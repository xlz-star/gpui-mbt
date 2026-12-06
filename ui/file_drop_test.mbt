// 系统拖进窗口的文件：与 GPUI 一样是一次 `ExternalPaths` 类型的拖动，位置和放下
// 走鼠标移动、松开的分发，所以和元素的拖动共用 `on_drop`、`drag_over`。

///|
fn drop_enter(window : @ui.Window, x : Float, y : Float) -> Unit {
  window.dispatch_file_drop(Entered(paths=["/tmp/a.png"], position=pt(x, y)))
}

///|
fn drop_move(window : @ui.Window, x : Float, y : Float) -> Unit {
  window.dispatch_file_drop(Pending(position=pt(x, y)))
}

///|
fn drop_submit(window : @ui.Window, x : Float, y : Float) -> Unit {
  window.dispatch_file_drop(
    Submit(paths=["/tmp/a.png", "/tmp/b.txt"], position=pt(x, y)),
  )
}

///|
/// 外层 200x200 登记 `outer`；里面 (0,0) 起 50x50 的元素登记 `inner`；
/// (0,100) 起 50x50 的元素只有悬停样式，没有放下回调。
fn drop_tree(log : Array[String]) -> @ui.Div {
  @ui.div()
  .size(200.0)
  .on_drop(@ui.external_paths, (e, _, _) => {
    log.push("outer \{e.paths.length()}")
  })
  .child(
    @ui.div()
    .size(50.0)
    .on_drop(@ui.external_paths, (e, window, _) => {
      log.push(
        "inner \{e.paths.join(",")} \{window.mouse_position().unwrap().x}",
      )
    }),
  )
  .child(
    @ui.div()
    .absolute()
    .top(100.0)
    .left(0.0)
    .size(50.0)
    .hover(s => s.bg(@scene.rgb(0x010101U))),
  )
}

///|
test "文件放下：交给鼠标下最上层登记了回调的元素，外层收不到；没登记的元素不接收" {
  let window = @ui.Window::new(@ui.App::new())
  let log = []
  frame(window, drop_tree(log))
  drop_enter(window, 10.0, 10.0)
  drop_submit(window, 10.0, 10.0)
  assert_eq(log, ["inner /tmp/a.png,/tmp/b.txt 10"])
  log.clear()
  // 只在外层上
  drop_enter(window, 150.0, 150.0)
  drop_submit(window, 150.0, 150.0)
  assert_eq(log, ["outer 2"])
  log.clear()
  // 压在外层上、自己没有回调的元素：放下仍交给外层，而不是被它吞掉
  drop_enter(window, 10.0, 110.0)
  drop_submit(window, 10.0, 110.0)
  assert_eq(log, ["outer 2"])
  log.clear()
  // 窗口里没有任何登记了回调的元素时，什么也不会发生
  frame(window, @ui.div().size(200.0).child(@ui.div().size(50.0)))
  drop_enter(window, 10.0, 10.0)
  drop_submit(window, 10.0, 10.0)
  assert_eq(log, [])
}

///|
test "文件放下：同一个元素登记的几个回调都会调用；Occlude 的上层元素挡住下层" {
  let window = @ui.Window::new(@ui.App::new())
  let log = []
  frame(
    window,
    @ui.div()
    .size(200.0)
    .child(
      @ui.div()
      .size(100.0)
      .on_drop(@ui.external_paths, (_, _, _) => log.push("below")),
    )
    .child(
      @ui.div()
      .absolute()
      .top(0.0)
      .left(0.0)
      .size(50.0)
      .occlude()
      .on_drop(@ui.external_paths, (_, _, _) => log.push("a"))
      .on_drop(@ui.external_paths, (_, _, _) => log.push("b")),
    ),
  )
  drop_enter(window, 10.0, 10.0)
  drop_submit(window, 10.0, 10.0)
  assert_eq(log, ["a", "b"])
  log.clear()
  drop_enter(window, 80.0, 80.0)
  drop_submit(window, 80.0, 80.0)
  assert_eq(log, ["below"])
}

///|
test "拖动经过：drag_over 样式随文件移动，离开、放下后恢复；拖文件时悬停样式不生效" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let base = @scene.rgb(0x111111U)
  let hover = @scene.rgb(0x222222U)
  let over = @scene.rgb(0x333333U)
  let tree = () => {
    @ui.div()
    .child(
      @ui.div()
      .size(100.0)
      .bg(base)
      .hover(s => s.bg(hover))
      .drag_over(@ui.external_paths, (s, _, _, _) => s.bg(over)),
    )
    .child(@ui.div().size(100.0).bg(base).hover(s => s.bg(hover)))
  }
  let background = (index : Int32) => window.scene().quads()[index].background
  frame(window, tree())
  assert_false(app.has_active_drag())
  drop_enter(window, 10.0, 10.0)
  assert_true(app.has_active_drag())
  assert_eq(@ui.external_paths.value().map(p => p.paths), Some(["/tmp/a.png"]))
  assert_true(window.is_dirty())
  frame(window, tree())
  assert_eq(background(0), Solid(over))
  // 移到下面那个只有 hover 的元素上：拖文件时它不算悬停，保持原样
  drop_move(window, 10.0, 150.0)
  assert_true(window.is_dirty())
  frame(window, tree())
  assert_eq(background(0), Solid(base))
  assert_eq(background(1), Solid(base))
  // 移回来，再拖出窗口
  drop_move(window, 10.0, 10.0)
  frame(window, tree())
  assert_eq(background(0), Solid(over))
  window.dispatch_file_drop(Exited)
  assert_false(app.has_active_drag())
  assert_eq(@ui.external_paths.value().map(p => p.paths), None)
  assert_eq(window.mouse_position(), None)
  frame(window, tree())
  assert_eq(background(0), Solid(base))
  // 放下之后样式同样恢复，鼠标留在放下的位置，普通悬停重新生效
  drop_enter(window, 10.0, 10.0)
  drop_submit(window, 10.0, 10.0)
  assert_false(app.has_active_drag())
  frame(window, tree())
  assert_eq(background(0), Solid(hover))
}

///|
test "拖动经过：没有 Entered 的移动事件不会把窗口当成正在拖文件，只是一次普通的鼠标移动" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  frame(window, @ui.div().size(100.0))
  drop_move(window, 10.0, 10.0)
  assert_false(app.has_active_drag())
  assert_eq(window.mouse_position().map(p => (p.x, p.y)), Some((10.0, 10.0)))
}

///|
test "文件放下：缓存视图沿用上一帧时，里面的放下回调仍然有效" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let (cached, renders) = panel(app, (_, _) => {
    @ui.div()
    .size_full()
    .on_drop(@ui.external_paths, (e, _, _) => log.push(e.paths[0]))
  })
  let (root, _) = host(app, window, () => {
    @ui.div().child(@ui.cached_view(cached, box100()))
  })
  render(window)
  root.notify(app)
  render(window)
  assert_eq(renders.val, 1)
  drop_enter(window, 50.0, 50.0)
  drop_submit(window, 50.0, 50.0)
  assert_eq(log, ["/tmp/a.png"])
}

///|
test "前台状态：只有变化时才重绘并通知观察者，取消订阅后不再通知" {
  let window = @ui.Window::new(@ui.App::new())
  let log = []
  assert_true(window.is_active())
  let subscription = window.observe_active((active, _, _) => log.push(active))
  frame(window, @ui.div())
  assert_false(window.is_dirty())
  window.set_active(true)
  assert_false(window.is_dirty())
  assert_eq(log, [])
  window.set_active(false)
  assert_false(window.is_active())
  assert_true(window.is_dirty())
  frame(window, @ui.div())
  window.set_active(true)
  assert_eq(log, [false, true])
  subscription.unsubscribe()
  window.set_active(false)
  assert_eq(log, [false, true])
}

///|
test "剪贴板图片和文件、通知、角标：默认没有，换成假实现后原样转发；只换一个时另一个不变" {
  let app = @ui.App::new()
  assert_eq(app.read_clipboard_image(), None)
  assert_eq(app.read_clipboard_files(), [])
  // 默认实现什么也不做
  app.show_notification("标题", "正文")
  app.set_dock_badge("3")
  app.request_attention()
  app.set_clipboard_media(image=() => Some(b"\x89PNG"))
  assert_eq(app.read_clipboard_image(), Some(b"\x89PNG"))
  assert_eq(app.read_clipboard_files(), [])
  app.set_clipboard_media(files=() => ["/tmp/a.png"])
  assert_eq(app.read_clipboard_image(), Some(b"\x89PNG"))
  assert_eq(app.read_clipboard_files(), ["/tmp/a.png"])
  let log = []
  app.set_desktop(notify=(title, body) => log.push("notify \{title} \{body}"))
  app.set_desktop(badge=text => log.push("badge \{text}"), attention=critical => {
    log.push("attention \{critical}")
  })
  app.show_notification("完成", "回复已生成")
  app.set_dock_badge("")
  app.request_attention()
  app.request_attention(critical=true)
  assert_eq(log, [
    "notify 完成 回复已生成", "badge ", "attention false", "attention true",
  ])
}
