// Tab 顺序（移植自 GPUI 的 `tab_stop.rs`）：每个带焦点句柄的元素每帧按绘制顺序登记
// 一次，Tab 键只在需要顺序时才排序。
//
// 顺序按（组路径，登记顺序）排：一个节点的路径是它外面各层 `Div::tab_group` 的
// `tab_index`，最后加上它自己的 `tab_index`；路径逐项比较，前缀相同时短的在前。
// 没有设 `tab_index` 的都是 0，所以普通元素就是绘制顺序；`tab_index` 小的靠前，
// 负数排在 0 之前，同一个 `tab_index` 的按绘制顺序。组把里面的元素收在一起：组本身
// 在外层顺序里占它自己的 `tab_index` 那个位置，组里面的 `tab_index` 又从 0 数起。
//
// 不是停靠点（`tab_stop` 为假）的元素也登记：它们不会被 Tab 选中，但焦点在它们身上
// 时，Tab 从它们所在的位置往后找，所以聚焦一个容器再按 Tab 会进到容器里的第一站。

///|
/// 登记过程里的一步：一个焦点句柄、进入一个组、离开一个组。缓存视图把自己这一段
/// 记下来，沿用时原样重放。
priv enum TabStopOperation {
  /// 句柄编号、`tab_index`、`tab_stop`（登记当时的值）
  Insert(Int32, Int32, Bool)
  Group(Int32)
  GroupEnd
}

///|
priv struct TabStopNode {
  /// 外层各组的 `tab_index`，最后一项是自己的 `tab_index`
  path : Array[Int32]
  /// 在登记历史里的下标，也就是登记顺序
  insertion : Int32
  id : Int32
  tab_stop : Bool
}

///|
/// 比较两条路径：逐项比较，前缀相同时短的在前。
fn compare_tab_path(a : Array[Int32], b : Array[Int32]) -> Int32 {
  let n = a.length().min(b.length())
  for i in 0..<n {
    let c = a[i].compare(b[i])
    if c != 0 {
      return c
    }
  }
  a.length().compare(b.length())
}

///|
fn tab_accepts(accept : ((Int32) -> Bool)?, id : Int32) -> Bool {
  match accept {
    Some(f) => f(id)
    None => true
  }
}

///|
priv struct TabStopMap {
  /// 正在登记的位置所在的组路径
  current_path : Array[Int32]
  history : Array[TabStopOperation]
  /// 每个句柄编号最近一次登记的节点在 `nodes` 里的位置
  by_id : @hashmap.HashMap[Int32, Int32]
  nodes : Array[TabStopNode]
  mut sorted : Bool
}

///|
fn TabStopMap::new() -> TabStopMap {
  {
    current_path: [],
    history: [],
    by_id: @hashmap.HashMap([]),
    nodes: [],
    sorted: false,
  }
}

///|
/// 登记一个焦点句柄。
fn TabStopMap::insert(
  self : TabStopMap,
  id : Int32,
  tab_index : Int32,
  tab_stop : Bool,
) -> Unit {
  self.history.push(Insert(id, tab_index, tab_stop))
  let path = self.current_path.copy()
  path.push(tab_index)
  self.by_id.set(id, self.nodes.length())
  self.sorted = false
  self.nodes.push({ path, insertion: self.history.length() - 1, id, tab_stop, })
}

///|
/// 进入一个组，直到对应的 `end_group`，里面登记的元素路径都带上 `tab_index`。
fn TabStopMap::begin_group(self : TabStopMap, tab_index : Int32) -> Unit {
  self.history.push(Group(tab_index))
  self.current_path.push(tab_index)
}

///|
fn TabStopMap::end_group(self : TabStopMap) -> Unit {
  self.history.push(GroupEnd)
  self.current_path.pop() |> ignore
}

///|
fn TabStopMap::clear(self : TabStopMap) -> Unit {
  self.current_path.clear()
  self.history.clear()
  self.by_id.clear()
  self.nodes.clear()
  self.sorted = false
}

///|
/// 登记历史现在有多少步：缓存视图画之前记下，画完取这之后的一段。
fn TabStopMap::paint_index(self : TabStopMap) -> Int32 {
  self.history.length()
}

///|
/// 重放缓存视图录下的一段登记：路径按重放时所在的组算。
fn TabStopMap::replay(
  self : TabStopMap,
  operations : Array[TabStopOperation],
) -> Unit {
  for operation in operations {
    match operation {
      Insert(id, tab_index, tab_stop) => self.insert(id, tab_index, tab_stop)
      Group(tab_index) => self.begin_group(tab_index)
      GroupEnd => self.end_group()
    }
  }
}

///|
/// 第一次需要顺序时才排序。节点的登记顺序都不相同，所以不会有相等的两项。
fn TabStopMap::ensure_sorted(self : TabStopMap) -> Unit {
  if self.sorted {
    return
  }
  self.nodes.sort_by((a, b) => {
    let c = compare_tab_path(a.path, b.path)
    if c != 0 {
      c
    } else {
      a.insertion.compare(b.insertion)
    }
  })
  self.by_id.clear()
  for position, node in self.nodes {
    // 同一个句柄登记过几次时取最近的一次
    match self.by_id.get(node.id) {
      Some(latest) if self.nodes[latest].insertion > node.insertion => ()
      _ => self.by_id.set(node.id, position)
    }
  }
  self.sorted = true
}

///|
/// 焦点在 `focused` 时的下一个停靠点；没有焦点（或焦点不在登记里）取第一个，
/// 到头了绕回第一个。`accept` 过滤候选，焦点陷阱用它只看里面的元素。
fn TabStopMap::next(
  self : TabStopMap,
  focused : Int32?,
  accept? : (Int32) -> Bool,
) -> Int32? {
  self.ensure_sorted()
  let n = self.nodes.length()
  let start = match focused {
    Some(id) =>
      match self.by_id.get(id) {
        Some(position) => position + 1
        None => 0
      }
    None => 0
  }
  for step in 0..<n {
    let node = self.nodes[(start + step) % n]
    if node.tab_stop && tab_accepts(accept, node.id) {
      return Some(node.id)
    }
  }
  None
}

///|
/// 焦点在 `focused` 时的上一个停靠点；没有焦点取最后一个，到头了绕回最后一个。
fn TabStopMap::prev(
  self : TabStopMap,
  focused : Int32?,
  accept? : (Int32) -> Bool,
) -> Int32? {
  self.ensure_sorted()
  let n = self.nodes.length()
  let end = match focused {
    Some(id) =>
      match self.by_id.get(id) {
        Some(position) => position
        None => n
      }
    None => n
  }
  // 焦点之前的从近到远，再从最后往焦点（含它自己）倒着找
  for step in 0..<n {
    let position = (end - 1 - step + n) % n
    let node = self.nodes[position]
    if node.tab_stop && tab_accepts(accept, node.id) {
      return Some(node.id)
    }
  }
  None
}
