// 缓存沿用的随机差分测试：随机建一棵布局树（flex / block / grid 混合，带测量叶子），
// 之后改 7 轮样式、子节点、上下文，每轮在跨轮保留、带着各级缓存的树上布局，再和按
// 同样的操作重放出来、只布局一次的新树逐节点比较最终布局。两边必须相同：沿用缓存
// 只是省掉计算，不能改变结果。
//
// 生成器原样保留，种子 139、803、1013 是两处缓存错误的现场（量自动最小尺寸时临时
// 清掉主轴尺寸量出的结果留在了尺寸缓存里；更深处的基线从子树里残留的位置算）。
// 百分比取值按 chicle 的小数写法是 10–100，即 1000%–10000%，树比真实界面极端得多，
// 只用来逼出缓存问题，不代表期望的布局。

///|
struct Rng {
  mut state : UInt32
}

///|
fn Rng::next(self : Rng) -> Int32 {
  let mut x = self.state
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  self.state = x
  x.reinterpret_as_int() & 0x7FFFFFFF
}

///|
fn Rng::below(self : Rng, n : Int32) -> Int32 {
  self.next() % n
}

///|
fn Rng::chance(self : Rng, percent : Int32) -> Bool {
  self.below(100) < percent
}

///|
fn[T] Rng::pick(self : Rng, items : Array[T]) -> T {
  items[self.below(items.length())]
}

///|
fn[T] shuffled(rng : Rng, items : Array[T]) -> Array[T] {
  let copy = items.copy()
  for i = copy.length() - 1; i > 0; i = i - 1 {
    let j = rng.below(i + 1)
    let t = copy[i]
    copy[i] = copy[j]
    copy[j] = t
  }
  copy
}

///|
let lengths : Array[Double] = [
  0.0, 0.5, 1.0, 2.5, 3.0, 4.1, 7.3, 10.0, 12.5, 20.0, 33.33, 40.0,
]

///|
let percents : Array[Double] = [10.0, 25.0, 33.3, 50.0, 66.67, 100.0]

///|
let gaps : Array[Double] = [0.0, 1.5, 4.0, 9.1]

///|
fn rand_dim(rng : Rng) -> @style.Dimension {
  match rng.below(12) {
    0 => @style.DimAuto
    1 | 2 => @style.DimPercent(rng.pick(percents))
    3 => @style.DimMinContent
    4 => @style.DimMaxContent
    _ => @style.DimLength(rng.pick(lengths))
  }
}

///|
fn rand_side(rng : Rng, auto_ok~ : Bool) -> @style.Dimension {
  if auto_ok && rng.chance(15) {
    @style.DimAuto
  } else if rng.chance(45) {
    @style.DimLength(0.0)
  } else {
    @style.DimLength(rng.pick(lengths))
  }
}

///|
fn rand_rect(rng : Rng, auto_ok~ : Bool) -> @geometry.Rect[@style.Dimension] {
  @geometry.Rect(
    left=rand_side(rng, auto_ok~),
    right=rand_side(rng, auto_ok~),
    top=rand_side(rng, auto_ok~),
    bottom=rand_side(rng, auto_ok~),
  )
}

///|
fn rand_align(rng : Rng) -> @style.AlignItems {
  rng.pick([
    @style.ItemsStart,
    @style.ItemsEnd,
    @style.ItemsFlexStart,
    @style.ItemsFlexEnd,
    @style.ItemsCenter,
    @style.ItemsBaseline,
    @style.ItemsStretch,
  ])
}

///|
fn rand_content_align(rng : Rng) -> @style.AlignContent {
  rng.pick([
    @style.AlignStart,
    @style.AlignEnd,
    @style.AlignFlexStart,
    @style.AlignFlexEnd,
    @style.AlignCenter,
    @style.AlignStretch,
    @style.AlignSpaceBetween,
    @style.AlignSpaceEvenly,
    @style.AlignSpaceAround,
  ])
}

///|
fn rand_tracks(rng : Rng) -> Array[@style.Dimension] {
  let n = rng.below(3) + 1
  Array::makei(n, _ => {
    rng.pick([
      @style.DimAuto,
      @style.DimLength(rng.pick(lengths)),
      @style.DimFr(1.0),
      @style.DimFr(2.5),
      @style.DimPercent(30.0),
      @style.DimMinMax(@style.DimLength(3.0), @style.DimFr(1.0)),
      @style.DimFitContent(@style.DimLength(50.0)),
    ])
  })
}

///|
fn rand_placement(rng : Rng) -> @geometry.Line[@style.GridPlacement] {
  let place = () => {
    rng.pick([
      @style.PlaceAuto,
      @style.PlaceAuto,
      @style.PlaceAuto,
      @style.PlaceLine(rng.below(3) + 1),
      @style.PlaceSpan(rng.below(2) + 1),
    ])
  }
  @geometry.Line(start=place(), end=place())
}

///|
fn rand_style(rng : Rng, container~ : Bool) -> @style.Style {
  let display = if container {
    if rng.chance(8) {
      @style.DisplayNone
    } else {
      rng.pick([
        @style.DisplayFlex,
        @style.DisplayFlex,
        @style.DisplayFlex,
        @style.DisplayBlock,
        @style.DisplayGrid,
      ])
    }
  } else if rng.chance(10) {
    @style.DisplayNone
  } else {
    rng.pick([@style.DisplayFlex, @style.DisplayBlock])
  }
  let position = if rng.chance(20) {
    @style.PosAbsolute
  } else {
    @style.PosRelative
  }
  let mut style = @style.Style::default()
    .with_display(display)
    .with_position(position)
    .with_size(@geometry.Size(width=rand_dim(rng), height=rand_dim(rng)))
    .with_padding(rand_rect(rng, auto_ok=false))
    .with_border(rand_rect(rng, auto_ok=false))
    .with_margin(rand_rect(rng, auto_ok=true))
    .with_gap(
      @geometry.Size(
        width=@style.DimLength(rng.pick(gaps)),
        height=@style.DimLength(rng.pick(gaps)),
      ),
    )
    .with_flex_direction(
      rng.pick([
        @style.FlexRow,
        @style.FlexRow,
        @style.FlexColumn,
        @style.FlexRowReverse,
        @style.FlexColumnReverse,
      ]),
    )
    .with_flex_wrap(
      rng.pick([
        @style.FlexNoWrap,
        @style.FlexNoWrap,
        @style.FlexWrap,
        @style.FlexWrapReverse,
      ]),
    )
    .with_flex_grow(rng.pick([0.0, 0.0, 0.0, 1.0, 2.5]))
    .with_flex_shrink(rng.pick([0.0, 1.0, 1.0, 2.5]))
    .with_flex_basis(
      rng.pick([
        @style.DimAuto,
        @style.DimAuto,
        @style.DimAuto,
        @style.DimLength(rng.pick(lengths)),
        @style.DimPercent(50.0),
      ]),
    )
    .with_inset(rand_rect(rng, auto_ok=true))
    .with_overflow(
      @geometry.Point(
        x=rng.pick([
          @style.OverflowVisible,
          @style.OverflowVisible,
          @style.OverflowClip,
          @style.OverflowScroll,
        ]),
        y=rng.pick([
          @style.OverflowVisible,
          @style.OverflowVisible,
          @style.OverflowHidden,
          @style.OverflowScroll,
        ]),
      ),
    )
    .with_scrollbar_width(rng.pick([0.0, 0.0, 3.5]))
    .with_grid_template_columns(rand_tracks(rng))
    .with_grid_template_rows(rand_tracks(rng))
    .with_grid_auto_flow(
      rng.pick([@style.Row, @style.Column, @style.RowDense, @style.ColumnDense]),
    )
    .with_grid_row(rand_placement(rng))
    .with_grid_column(rand_placement(rng))
  if rng.chance(30) {
    style = style.with_align_items(rand_align(rng))
  }
  if rng.chance(30) {
    style = style.with_align_self(rand_align(rng))
  }
  if rng.chance(30) {
    style = style.with_justify_content(rand_content_align(rng))
  }
  if rng.chance(20) {
    style = style.with_align_content(rand_content_align(rng))
  }
  if rng.chance(20) {
    style = style.with_justify_items(rand_align(rng))
  }
  if rng.chance(20) {
    style = style.with_min_size(
      @geometry.Size(width=rand_dim(rng), height=rand_dim(rng)),
    )
  }
  if rng.chance(30) {
    style = style.with_max_size(
      @geometry.Size(width=rand_dim(rng), height=rand_dim(rng)),
    )
  }
  if rng.chance(10) {
    style = style.with_aspect_ratio(rng.pick([0.5, 1.0, 1.618]))
  }
  if rng.chance(10) {
    style = style.with_box_sizing(@style.ContentBox)
  }
  style
}

///|
enum Op {
  NewLeaf(@style.Style)
  NewMeasured(@style.Style)
  NewNode(@style.Style, Array[Int32])
  SetStyle(Int32, @style.Style)
  SetChildren(Int32, Array[Int32])
  RemoveChild(Int32, Int32)
  AddChild(Int32, Int32)
  MarkDirty(Int32)
  SetContext(Int32)
  ClearContext(Int32)
}

///|
/// 操作记录对应的树结构：每个节点的父节点（-1 表示没有）和子节点。
struct Model {
  mut created : Int32
  parent : Array[Int32]
  children : Array[Array[Int32]]
  styles : Array[@style.Style]
}

///|
fn Model::Model() -> Model {
  { created: 0, parent: [], children: [], styles: [], }
}

///|
/// 把 `op` 应用到模型上，新建的节点返回编号。
fn Model::emit(self : Model, op : Op) -> Int32 {
  match op {
    NewLeaf(style) | NewMeasured(style) | NewNode(style, _) => {
      let id = self.created
      self.created += 1
      self.parent.push(-1)
      self.children.push([])
      self.styles.push(style)
      match op {
        NewNode(_, kids) =>
          for k in kids {
            self.parent[k] = id
            self.children[id].push(k)
          }
        _ => ()
      }
      id
    }
    SetStyle(id, style) => {
      self.styles[id] = style
      -1
    }
    MarkDirty(_) | SetContext(_) | ClearContext(_) => -1
    SetChildren(p, kids) => {
      for old in self.children[p] {
        self.parent[old] = -1
      }
      self.children[p].clear()
      for k in kids {
        self.parent[k] = p
        self.children[p].push(k)
      }
      -1
    }
    RemoveChild(p, c) => {
      let mut i = 0
      while i < self.children[p].length() && self.children[p][i] != c {
        i += 1
      }
      if i < self.children[p].length() {
        ignore(self.children[p].remove(i))
      }
      self.parent[c] = -1
      -1
    }
    AddChild(p, c) => {
      self.parent[c] = p
      self.children[p].push(c)
      -1
    }
  }
}

///|
/// `node` 是不是 `root` 或者它的后代。
fn Model::in_subtree(self : Model, root : Int32, node : Int32) -> Bool {
  let mut cur = node
  while cur >= 0 {
    if cur == root {
      return true
    }
    cur = self.parent[cur]
  }
  false
}

///|
/// `root` 子树里的全部节点，先父后子。
fn Model::reachable(self : Model, root : Int32) -> Array[Int32] {
  let nodes = [root]
  for i = 0; i < nodes.length(); i = i + 1 {
    for child in self.children[nodes[i]] {
      nodes.push(child)
    }
  }
  nodes
}

///|
fn gen_leaf(rng : Rng) -> Op {
  if rng.chance(40) {
    NewMeasured(rand_style(rng, container=false))
  } else {
    NewLeaf(rand_style(rng, container=false))
  }
}

///|
struct Log {
  ops : Array[Op]
  model : Model
}

///|
/// 记下 `op` 并应用到模型上，新建的节点返回编号。
fn Log::emit(self : Log, op : Op) -> Int32 {
  self.ops.push(op)
  self.model.emit(op)
}

///|
fn gen_build(rng : Rng, log : Log) -> Unit {
  let unparented : Array[Int32] = []
  for _ in 0..<(rng.below(6) + 2) {
    unparented.push(log.emit(gen_leaf(rng)))
  }
  for _ in 0..<(rng.below(3) + 1) {
    let level : Array[Int32] = []
    for _ in 0..<(rng.below(4) + 1) {
      let kids : Array[Int32] = []
      // 留一个给根
      let can_take = if unparented.length() > 1 {
        unparented.length() - 1
      } else {
        0
      }
      let take = if can_take > 0 { rng.below(can_take + 1) } else { 0 }
      for _ in 0..<take {
        let i = rng.below(unparented.length())
        kids.push(unparented[i])
        ignore(unparented.remove(i))
      }
      for _ in 0..<rng.below(3) {
        kids.push(log.emit(gen_leaf(rng)))
      }
      level.push(log.emit(NewNode(rand_style(rng, container=true), kids)))
    }
    unparented.append(level)
  }
  let root_style = rand_style(rng, container=true)
    .with_display(@style.DisplayFlex)
    .with_position(@style.PosRelative)
  ignore(log.emit(NewNode(root_style, unparented.copy())))
}

///|
fn leaf_like(model : Model, rng : Rng) -> Int32 {
  let mut id = rng.below(model.created)
  for _ in 0..<20 {
    if model.children[id].length() == 0 {
      break
    }
    id = rng.below(model.created)
  }
  id
}

///|
fn parent_with_children(model : Model, rng : Rng) -> Int32 {
  let mut id = rng.below(model.created)
  for _ in 0..<20 {
    if model.children[id].length() > 0 {
      break
    }
    id = rng.below(model.created)
  }
  id
}

///|
fn gen_mutations(rng : Rng, log : Log, root : Int32) -> Unit {
  let model = log.model
  let any = () => rng.below(model.created)
  match rng.below(14) {
    0 | 1 =>
      // 改一个叶子的样式
      ignore(
        log.emit(
          SetStyle(leaf_like(model, rng), rand_style(rng, container=false)),
        ),
      )
    2 | 3 | 4 =>
      ignore(log.emit(SetStyle(any(), rand_style(rng, container=true))))
    5 | 6 => {
      // 子节点换顺序，有时加一个新叶子
      let p = parent_with_children(model, rng)
      if model.children[p].length() > 0 {
        let kids = shuffled(rng, model.children[p])
        if rng.chance(50) {
          kids.push(log.emit(gen_leaf(rng)))
        }
        ignore(log.emit(SetChildren(p, kids)))
      }
    }
    7 | 8 => {
      // 摘下一个子节点，也许挂到别处
      let p = parent_with_children(model, rng)
      if model.children[p].length() > 0 {
        let c = rng.pick(model.children[p])
        ignore(log.emit(RemoveChild(p, c)))
        if rng.chance(70) {
          let mut q = any()
          for _ in 0..<20 {
            if !(q == c || model.in_subtree(c, q)) {
              break
            }
            q = any()
          }
          if !(q == c || model.in_subtree(c, q)) {
            ignore(log.emit(AddChild(q, c)))
          }
        }
      }
    }
    9 => ignore(log.emit(MarkDirty(any())))
    10 => {
      // 没有子节点的节点加上或者去掉测量上下文
      let id = leaf_like(model, rng)
      if model.children[id].length() == 0 {
        ignore(
          log.emit(
            if rng.chance(50) {
              SetContext(id)
            } else {
              ClearContext(id)
            },
          ),
        )
      }
    }
    11 => {
      let id = log.emit(gen_leaf(rng))
      ignore(log.emit(AddChild(rng.below(model.created - 1), id)))
    }
    12 | 13 => ignore(log.emit(SetStyle(root, rand_style(rng, container=true))))
    _ => ()
  }
}

///|
let measure_fn : (
  @geometry.Size[Double?],
  @geometry.Size[@geometry.AvailableSpace],
  Int32,
  Unit?,
  @style.Style,
) -> @geometry.Size[Double] = (known, available, node, _context, _style) => {
  let natural = 12.5 + (node % 7).to_double() * 3.3
  let width = match known.width {
    Some(w) => w
    None =>
      match available.width {
        @geometry.AvailDefinite(v) => if v < natural { v } else { natural }
        @geometry.AvailMinContent => 5.0
        @geometry.AvailMaxContent => natural
      }
  }
  let height = match known.height {
    Some(h) => h
    None =>
      if width < 8.0 {
        27.5
      } else {
        10.5 + (node % 3).to_double() * 1.25
      }
  }
  @geometry.Size(width~, height~)
}

///|
let spaces : Array[@geometry.Size[@geometry.AvailableSpace]] = [
  @geometry.Size(
    width=@geometry.AvailDefinite(300.5),
    height=@geometry.AvailDefinite(200.25),
  ),
  @geometry.Size(
    width=@geometry.AvailMaxContent,
    height=@geometry.AvailMaxContent,
  ),
  @geometry.Size(
    width=@geometry.AvailDefinite(120.33),
    height=@geometry.AvailMaxContent,
  ),
  @geometry.Size(
    width=@geometry.AvailMaxContent,
    height=@geometry.AvailDefinite(80.4),
  ),
  @geometry.Size(
    width=@geometry.AvailMinContent,
    height=@geometry.AvailMaxContent,
  ),
  @geometry.Size(
    width=@geometry.AvailDefinite(97.3),
    height=@geometry.AvailMinContent,
  ),
  @geometry.Size(
    width=@geometry.AvailDefinite(64.0),
    height=@geometry.AvailMaxContent,
  ),
]

///|
let field_names : Array[String] = [
  "order", "x", "y", "w", "h", "cw", "ch", "sw", "sh", "bl", "br", "bt", "bb", "pl",
  "pr", "pt", "pb",
]

///|
fn first_diff(a : Array[Double], b : Array[Double]) -> String {
  let mut s = ""
  for i in 0..<a.length() {
    if a[i] != b[i] && !(a[i].is_nan() && b[i].is_nan()) {
      s += " \{field_names[i]}: \{a[i]} vs \{b[i]}"
    }
  }
  s
}

///|
fn same(a : Array[Double], b : Array[Double], tolerance~ : Double) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i in 0..<a.length() {
    let d = (a[i] - b[i]).abs()
    if d.is_nan() {
      if !(a[i].is_nan() && b[i].is_nan()) {
        return false
      }
    } else if d > tolerance {
      return false
    }
  }
  true
}

///|
fn flat_layout(l : @tree.Layout) -> Array[Double] {
  [
    l.order.to_double(),
    l.location.x,
    l.location.y,
    l.size.width,
    l.size.height,
    l.content_size.width,
    l.content_size.height,
    l.scrollbar_size.width,
    l.scrollbar_size.height,
    l.border.left,
    l.border.right,
    l.border.top,
    l.border.bottom,
    l.padding.left,
    l.padding.right,
    l.padding.top,
    l.padding.bottom,
  ]
}

///|
fn apply_op(tree : @tree.ChicleTree[Unit], op : Op) -> Unit {
  try {
    match op {
      NewLeaf(style) => ignore(tree.new_leaf(style))
      NewMeasured(style) => ignore(tree.new_leaf_with_context(style, ()))
      NewNode(style, kids) => ignore(tree.new_with_children(style, kids))
      SetStyle(id, style) => tree.set_style(id, style)
      SetChildren(id, kids) => tree.set_children(id, kids)
      RemoveChild(p, c) => ignore(tree.remove_child(p, c))
      AddChild(p, c) => ignore(tree.add_child(p, c))
      MarkDirty(id) => tree.mark_dirty(id)
      SetContext(id) => tree.set_node_context(id, ())
      ClearContext(id) => tree.clear_node_context(id)
    }
  } catch {
    _ => abort("op failed")
  }
}

///|
fn layout_of(tree : @tree.ChicleTree[Unit], id : Int32) -> Array[Double] {
  flat_layout(tree.layout(id)) catch {
    _ => abort("layout failed")
  }
}

///|
/// 跑一个种子，返回每一处“沿用缓存 vs 新建”不一致的说明。
fn kept_vs_fresh(seed : Int32) -> Array[String] {
  let rng : Rng = { state: seed.reinterpret_as_uint() ^ 0x9E3779B9U, }
  let log : Log = { ops: [], model: Model::Model(), }
  gen_build(rng, log)
  let root = log.model.created - 1
  // 跨轮保留、带着缓存的树
  let kept : @tree.ChicleTree[Unit] = @tree.ChicleTree::with_capacity(0)
  let mismatches = []
  let mut applied = 0
  for round in 0..<8 {
    if round > 0 {
      for _ in 0..<(rng.below(3) + 1) {
        gen_mutations(rng, log, root)
      }
    }
    while applied < log.ops.length() {
      apply_op(kept, log.ops[applied])
      applied += 1
    }
    // 按同样的操作重放出来的新树，只布局一次
    let fresh : @tree.ChicleTree[Unit] = @tree.ChicleTree::with_capacity(0)
    for op in log.ops {
      apply_op(fresh, op)
    }
    let available = rng.pick(spaces)
    let rounding = rng.chance(80)
    try {
      for tree in [kept, fresh] {
        if rounding {
          tree.enable_rounding()
        } else {
          tree.disable_rounding()
        }
        tree.compute_layout_with_measure(root, available, measure_fn)
      }
    } catch {
      _ => abort("seed \{seed} round \{round}: layout failed")
    }
    // 不取整时只容许末位的舍入误差
    let tolerance = if rounding { 0.0 } else { 0.000000001 }
    for node in log.model.reachable(root) {
      if log.model.styles[node].display is @style.DisplayNone {
        continue
      }
      let a = layout_of(kept, node)
      let b = layout_of(fresh, node)
      if !same(a, b, tolerance~) {
        mismatches.push(
          "seed \{seed} round \{round} node \{node}:\{first_diff(a, b)}",
        )
      }
    }
  }
  mismatches
}

///|
test "跨帧保留缓存的树和按同样操作新建的树布局相同（随机树）" {
  let mismatches = []
  for seed in 1..<1500 {
    mismatches.append(kept_vs_fresh(seed))
  }
  assert_eq(mismatches, [])
}
