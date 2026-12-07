///|
/// 表格滚动的每帧耗时：单独一张一万行、30 列的数据表格，和组件库展示页的表格页
/// （六张表格同时在屏幕上）。分别测整页刷新（不改布局）、纵向滚轮（每帧滚 2、
/// 8、40、400 像素）、横向滚轮（Shift + 滚轮）和鼠标在行上移动。每项连续画
/// 200 帧，前 100 帧往一个方向滚，后 100 帧滚回来。
///
/// 用法：`moon run examples/table_bench --target native --release`
fn main {
  let app = @ui.App::new()
  app.text_system().load_system_fonts() |> ignore
  @kit.setup(app)
  standalone(app)
  gallery(app)
}

///|
/// 单独测的表格：每格一段文字，左边两列固定。
struct Rows {
  columns : Array[@kit.Column]
  count : Int32
}

///|
impl @kit.TableDelegate for Rows with fn columns_count(self, _) {
  self.columns.length()
}

///|
impl @kit.TableDelegate for Rows with fn rows_count(self, _) {
  self.count
}

///|
impl @kit.TableDelegate for Rows with fn column(self, col_ix, _) {
  self.columns[col_ix]
}

///|
impl @kit.TableDelegate for Rows with fn render_td(_self, row_ix, col_ix, _, _) {
  @ui.div().child("\{row_ix}-\{col_ix}").into_any()
}

///|
struct Host {
  table : @ui.Entity[@kit.TableState[Rows]]
}

///|
impl @ui.Render for Host with fn render(self, _, _) {
  @ui.div().size_full().child(@kit.DataTable::new(self.table)).into_any()
}

///|
let frames : Int32 = 200

///|
let scale : Float = 2.0

///|
fn wheel(
  window : @ui.Window,
  x : Float,
  y : Float,
  delta : Float,
  shift~ : Bool = false,
) -> Unit {
  window.dispatch_mouse_event(
    ScrollWheel({
      position: { x, y, },
      delta_x: 0.0,
      delta_y: delta,
      modifiers: { ..@ui.Modifiers::none(), shift, },
    }),
  )
}

///|
/// 前一半帧往下（往右）滚，后一半滚回来。
fn back_and_forth(i : Int32, delta : Float) -> Float {
  if i < frames / 2 {
    -delta
  } else {
    delta
  }
}

///|
fn ms(us : Double) -> String {
  ((us / 10.0).round() / 100.0).to_string() + " ms"
}

///|
fn run_case(
  label : String,
  window : @ui.Window,
  width : Float,
  height : Float,
  step : (Int32) -> Unit,
) -> Unit {
  let mut total = 0.0
  let mut worst = 0.0
  let mut drawn = 0
  for i in 0..<frames {
    let t = @bench.monotonic_clock_start()
    step(i)
    if window.render_root(width, height, scale) {
      drawn += 1
    }
    let elapsed = @bench.monotonic_clock_end(t)
    total += elapsed
    worst = worst.max(elapsed)
  }
  println(
    "  \{label}: 平均 \{ms(total / frames.to_double())}，最慢 \{ms(worst)}，重画 \{drawn}/\{frames} 帧",
  )
}

///|
fn standalone(app : @ui.App) -> Unit {
  let columns = [
    @kit.Column::new("id", "ID").width(72.0).fixed_left(),
    @kit.Column::new("name", "名字").width(120.0).fixed_left(),
  ]
  for i in 0..<28 {
    columns.push(@kit.Column::new("c\{i}", "列 \{i}").width(120.0))
  }
  let window = @ui.Window::new(app)
  let table = app.new_entity(cx => {
    @kit.TableState::new({ columns, count: 10000, }, cx)
  })
  window.set_root(app.new_entity(_ => Host::{ table, }))
  let width : Float = 1100.0
  let height : Float = 700.0
  let t = @bench.monotonic_clock_start()
  window.render_root(width, height, scale) |> ignore
  println(
    "单独一张表格（一万行、30 列，\{width.to_int()}x\{height.to_int()}），第一帧 \{ms(@bench.monotonic_clock_end(t))}",
  )
  let x : Float = 550.0
  let y : Float = 350.0
  let vertical : Array[Float] = [2.0, 8.0, 40.0, 400.0]
  let horizontal : Array[Float] = [8.0, 40.0]
  run_case("整页刷新", window, width, height, _ => window.refresh())
  for delta in vertical {
    run_case(
      "纵向滚轮，每帧 \{delta.to_int()} 像素",
      window,
      width,
      height,
      i => wheel(window, x, y, back_and_forth(i, delta)),
    )
  }
  for delta in horizontal {
    run_case(
      "横向滚轮，每帧 \{delta.to_int()} 像素",
      window,
      width,
      height,
      i => wheel(window, x, y, back_and_forth(i, delta), shift=true),
    )
  }
  run_case("鼠标在行上移动", window, width, height, i => {
    window.dispatch_mouse_event(
      Move({
        position: { x, y: 100.0 + Float::from_int(i % 8) * 40.0, },
        modifiers: @ui.Modifiers::none(),
      }),
    )
  })
}

///|
fn gallery(app : @ui.App) -> Unit {
  let window = @ui.Window::new(app)
  let page = @kit_gallery.kit_gallery_root(app, window)
  page.update(app, (page, cx) => page.set_page(7, cx))
  // 整页高度：六张表格都在屏幕上
  let width : Float = 1180.0
  let height : Float = 1909.0
  let t = @bench.monotonic_clock_start()
  window.render_root(width, height, scale) |> ignore
  println(
    "展示页的表格页（\{width.to_int()}x\{height.to_int()}），第一帧 \{ms(@bench.monotonic_clock_end(t))}",
  )
  run_case("整页刷新", window, width, height, _ => window.refresh())
  run_case(
    "一万行表格上纵向滚轮，每帧 40 像素",
    window,
    width,
    height,
    i => wheel(window, 490.0, 976.0, back_and_forth(i, 40.0)),
  )
  run_case(
    "主表格上纵向滚轮，每帧 8 像素",
    window,
    width,
    height,
    i => wheel(window, 490.0, 305.0, back_and_forth(i, 8.0)),
  )
  run_case(
    "主表格上横向滚轮，每帧 8 像素",
    window,
    width,
    height,
    i => wheel(window, 490.0, 305.0, back_and_forth(i, 8.0), shift=true),
  )
  run_case("鼠标在主表格的行上移动", window, width, height, i => {
    window.dispatch_mouse_event(
      Move({
        position: { x: 490.0, y: 190.0 + Float::from_int(i % 8) * 32.0, },
        modifiers: @ui.Modifiers::none(),
      }),
    )
  })
}
