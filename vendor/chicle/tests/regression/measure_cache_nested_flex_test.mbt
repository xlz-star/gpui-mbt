///|
fn optional_key(value : Double?) -> String {
  match value {
    Some(v) => v.to_string()
    None => "_"
  }
}

///|
fn available_key(space : @regression.AvailableSpace) -> String {
  match space {
    AvailDefinite(v) => v.to_string()
    AvailMinContent => "min"
    AvailMaxContent => "max"
  }
}

///|
fn column() -> @regression.Style {
  @regression.Style::default().with_flex_direction(
    @regression.flex_direction_column(),
  )
}

///|
fn padding(value : Double) -> @regression.Rect[@regression.Dimension] {
  let v = @regression.length(value)
  @regression.Rect(left=v, right=v, top=v, bottom=v)
}

///|
fn gap(value : Double) -> @regression.Size[@regression.Dimension] {
  @regression.Size(
    width=@regression.length(value),
    height=@regression.length(value),
  )
}

///|
test "nested flex measures each leaf at most once per constraint in one pass" {
  // Shaped like a dashboard: sidebar, stat cards, a scrolling list of rows
  // and a fixed-width notes card, each text wrapped in a block container.
  let chicle : @regression.ChicleTree[Int32] = @regression.ChicleTree()
  let mut next_leaf = 0
  let text = () => {
    next_leaf += 1
    let leaf = chicle.new_leaf_with_context(
      @regression.Style::default(),
      next_leaf,
    )
    chicle.new_with_children(column(), [leaf])
  }
  let row = @regression.Style::default().with_align_items(
    @regression.align_items_center(),
  )
  let sidebar = chicle.new_with_children(
    column()
    .with_size(
      @regression.Size(
        width=@regression.length(200.0),
        height=@regression.auto(),
      ),
    )
    .with_flex_shrink(0.0)
    .with_padding(padding(16.0)),
    [text(), text(), text(), text()],
  )
  let header = chicle.new_with_children(
    row.with_justify_content(@regression.justify_content_space_between()),
    [text(), chicle.new_with_children(row.with_gap(gap(8.0)), [text(), text()])],
  )
  let stats = chicle.new_with_children(
    @regression.Style::default().with_gap(gap(16.0)),
    [0, 1, 2].map(_ => {
      chicle.new_with_children(
        column()
        .with_flex_grow(1.0)
        .with_padding(padding(16.0))
        .with_gap(gap(6.0)),
        [text(), text(), text()],
      )
    }),
  )
  let rows = []
  for _ in 0..<10 {
    let avatar = chicle.new_with_children(
      row
      .with_size(
        @regression.Size(
          width=@regression.length(32.0),
          height=@regression.length(32.0),
        ),
      )
      .with_flex_shrink(0.0),
      [text()],
    )
    let body = chicle.new_with_children(column().with_flex_grow(1.0), [
      text(),
      text(),
    ])
    rows.push(
      chicle.new_with_children(
        row
        .with_flex_shrink(0.0)
        .with_gap(gap(12.0))
        .with_padding(padding(10.0)),
        [avatar, body],
      ),
    )
  }
  let list = chicle.new_with_children(
    column()
    .with_flex_grow(1.0)
    .with_overflow(
      @regression.Point(
        x=@regression.overflow_visible(),
        y=@regression.overflow_scroll(),
      ),
    ),
    rows,
  )
  let no_min_height = @regression.Size(
    width=@regression.auto(),
    height=@regression.length(0.0),
  )
  let activity = chicle.new_with_children(
    column()
    .with_flex_grow(1.0)
    .with_min_size(no_min_height)
    .with_padding(padding(16.0)),
    [text(), list],
  )
  let notes = chicle.new_with_children(
    column()
    .with_size(
      @regression.Size(
        width=@regression.length(280.0),
        height=@regression.auto(),
      ),
    )
    .with_flex_shrink(0.0)
    .with_padding(padding(16.0))
    .with_gap(gap(12.0)),
    [text(), text()],
  )
  let content = chicle.new_with_children(
    @regression.Style::default()
    .with_flex_grow(1.0)
    .with_min_size(no_min_height)
    .with_gap(gap(16.0)),
    [activity, notes],
  )
  let main = chicle.new_with_children(
    column().with_flex_grow(1.0).with_padding(padding(24.0)).with_gap(gap(16.0)),
    [header, stats, content],
  )
  let root = chicle.new_with_children(
    @regression.Style::default().with_size(
      @regression.Size(
        width=@regression.length(960.0),
        height=@regression.length(640.0),
      ),
    ),
    [sidebar, main],
  )
  let calls : Map[String, Int32] = Map([])
  chicle.compute_layout_with_measure(root, @regression.Size::max_content(), (
    known,
    available,
    _node,
    context,
    _style,
  ) => {
    let leaf = context.unwrap()
    let key = "leaf \{leaf} known=(\{optional_key(known.width)}, \{optional_key(known.height)}) available=(\{available_key(available.width)}, \{available_key(available.height)})"
    calls[key] = calls.get(key).unwrap_or(0) + 1
    // Wrapping text: 120 wide on one line, one more line per 20 lost
    let width = match (known.width, available.width) {
      (Some(w), _) => w
      (None, AvailDefinite(w)) => if w < 120.0 { w } else { 120.0 }
      (None, AvailMinContent) => 20.0
      (None, AvailMaxContent) => 120.0
    }
    let lines = (120.0 / (if width > 20.0 { width } else { 20.0 })).ceil()
    @regression.Size(width~, height=lines * 10.0)
  })
  let repeated = calls.iter().filter(entry => entry.1 > 1).collect()
  assert_eq(repeated, [])
  // The list rows span the activity card's content box
  assert_eq(chicle.layout(rows[0]).size.width, chicle.layout(list).size.width)
}
