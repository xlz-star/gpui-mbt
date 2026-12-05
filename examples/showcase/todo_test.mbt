///|
fn todo_window() -> (@ui.App, @ui.Window, @ui.Entity[@showcase.Todo]) {
  let app = @ui.App::new()
  app.text_system().load_system_fonts() |> ignore
  @showcase.bind_todo_keys(app)
  let window = @ui.Window::new(app)
  let todo = app.new_entity(@showcase.Todo::new)
  window.set_root(todo)
  redraw_todo(window)
  (app, window, todo)
}

///|
fn redraw_todo(window : @ui.Window) -> Unit {
  window.render_root(@showcase.todo_width, @showcase.todo_height, 1.0) |> ignore
}

///|
fn enter(window : @ui.Window) -> Unit {
  window.dispatch_key_down({
    keystroke: @ui.Keystroke::parse("enter"),
    is_held: false,
  })
  |> ignore
}

///|
test "待办：打开即可输入，拼音提交后回车添加并清空输入框；只有空白时不添加" {
  let (app, window, todo) = todo_window()
  assert_true(window.accepts_text_input())
  window.dispatch_ime_preedit("mai cai", None)
  window.dispatch_ime_preedit("", None)
  window.dispatch_ime_commit("买菜")
  enter(window)
  assert_eq(todo.read(app).items(), [("买菜", false)])
  assert_eq(todo.read(app).input().read(app).text(), "")
  window.dispatch_ime_commit("   ")
  enter(window)
  assert_eq(todo.read(app).items().length(), 1)
}

///|
test "待办：点击添加按钮添加，输入框保持焦点；勾选和删除按钮生效" {
  let (app, window, todo) = todo_window()
  window.dispatch_ime_commit("写文档")
  // 添加按钮在输入框右侧：窗口宽 480，外边距 24
  let click = (x : Float, y : Float) => {
    let modifiers = @ui.Modifiers::none()
    window.dispatch_mouse_event(
      Down({ button: Left, position: { x, y, }, modifiers, }),
    )
    window.dispatch_mouse_event(
      Up({ button: Left, position: { x, y, }, modifiers, }),
    )
    redraw_todo(window)
  }
  click(440.0, 90.0)
  assert_eq(todo.read(app).items(), [("写文档", false)])
  assert_true(window.accepts_text_input())
  window.dispatch_ime_commit("开会")
  enter(window)
  redraw_todo(window)
  // 第一项的勾选框和删除按钮（行高约 41，第一行从 y=124 开始）
  click(46.0, 145.0)
  assert_eq(todo.read(app).items(), [("写文档", true), ("开会", false)])
  click(424.0, 145.0)
  assert_eq(todo.read(app).items(), [("开会", false)])
}
