///|
/// A text-like leaf: honours a known width, otherwise reports its natural size.
fn text_like_leaf(
  known_dimensions : @regression.Size[Double?],
  _available_space : @regression.Size[@regression.AvailableSpace],
  _node_id : @regression.NodeId,
  _node_context : Unit?,
  _style : @regression.Style,
) -> @regression.Size[Double] {
  Size(width=known_dimensions.width.unwrap_or(30.0), height=10.0)
}

///|
test "stretched measured leaf does not take the available width while its container is sized" {
  let chicle : @regression.ChicleTree[Unit] = ChicleTree()
  let leaf = chicle.new_leaf_with_context(@regression.Style::default(), ())
  // Column container without a width: its width comes from the leaf
  let inner = chicle.new_with_children(
    @regression.Style::default().with_flex_direction(
      @regression.flex_direction_column(),
    ),
    [leaf],
  )
  let outer = chicle.new_with_children(
    @regression.Style::default()
    .with_flex_direction(@regression.flex_direction_column())
    .with_align_items(@regression.align_items_center())
    .with_size(
      Size(width=@regression.length(200.0), height=@regression.length(100.0)),
    ),
    [inner],
  )
  chicle.compute_layout_with_measure(
    outer,
    @regression.Size::max_content(),
    text_like_leaf,
  )
  let inner_layout = chicle.layout(inner)
  assert_eq(inner_layout.size.width, 30.0)
  assert_eq(inner_layout.location.x, 85.0)
  // Once the container is sized, the leaf is stretched to it
  assert_eq(chicle.layout(leaf).size.width, 30.0)
}
