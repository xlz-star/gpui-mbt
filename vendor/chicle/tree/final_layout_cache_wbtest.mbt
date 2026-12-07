// 整次布局缓存（`Cache::final_layout_entry`）的测试：位置相对父节点存放，样式和
// 输入都没变的节点不论被放到哪里、有几个子节点，都沿用上一次的结果，不再进子树。

///|
fn px(value : Double) -> Dimension {
  DimLength(value)
}

///|
fn sized(width : Double, height : Double) -> Style {
  Style::default().with_size(Size(width=px(width), height=px(height)))
}

///|
fn column(gap : Double) -> Style {
  Style::default()
  .with_flex_direction(FlexColumn)
  .with_gap(Size(width=px(0.0), height=px(gap)))
}

///|
fn row(gap : Double) -> Style {
  Style::default().with_gap(Size(width=px(gap), height=px(0.0)))
}

///|
fn pad(value : Double) -> Rect[Dimension] {
  Rect(left=px(value), right=px(value), top=px(value), bottom=px(value))
}

///|
/// 宽 `width` 的纵向容器 a（内边距 4、间距 2），高按内容。
fn a_style(width : Double) -> Style {
  column(2.0)
  .with_padding(pad(4.0))
  .with_size(Size(width=px(width), height=DimAuto))
}

///|
/// 测试用的树：
///
/// ```
/// row：400 x 200、内边距 3、边框 2、间距 5，子项顶对齐
/// ├ a：宽 `a_width`，内边距 4、间距 2
/// │ ├ a1：横向，内边距 2、间距 3，两个固定尺寸的叶子
/// │ └ a2：纵向，内边距 1，测量叶子 a2x 和高 `a2y_height` 的叶子 a2y
/// ├ b：宽 80、左外边距 3，内边距 4、间距 2，测量叶子和两个各带两个叶子的横向容器
/// └ c：宽 60，内边距 6，测量叶子和一个带两个叶子的横向容器
/// ```
///
/// a2y 是要改的叶子，b、c 是 a 的兄弟子树：节点都不在原点，也不止一个子节点。
struct CacheTree {
  tree : ChicleTree[Unit]
  root : NodeId
  a : NodeId
  a2y : NodeId
  b : NodeId
  c : NodeId
}

///|
fn cache_tree(a_width : Double, a2y_height : Double) -> CacheTree {
  let tree : ChicleTree[Unit] = ChicleTree()
  let a1x = tree.new_leaf(sized(20.0, 10.0))
  let a1y = tree.new_leaf(sized(20.0, 14.0))
  let a1 = tree.new_with_children(row(3.0).with_padding(pad(2.0)), [a1x, a1y])
  let a2x = tree.new_leaf_with_context(Style::default(), ())
  let a2y = tree.new_leaf(sized(12.0, a2y_height))
  let a2 = tree.new_with_children(column(2.0).with_padding(pad(1.0)), [a2x, a2y])
  let a = tree.new_with_children(a_style(a_width), [a1, a2])
  let b0 = tree.new_leaf_with_context(Style::default(), ())
  let b1x = tree.new_leaf(sized(20.0, 10.0))
  let b1y = tree.new_leaf(sized(20.0, 14.0))
  let b1 = tree.new_with_children(row(1.0), [b1x, b1y])
  let b2x = tree.new_leaf(sized(10.0, 10.0))
  let b2y = tree.new_leaf(sized(30.0, 6.0))
  let b2 = tree.new_with_children(row(1.0), [b2x, b2y])
  let b = tree.new_with_children(
    column(2.0)
    .with_padding(pad(4.0))
    .with_size(Size(width=px(80.0), height=DimAuto))
    .with_margin(Rect(left=px(3.0), right=px(0.0), top=px(0.0), bottom=px(0.0))),
    [b0, b1, b2],
  )
  let c0 = tree.new_leaf_with_context(Style::default(), ())
  let c1x = tree.new_leaf(sized(10.0, 10.0))
  let c1y = tree.new_leaf(sized(10.0, 10.0))
  let c1 = tree.new_with_children(row(1.0), [c1x, c1y])
  let c = tree.new_with_children(
    column(0.0)
    .with_padding(pad(6.0))
    .with_size(Size(width=px(60.0), height=DimAuto)),
    [c0, c1],
  )
  let root = tree.new_with_children(
    row(5.0)
    .with_padding(pad(3.0))
    .with_border(Rect(left=px(2.0), right=px(2.0), top=px(2.0), bottom=px(2.0)))
    .with_size(Size(width=px(400.0), height=px(200.0)))
    .with_align_items(ItemsStart),
    [a, b, c],
  )
  { tree, root, a, a2y, b, c, }
}

///|
/// 子树 `node`（含自己）的全部节点，先父后子。
fn subtree_nodes(tree : ChicleTree[Unit], node : NodeId) -> Array[NodeId] {
  let nodes = [node]
  for i = 0; i < nodes.length(); i = i + 1 {
    for child in tree.children[nodes[i]] {
      nodes.push(child)
    }
  }
  nodes
}

///|
/// `node` 在布局根里的位置：它相对父节点的位置一路加到根。
fn absolute_position(
  tree : ChicleTree[Unit],
  node : NodeId,
) -> (Double, Double) raise ChicleError {
  let layout = tree.layout(node)
  match tree.parents[node] {
    None => (layout.location.x, layout.location.y)
    Some(parent) => {
      let (x, y) = absolute_position(tree, parent)
      (x + layout.location.x, y + layout.location.y)
    }
  }
}

///|
/// 子树里每个节点（先父后子）的绝对位置和尺寸。
fn absolute_layouts(
  tree : ChicleTree[Unit],
  root : NodeId,
) -> Array[(Double, Double, Double, Double)] raise ChicleError {
  subtree_nodes(tree, root).map(node => {
    let layout = tree.layout(node)
    let (x, y) = absolute_position(tree, node)
    (x, y, layout.size.width, layout.size.height)
  })
}

///|
/// 记号：正常布局给 `order` 的值都很小。
let mark : Int32 = 1000000

///|
/// 给 `node` 的子树里 `node` 以外的节点做上记号。父节点照样可以问 `node` 自己的
/// 尺寸，所以不标记它。被重新排过的节点（重新计算，或者从缓存恢复）记号都会没了。
fn mark_descendants(tree : ChicleTree[Unit], node : NodeId) -> Unit {
  for child in tree.children[node] {
    let layout = tree.nodes[child].unrounded_layout
    tree.set_unrounded_layout(child, { ..layout, order: mark + child, })
    mark_descendants(tree, child)
  }
}

///|
/// 子树 `node` 里还带着记号的节点数。
fn marked_descendants(tree : ChicleTree[Unit], node : NodeId) -> Int32 {
  let mut count = 0
  for child in tree.children[node] {
    if tree.nodes[child].unrounded_layout.order >= mark {
      count += 1
    }
    count += marked_descendants(tree, child)
  }
  count
}

///|
/// 文字那样的测量叶子：取已知的尺寸，否则 30 x 10；每量一次给 `measures` 记一次。
fn counting_measure(
  measures : Array[Int32],
) -> (Size[Double?], Size[AvailableSpace], NodeId, Unit?, Style) -> Size[Double] {
  (known, _available_space, node, _context, _style) => {
    measures[node] = measures[node] + 1
    Size(width=known.width.unwrap_or(30.0), height=known.height.unwrap_or(10.0))
  }
}

///|
test "改了深处的一个叶子：兄弟子树不重排，被推着挪动时也不重排" {
  let measures : Array[Int32] = Array::make(64, 0)
  let measure = counting_measure(measures)
  let available = Size(
    width=@geometry.AvailMaxContent,
    height=@geometry.AvailMaxContent,
  )
  let tree = cache_tree(100.0, 12.0)
  tree.tree.compute_layout_with_measure(tree.root, available, measure)
  let siblings = [
    ..subtree_nodes(tree.tree, tree.b),
    ..subtree_nodes(tree.tree, tree.c),
  ]
  // b、c 里的测量叶子量过了
  let measured = () => {
    let mut total = 0
    for node in siblings {
      total += measures[node]
    }
    total
  }
  let before = measured()
  assert_true(before > 0)
  mark_descendants(tree.tree, tree.b)
  mark_descendants(tree.tree, tree.c)
  // 再算一遍：b 现在在 x = `b_x`，它的子树一个节点都没动、叶子也没有再量，各个
  // 节点的绝对位置和尺寸都和按现在的样式新建的树（a 宽 `a_width`、a2y 高
  // `a2y_height`）一样
  let check = (a_width : Double, a2y_height : Double, b_x : Double) => {
    tree.tree.compute_layout_with_measure(tree.root, available, measure)
    let (x, _) = absolute_position(tree.tree, tree.b)
    assert_eq(x, b_x)
    for sibling in [tree.b, tree.c] {
      assert_eq(
        marked_descendants(tree.tree, sibling),
        subtree_nodes(tree.tree, sibling).length() - 1,
      )
    }
    assert_eq(measured(), before)
    // 新建的树自己数，不动 `measures`
    let fresh_measures : Array[Int32] = Array::make(64, 0)
    let fresh = cache_tree(a_width, a2y_height)
    fresh.tree.compute_layout_with_measure(
      fresh.root,
      available,
      counting_measure(fresh_measures),
    )
    assert_eq(
      absolute_layouts(tree.tree, tree.root),
      absolute_layouts(fresh.tree, fresh.root),
    )
  }
  // a2y 长高：a 到根的路径重排。根的尺寸是定下的，b、c 拿到的输入没有变
  tree.tree.set_style(tree.a2y, sized(12.0, 40.0))
  check(100.0, 40.0, 113.0)
  assert_eq(tree.tree.layout(tree.a2y).size.height, 40.0)
  // a 变宽：b、c 被推着往右挪 40，照样不重排
  tree.tree.set_style(tree.a, a_style(140.0))
  check(140.0, 40.0, 153.0)
}
