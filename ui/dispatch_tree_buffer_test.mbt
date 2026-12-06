// 键盘分发树双缓冲：渲染、预绘制、绘制期间读到的是上一次画出来的树，
// 本帧正在建的树画完才交换。

///|
/// 渲染时记下各种和分发树有关的反查结果。
priv struct TreeProbe {
  action : @ui.Action
  handle : @ui.FocusHandle
  hints : Array[@ui.Keystroke?]
  contains : Array[Bool]
}

///|
impl @ui.RenderOnce for TreeProbe with fn render(self, window, _app) {
  self.hints.push(
    window.binding_for_action_in(self.action, self.handle).map(b => b.keystroke),
  )
  self.contains.push(self.handle.contains_focused(window))
  @ui.div().size(1.0).into_any()
}

///|
test "渲染时反查快捷键：读到的是上一帧的元素树里的上下文绑定" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let copy = @ui.action("test::Copy")
  app.bind_keys([
    @ui.KeyBinding::new("cmd-c", copy),
    @ui.KeyBinding::new("ctrl-c", copy, context="Menu"),
  ])
  let menu = app.focus_handle()
  let hints = []
  let contains = []
  let tree = () => {
    @ui.div()
    .size_full()
    .child(@ui.div().size(50.0).key_context("Menu").track_focus(menu))
    .child(
      @ui.component(TreeProbe::{ action: copy, handle: menu, hints, contains, }),
    )
  }
  frame(window, tree())
  // 第一帧：还没有上一帧的树，只看得到没有上下文的绑定
  assert_eq(hints, [Some(@ui.Keystroke::parse("cmd-c"))])
  frame(window, tree())
  // 第二帧渲染时，上一帧的树里已经有 Menu 上下文的元素
  assert_eq(hints[1], Some(@ui.Keystroke::parse("ctrl-c")))
  // 元素去掉之后，下一帧渲染时读到的仍是上一帧（还有它）的，再下一帧才没有
  frame(
    window,
    @ui.div()
    .size_full()
    .child(
      @ui.component(TreeProbe::{ action: copy, handle: menu, hints, contains, }),
    ),
  )
  assert_eq(hints[2], Some(@ui.Keystroke::parse("ctrl-c")))
  frame(
    window,
    @ui.div()
    .size_full()
    .child(
      @ui.component(TreeProbe::{ action: copy, handle: menu, hints, contains, }),
    ),
  )
  assert_eq(hints[3], Some(@ui.Keystroke::parse("cmd-c")))
}

///|
test "渲染时看焦点路径：contains_focused 读到的是上一帧的元素树" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let copy = @ui.action("test::Copy")
  let menu = app.focus_handle()
  let hints = []
  let contains = []
  let tree = () => {
    @ui.div()
    .size_full()
    .child(@ui.div().size(50.0).track_focus(menu))
    .child(
      @ui.component(TreeProbe::{ action: copy, handle: menu, hints, contains, }),
    )
  }
  frame(window, tree())
  menu.focus(window)
  frame(window, tree())
  // 渲染第二帧时，上一帧的树里有 menu，而且它有焦点
  assert_eq(contains, [false, true])
}

///|
test "两帧之间分发用的是画出来的树：按键、动作照常，缓存视图重放的节点也在里面" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let act = @ui.action("test::Act")
  let log = []
  let focus = app.focus_handle()
  let (cached, _) = panel(app, (_, _) => {
    @ui.div()
    .size_full()
    .track_focus(focus)
    .on_action(act, (_, _) => log.push("act"))
  })
  let (root, _) = host(app, window, () => {
    @ui.div().child(@ui.cached_view(cached, box100()))
  })
  render(window)
  focus.focus(window)
  render(window)
  // 缓存视图里的节点在重画、重放时都进了画出来的树
  for _ in 0..<3 {
    root.notify(app)
    render(window)
    log.clear()
    assert_true(window.dispatch_action(act))
    assert_eq(log, ["act"])
  }
}

///|
test "画出来之前窗口就能分发（初始的树只有根）" {
  let window = @ui.Window::new(@ui.App::new())
  assert_false(window.dispatch_action(@ui.action("test::None")))
  assert_false(key(window, "x"))
}
