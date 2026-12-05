///|
fn counter_window() -> (@ui.App, @ui.Window, @ui.Entity[@showcase.Counter]) {
  let app = @ui.App::new()
  app.text_system().load_system_fonts() |> ignore
  @showcase.bind_counter_keys(app)
  let window = @ui.Window::new(app)
  let counter = app.new_entity(@showcase.Counter::new)
  window.set_root(counter)
  redraw(window)
  (app, window, counter)
}

///|
fn redraw(window : @ui.Window) -> Unit {
  window.render_root(@showcase.counter_width, @showcase.counter_height, 1.0)
  |> ignore
}

///|
/// 三个按钮按绘制顺序（减一、清零、加一）的中心点：场景里带 2 像素边框的矩形。
fn button_centers(window : @ui.Window) -> Array[@ui.Point] {
  window
  .scene()
  .quads()
  .iter()
  .filter(q => q.border_widths.top == 2.0)
  .map(q => @ui.Point::{
    x: q.bounds.x + q.bounds.width / 2.0,
    y: q.bounds.y + q.bounds.height / 2.0,
  })
  .to_array()
}

///|
fn click(window : @ui.Window, p : @ui.Point) -> Unit {
  let modifiers = @ui.Modifiers::none()
  window.dispatch_mouse_event(Down({ button: Left, position: p, modifiers, }))
  window.dispatch_mouse_event(Up({ button: Left, position: p, modifiers, }))
}

///|
fn type_key(window : @ui.Window, keys : String, key_char? : String) -> Unit {
  let keystroke = { ..@ui.Keystroke::parse(keys), key_char, }
  window.dispatch_key_down({ keystroke, is_held: false, }) |> ignore
}

///|
test "计数器：点击按钮改变计数，窗口随之变脏并重绘出新数字" {
  let (app, window, counter) = counter_window()
  let buttons = button_centers(window)
  assert_eq(buttons.length(), 3)
  click(window, buttons[2])
  click(window, buttons[2])
  assert_eq(counter.read(app).count(), 2)
  assert_true(window.is_dirty())
  click(window, buttons[0])
  assert_eq(counter.read(app).count(), 1)
  redraw(window)
  assert_false(window.is_dirty())
  click(window, buttons[1])
  assert_eq(counter.read(app).count(), 0)
}

///|
test "计数器：按键绑定在计数器内生效，`+` 按输入的字符匹配" {
  let (app, window, counter) = counter_window()
  type_key(window, "=")
  type_key(window, "shift-=", key_char="+")
  type_key(window, "up")
  assert_eq(counter.read(app).count(), 3)
  type_key(window, "-")
  type_key(window, "down")
  assert_eq(counter.read(app).count(), 1)
  type_key(window, "r")
  assert_eq(counter.read(app).count(), 0)
}

///|
test "计数器：Tab 切到按钮后回车触发它，按钮获得焦点时计数器的按键绑定仍然生效" {
  let (app, window, counter) = counter_window()
  // 第一帧把焦点给了计数器本身，这里重绘一次让焦点生效到分发树
  redraw(window)
  type_key(window, "tab")
  type_key(window, "enter")
  assert_eq(counter.read(app).count(), -1)
  redraw(window)
  type_key(window, "tab")
  type_key(window, "tab")
  type_key(window, "space")
  assert_eq(counter.read(app).count(), 0)
  type_key(window, "=")
  assert_eq(counter.read(app).count(), 1)
}
