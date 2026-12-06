///|
/// 一列 20 px 高的行，第 i 行的背景色是 `color(i)`；`calls` 记下每次构建的行。
fn colored_list(
  scroll : @ui.ScrollHandle,
  calls : Array[(Int32, Int32)],
  count~ : Int32 = 1000,
  container~ : @ui.Div = @ui.div().h(100.0),
) -> @ui.Div {
  @ui.div().child(
    container
    |> @ui.uniform_list(scroll, count, 20.0, (start, end) => {
      calls.push((start, end))
      Array::makei(end - start, i => {
        @ui.div().h_full().bg(color((start + i).reinterpret_as_uint()))
      })
    }),
  )
}

///|
/// 场景里不透明的矩形（行）的个数；滚动条滑块是半透明的，不算。
fn opaque_quads(window : @ui.Window) -> Int32 {
  let mut n = 0
  for quad in window.scene().quads() {
    if quad.background is Solid(c) && c.a == 1.0 {
      n += 1
    }
  }
  n
}

///|
test "uniform_list：按窗口高度只构建可见范围里的行，总高度撑出滚动范围" {
  let scroll = @ui.ScrollHandle::new()
  let calls = []
  let window = @ui.Window::new(@ui.App::new())
  window.draw(colored_list(scroll, calls).into_any(), 400.0, 300.0, 1.0)
  assert_eq(calls, [(0, 15)])
  // 容器只有 100 高：可见的 5 行画出来，其余被裁掉
  assert_eq(opaque_quads(window), 5)
  assert_eq(bounds_of(window, color(4)).y, 80.0)
  assert_eq(scroll.max_offset(), 19900.0)
}

///|
test "uniform_list：滚动后从对应的行开始构建，行的位置和滚动范围不变" {
  let scroll = @ui.ScrollHandle::new()
  let calls = []
  let window = @ui.Window::new(@ui.App::new())
  window.draw(colored_list(scroll, calls).into_any(), 400.0, 300.0, 1.0)
  scroll.scroll_to(1010.0)
  window.draw(colored_list(scroll, calls).into_any(), 400.0, 300.0, 1.0)
  assert_eq(calls[calls.length() - 1], (50, 66))
  assert_eq(bounds_of(window, color(50)).y, -10.0)
  assert_eq(bounds_of(window, color(55)).y, 90.0)
  assert_eq(scroll.max_offset(), 19900.0)
  assert_false(window.is_dirty())
}

///|
test "uniform_list：滚过头时偏移收回，没构建到的行马上补画一帧" {
  let scroll = @ui.ScrollHandle::new()
  scroll.scroll_to(1.0e9)
  let calls = []
  let window = @ui.Window::new(@ui.App::new())
  window.draw(colored_list(scroll, calls).into_any(), 400.0, 300.0, 1.0)
  assert_eq(scroll.offset(), 19900.0)
  assert_true(window.is_dirty())
  window.draw(colored_list(scroll, calls).into_any(), 400.0, 300.0, 1.0)
  assert_eq(calls[calls.length() - 1], (995, 1000))
  assert_eq(bounds_of(window, color(995)).y, 0.0)
  assert_eq(bounds_of(window, color(999)).y, 80.0)
  assert_false(window.is_dirty())
}

///|
test "uniform_list：行前面有别的子元素时，第二帧按行的实际位置构建" {
  let scroll = @ui.ScrollHandle::new()
  scroll.scroll_to(200.0)
  let calls = []
  let window = @ui.Window::new(@ui.App::new())
  let list = () => {
    colored_list(
      scroll,
      calls,
      container=@ui.div()
        .h(100.0)
        .pt(10.0)
        .child(@ui.div().h(30.0).bg(color(5000))),
    )
  }
  // 第一帧只知道内边距，以为行从 10 开始；实际从 40 开始，第 8 行露出来了
  window.draw(list().into_any(), 400.0, 300.0, 1.0)
  assert_eq(calls, [(9, 25)])
  assert_true(window.is_dirty())
  window.draw(list().into_any(), 400.0, 300.0, 1.0)
  assert_eq(calls[1], (8, 23))
  assert_eq(bounds_of(window, color(8)).y, 0.0)
  assert_false(window.is_dirty())
}

///|
test "uniform_list：没有行时不调用 render" {
  let scroll = @ui.ScrollHandle::new()
  let calls = []
  let window = @ui.Window::new(@ui.App::new())
  window.draw(
    colored_list(scroll, calls, count=0).into_any(),
    400.0,
    300.0,
    1.0,
  )
  assert_eq(calls, [])
  assert_eq(scroll.max_offset(), 0.0)
  assert_false(window.is_dirty())
}
