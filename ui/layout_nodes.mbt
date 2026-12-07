// 跨帧保留布局树。
//
// 元素树每帧重建，但 chicle 的布局树保留下来：本帧第 i 个登记的布局节点沿用
// 上一帧第 i 个节点。样式（只看 `LayoutStyle`）、子节点和测量键都没变的节点
// 不动，chicle 的缓存继续有效；变了的节点经 `set_style` / `set_children` /
// `mark_dirty` 让它和祖先的缓存失效。只改颜色的帧（悬停、按下）因此几乎不用
// 重新布局，输入文字只让那一行文字到根节点的路径重新计算。整棵树一个节点都没
// 变、可用空间也和上次一样时，干脆不再计算，沿用上一次的结果。

///|
/// 本帧（或上一帧）登记的一个布局节点。
priv struct LayoutNode {
  /// chicle 节点编号，跨帧沿用
  id : Int32
  /// 块级父容器登记时会把收缩系数改成 0，所以可变
  mut style : LayoutStyle
  children : Array[Int32]
  measure : Measure
}

///|
priv enum Measure {
  /// 容器
  Container
  /// 测量叶子和它的缓存键；没有键时每帧都重新测量
  Measured(String?)
}

///|
/// 两帧之间测量叶子的结果能否沿用。
fn Measure::reusable(self : Measure, previous : Measure) -> Bool {
  match (self, previous) {
    (Container, Container) => true
    (Measured(Some(key)), Measured(Some(previous_key))) => key == previous_key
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
    state.removed = 0
  }
  state.next_nodes.clear()
  state.measures.clear()
}

///|
/// 登记一个布局节点：沿用上一帧同一位置的 chicle 节点，没有时新建。
/// 样式和子节点在 `commit_layout` 里才写进布局树。
fn Window::push_layout_node(
  self : Window,
  style : LayoutStyle,
  children : Array[LayoutId],
  measure : Measure,
) -> LayoutId {
  let state = self.layout_state
  let index = state.next_nodes.length()
  let id = if index < state.nodes.length() {
    state.nodes[index].id
  } else {
    // chicle 的 flex 算法按“有没有上下文”区分测量叶子和空容器
    match measure {
      Measured(_) =>
        state.tree.new_leaf_with_context(@layout_style.Style::default(), ())
      Container => state.tree.new_leaf(@layout_style.Style::default())
    }
  }
  let next = state.next_nodes
  next.push({ id, style, children: children.map(c => next[c.0].id), measure, })
  LayoutId(index)
}

///|
/// 登记一个有子节点的布局节点。
pub fn Window::request_layout(
  self : Window,
  style : Style,
  children : Array[LayoutId],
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
  self.push_layout_node(style.layout_style(), children, Container)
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
  let id = self.push_layout_node(style.layout_style(), [], Measured(key))
  self.layout_state.measures.set(self.layout_state.next_nodes[id.0].id, measure)
  id
}

///|
/// 把本帧登记的节点写进布局树，删掉上一帧多出来的节点；有任何变化时记下，
/// 让 `compute_layout` 重新计算。
fn Window::commit_layout(self : Window) -> Unit {
  let state = self.layout_state
  let previous = state.nodes
  let next = state.next_nodes
  let tree = state.tree
  if next.length() != previous.length() {
    state.changed = true
  }
  layout_call(() => {
    for i in next.length()..<previous.length() {
      tree.remove(previous[i].id)
    }
    // 先拆开子节点有变化的节点，再统一接上：节点换了父节点时，不会同时
    // 挂在新旧两个父节点下
    for i, node in next {
      if i < previous.length() &&
        node.children != previous[i].children &&
        !previous[i].children.is_empty() {
        tree.set_children(node.id, [])
      }
    }
    for i, node in next {
      guard i < previous.length() else {
        tree.set_style(node.id, node.style.to_chicle())
        if !node.children.is_empty() {
          tree.set_children(node.id, node.children)
        }
        continue
      }
      let old = previous[i]
      if node.style != old.style {
        tree.set_style(node.id, node.style.to_chicle())
        state.changed = true
      }
      if node.children != old.children {
        tree.set_children(node.id, node.children)
        state.changed = true
      }
      match (node.measure, old.measure) {
        (Measured(_), Container) => {
          tree.set_node_context(node.id, ())
          state.changed = true
        }
        (Container, Measured(_)) => {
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
  if previous.length() > next.length() {
    state.removed += previous.length() - next.length()
  }
  previous.clear()
  state.nodes = next
  state.next_nodes = previous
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
