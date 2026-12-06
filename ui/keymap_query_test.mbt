///|
test "按动作反查绑定：后登记的优先（GPUI 的 highest_precedence），只报告当前上下文里生效的" {
  let app = @ui.App::new()
  let copy = @ui.action("test::Copy")
  app.bind_keys([
    @ui.KeyBinding::new("cmd-c", copy),
    @ui.KeyBinding::new("alt-c", copy, context="Editor"),
    @ui.KeyBinding::new("ctrl-c", copy, context="Menu"),
  ])
  let window = @ui.Window::new(app)
  let menu = app.focus_handle()
  let outside = app.focus_handle()
  let root = () => {
    @ui.div()
    .size(200.0)
    .key_context("Editor")
    .child(@ui.div().size(50.0).key_context("Menu").track_focus(menu))
    .child(@ui.div().size(50.0).track_focus(outside))
  }
  let keys = (binding : @ui.KeyBinding?) => binding.map(b => b.keystroke)
  window.draw(root().into_any(), 200.0, 200.0, 1.0)
  // 没有焦点：只有根节点，上下文都不生效，剩下不带上下文的
  assert_eq(
    keys(window.binding_for_action(copy)),
    Some(@ui.Keystroke::parse("cmd-c")),
  )
  menu.focus(window)
  window.draw(root().into_any(), 200.0, 200.0, 1.0)
  // Menu 在焦点路径上，ctrl-c 是最后登记的
  assert_eq(
    keys(window.binding_for_action(copy)),
    Some(@ui.Keystroke::parse("ctrl-c")),
  )
  outside.focus(window)
  window.draw(root().into_any(), 200.0, 200.0, 1.0)
  // Menu 不在焦点路径上：ctrl-c 不生效，轮到 alt-c
  assert_eq(
    keys(window.binding_for_action(copy)),
    Some(@ui.Keystroke::parse("alt-c")),
  )
  // 假设焦点在菜单上，和当前焦点无关
  assert_eq(
    keys(window.binding_for_action_in(copy, menu)),
    Some(@ui.Keystroke::parse("ctrl-c")),
  )
  // 和真实按键分发对得上：焦点在外面时 alt-c 能触发，ctrl-c 不能
  let fired : Array[String] = []
  let root_with_action = () => {
    root().on_action(copy, (_, _) => fired.push("copy"))
  }
  window.draw(root_with_action().into_any(), 200.0, 200.0, 1.0)
  window.dispatch_key_down({
    keystroke: @ui.Keystroke::parse("ctrl-c"),
    is_held: false,
  })
  |> ignore
  window.dispatch_key_down({
    keystroke: @ui.Keystroke::parse("alt-c"),
    is_held: false,
  })
  |> ignore
  assert_eq(fired, ["copy"])
}

///|
test "按上下文反查绑定：None 只看全局绑定；全部绑定后登记的在前；没有绑定时为 None" {
  let app = @ui.App::new()
  let copy = @ui.action("test::Copy")
  let paste = @ui.action("test::Paste")
  app.bind_keys([
    @ui.KeyBinding::new("cmd-c", copy),
    @ui.KeyBinding::new("ctrl-c", copy, context="Menu"),
    @ui.KeyBinding::new("alt-c", copy, context="Editor"),
  ])
  let keys = (binding : @ui.KeyBinding?) => binding.map(b => b.keystroke)
  assert_eq(
    keys(app.binding_for_action_in_context(copy, None)),
    Some(@ui.Keystroke::parse("cmd-c")),
  )
  assert_eq(
    keys(app.binding_for_action_in_context(copy, Some("Menu"))),
    Some(@ui.Keystroke::parse("ctrl-c")),
  )
  assert_eq(
    keys(app.binding_for_action_in_context(copy, Some("Other"))),
    Some(@ui.Keystroke::parse("cmd-c")),
  )
  assert_eq(app.binding_for_action_in_context(paste, None), None)
  assert_eq(app.bindings_for_action(copy).map(b => b.keystroke), [
    @ui.Keystroke::parse("alt-c"),
    @ui.Keystroke::parse("ctrl-c"),
    @ui.Keystroke::parse("cmd-c"),
  ])
}
