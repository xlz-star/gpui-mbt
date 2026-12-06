// 推迟绘制的元素继承原位置的文字样式（GPUI 的 `DeferredDraw::text_style_stack`）：
// 预绘制、绘制时 `Window::text_style` 是原位置继承到的样式，绘制阶段继承的文字颜色
// （祖先设的、悬停等状态样式改的）也一样，所以不用在推迟的内容上重设。

///|
/// 绘制时记下 `Window::text_style` 的探针。
fn ts_probe(out : Ref[@ui.ResolvedText?]) -> @ui.Canvas {
  @ui.canvas((_, window) => out.val = Some(window.text_style())).w(10.0).h(10.0)
}

///|
/// 一串文字样式：颜色、字号、字重、字体、行高、靠右、斜体。
fn ts_styled(root : @ui.Div) -> @ui.Div {
  root
  .text_color(color(1))
  .text_size(18.0)
  .font_weight(700)
  .font_family("Test Family")
  .line_height(30.0)
  .text_right()
  .italic()
}

///|
test "推迟的元素：绘制时的文字样式和原位置一样（颜色、字号、字重、字体、行高、对齐、斜体）" {
  let window = @ui.Window::new(@ui.App::new())
  let in_place : Ref[@ui.ResolvedText?] = Ref(None)
  let deferred_seen : Ref[@ui.ResolvedText?] = Ref(None)
  frame(
    window,
    ts_styled(@ui.div())
    .child(ts_probe(in_place))
    .child(
      @ui.deferred(
        @ui.div().absolute().top(100.0).left(0.0).child(ts_probe(deferred_seen)),
      ),
    ),
  )
  guard in_place.val is Some(expected) else {
    fail("原位置的探针没有画出来")
  }
  guard deferred_seen.val is Some(seen) else {
    fail("推迟的探针没有画出来")
  }
  assert_eq(seen, expected)
  assert_eq(seen.color, color(1))
  assert_eq(seen.style.font_size, 18.0)
  assert_eq(seen.style.weight, 700)
  assert_eq(seen.style.family, "Test Family")
  assert_eq(seen.style.line_height, 30.0)
  assert_eq(seen.style.italic, true)
  assert_true(seen.align is Right)
}

///|
test "推迟的元素：外层有文字样式覆盖时，推迟的内容在它们之上再叠自己的，没有覆盖的元素不改样式" {
  let window = @ui.Window::new(@ui.App::new())
  let plain : Ref[@ui.ResolvedText?] = Ref(None)
  let nested : Ref[@ui.ResolvedText?] = Ref(None)
  frame(
    window,
    ts_styled(@ui.div()).child(
      @ui.deferred(
        @ui.div()
        .absolute()
        .top(100.0)
        .left(0.0)
        // 没有文字样式的元素在中间：不影响继承
        .child(@ui.div().child(ts_probe(plain)))
        .child(
          @ui.div().text_color(color(2)).text_left().child(ts_probe(nested)),
        ),
      ),
    ),
  )
  guard plain.val is Some(plain_seen) else { fail("没有画出来") }
  guard nested.val is Some(nested_seen) else { fail("没有画出来") }
  assert_eq(plain_seen.color, color(1))
  assert_eq(plain_seen.style.font_size, 18.0)
  // 自己叠的覆盖：颜色和对齐换了，别的仍是继承来的
  assert_eq(nested_seen.color, color(2))
  assert_true(nested_seen.align is Left)
  assert_eq(nested_seen.style.font_size, 18.0)
  assert_eq(nested_seen.style.weight, 700)
  assert_eq(nested_seen.style.family, "Test Family")
}

///|
test "推迟的元素里再有推迟的元素：里层继承外层推迟内容里叠上去的样式，再往上是原位置的" {
  let window = @ui.Window::new(@ui.App::new())
  let inner : Ref[@ui.ResolvedText?] = Ref(None)
  let outer : Ref[@ui.ResolvedText?] = Ref(None)
  frame(
    window,
    ts_styled(@ui.div()).child(
      @ui.deferred(
        @ui.div()
        .absolute()
        .top(100.0)
        .left(0.0)
        .text_color(color(3))
        .child(ts_probe(outer))
        .child(
          @ui.deferred(
            @ui.div()
            .absolute()
            .top(150.0)
            .left(0.0)
            .text_size(30.0)
            .child(ts_probe(inner)),
          ),
        ),
      ),
    ),
  )
  guard outer.val is Some(outer_seen) else { fail("没有画出来") }
  guard inner.val is Some(inner_seen) else { fail("没有画出来") }
  assert_eq(outer_seen.color, color(3))
  assert_eq(outer_seen.style.font_size, 18.0)
  // 里层：颜色来自外层推迟内容、字号自己设的、字重字体来自最外层原位置
  assert_eq(inner_seen.color, color(3))
  assert_eq(inner_seen.style.font_size, 30.0)
  assert_eq(inner_seen.style.weight, 700)
  assert_eq(inner_seen.style.family, "Test Family")
  assert_true(inner_seen.align is Right)
}

///|
test "推迟的元素：绘制后样式栈恢复原样，后面的元素不受推迟内容的影响" {
  let window = @ui.Window::new(@ui.App::new())
  let after : Ref[@ui.ResolvedText?] = Ref(None)
  frame(
    window,
    @ui.div()
    .child(
      @ui.deferred(
        ts_styled(@ui.div()).absolute().top(100.0).left(0.0).child(@ui.div()),
      ),
    )
    .child(@ui.div().child(ts_probe(after))),
  )
  guard after.val is Some(seen) else { fail("没有画出来") }
  assert_eq(seen, @ui.default_text)
}

///|
/// 这个颜色的字形个数。
fn ts_glyphs(window : @ui.Window, shade : @scene.Rgba) -> Int32 {
  let mut count = 0
  for sprite in window.scene().sprites() {
    if sprite.color == shade {
      count += 1
    }
  }
  count
}

///|
test "推迟的文字：祖先悬停时改了文字颜色，推迟的文字和原位置的文字一样跟着变" {
  let app = fonts()
  let window = @ui.Window::new(app)
  let tree = () => {
    @ui.div().child(
      @ui.div()
      .id("area")
      .size(200.0)
      .text_color(color(1))
      .hover(s => s.text_color(color(2)))
      .child(@ui.div().child("Hi"))
      .child(
        @ui.deferred(@ui.div().absolute().top(100.0).left(0.0).child("Hi")),
      ),
    )
  }
  frame(window, tree())
  let glyphs = ts_glyphs(window, color(1))
  assert_true(glyphs >= 4)
  assert_eq(ts_glyphs(window, color(2)), 0)
  // 鼠标移到祖先上：两处文字都换成悬停的颜色
  move_to(window, 10.0, 10.0)
  frame(window, tree())
  assert_eq(ts_glyphs(window, color(1)), 0)
  assert_eq(ts_glyphs(window, color(2)), glyphs)
  // 移开：恢复
  move_to(window, 300.0, 250.0)
  frame(window, tree())
  assert_eq(ts_glyphs(window, color(1)), glyphs)
  assert_eq(ts_glyphs(window, color(2)), 0)
}

///|
test "缓存视图：里面推迟的元素继承缓存视图所在位置的文字样式" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let seen : Ref[@ui.ResolvedText?] = Ref(None)
  let (cached, _) = panel(app, (_, _) => {
    @ui.div()
    .size_full()
    .child(
      @ui.deferred(
        @ui.div().absolute().top(0.0).left(0.0).child(ts_probe(seen)),
      ),
    )
  })
  let (_, _) = host(app, window, () => {
    @ui.div()
    .text_color(color(4))
    .text_size(22.0)
    .font_weight(600)
    .child(@ui.cached_view(cached, box100()))
  })
  render(window)
  guard seen.val is Some(first) else { fail("没有画出来") }
  assert_eq(first.color, color(4))
  assert_eq(first.style.font_size, 22.0)
  assert_eq(first.style.weight, 600)
  // 再画一帧：缓存视图重新录制，样式不变
  seen.val = None
  window.refresh()
  render(window)
  guard seen.val is Some(second) else { fail("没有画出来") }
  assert_eq(second, first)
}
