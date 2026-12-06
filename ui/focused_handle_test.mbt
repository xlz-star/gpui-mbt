///|
test "focused_handle：返回焦点元素登记的句柄，元素不在树里时编号不变，失焦后为 None" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let copy = @ui.action("test::Copy")
  app.bind_keys([@ui.KeyBinding::new("ctrl-c", copy, context="Menu")])
  let handle = app.focus_handle().tab_stop(true)
  let draw = (with_menu : Bool) => {
    let root = @ui.div().size_full()
    if with_menu {
      root.child(@ui.div().size(10.0).key_context("Menu").track_focus(handle))
      |> ignore
    }
    window.draw(root.into_any(), 100.0, 100.0, 1.0)
  }
  draw(true)
  assert_true(window.focused_handle() is None)
  handle.focus(window)
  draw(true)
  guard window.focused_handle() is Some(focused) else {
    fail("聚焦之后应当有焦点句柄")
  }
  assert_true(physical_equal(focused, handle))
  // 拿它按动作查绑定，和用原句柄一样能找到上下文里的绑定
  assert_eq(
    window.binding_for_action_in(copy, focused).map(b => b.keystroke),
    Some(@ui.Keystroke::parse("ctrl-c")),
  )
  // 元素离开元素树、焦点还没移走时，仍然返回编号相同的句柄
  draw(false)
  guard window.focused_handle() is Some(detached) else {
    fail("焦点还在时应当有焦点句柄")
  }
  assert_eq(detached.id(), handle.id())
  assert_true(detached.is_focused(window))
  window.blur()
  assert_true(window.focused_handle() is None)
}
