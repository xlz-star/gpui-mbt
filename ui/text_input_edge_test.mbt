// 输入框的光标在文字最开头、最末尾时，往那个方向走的方向键和最开头的退格无处可用，
// 按键交给外层（gpui-kit 的 `move_backward`、`move_forward`、`backspace`：比如可以层层
// 返回的命令面板）。有选区、光标在中间时输入框自己处理，外层收不到。

///|
/// 外层元素：登记了和输入框同名的动作，还有一个按键监听者，记下它们收到的东西。
struct EdgeForm {
  input : @ui.Entity[@ui.TextInput]
  log : Array[String]
  /// 登记外层的动作处理函数：关掉时动作没人处理，按键落到 `on_key_down`
  with_actions : Bool
}

///|
impl @ui.Render for EdgeForm with fn render(self, _window, _cx) {
  let log = self.log
  let root = @ui.div()
    .w(300.0)
    .on_key_down((event, _, _) => log.push("key \{event.keystroke.key}"))
  if self.with_actions {
    root
    .on_action(@ui.input_left, (_, _) => log.push("parent left"))
    .on_action(@ui.input_right, (_, _) => log.push("parent right"))
    .on_action(@ui.input_backspace, (_, _) => log.push("parent backspace"))
    |> ignore
  }
  root.child(self.input).into_any()
}

///|
/// 输入框里放着 "abc"，光标在 `offset`；外层的记录在 `log`。
fn edge_window(
  offset : Int32,
  with_actions~ : Bool = true,
) -> (@ui.App, @ui.Window, @ui.Entity[@ui.TextInput], Array[String]) {
  let app = fonts()
  let window = @ui.Window::new(app)
  let input = app.new_entity(cx => @ui.TextInput::new(cx))
  let log = []
  window.set_root(app.new_entity(_ => EdgeForm::{ input, log, with_actions, }))
  redraw_form(window)
  input.read(app).focus_handle().focus(window)
  redraw_form(window)
  input.update(app, (state, cx) => state.set_text("abc", cx))
  press_keys(window, "home")
  for _ in 0..<offset {
    press_keys(window, "right")
  }
  log.clear()
  (app, window, input, log)
}

///|
test "光标在最开头：左键无处可走，交给外层；在最末尾：右键交给外层；在中间输入框自己处理" {
  let (app, window, input, log) = edge_window(0)
  press_keys(window, "left")
  assert_eq(log, ["parent left"])
  assert_eq(input.read(app).selected_range(), (0, 0))
  // 往右走：不是边界，输入框自己处理，外层收不到
  log.clear()
  press_keys(window, "right")
  assert_eq(log, [])
  assert_eq(input.read(app).selected_range(), (1, 1))
  press_keys(window, "left")
  assert_eq(log, [])
  assert_eq(input.read(app).selected_range(), (0, 0))
  // 在最末尾：右键交给外层，左键照常走
  press_keys(window, "end")
  press_keys(window, "right")
  assert_eq(log, ["parent right"])
  assert_eq(input.read(app).selected_range(), (3, 3))
  log.clear()
  press_keys(window, "left")
  assert_eq(log, [])
  assert_eq(input.read(app).selected_range(), (2, 2))
}

///|
test "光标在边界但有选区：收成光标，不交给外层" {
  let (app, window, input, log) = edge_window(0)
  press_keys(window, "cmd-a")
  press_keys(window, "left")
  assert_eq(log, [])
  assert_eq(input.read(app).selected_range(), (0, 0))
  press_keys(window, "cmd-a")
  press_keys(window, "right")
  assert_eq(log, [])
  assert_eq(input.read(app).selected_range(), (3, 3))
  // 空文字时开头就是末尾：两个方向都交给外层
  input.update(app, (state, cx) => state.set_text("", cx))
  press_keys(window, "left")
  press_keys(window, "right")
  assert_eq(log, ["parent left", "parent right"])
}

///|
test "从右往左：边界按逻辑的开头、末尾算，镜像后的右键在开头、左键在末尾交给外层" {
  let (app, window, input, log) = edge_window(0)
  @ui.LayoutDirection::set_global(Rtl, app)
  // 开头：右键朝开头走，无处可走；左键朝末尾走，照常
  press_keys(window, "right")
  assert_eq(log, ["parent right"])
  log.clear()
  press_keys(window, "left")
  assert_eq(log, [])
  assert_eq(input.read(app).selected_range(), (1, 1))
  // 末尾：左键朝末尾走，无处可走
  press_keys(window, "end")
  press_keys(window, "left")
  assert_eq(log, ["parent left"])
  log.clear()
  press_keys(window, "right")
  assert_eq(log, [])
  assert_eq(input.read(app).selected_range(), (2, 2))
}

///|
test "最开头的退格没有东西可删，交给外层；有东西可删或有选区时输入框自己处理" {
  let (app, window, input, log) = edge_window(0)
  press_keys(window, "backspace")
  assert_eq(log, ["parent backspace"])
  assert_eq(input.read(app).text(), "abc")
  log.clear()
  press_keys(window, "right")
  press_keys(window, "backspace")
  assert_eq(log, [])
  assert_eq(input.read(app).text(), "bc")
  // 光标回到开头又有选区：删掉选区，不交给外层
  press_keys(window, "cmd-a")
  press_keys(window, "backspace")
  assert_eq(log, [])
  assert_eq(input.read(app).text(), "")
  // 空文字里退格：交给外层
  press_keys(window, "backspace")
  assert_eq(log, ["parent backspace"])
}

///|
test "外层没有登记动作时，边界上的按键落到外层的 on_key_down；不在边界时不会" {
  let (_, window, _, log) = edge_window(0, with_actions=false)
  press_keys(window, "left")
  assert_eq(log, ["key left"])
  log.clear()
  press_keys(window, "right")
  press_keys(window, "left")
  press_keys(window, "backspace")
  assert_eq(log, ["key backspace"])
}
