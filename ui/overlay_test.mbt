///|
/// A 高 100、裁剪子元素，里面推迟绘制的菜单从 y = 50 画到 150，盖住后面的
/// 兄弟 B（y 100 到 200，宽 100）。
fn menu_over_sibling(log : Array[String], menu : @ui.Div) -> @ui.Div {
  @ui.div()
  .child(
    @ui.div()
    .size(100.0)
    .overflow_hidden()
    .child(@ui.deferred(menu.absolute().top(50.0).left(0.0).w(80.0).h(100.0))),
  )
  .child(button("b", log).bg(color(2)))
}

///|
test "deferred：画在后面的兄弟上面，不受祖先裁剪，点击先到它" {
  let window = @ui.Window::new(@ui.App::new())
  let log = []
  frame(
    window,
    menu_over_sibling(
      log,
      @ui.div()
      .id("menu")
      .bg(color(7))
      .occlude()
      .on_click((_, _, _) => log.push("click menu")),
    ),
  )
  let quads = window.scene().quads()
  let last = quads[quads.length() - 1]
  assert_eq(last.bounds, @scene.Bounds::new(0.0, 50.0, 80.0, 100.0))
  assert_eq(
    last.content_mask.bounds,
    @scene.Bounds::new(0.0, 0.0, 400.0, 300.0),
  )
  press_at(window, 10.0, 120.0)
  release_at(window, 10.0, 120.0)
  press_at(window, 90.0, 120.0)
  release_at(window, 90.0, 120.0)
  assert_eq(log, ["click menu", "click b"])
}

///|
test "on_mouse_down_out：只在外面按下时调用；停止传递后这次按下点不到下面的元素" {
  let window = @ui.Window::new(@ui.App::new())
  let log = []
  let menu = () => {
    @ui.div()
    .occlude()
    .on_mouse_down_out((_, window, _) => {
      log.push("out")
      window.stop_propagation()
    })
  }
  frame(window, menu_over_sibling(log, menu()))
  press_at(window, 10.0, 60.0)
  release_at(window, 10.0, 60.0)
  assert_eq(log, [])
  press_at(window, 90.0, 120.0)
  release_at(window, 90.0, 120.0)
  assert_eq(log, ["out"])
  // 关掉菜单后照常点到 B
  frame(window, @ui.div().child(@ui.div().size(100.0)).child(button("b", log)))
  press_at(window, 90.0, 120.0)
  release_at(window, 90.0, 120.0)
  assert_eq(log, ["out", "click b"])
}

///|
test "deferred：按键从推迟绘制的元素冒泡到它原位置的祖先" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let outer = app.focus_handle()
  let menu = app.focus_handle()
  let tree = () => {
    @ui.div()
    .size(300.0)
    .track_focus(outer)
    .on_key_down((e, _, _) => log.push("outer " + e.keystroke.key))
    .child(
      @ui.div()
      .size(100.0)
      .child(
        @ui.deferred(
          @ui.div()
          .absolute()
          .top(150.0)
          .left(150.0)
          .size(50.0)
          .track_focus(menu)
          .on_key_down((e, _, _) => log.push("menu " + e.keystroke.key)),
        ),
      ),
    )
  }
  frame(window, tree())
  press_at(window, 160.0, 160.0)
  assert_true(menu.is_focused(window))
  frame(window, tree())
  key(window, "a") |> ignore
  assert_eq(log, ["menu a", "outer a"])
}

///|
test "缓存视图：里面有推迟绘制的元素时每帧重画，去掉后恢复沿用" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let open = Ref(true)
  let (cached, renders) = panel(app, (shade, _) => {
    let content = @ui.div().size_full().bg(color(shade))
    if open.val {
      content.child(
        @ui.deferred(@ui.div().absolute().top(80.0).size(60.0).bg(color(9))),
      )
    } else {
      content
    }
  })
  let (root, _) = host(app, window, () => {
    @ui.div().child(@ui.cached_view(cached, box100()))
  })
  render(window)
  root.notify(app)
  render(window)
  assert_eq(renders.val, 2)
  let quads = window.scene().quads()
  assert_eq(
    quads[quads.length() - 1].bounds,
    @scene.Bounds::new(0.0, 80.0, 60.0, 60.0),
  )
  open.val = false
  cached.notify(app)
  render(window)
  root.notify(app)
  render(window)
  assert_eq(renders.val, 3)
}

///|
let handle_drag : @ui.DragType[Unit] = @ui.DragType::new()

///|
test "拖动：超过阈值才开始；移出元素也收到 on_drag_move；拖动期间光标取拖动元素的" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let tree = () => {
    @ui.div()
    .flex_row()
    .child(
      @ui.div()
      .id("handle")
      .w(10.0)
      .h(100.0)
      .cursor(ResizeColumn)
      .on_drag(handle_drag, (), (_, _, _, app) => @ui.Empty::view(app))
      .on_drag_move(handle_drag, (e, _, _) => {
        log.push("move \{(e.event.position.x - e.bounds.x).to_int()}")
      }),
    )
    .child(@ui.div().size(100.0))
  }
  frame(window, tree())
  press_at(window, 5.0, 50.0)
  // 没超过阈值：还没开始拖动
  move_to(window, 6.0, 50.0)
  assert_true(!app.has_active_drag())
  // 超过阈值的这次移动开始拖动，本身不算拖动中的移动
  move_to(window, 60.0, 50.0)
  assert_true(app.has_active_drag())
  assert_true(window.cursor_style() is ResizeColumn)
  // 拖动中途重绘，拖动接着进行
  frame(window, tree())
  move_to(window, 300.0, 50.0)
  release_at(window, 300.0, 50.0)
  assert_true(!app.has_active_drag())
  move_to(window, 60.0, 50.0)
  assert_true(window.cursor_style() is Arrow)
  assert_eq(log, ["move 300"])
}
