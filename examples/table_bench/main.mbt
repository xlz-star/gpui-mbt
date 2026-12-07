///|
/// 表格滚动和结构变化的每帧耗时：单独一张一万行、30 列的数据表格，和组件库展示
/// 页的表格页（六张表格同时在屏幕上）。分别测整页刷新（不改布局）、纵向滚轮
/// （每帧滚 2、8、40、400 像素）、横向滚轮（Shift + 滚轮）和鼠标在行上移动，
/// 以及经由真实点击让元素树结构变化的几种情况：表格页的“切换加载中”“关闭条纹”，
/// 展示页第一页的折叠面板和弹出框。每项连续画 200 帧，滚动的前 100 帧往一个
/// 方向滚，后 100 帧滚回来；点击的每帧点一次。
///
/// 滚过头回弹（最后一项，用假时钟）：在表格顶上用触控板往上拖 80 像素、停住再松手，
/// 然后按 16 毫秒一帧画到位移回到 0，报回到 0 画的帧数和这些帧的耗时。
///
/// 用法：`moon run examples/table_bench --target native --release`
fn main {
  let app = @ui.App::new()
  app.text_system().load_system_fonts() |> ignore
  @kit.setup(app)
  standalone(app)
  gallery(app)
  disclosure(app)
  bounce(app)
}

///|
/// 单独测的表格的列：左边两列固定，后面 28 列各 120 宽。
fn standalone_columns() -> Array[@kit.Column] {
  let columns = [
    @kit.Column::new("id", "ID").width(72.0).fixed_left(),
    @kit.Column::new("name", "名字").width(120.0).fixed_left(),
  ]
  for i in 0..<28 {
    columns.push(@kit.Column::new("c\{i}", "列 \{i}").width(120.0))
  }
  columns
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
      precise: true,
      touch_phase: Moved,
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
/// 在 (`x`, `y`) 处按下再松开左键。
fn click(window : @ui.Window, x : Float, y : Float) -> Unit {
  let none = @ui.Modifiers::none()
  window.dispatch_mouse_event(
    Down({ button: Left, position: { x, y, }, modifiers: none, }),
  )
  window.dispatch_mouse_event(
    Up({ button: Left, position: { x, y, }, modifiers: none, }),
  )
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
  let columns = standalone_columns()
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
  // 坐标取自 `kit/7` 的截图：两个按钮在主表格下面
  run_case(
    "切换加载中（骨架屏和数据），每帧点一次",
    window,
    width,
    height,
    _ => click(window, 143.0, 481.0),
  )
  run_case("开关条纹，每帧点一次", window, width, height, _ => {
    click(window, 52.0, 481.0)
  })
}

///|
/// 展示页第一页（按内容加高到整页）：点折叠面板的第一项让内容出现、消失，点
/// 弹出框的触发按钮打开、关闭弹出框。用假时钟，每帧往前走一秒，弹簧动画在一两
/// 帧内走完，每次点击都让元素树的结构变化。坐标取自 `kit/0` 的截图。
fn disclosure(app : @ui.App) -> Unit {
  let now = Ref(0.0)
  app.set_clock(() => now.val)
  let window = @ui.Window::new(app)
  @kit_gallery.kit_gallery_root(app, window) |> ignore
  let width : Float = 1180.0
  let height : Float = 1313.0
  window.render_root(width, height, scale) |> ignore
  println("展示页第一页（\{width.to_int()}x\{height.to_int()}）")
  let toggle = (x : Float, y : Float) => {
    click(window, x, y)
    now.val = now.val + 1000.0
    window.advance_time() |> ignore
  }
  run_case(
    "折叠面板第一项展开、收起，每帧点一次",
    window,
    width,
    height,
    _ => toggle(700.0, 996.0),
  )
  run_case(
    "弹出框打开、关闭，每帧点一次",
    window,
    width,
    height,
    _ => toggle(672.0, 949.0),
  )
}

///|
/// 滚过头回弹：一万行、30 列的表格在顶上被触控板往上拖 80 像素，停住再松手，然后
/// 按 16 毫秒一帧推进假时钟，一直画到位移回到 0（不再有请求的帧）。报回到 0 画的
/// 帧数和这些帧的平均、最慢耗时。
fn bounce(app : @ui.App) -> Unit {
  let now = Ref(0.0)
  app.set_clock(() => now.val)
  let window = @ui.Window::new(app)
  let table = app.new_entity(cx => {
    @kit.TableState::new({ columns: standalone_columns(), count: 10000, }, cx)
  })
  window.set_root(app.new_entity(_ => Host::{ table, }))
  let width : Float = 1100.0
  let height : Float = 700.0
  window.render_root(width, height, scale) |> ignore
  let frame = () => {
    now.val = now.val + 16.0
    window.advance_time() |> ignore
    window.render_root(width, height, scale)
  }
  for _ in 0..<4 {
    frame() |> ignore
  }
  let gesture = (dy : Float, phase : @ui.TouchPhase) => {
    window.dispatch_mouse_event(
      ScrollWheel({
        position: { x: 550.0, y: 350.0, },
        delta_x: 0.0,
        delta_y: dy,
        modifiers: @ui.Modifiers::none(),
        precise: true,
        touch_phase: phase,
      }),
    )
  }
  println(
    "滚过头回弹（一万行、30 列，顶上往上拖 80 像素后松手，每帧 16 毫秒）",
  )
  let mut drawn = 0
  let mut total = 0.0
  let mut worst = 0.0
  let mut hold_ms = 0.0
  let mut hold_worst = 0.0
  for _ in 0..<2 {
    // 两次：第一次量拉出来那一帧，第二次从松手起量回弹
    gesture(0.0, Started)
    window.render_root(width, height, scale) |> ignore
    let t = @bench.monotonic_clock_start()
    gesture(80.0, Moved)
    window.render_root(width, height, scale) |> ignore
    let pulled = @bench.monotonic_clock_end(t)
    // 按住不动：位移不变，这些帧不该重新画
    for _ in 0..<8 {
      let t = @bench.monotonic_clock_start()
      frame() |> ignore
      let elapsed = @bench.monotonic_clock_end(t)
      hold_ms = hold_ms + elapsed
      hold_worst = hold_worst.max(elapsed)
    }
    gesture(0.0, Ended)
    for _ in 0..<200 {
      let t = @bench.monotonic_clock_start()
      let dirty = frame()
      let elapsed = @bench.monotonic_clock_end(t)
      if !dirty {
        break
      }
      drawn += 1
      total += elapsed
      worst = worst.max(elapsed)
    }
    println("  拉出来的那一帧 \{ms(pulled)}")
  }
  println(
    "  松手后回到 0：\{drawn} 帧，平均 \{ms(total / drawn.to_double())}，最慢 \{ms(worst)}",
  )
  println(
    "  按住不动的 \{16} 帧：平均 \{ms(hold_ms / 16.0)}，最慢 \{ms(hold_worst)}",
  )
}
