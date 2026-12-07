///|
fn pct_box(width : Double, height : Double) -> @regression.Style {
  @regression.Style::default().with_size(
    Size(width=@regression.length(width), height=@regression.length(height)),
  )
}

///|
fn pct_column() -> @regression.Style {
  @regression.Style::default().with_flex_direction(
    @regression.flex_direction_column(),
  )
}

///|
fn pct_pad(value : Double) -> @regression.Rect[@regression.Dimension] {
  Rect(
    left=@regression.length(value),
    right=@regression.length(value),
    top=@regression.length(value),
    bottom=@regression.length(value),
  )
}

///|
test "折行容器里子项的百分比高度不按上一层的确定高度算" {
  let chicle : @regression.ChicleTree[Unit] = ChicleTree()
  // 宽 200 的折行容器：第一项宽 180，第二项（内边距 4）被挤到第二行，里面一个高
  // 度 100% 的容器装一个 30 x 10 的叶子。
  let leaf = chicle.new_leaf(pct_box(30.0, 10.0))
  let content = chicle.new_with_children(
    @regression.Style::default().with_size(
      Size(width=@regression.auto(), height=@regression.percent(1.0)),
    ),
    [leaf],
  )
  let item = chicle.new_with_children(pct_column().with_padding(pct_pad(4.0)), [
    content,
  ])
  let first = chicle.new_leaf(pct_box(180.0, 20.0))
  let row = chicle.new_with_children(
    @regression.Style::default()
    .with_flex_wrap(@regression.flex_wrap_wrap())
    .with_size(Size(width=@regression.length(200.0), height=@regression.auto())),
    [first, item],
  )
  chicle.compute_layout(
    row,
    Size(width=AvailDefinite(300.0), height=AvailDefinite(100.0)),
  )
  // 第二项自己落在第二行，行高就是它按内容排出来的高度。量它尺寸时它的高度还
  // 没定，里面的百分比高度当作 auto：内容容器高 10，第二项高 18。
  assert_eq(chicle.layout(item).location.y, 20.0)
  assert_eq(chicle.layout(item).size.height, 18.0)
  assert_eq(chicle.layout(content).size.height, 10.0)
  assert_eq(chicle.layout(row).size.height, 38.0)
}

///|
test "高度按内容定的容器里，百分比高度当作 auto；高度确定了才按它算" {
  let chicle : @regression.ChicleTree[Unit] = ChicleTree()
  let leaf = chicle.new_leaf_with_context(@regression.Style::default(), ())
  let half = chicle.new_with_children(
    pct_column().with_size(
      Size(width=@regression.length(20.0), height=@regression.percent(0.5)),
    ),
    [leaf],
  )
  let tail = chicle.new_leaf(pct_box(20.0, 10.0))
  let auto_mid = chicle.new_with_children(pct_column(), [half, tail])
  // 高度确定的对照：同样的子项，50% 是 30
  let leaf2 = chicle.new_leaf_with_context(@regression.Style::default(), ())
  let half2 = chicle.new_with_children(
    pct_column().with_size(
      Size(width=@regression.length(20.0), height=@regression.percent(0.5)),
    ),
    [leaf2],
  )
  let fixed_mid = chicle.new_with_children(
    pct_column().with_size(
      Size(width=@regression.length(20.0), height=@regression.length(60.0)),
    ),
    [half2],
  )
  let root = chicle.new_with_children(pct_column(), [auto_mid, fixed_mid])
  chicle.compute_layout_with_measure(
    root,
    Size(width=AvailDefinite(200.0), height=AvailDefinite(100.0)),
    (known, _available, _node, _context, _style) => {
      Size(
        width=known.width.unwrap_or(30.0),
        height=known.height.unwrap_or(10.0),
      )
    },
  )
  // auto_mid 的高度由内容决定，即使上面给了确定的高度 100，它里面的 50% 也当作
  // auto：按叶子的高度 10 排。
  assert_eq(chicle.layout(half).size.height, 10.0)
  assert_eq(chicle.layout(auto_mid).size.height, 20.0)
  assert_eq(chicle.layout(tail).location.y, 10.0)
  assert_eq(chicle.layout(fixed_mid).location.y, 20.0)
  assert_eq(chicle.layout(half2).size.height, 30.0)
}

///|
test "单行容器里被拉伸的子项，它被拉到的高度是确定的尺寸，里面的百分比按它算" {
  let chicle : @regression.ChicleTree[Unit] = ChicleTree()
  let inner = chicle.new_leaf(
    @regression.Style::default().with_size(
      Size(width=@regression.auto(), height=@regression.percent(0.5)),
    ),
  )
  let filler = chicle.new_with_children(
    @regression.Style::default()
    .with_flex_direction(@regression.flex_direction_column())
    .with_size(Size(width=@regression.length(20.0), height=@regression.auto())),
    [inner],
  )
  let tall = chicle.new_leaf(pct_box(20.0, 60.0))
  let row = chicle.new_with_children(
    @regression.Style::default().with_size(
      Size(width=@regression.length(100.0), height=@regression.auto()),
    ),
    [tall, filler],
  )
  chicle.compute_layout(
    row,
    Size(width=AvailDefinite(100.0), height=AvailDefinite(100.0)),
  )
  // 容器高度按内容定，是 60。第二个子项自己没写高度，被拉伸到 60：这个高度是
  // 确定的，它里面 50% 高的叶子是 30。量尺寸时它还没被拉伸，百分比当作 auto。
  assert_eq(chicle.layout(filler).size.height, 60.0)
  assert_eq(chicle.layout(inner).size.height, 30.0)
  assert_eq(chicle.layout(inner).location.y, 0.0)
}

///|
/// 根是自动尺寸的纵向容器：mid（自动尺寸）里放 half（宽高都写 50%，里面是
/// `leaf_a`）和一个横向容器 row（60 高的叶子和被拉伸的 filler，filler 里一个高度
/// 50% 的叶子），root 里 mid 后面再跟一个叶子。返回所有节点的编号，顺序和新建
/// 时一样。
fn pct_nested_tree(
  chicle : @regression.ChicleTree[Unit],
  leaf_a : @regression.Style,
) -> Array[@regression.NodeId] {
  let a = chicle.new_leaf(leaf_a)
  let half = chicle.new_with_children(
    pct_column().with_size(
      Size(width=@regression.percent(0.5), height=@regression.percent(0.5)),
    ),
    [a],
  )
  let tall = chicle.new_leaf(pct_box(20.0, 60.0))
  let inner = chicle.new_leaf(
    @regression.Style::default().with_size(
      Size(width=@regression.auto(), height=@regression.percent(0.5)),
    ),
  )
  let filler = chicle.new_with_children(
    pct_column().with_size(
      Size(width=@regression.length(20.0), height=@regression.auto()),
    ),
    [inner],
  )
  let row = chicle.new_with_children(@regression.Style::default(), [
    tall, filler,
  ])
  let mid = chicle.new_with_children(pct_column(), [half, row])
  let tail = chicle.new_leaf(pct_box(20.0, 10.0))
  let root = chicle.new_with_children(pct_column(), [mid, tail])
  [root, tail, mid, row, filler, inner, tall, half, a]
}

///|
/// 百分比所在的父节点尺寸由内容决定时，量尺寸和最终排版两次都按 auto 算。所以
/// 改一个叶子的样式以后增量布局的结果，和同样的树从头新建再布局的结果相同。
test "父节点尺寸由内容决定时，增量布局和新建的树结果一样" {
  let space = @regression.Size(
    width=@geometry.AvailDefinite(300.0),
    height=@geometry.AvailDefinite(200.0),
  )
  let fresh : @regression.ChicleTree[Unit] = ChicleTree()
  let fresh_ids = pct_nested_tree(fresh, pct_box(40.0, 12.0))
  fresh.compute_layout(fresh_ids[0], space)
  let step : @regression.ChicleTree[Unit] = ChicleTree()
  let step_ids = pct_nested_tree(step, pct_box(30.0, 10.0))
  step.compute_layout(step_ids[0], space)
  step.set_style(step_ids[8], pct_box(40.0, 12.0))
  step.compute_layout(step_ids[0], space)
  for i in 0..<fresh_ids.length() {
    let want = fresh.layout(fresh_ids[i])
    let got = step.layout(step_ids[i])
    assert_eq(got.location.x, want.location.x, msg="节点 \{i} 的 x")
    assert_eq(got.location.y, want.location.y, msg="节点 \{i} 的 y")
    assert_eq(got.size.width, want.size.width, msg="节点 \{i} 的宽")
    assert_eq(got.size.height, want.size.height, msg="节点 \{i} 的高")
  }
  // half 的 50% 当作 auto，是叶子的大小；row 的高由 60 高的叶子定，filler 被拉到
  // 60，里面 50% 高的叶子是 30
  assert_eq(fresh.layout(fresh_ids[7]).size.height, 12.0)
  assert_eq(fresh.layout(fresh_ids[4]).size.height, 60.0)
  assert_eq(fresh.layout(fresh_ids[5]).size.height, 30.0)
  assert_eq(fresh.layout(fresh_ids[1]).location.y, 72.0)
}
