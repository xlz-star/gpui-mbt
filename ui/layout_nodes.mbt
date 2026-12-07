// 跨帧保留布局树。
//
// 元素树每帧重建，但 chicle 的布局树保留下来：提交时把本帧登记的节点和上一帧
// 的节点配对，配上的沿用上一帧的 chicle 节点。有编号（`Div::id`）的元素和视图的
// 节点按编号路径配对，挪到哪里都认得出；没有编号的在配好的父节点下按位置配对
// （只数没有编号的兄弟），所以在一个父节点下插入、删除元素，不会让别的父节点
// 下的节点错位。样式（只看 `LayoutStyle`）、子节点和测量键都没变的节点不动，
// chicle 的缓存继续有效；变了的节点经 `set_style` / `set_children` / `mark_dirty`
// 让它和祖先的缓存失效。只改颜色的帧（悬停、按下）因此几乎不用重新布局，输入
// 文字只让那一行文字到根节点的路径重新计算，弹出、收起一块内容只让它所在的父
// 节点到根节点的路径重新计算。整棵树一个节点都没变、可用空间也和上次一样时，
// 干脆不再计算，沿用上一次的结果。

///|
/// 本帧（或上一帧）登记的一个布局节点。
priv struct LayoutNode {
  /// chicle 节点编号：提交时取配上的上一帧节点的，配不上的新建；提交前是 -1
  mut id : Int32
  /// 块级父容器登记时会把收缩系数改成 0，所以可变
  mut style : LayoutStyle
  /// 子节点在同一帧里的编号
  children : Array[LayoutId]
  measure : Measure
  /// 配对用的键（编号路径的散列，见 `element_path_key`）；0 表示没有键
  mut key : UInt64
  /// 父节点在同一帧里的编号，父节点登记时填写；没有父节点时为 -1
  mut parent : Int32
  /// 以下由提交时的配对（`LayoutState::match_nodes`）填写。
  /// 按键配对：有键，并且是这一帧里第一个用这个键的节点
  mut keyed : Bool
  /// 配上的另一帧的节点：本帧的节点指向上一帧的，上一帧的指回来；没配上为 -1。
  /// 提交完清回 -1
  mut partner : Int32
  /// 配上了，并且子节点（chicle 编号）和配上的节点的不同
  mut relink : Bool
}

///|
priv enum Measure {
  /// 容器
  Container
  /// 测量叶子：缓存键（没有键时每帧都重新测量）和测量函数
  Measured(String?, MeasureFn)
}

///|
/// 两帧之间测量叶子的结果能否沿用。
fn Measure::reusable(self : Measure, previous : Measure) -> Bool {
  match (self, previous) {
    (Container, Container) => true
    (Measured(Some(key), _), Measured(Some(previous_key), _)) =>
      key == previous_key
    _ => false
  }
}

///|
/// 一棵跨帧保留的布局树。窗口的元素树用一棵；单独布局的子树（`LayoutRoot`，
/// 见 `layout_root.mbt`）各用一棵。
priv struct LayoutState {
  mut tree : @layout_tree.ChicleTree[Unit]
  /// 上一帧提交给布局树的节点，按登记顺序
  mut nodes : Array[LayoutNode]
  /// 本帧登记的节点
  mut next_nodes : Array[LayoutNode]
  /// 上一帧有键的节点（`nodes` 里的编号），按给键的顺序
  mut keyed_nodes : Array[Int32]
  /// 本帧的
  mut next_keyed_nodes : Array[Int32]
  /// 上一帧按键配对的节点：键到它在 `keyed_nodes` 里的位置。键的顺序和上一帧
  /// 一样时原样沿用，否则提交时在 `spare_keys` 里重建再换过来
  mut keys : @hashmap.HashMap[UInt64, Int32]
  mut spare_keys : @hashmap.HashMap[UInt64, Int32]
  /// 布局树里已删除的节点数（chicle 不复用节点槽位）
  mut removed : Int32
  /// 本帧测量叶子的测量函数，按 chicle 节点编号
  measures : @hashmap.HashMap[Int32, MeasureFn]
  /// 上一次计算之后布局树有变化（增删节点、改样式、子节点或测量键）
  mut changed : Bool
  /// 上一次计算的根节点（chicle 编号）和两个方向的可用空间
  mut computed : (Int32, AvailableSpace, AvailableSpace)?
}

///|
fn LayoutState::new() -> LayoutState {
  {
    tree: @layout_tree.ChicleTree::ChicleTree(),
    nodes: [],
    next_nodes: [],
    keyed_nodes: [],
    next_keyed_nodes: [],
    keys: @hashmap.HashMap([]),
    spare_keys: @hashmap.HashMap([]),
    removed: 0,
    measures: @hashmap.HashMap([]),
    changed: true,
    computed: None,
  }
}

///|
/// 已删除的节点超过这个数、且多于存活节点时，下一帧整棵布局树重建。
let max_removed_layout_nodes : Int32 = 1024

///|
fn Window::begin_layout_frame(self : Window) -> Unit {
  let state = self.layout_state
  if state.removed > max_removed_layout_nodes &&
    state.removed > state.nodes.length() {
    state.tree = @layout_tree.ChicleTree::ChicleTree()
    state.nodes.clear()
    state.keyed_nodes.clear()
    state.keys.clear()
    state.removed = 0
  }
  state.next_nodes.clear()
  state.next_keyed_nodes.clear()
  state.measures.clear()
}

///|
/// 测量叶子的子节点：都是空的，共用一个
let no_layout_children : Array[LayoutId] = []

///|
/// 登记一个布局节点，`key` 是配对用的键（0 表示没有）。chicle 节点在
/// `commit_layout` 里配对后才确定，样式和子节点也在那时写进布局树。
fn Window::push_layout_node(
  self : Window,
  style : LayoutStyle,
  children : Array[LayoutId],
  measure : Measure,
  key : UInt64,
) -> LayoutId {
  let state = self.layout_state
  let next = state.next_nodes
  let index = next.length()
  for child in children {
    next[child.0].parent = index
  }
  next.push({
    id: -1,
    style,
    children,
    measure,
    key,
    parent: -1,
    keyed: false,
    partner: -1,
    relink: false,
  })
  if key != 0 {
    state.next_keyed_nodes.push(index)
  }
  LayoutId(index)
}

///|
/// FNV-1a 散列接上字符串 `s` 的各个码元。
fn fnv1a(hash : UInt64, s : String) -> UInt64 {
  let mut hash = hash
  for i in 0..<s.length() {
    hash = (hash ^ s.at(i).to_uint64()) * 0x100000001b3UL
  }
  hash
}

///|
/// 编号路径散列的前缀缓存：最近一次算键时路径的各段（按对象比较）和算到这一段
/// （连同后面的 `/`）为止的散列。同一帧里相邻元素的路径大多有共同的前缀，只用
/// 接着算不同的部分。
priv struct PathHashes {
  ids : Array[String]
  hashes : Array[UInt64]
}

///|
let path_hashes : PathHashes = { ids: [], hashes: [], }

///|
/// 编号路径（`ids` 各段后面接 `/`，再接上 `last`）的 64 位散列，作节点配对的
/// 键。散列撞上了只是少沿用些缓存：配上的节点照样比较样式、子节点和测量键。
/// 0 留给“没有键”。
fn element_path_key(ids : Array[String], last : String?) -> UInt64 {
  let cache = path_hashes
  let mut depth = 0
  while depth < ids.length() &&
        depth < cache.ids.length() &&
        physical_equal(cache.ids[depth], ids[depth]) {
    depth += 1
  }
  cache.ids.truncate(depth)
  cache.hashes.truncate(depth)
  let mut hash = if depth == 0 {
    0xcbf29ce484222325UL
  } else {
    cache.hashes[depth - 1]
  }
  for i in depth..<ids.length() {
    hash = (fnv1a(hash, ids[i]) ^ 0x2FUL) * 0x100000001b3UL
    cache.ids.push(ids[i])
    cache.hashes.push(hash)
  }
  if last is Some(last) {
    hash = fnv1a(hash, last)
  }
  if hash == 0 {
    1
  } else {
    hash
  }
}

///|
/// 有编号 `id` 的元素的节点配对用的键：从根到它的编号路径（与在它里面时的
/// `global_element_id` 相同）。没有编号时是 0（没有键）。
fn Window::layout_key(self : Window, id : String?) -> UInt64 {
  guard id is Some(_) else { return 0 }
  element_path_key(self.element_ids, id)
}

///|
/// 登记一个有子节点的布局节点。`children` 交给窗口留到下一帧配对时用，之后
/// 不能再改。
pub fn Window::request_layout(
  self : Window,
  style : Style,
  children : Array[LayoutId],
) -> LayoutId {
  self.request_keyed_layout(style, children, 0)
}

///|
/// 登记一个有子节点的布局节点，`key` 是配对用的键（见 `Window::layout_key`，
/// 0 表示没有）。`children` 同 `Window::request_layout`，之后不能再改。
fn Window::request_keyed_layout(
  self : Window,
  style : Style,
  children : Array[LayoutId],
  key : UInt64,
) -> LayoutId {
  if style.display is Block {
    // 块级容器按纵向 flex 布局（见 `LayoutStyle::to_chicle`），子元素不能被压缩
    for child in children {
      let node = self.layout_state.next_nodes[child.0]
      if node.style.flex_shrink != 0.0 {
        node.style = { ..node.style, flex_shrink: 0.0, }
      }
    }
  }
  self.push_layout_node(style.layout_style(), children, Container, key)
}

///|
/// 刚登记的节点 `id` 还没有配对用的键时，用当前的编号路径作键（视图的节点：
/// 路径以视图那一段结尾）。
fn Window::key_layout_node(self : Window, id : LayoutId) -> Unit {
  let state = self.layout_state
  let node = state.next_nodes[id.0]
  if node.key == 0 {
    node.key = element_path_key(self.element_ids, None)
    state.next_keyed_nodes.push(id.0)
  }
}

///|
/// 登记一个叶子节点，尺寸由 `measure` 决定（文字等）。
///
/// `key` 相同表示测量结果相同（同样的约束下 `measure` 返回同样的尺寸），
/// 下一帧 `key` 不变时沿用上一帧的测量结果；不给 `key` 时每帧都重新测量。
pub fn Window::request_measured_layout(
  self : Window,
  style : Style,
  measure : MeasureFn,
  key? : String,
) -> LayoutId {
  self.push_layout_node(
    style.layout_style(),
    no_layout_children,
    Measured(key, measure),
    0,
  )
}

///|
/// 本帧的节点 `next[i]` 和上一帧的节点 `previous[p]` 配成一对。
fn pair_layout_nodes(
  next : Array[LayoutNode],
  i : Int32,
  previous : Array[LayoutNode],
  p : Int32,
) -> Unit {
  next[i].partner = p
  previous[p].partner = i
}

///|
/// 上一帧的节点还能按位置配对：没有按键配对，也还没配上。
fn LayoutNode::unclaimed(self : LayoutNode) -> Bool {
  !self.keyed && self.partner < 0
}

///|
/// 有键的节点按键配对：同一帧里重复的键只有第一个（按给键的顺序）算数，其余
/// 的当作没有键。键的顺序和上一帧完全一样时（多数帧）逐个对应，不查表。
fn LayoutState::match_keys(self : LayoutState) -> Unit {
  let previous = self.nodes
  let next = self.next_nodes
  let old_keyed = self.keyed_nodes
  let new_keyed = self.next_keyed_nodes
  let mut same = old_keyed.length() == new_keyed.length()
  for j = 0; same && j < new_keyed.length(); j = j + 1 {
    same = next[new_keyed[j]].key == previous[old_keyed[j]].key
  }
  if same {
    for j, i in new_keyed {
      let p = old_keyed[j]
      if previous[p].keyed {
        next[i].keyed = true
        pair_layout_nodes(next, i, previous, p)
      }
    }
    return
  }
  let keys = self.spare_keys
  for j, i in new_keyed {
    let node = next[i]
    guard !keys.contains(node.key) else { continue }
    keys.set(node.key, j)
    node.keyed = true
    if self.keys.get(node.key) is Some(k) {
      pair_layout_nodes(next, i, previous, old_keyed[k])
    }
  }
  self.keys.clear()
  self.spare_keys = self.keys
  self.keys = keys
}

///|
/// 把本帧登记的节点和上一帧的配对，填写两帧节点的 `partner`。
///
/// 1. 有键的按键配对，见 `LayoutState::match_keys`。
/// 2. 没有键的按位置配对：没有父节点的（根）和上一帧没有父节点的从后往前依次
///    配对；父节点配上了的，它没有键的子节点和配上的那个节点没有键的子节点
///    依次配对。父节点没配上时它没有键的子节点也都不配（有键的照样按键配）。
///
/// 节点总在子节点之后登记，所以倒着走时父节点总比子节点先配好。
fn LayoutState::match_nodes(self : LayoutState) -> Unit {
  let previous = self.nodes
  let next = self.next_nodes
  self.match_keys()
  // 根一般只有一个，排在最后
  let mut root = previous.length() - 1
  for i = next.length() - 1; i >= 0; i = i - 1 {
    let node = next[i]
    if node.parent < 0 && !node.keyed {
      while root >= 0 &&
            !(previous[root].parent < 0 && previous[root].unclaimed()) {
        root -= 1
      }
      if root >= 0 {
        pair_layout_nodes(next, i, previous, root)
        root -= 1
      }
    }
    guard node.partner >= 0 else { continue }
    let old_children = previous[node.partner].children
    let mut k = 0
    for child in node.children {
      guard !next[child.0].keyed else { continue }
      while k < old_children.length() &&
            !previous[old_children[k].0].unclaimed() {
        k += 1
      }
      guard k < old_children.length() else { break }
      pair_layout_nodes(next, child.0, previous, old_children[k].0)
      k += 1
    }
  }
}

///|
/// 本帧的节点 `node` 和配上的上一帧节点 `old` 的子节点（chicle 编号）相同。
fn same_layout_children(
  node : LayoutNode,
  next : Array[LayoutNode],
  old : LayoutNode,
  previous : Array[LayoutNode],
) -> Bool {
  guard node.children.length() == old.children.length() else { return false }
  for i, child in node.children {
    if next[child.0].id != previous[old.children[i].0].id {
      return false
    }
  }
  true
}

///|
/// 节点的子节点（chicle 编号）。
fn layout_children_ids(
  node : LayoutNode,
  next : Array[LayoutNode],
) -> Array[Int32] {
  node.children.map(child => next[child.0].id)
}

///|
/// 把本帧登记的节点和上一帧的配对（见 `LayoutState::match_nodes`），写进布局
/// 树：配上的沿用 chicle 节点，只写变了的部分；配不上的新建，上一帧多出来的
/// 删掉。有任何变化时记下，让 `compute_layout` 重新计算。
fn Window::commit_layout(self : Window) -> Unit {
  let state = self.layout_state
  state.match_nodes()
  let previous = state.nodes
  let next = state.next_nodes
  let tree = state.tree
  let measures = state.measures
  layout_call(() => {
    let mut matched = 0
    for node in next {
      if node.partner >= 0 {
        matched += 1
        let old = previous[node.partner]
        node.id = old.id
        // 子节点先登记，编号已经定了。子节点有变化的先拆开，等所有节点都拆完
        // 再接上：节点换了父节点时，不会同时挂在新旧两个父节点下，也不会暂时
        // 成环
        if !same_layout_children(node, next, old, previous) {
          node.relink = true
          if !old.children.is_empty() {
            tree.set_children(node.id, [])
          }
        }
      } else {
        // chicle 的 flex 算法按“有没有上下文”区分测量叶子和空容器
        let style = node.style.to_chicle()
        node.id = match node.measure {
          Measured(_, _) => tree.new_leaf_with_context(style, ())
          Container => tree.new_leaf(style)
        }
        state.changed = true
      }
      if node.measure is Measured(_, measure) {
        measures.set(node.id, measure)
      }
    }
    if matched < previous.length() {
      for old in previous {
        if old.partner < 0 {
          tree.remove(old.id)
          state.removed += 1
          state.changed = true
        }
      }
    }
    for node in next {
      guard node.partner >= 0 else {
        if !node.children.is_empty() {
          tree.set_children(node.id, layout_children_ids(node, next))
        }
        continue
      }
      let old = previous[node.partner]
      node.partner = -1
      if node.style != old.style {
        tree.set_style(node.id, node.style.to_chicle())
        state.changed = true
      }
      if node.relink {
        node.relink = false
        tree.set_children(node.id, layout_children_ids(node, next))
        state.changed = true
      }
      match (node.measure, old.measure) {
        (Measured(_, _), Container) => {
          tree.set_node_context(node.id, ())
          state.changed = true
        }
        (Container, Measured(_, _)) => {
          tree.clear_node_context(node.id)
          state.changed = true
        }
        (measure, old_measure) =>
          if !measure.reusable(old_measure) {
            tree.mark_dirty(node.id)
            state.changed = true
          }
      }
    }
  })
  previous.clear()
  state.nodes = next
  state.next_nodes = previous
  let keyed = state.keyed_nodes
  keyed.clear()
  state.keyed_nodes = state.next_keyed_nodes
  state.next_keyed_nodes = keyed
}

///|
fn layout_space(space : AvailableSpace) -> @layout_geometry.AvailableSpace {
  match space {
    Definite(v) => AvailDefinite(v.to_double())
    MinContent => AvailMinContent
    MaxContent => AvailMaxContent
  }
}

///|
/// 以 `root` 为根、在 `width` x `height` 的可用空间里计算布局。布局树自上次
/// 计算以来没有变化、根和可用空间也相同时不再计算：上次的结果仍然有效。
fn Window::compute_layout(
  self : Window,
  root : LayoutId,
  width : AvailableSpace,
  height : AvailableSpace,
) -> Unit {
  let state = self.layout_state
  let computed = Some((state.nodes[root.0].id, width, height))
  if !state.changed && state.computed == computed {
    return
  }
  let measures = state.measures
  layout_call(() => {
    state.tree.compute_layout_with_measure(
      state.nodes[root.0].id,
      { width: layout_space(width), height: layout_space(height), },
      (known, available, node, _context, _style) => {
        match measures.get(node) {
          Some(measure) => {
            let (w, h) = measure(
              known.width.map(Float::from_double),
              known.height.map(Float::from_double),
              available_space(available.width),
              available_space(available.height),
            )
            { width: w.to_double(), height: h.to_double(), }
          }
          // 没有子元素的容器
          None => { width: 0.0, height: 0.0, }
        }
      },
    )
  })
  state.changed = false
  state.computed = computed
}

///|
fn Window::layout(self : Window, id : LayoutId) -> NodeLayout {
  let state = self.layout_state
  let layout = layout_call(() => state.tree.layout(state.nodes[id.0].id))
  {
    x: Float::from_double(layout.location.x),
    y: Float::from_double(layout.location.y),
    width: Float::from_double(layout.size.width),
    height: Float::from_double(layout.size.height),
  }
}
