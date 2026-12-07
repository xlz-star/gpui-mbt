///|
/// A text-like leaf: takes the known size, otherwise 30 x 10.
fn sized_leaf(
  known_dimensions : @regression.Size[Double?],
  _available_space : @regression.Size[@regression.AvailableSpace],
  _node_id : @regression.NodeId,
  _node_context : Unit?,
  _style : @regression.Style,
) -> @regression.Size[Double] {
  Size(
    width=known_dimensions.width.unwrap_or(30.0),
    height=known_dimensions.height.unwrap_or(10.0),
  )
}

///|
fn fixed_size(width : Double, height : Double) -> @regression.Style {
  @regression.Style::default().with_size(
    Size(width=@regression.length(width), height=@regression.length(height)),
  )
}

///|
test "a subtree moved away from the origin and back is laid out where it is" {
  let chicle : @regression.ChicleTree[Unit] = ChicleTree()
  // Row: a spacer, then a box holding an absolutely positioned filler whose
  // only child grows to fill it. The box has one child, so at the origin its
  // final layout is cached.
  let fill = chicle.new_leaf(@regression.Style::default().with_flex_grow(1.0))
  let filler = chicle.new_with_children(
    @regression.Style::default()
    .with_position(@regression.position_absolute())
    .with_inset(
      Rect(
        left=@regression.length(0.0),
        right=@regression.length(0.0),
        top=@regression.length(0.0),
        bottom=@regression.length(0.0),
      ),
    ),
    [fill],
  )
  let box = chicle.new_with_children(fixed_size(38.0, 30.0), [filler])
  let spacer = chicle.new_leaf(fixed_size(0.0, 10.0))
  let row = chicle.new_with_children(@regression.Style::default(), [spacer, box])
  let xs = []
  for width in [0.0, 42.0, 0.0, 42.0, 0.0] {
    // Only the spacer changes; the box and everything in it stay clean
    chicle.set_style(spacer, fixed_size(width, 10.0))
    chicle.compute_layout(row, @regression.Size::max_content())
    // Where the filling leaf ends up: the box's position plus the filler's
    // and the leaf's, each relative to its parent
    xs.push(
      chicle.layout(box).location.x +
      chicle.layout(filler).location.x +
      chicle.layout(fill).location.x,
    )
  }
  assert_eq(xs, [0.0, 42.0, 0.0, 42.0, 0.0])
}

///|
test "sizing a subtree for new constraints does not leave its final layout stale" {
  let chicle : @regression.ChicleTree[Unit] = ChicleTree()
  // Column of a fixed height: the inner row grows to fill it but is never
  // wider than 100, and centres its leaf. Changing the column's width makes
  // the column size the row again for the new width; the row's final size
  // stays 100 x 50, so its cached final layout matches again.
  let leaf = chicle.new_leaf_with_context(@regression.Style::default(), ())
  let inner = chicle.new_with_children(
    @regression.Style::default()
    .with_flex_grow(1.0)
    .with_max_size(
      Size(width=@regression.length(100.0), height=@regression.auto()),
    )
    .with_justify_content(@regression.justify_content_center())
    .with_align_items(@regression.align_items_center()),
    [leaf],
  )
  let column = (width : Double) => {
    @regression.Style::default()
    .with_flex_direction(@regression.flex_direction_column())
    .with_size(
      Size(width=@regression.length(width), height=@regression.length(50.0)),
    )
  }
  let outer = chicle.new_with_children(column(300.0), [inner])
  for width in [300.0, 280.0, 300.0, 260.0] {
    chicle.set_style(outer, column(width))
    chicle.compute_layout_with_measure(
      outer,
      @regression.Size::max_content(),
      sized_leaf,
    )
    let inner_layout = chicle.layout(inner)
    assert_eq(inner_layout.size.width, 100.0)
    assert_eq(inner_layout.size.height, 50.0)
    let leaf_layout = chicle.layout(leaf)
    assert_eq(leaf_layout.location.x, 35.0)
    assert_eq(leaf_layout.location.y, 20.0)
  }
}
