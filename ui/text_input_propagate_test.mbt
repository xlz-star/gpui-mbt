// 输入框自己用不上、或者没有可做的按键，交给外层（gpui-kit 里输入框状态的各处
// `cx.propagate()`）：回车（单行不插换行、多行 Shift 才插、Cmd 回车只算提交）、Escape
// （输入法组字时先收起预编辑区）、没有选区的复制、没有可撤销 / 重做的撤销 / 重做。
// 外层登记了动作的处理函数、按键绑定或 `on_key_down`，都要收到。

///|
let prop_cancel : @ui.Action = @ui.action("test::cancel")

///|
let prop_enter : @ui.Action = @ui.action("test::enter")

///|
/// 外层元素：`Catcher` 上下文里 Escape、回车绑定到自己的动作（对话框那样），还登记了
/// 输入框同名的复制、撤销、重做动作和一个按键监听者，记下收到的东西。
struct PropForm {
  input : @ui.Entity[@ui.TextInput]
  log : Array[String]
}

///|
impl @ui.Render for PropForm with fn render(self, _window, _cx) {
  let log = self.log
  @ui.div()
  .w(300.0)
  .key_context("Catcher")
  .on_action(prop_cancel, (_, _) => log.push("parent cancel"))
  .on_action(prop_enter, (_, _) => log.push("parent enter"))
  .on_action(@ui.input_copy, (_, _) => log.push("parent copy"))
  .on_action(@ui.input_undo, (_, _) => log.push("parent undo"))
  .on_action(@ui.input_redo, (_, _) => log.push("parent redo"))
  .on_key_down((event, _, _) => log.push("key \{event.keystroke.key}"))
  .child(self.input)
  .into_any()
}

///|
/// 已获得焦点的输入框，外层是 `PropForm`。
fn prop_window(
  multiline~ : Bool = false,
) -> (@ui.App, @ui.Window, @ui.Entity[@ui.TextInput], Array[String]) {
  let app = fonts()
  app.bind_keys([
    @ui.KeyBinding::new("escape", prop_cancel, context="Catcher"),
    @ui.KeyBinding::new("enter", prop_enter, context="Catcher"),
  ])
  let window = @ui.Window::new(app)
  let input = app.new_entity(cx => @ui.TextInput::new(cx, multiline~))
  let log = []
  window.set_root(app.new_entity(_ => PropForm::{ input, log, }))
  redraw_form(window)
  input.read(app).focus_handle().focus(window)
  redraw_form(window)
  (app, window, input, log)
}

///|
test "回车：单行输入框不处理，外层绑在回车上的动作收到；Shift 回车、Cmd 回车同样落到外层的按键监听者" {
  let (app, window, input, log) = prop_window()
  type_text(window, "ab")
  log.clear()
  press_keys(window, "enter")
  assert_eq(log, ["parent enter"])
  assert_eq(input.read(app).text(), "ab")
  // Shift 回车：没有绑到外层的动作，落到 on_key_down；单行不插换行
  log.clear()
  press_keys(window, "shift-enter")
  assert_eq(log, ["key enter"])
  assert_eq(input.read(app).text(), "ab")
  log.clear()
  press_keys(window, "cmd-enter")
  assert_eq(log, ["key enter"])
}

///|
test "回车：多行输入框里普通回车和 Cmd 回车是提交，交给外层；Shift 回车才插换行，外层收不到" {
  let (app, window, input, log) = prop_window(multiline=true)
  type_text(window, "ab")
  log.clear()
  press_keys(window, "enter")
  assert_eq(log, ["parent enter"])
  assert_eq(input.read(app).text(), "ab")
  log.clear()
  press_keys(window, "cmd-enter")
  assert_eq(log, ["key enter"])
  assert_eq(input.read(app).text(), "ab")
  // Shift 回车插换行，输入框自己处理
  log.clear()
  press_keys(window, "shift-enter")
  assert_eq(log, [])
  assert_eq(input.read(app).text(), "ab\n")
}

///|
test "Escape：输入框继续交给外层，外层绑在 Escape 上的动作收到；没有绑定时落到按键监听者" {
  let (app, window, input, log) = prop_window()
  type_text(window, "ab")
  log.clear()
  press_keys(window, "escape")
  assert_eq(log, ["parent cancel"])
  assert_eq(input.read(app).text(), "ab")
  // 外层没有这个绑定时：落到按键监听者
  let (_, plain, _, plain_log) = edge_window(0, with_actions=false)
  press_keys(plain, "escape")
  assert_eq(plain_log, ["key escape"])
}

///|
test "Escape：输入法正在组字时先收起预编辑区，文字留下，然后照样交给外层" {
  let (app, window, input, log) = prop_window()
  input.update(app, (state, cx) => {
    state.replace_and_mark_text_in_range(None, "ni", None, cx)
  })
  assert_true(input.read(app).marked_range() is Some(_))
  log.clear()
  press_keys(window, "escape")
  assert_eq(log, ["parent cancel"])
  assert_true(input.read(app).marked_range() is None)
  assert_eq(input.read(app).text(), "ni")
}

///|
test "复制：没有选区时交给外层，有选区时写剪贴板、外层收不到；剪切没有选区时什么也不做" {
  let (app, window, input, log) = prop_window()
  type_text(window, "abc")
  let written : Ref[String?] = Ref(None)
  app.set_clipboard(() => written.val, text => written.val = Some(text))
  log.clear()
  press_keys(window, "cmd-c")
  assert_eq(log, ["parent copy"])
  assert_eq(written.val, None)
  // 有选区：输入框自己复制
  log.clear()
  press_keys(window, "cmd-a")
  press_keys(window, "cmd-c")
  assert_eq(log, [])
  assert_eq(written.val, Some("abc"))
  // 剪切没有选区：参考实现也不交给外层
  press_keys(window, "right")
  log.clear()
  press_keys(window, "cmd-x")
  assert_eq(log, [])
  assert_eq(input.read(app).text(), "abc")
}

///|
test "撤销、重做：没有可撤销、可重做的编辑时交给外层；有的时候输入框自己处理" {
  let (app, window, input, log) = prop_window()
  press_keys(window, "cmd-z")
  press_keys(window, "cmd-shift-z")
  assert_eq(log, ["parent undo", "parent redo"])
  type_text(window, "ab")
  log.clear()
  press_keys(window, "cmd-z")
  assert_eq(log, [])
  assert_eq(input.read(app).text(), "")
  // 撤销栈空了：再撤销交给外层；重做栈里有一步：输入框自己重做
  press_keys(window, "cmd-z")
  assert_eq(log, ["parent undo"])
  log.clear()
  press_keys(window, "cmd-shift-z")
  assert_eq(log, [])
  assert_eq(input.read(app).text(), "ab")
  press_keys(window, "cmd-shift-z")
  assert_eq(log, ["parent redo"])
}
