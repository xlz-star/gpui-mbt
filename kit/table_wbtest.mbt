// 数据表格里不对外公开的逻辑：列范围计算、调宽夹取、选项和基础表格的内部状态。

///|
fn table_origins(widths : Array[Float]) -> Array[Float] {
  let origins : Array[Float] = [0.0]
  let mut acc : Float = 0.0
  for w in widths {
    acc += w
    origins.push(acc)
  }
  origins
}

///|
test "可见的滚动列范围：空、单列、没滚动、滚到一半、滚到头，零宽或负宽视口什么也不画" {
  // 没有列
  assert_eq(visible_scrollable_col_range([0.0], (0, 0), 0.0, 400.0), (0, 0))
  // 零或负的视口宽度什么也不画，而不是画出所有列
  let ten = table_origins(Array::make(10, 100.0))
  assert_eq(visible_scrollable_col_range(ten, (0, 10), 0.0, 0.0), (0, 0))
  assert_eq(visible_scrollable_col_range(ten, (0, 10), 0.0, -20.0), (0, 0))
  // 单个可滚动列放得下视口（带不带固定列前缀）
  let one = table_origins([180.0])
  assert_eq(visible_scrollable_col_range(one, (0, 1), 0.0, 640.0), (0, 1))
  let fixed_plus_one = table_origins([180.0, 180.0])
  assert_eq(
    visible_scrollable_col_range(fixed_plus_one, (1, 2), 0.0, 460.0),
    (0, 1),
  )
  // 没滚动：视口 0..300 到达第 2 列的末尾（past_end = 3），再多画 2 列
  assert_eq(visible_scrollable_col_range(ten, (0, 10), 0.0, 300.0), (0, 5))
  // 前面一个左固定列、后面一个右固定列，可滚动的 8 列各 100 宽：
  // 视口 250..550 碰到相对的第 2 到第 5 列，再多画 2 列
  assert_eq(visible_scrollable_col_range(ten, (1, 9), 250.0, 300.0), (2, 7))
  // 滚到头：夹在可滚动列数内
  assert_eq(visible_scrollable_col_range(ten, (1, 9), 500.0, 300.0), (5, 8))
}

///|
test "表头要画的列：比可视区域多画 200 像素，没量出大小时画全部" {
  let ten = table_origins(Array::make(10, 100.0))
  assert_eq(table_header_col_range(ten, (0, 10), 0.0, 0.0), (0, 10))
  // 0..300 加 200 像素缓冲：画到右边缘超过 500 的第一列为止
  assert_eq(table_header_col_range(ten, (0, 10), 0.0, 300.0), (0, 6))
  assert_eq(table_header_col_range(ten, (0, 10), 250.0, 300.0), (2, 8))
  assert_eq(table_header_col_range(ten, (0, 10), 700.0, 300.0), (7, 10))
}

///|
priv struct WidthsDelegate {}

///|
impl TableDelegate for WidthsDelegate with fn columns_count(_, _) {
  6
}

///|
impl TableDelegate for WidthsDelegate with fn rows_count(_, _) {
  0
}

///|
impl TableDelegate for WidthsDelegate with fn column(_, col_ix, _) {
  match col_ix {
    0 => Column::new("narrow", "Narrow").min_width(80.0).width(40.0)
    1 => Column::new("wide", "Wide").max_width(120.0).width(300.0)
    // 只给 width，比默认的 20 最小宽度还小
    2 => Column::new("tiny", "Tiny").width(10.0)
    // 默认的最大宽度只保护调宽，不限制初始宽度
    3 => Column::new("wide_default", "Wide Default").width(2000.0)
    // 想调得更宽的列自己设更大的最大宽度
    4 =>
      Column::new("wide_explicit", "Wide Explicit")
      .max_width(2400.0)
      .width(2000.0)
    // 最小宽度大于最大宽度不能崩
    _ => Column::new("inverted", "Inverted").min_width(200.0).max_width(100.0)
  }
}

///|
impl TableDelegate for WidthsDelegate with fn render_td(_, _, _, _, _) {
  @ui.div().into_any()
}

///|
test "列宽：初始宽度不受默认范围限制；调宽夹在最小、最大宽度之间，范围颠倒也不崩" {
  let app = @ui.App::new()
  let state = app.new_entity(cx => TableState::new(WidthsDelegate::{ }, cx))
  let widths = () => {
    let table = state.read(app)
    Array::makei(6, ix => table.col_width(ix).unwrap())
  }
  assert_eq(widths(), [40.0, 300.0, 10.0, 2000.0, 2000.0, 100.0])
  state.update(app, (table, cx) => {
    for ix in 0..<6 {
      table.resize_cols(ix, 10000.0, cx) |> ignore
    }
  })
  assert_eq(widths(), [1200.0, 120.0, 1200.0, 1200.0, 2400.0, 100.0])
  state.update(app, (table, cx) => {
    for ix in 0..<6 {
      table.resize_cols(ix, -100.0, cx) |> ignore
    }
  })
  assert_eq(widths(), [80.0, 20.0, 20.0, 20.0, 20.0, 100.0])
  // 越界的列不动，也不崩
  assert_eq(state.read(app).col_width(6), None)
  // 宽度没变返回 false
  let changed = Ref(true)
  state.update(app, (table, cx) => changed.val = table.resize_cols(0, 80.0, cx))
  assert_false(changed.val)
}

///|
test "Column 构建：min_width 把过小的宽度抬上来，max_width 把过大的宽度压下去" {
  assert_eq(Column::new("a", "A").min_width(150.0).width, 150.0)
  assert_eq(Column::new("a", "A").max_width(60.0).width, 60.0)
  // 之后再设 width 不受限
  assert_eq(Column::new("a", "A").max_width(60.0).width(500.0).width, 500.0)
  let column = Column::new("a", "A")
  assert_eq(column.width, 100.0)
  assert_eq(column.min_width, 20.0)
  assert_eq(column.max_width, 1200.0)
  assert_true(column.resizable && column.movable && column.selectable)
  assert_eq(column.sort, None)
  assert_eq(Column::new("a", "A").sortable().sort, Some(ColumnSort::Default))
  assert_eq(Column::new("a", "A").ascending().sort, Some(ColumnSort::Ascending))
  assert_eq(
    Column::new("a", "A").descending().sort,
    Some(ColumnSort::Descending),
  )
  assert_eq(Column::new("a", "A").text_right().align, @ui.TextAlign::Right)
  assert_eq(Column::new("a", "A").fixed_right().fixed, Some(ColumnFixed::Right))
}

///|
test "表格尺寸：行高和单元格内边距按尺寸取" {
  assert_eq(Size::XSmall.table_row_height(), 26.0)
  assert_eq(Size::Small.table_row_height(), 30.0)
  assert_eq(Size::Medium.table_row_height(), 32.0)
  assert_eq(Size::Large.table_row_height(), 40.0)
  assert_eq(Size::Px(48.0).table_row_height(), 48.0)
  assert_eq(Size::Medium.table_cell_padding().left, 8.0)
  assert_eq(Size::Large.table_cell_padding().top, 8.0)
}

///|
test "DataTable 选项：每个构建方法写进选项，焦点环可开关" {
  let app = @ui.App::new()
  let state = app.new_entity(cx => TableState::new(WidthsDelegate::{ }, cx))
  assert_true(DataTable::new(state).is_focus_ring_enabled())
  let table = DataTable::new(state)
    .stripe(true)
    .bordered(false)
    .scroll_bounce(false)
    .header_row_height(32.0)
    .fixed_cols_border(false)
    .scrollbar_visible(false, true)
    .scrollbar_mode(Always)
    .with_size(Small)
    .focus_ring(false)
  assert_true(table.options.stripe)
  assert_false(table.options.bordered)
  assert_eq(table.options.scroll_bounce, Some(false))
  assert_eq(table.options.header_row_height, Some(32.0))
  assert_false(table.options.fixed_cols_border)
  assert_eq(table.options.scrollbar_visible, (false, true))
  assert_eq(table.options.scrollbar_mode, Some(ScrollbarMode::Always))
  assert_eq(table.options.size, Size::Small)
  assert_false(table.is_focus_ring_enabled())
  assert_true(table.focus_ring(true).is_focus_ring_enabled())
  assert_eq(
    DataTable::new(state)
    .accessibility_label("员工")
    .get_accessibility_label(),
    Some("员工"),
  )
}

///|
test "橡皮筋：滚过头时 scroll_bounce 开着就记下过头的量，反向滚动先收回来；关掉就不记" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let make = (bounce : Bool) => {
    let delegate = WidthsDelegateRows::{ rows: 100, }
    let state = app.new_entity(cx => TableState::new(delegate, cx))
    state.update(app, (table, _) => table.options.scroll_bounce = Some(bounce))
    state.update(app, (table, _) => {
      table.bounds = @scene.Bounds::new(0.0, 0.0, 300.0, 200.0)
    })
    state
  }
  let on = make(true)
  let wheel = (dy : Float) => @ui.ScrollWheelEvent::{
    position: { x: 10.0, y: 10.0, },
    delta_x: 0.0,
    delta_y: dy,
    modifiers: @ui.Modifiers::none(),
  }
  // 在顶部继续往上滚：滚过头 100，折成 30 的橡皮筋偏移，行往下拉
  on.update(app, (table, cx) => {
    table.on_scroll_wheel(wheel(100.0), window, cx) |> ignore
  })
  assert_eq(on.read(app).scroll_y(), 0.0)
  assert_true((on.read(app).overscroll - 30.0).abs() < 0.01)
  // 反方向滚动：先把橡皮筋收回来
  on.update(app, (table, cx) => {
    table.on_scroll_wheel(wheel(-10.0), window, cx) |> ignore
  })
  assert_eq(on.read(app).overscroll, 0.0)
  assert_eq(on.read(app).scroll_y(), 10.0)
  let off = make(false)
  off.update(app, (table, cx) => {
    table.on_scroll_wheel(wheel(100.0), window, cx) |> ignore
  })
  assert_eq(off.read(app).overscroll, 0.0)
}

///|
/// 有 `rows` 行、一列的委托，用来量滚动。
priv struct WidthsDelegateRows {
  rows : Int32
}

///|
impl TableDelegate for WidthsDelegateRows with fn columns_count(_, _) {
  1
}

///|
impl TableDelegate for WidthsDelegateRows with fn rows_count(self, _) {
  self.rows
}

///|
impl TableDelegate for WidthsDelegateRows with fn column(_, _, _) {
  Column::new("a", "A")
}

///|
impl TableDelegate for WidthsDelegateRows with fn render_td(_, _, _, _, _) {
  @ui.div().into_any()
}

///|
test "语义层：表格名字、行数列数、行列序号" {
  let table = BaseTable::new("positions")
    .accessibility_label("Open positions")
    .row_count(200)
    .column_count(5)
  assert_eq(table.get_accessibility_label(), Some("Open positions"))
  assert_eq(table.get_row_count(), Some(200))
  assert_eq(table.get_column_count(), Some(5))
  assert_eq(table.role(), TableRole::Table)
  assert_eq(BaseTableRow::new("row", 3).row_index(), 3)
  assert_eq(BaseTableRow::new("row", 3).role(), TableRole::Row)
  let head = BaseTableCell::head("head", 2)
  assert_eq(head.column_index(), 2)
  assert_eq(head.role(), TableRole::ColumnHeader)
  let cell = BaseTableCell::data("cell", 4)
  assert_eq(cell.column_index(), 4)
  assert_eq(cell.role(), TableRole::Cell)
  assert_eq(BaseTableGroup::header("h").role(), TableRole::RowGroup)
}

///|
test "基础表格：名字、行的悬停样式、行的编号都存着" {
  assert_eq(Table::new().get_accessibility_label(), None)
  assert_eq(
    Table::new()
    .accessibility_label("Recent invoices")
    .get_accessibility_label(),
    Some("Recent invoices"),
  )
  assert_true(TableRow::new().hover is None)
  let row = TableRow::new().hover(r => r.bg(@scene.rgb(0xFF0000U)))
  assert_true(row.hover is Some(_))
  assert_eq(TableRow::new().id, None)
  assert_eq(TableRow::new().id("alice").id, Some("alice"))
  // 列跨度至少 1
  assert_eq(TableCell::new().col_span(0).col_span, 1)
  assert_eq(TableHead::new().col_span(3).col_span, 3)
}
