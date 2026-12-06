///|
/// 绘制时记下继承到的文字颜色的画布（没有外层颜色时记成透明）。
fn color_probe(out : Ref[@scene.Rgba]) -> @ui.Canvas {
  @ui.canvas((_, window) => {
    out.val = window.inherited_text_color(@scene.transparent)
  }).size(10.0)
}

///|
test "悬停样式改的文字颜色传给里面继承颜色的元素，里面自己设的颜色优先" {
  let window = @ui.Window::new(@ui.App::new())
  let red = @scene.rgb(0xFF0000U)
  let blue = @scene.rgb(0x0000FFU)
  let inherited = Ref(@scene.transparent)
  let own = Ref(@scene.transparent)
  let root = () => {
    @ui.div()
    .size(100.0)
    .hover(s => s.text_color(red))
    .child(color_probe(inherited))
    .child(@ui.div().text_color(blue).child(color_probe(own)))
  }
  frame(window, root())
  assert_eq(inherited.val, @scene.transparent)
  move_to(window, 5.0, 5.0)
  frame(window, root())
  assert_eq(inherited.val, red)
  assert_eq(own.val, blue)
}

///|
test "组悬停和组按下：鼠标在组的任何位置都算" {
  let window = @ui.Window::new(@ui.App::new())
  let red = @scene.rgb(0xFF0000U)
  let green = @scene.rgb(0x00FF00U)
  let root = () => {
    @ui.div()
    .group("card")
    .size(100.0)
    .child(
      @ui.div()
      .size(10.0)
      .bg(@scene.rgb(0xFFFFFFU))
      .group_hover("card", s => s.bg(red))
      .group_active("card", s => s.bg(green)),
    )
  }
  let child_bg = () => window.scene().quads()[0].background
  frame(window, root())
  assert_eq(child_bg(), Solid(@scene.rgb(0xFFFFFFU)))
  // 鼠标在组里、子元素外
  move_to(window, 80.0, 80.0)
  frame(window, root())
  assert_eq(child_bg(), Solid(red))
  press_at(window, 80.0, 80.0)
  frame(window, root())
  assert_eq(child_bg(), Solid(green))
  release_at(window, 80.0, 80.0)
  move_to(window, 300.0, 200.0)
  frame(window, root())
  assert_eq(child_bg(), Solid(@scene.rgb(0xFFFFFFU)))
}

///|
let counters : @ui.KeyedState[Ref[Int32]] = @ui.KeyedState::new()

///|
/// 每帧把按 id 记住的计数加一的视图。
struct Counting {
  mut show : Bool
  mut seen : Int32
  mut focus : Int32?
}

///|
impl @ui.Render for Counting with fn render(self, window, _cx) {
  if self.show {
    let count = window.use_keyed_state(counters, "count", () => Ref(0))
    count.val += 1
    self.seen = count.val
    self.focus = Some(window.use_focus_handle("button").id())
  }
  @ui.div().into_any()
}

///|
test "use_keyed_state 和 use_focus_handle 跨帧保留，某一帧没用到就丢弃" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let view = app.new_entity(_ => { show: true, seen: 0, focus: None, })
  let draw = () => window.draw(@ui.view(view), 100.0, 100.0, 1.0)
  draw()
  draw()
  assert_eq(view.read(app).seen, 2)
  let focus = view.read(app).focus
  draw()
  assert_eq(view.read(app).focus, focus)
  view.update(app, (s, _) => s.show = false)
  draw()
  view.update(app, (s, _) => s.show = true)
  draw()
  assert_eq(view.read(app).seen, 1)
  assert_true(view.read(app).focus != focus)
}

///|
test "焦点只在键盘操作后可见；contains_focused 包括里面的元素" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let outer = app.focus_handle()
  let inner = app.focus_handle().tab_stop(true)
  let root = () => {
    @ui.div()
    .size(100.0)
    .track_focus(outer)
    .child(@ui.div().size(50.0).track_focus(inner))
  }
  frame(window, root())
  assert_true(key(window, "tab"))
  frame(window, root())
  assert_true(inner.is_focused(window))
  assert_true(inner.is_focus_visible(window))
  assert_true(outer.contains_focused(window))
  assert_true(inner.contains_focused(window))
  press_at(window, 10.0, 10.0)
  frame(window, root())
  assert_true(inner.is_focused(window))
  assert_true(!inner.is_focus_visible(window))
  press_at(window, 80.0, 80.0)
  frame(window, root())
  assert_true(outer.is_focused(window))
  assert_true(!inner.contains_focused(window))
}

///|
test "系统外观变化时通知观察者并整窗重绘" {
  let window = @ui.Window::new(@ui.App::new())
  let seen = []
  let _ = window.observe_appearance((a, _, _) => seen.push(a))
  frame(window, @ui.div())
  window.set_appearance(Light)
  assert_eq(seen, [])
  window.set_appearance(Dark)
  assert_eq(seen, [Dark])
  assert_true(window.is_dirty())
  assert_eq(window.appearance(), Dark)
}
