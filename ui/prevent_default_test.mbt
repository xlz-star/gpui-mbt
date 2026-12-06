// `Window::prevent_default` / `default_prevented`（GPUI 同名方法）：鼠标按下时，可获得
// 焦点的元素获得焦点，除非有人阻止了默认动作；获得焦点后默认动作也被阻止，外层可获得
// 焦点的元素就不再抢。元素的按下样式同样只在没人阻止时生效。每个事件开始分发时清掉。

///|
/// 外层 100x100 可获得焦点，里面 (10,10) 起 30x30 的元素也可获得焦点。
fn pd_tree(
  outer : @ui.FocusHandle,
  inner : @ui.FocusHandle,
  log : Array[String],
  inner_prevents~ : Bool = false,
) -> @ui.Div {
  let inner_div = @ui.div()
    .id("inner")
    .absolute()
    .left(10.0)
    .top(10.0)
    .size(30.0)
    .track_focus(inner)
    .on_mouse_down(Left, (_, window, _) => {
      log.push("inner sees \{window.default_prevented()}")
      if inner_prevents {
        window.prevent_default()
      }
    })
  @ui.div().child(
    @ui.div()
    .id("outer")
    .size(100.0)
    .track_focus(outer)
    .on_mouse_down(Left, (_, window, _) => {
      log.push("outer sees \{window.default_prevented()}")
    })
    .child(inner_div),
  )
}

///|
test "鼠标按下：可获得焦点的元素获得焦点；嵌套时最内层先拿，外层按下回调里已经看到默认动作被阻止，也不再抢" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let outer = app.focus_handle()
  let inner = app.focus_handle()
  let log = []
  frame(window, pd_tree(outer, inner, log))
  assert_false(window.default_prevented())
  press_at(window, 20.0, 20.0)
  assert_true(inner.is_focused(window))
  assert_false(outer.is_focused(window))
  // 里层的获得焦点在它自己的按下回调之后；外层的回调在里层获得焦点之后
  assert_eq(log, ["inner sees false", "outer sees true"])
  // 只按在外层上：外层获得焦点，它自己的回调看到的还没有被阻止
  log.clear()
  release_at(window, 20.0, 20.0)
  press_at(window, 80.0, 80.0)
  assert_true(outer.is_focused(window))
  assert_eq(log, ["outer sees false"])
}

///|
test "鼠标按下：元素在自己的 on_mouse_down 里阻止默认动作，自己不获得焦点，外层也不抢，焦点留在原处" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let outer = app.focus_handle()
  let inner = app.focus_handle()
  let elsewhere = app.focus_handle().tab_stop(true)
  let log = []
  frame(
    window,
    @ui.div()
    .child(pd_tree(outer, inner, log, inner_prevents=true))
    .child(
      @ui.div()
      .id("elsewhere")
      .absolute()
      .left(200.0)
      .top(0.0)
      .size(20.0)
      .track_focus(elsewhere),
    ),
  )
  elsewhere.focus(window)
  press_at(window, 20.0, 20.0)
  assert_true(elsewhere.is_focused(window))
  assert_false(inner.is_focused(window))
  assert_false(outer.is_focused(window))
  assert_eq(log, ["inner sees false", "outer sees true"])
}

///|
test "每个事件开始分发时清掉：上一次按下被阻止，下一次按下、按键的监听者看到的都是没有阻止" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let outer = app.focus_handle()
  let inner = app.focus_handle()
  let typing = app.focus_handle().tab_stop(true)
  let log = []
  frame(
    window,
    @ui.div()
    .child(pd_tree(outer, inner, log, inner_prevents=true))
    .child(
      @ui.div()
      .id("typing")
      .absolute()
      .left(200.0)
      .top(0.0)
      .size(20.0)
      .track_focus(typing)
      // 开始分发时（捕获阶段）按下点在外面的元素看到的状态
      .on_mouse_down_out((_, window, _) => {
        log.push("start \{window.default_prevented()}")
      })
      .on_key_down((_, window, _) => {
        log.push("key \{window.default_prevented()}")
      }),
    ),
  )
  press_at(window, 20.0, 20.0)
  log.clear()
  // 上一次分发结束时是被阻止的；新的按下开始时已经清掉
  press_at(window, 20.0, 20.0)
  assert_eq(log[0], "start false")
  typing.focus(window)
  log.clear()
  key(window, "a") |> ignore
  assert_eq(log, ["key false"])
}

///|
test "按键：监听者里阻止默认动作，往外的监听者看得到；下一个按键又是没有阻止" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let focus = app.focus_handle().tab_stop(true)
  let log = []
  frame(
    window,
    @ui.div()
    .on_key_down((_, window, _) => {
      log.push("outer \{window.default_prevented()}")
    })
    .child(
      @ui.div()
      .id("typing")
      .size(20.0)
      .track_focus(focus)
      .on_key_down((_, window, _) => {
        log.push("inner \{window.default_prevented()}")
        window.prevent_default()
        window.propagate()
      }),
    ),
  )
  focus.focus(window)
  key(window, "a") |> ignore
  key(window, "a") |> ignore
  assert_eq(log, ["inner false", "outer true", "inner false", "outer true"])
}

///|
fn pd_has_color(window : @ui.Window, shade : @scene.Rgba) -> Bool {
  for quad in window.scene().quads() {
    if quad.background == Solid(shade) {
      return true
    }
  }
  false
}

///|
/// 外层 100x100，带按下样式和点击；里面 (10,10) 起 30x30 的元素按 `inner` 决定
/// 是不是可获得焦点、按下时阻止不阻止默认动作。
fn pd_active_tree(
  clicks : Ref[Int32],
  inner_focus : @ui.FocusHandle?,
  inner_prevents~ : Bool = false,
) -> @ui.Div {
  let inner = @ui.div().id("inner").absolute().left(10.0).top(10.0).size(30.0)
  if inner_focus is Some(handle) {
    inner.track_focus(handle) |> ignore
  }
  if inner_prevents {
    inner.on_mouse_down(Left, (_, window, _) => window.prevent_default())
    |> ignore
  }
  @ui.div().child(
    @ui.div()
    .id("outer")
    .size(100.0)
    .bg(color(1))
    .active(s => s.bg(color(2)))
    .on_click((_, _, _) => clicks.val += 1)
    .child(inner),
  )
}

///|
test "按下样式：没人阻止时外层照常显示；里层获得焦点（阻止了默认动作）后外层不显示，点击不受影响" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let clicks = Ref(0)
  // 里层不可获得焦点：外层按下样式生效
  frame(window, pd_active_tree(clicks, None))
  press_at(window, 20.0, 20.0)
  frame(window, pd_active_tree(clicks, None))
  assert_true(pd_has_color(window, color(2)))
  release_at(window, 20.0, 20.0)
  assert_eq(clicks.val, 1)
  frame(window, pd_active_tree(clicks, None))
  assert_false(pd_has_color(window, color(2)))
  // 里层可获得焦点：它拿了焦点就阻止了默认动作，外层的按下样式不显示，点击仍然算
  let inner = app.focus_handle()
  frame(window, pd_active_tree(clicks, Some(inner)))
  press_at(window, 20.0, 20.0)
  frame(window, pd_active_tree(clicks, Some(inner)))
  assert_true(inner.is_focused(window))
  assert_false(pd_has_color(window, color(2)))
  release_at(window, 20.0, 20.0)
  assert_eq(clicks.val, 2)
}

///|
test "按下样式：里层在自己的按下回调里阻止默认动作，外层的按下样式不显示；元素自己的按下样式不受自己回调的影响" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let clicks = Ref(0)
  frame(window, pd_active_tree(clicks, None, inner_prevents=true))
  press_at(window, 20.0, 20.0)
  frame(window, pd_active_tree(clicks, None, inner_prevents=true))
  assert_false(pd_has_color(window, color(2)))
  release_at(window, 20.0, 20.0)
  assert_eq(clicks.val, 1)
  // 外层自己的按下回调阻止默认动作：它自己的按下样式仍然显示
  let self_prevents = () => {
    @ui.div().child(
      @ui.div()
      .id("outer")
      .size(100.0)
      .bg(color(1))
      .active(s => s.bg(color(2)))
      .on_mouse_down(Left, (_, window, _) => window.prevent_default()),
    )
  }
  frame(window, self_prevents())
  press_at(window, 20.0, 20.0)
  frame(window, self_prevents())
  assert_true(pd_has_color(window, color(2)))
}
