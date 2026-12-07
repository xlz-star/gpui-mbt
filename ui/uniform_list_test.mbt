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
test "uniform_list：只构建看得见的行，总高度撑出滚动范围" {
  let scroll = @ui.ScrollHandle::new()
  let calls = []
  let window = @ui.Window::new(@ui.App::new())
  window.draw(colored_list(scroll, calls).into_any(), 400.0, 300.0, 1.0)
  // 容器只有 100 高：只构建、画出可见的 5 行
  assert_eq(calls, [(0, 5)])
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
  assert_eq(calls[calls.length() - 1], (50, 56))
  assert_eq(bounds_of(window, color(50)).y, -10.0)
  assert_eq(bounds_of(window, color(55)).y, 90.0)
  assert_eq(scroll.max_offset(), 19900.0)
  assert_false(window.is_dirty())
}

///|
test "uniform_list：滚过头时偏移在同一帧里收回，直接构建最后几行" {
  let scroll = @ui.ScrollHandle::new()
  scroll.scroll_to(1.0e9)
  let calls = []
  let window = @ui.Window::new(@ui.App::new())
  window.draw(colored_list(scroll, calls).into_any(), 400.0, 300.0, 1.0)
  assert_eq(scroll.offset(), 19900.0)
  assert_eq(calls, [(995, 1000)])
  assert_eq(bounds_of(window, color(995)).y, 0.0)
  assert_eq(bounds_of(window, color(999)).y, 80.0)
  assert_false(window.is_dirty())
}

///|
test "uniform_list：行排在边框和内边距以内，滚动范围算上内边距和边框" {
  let scroll = @ui.ScrollHandle::new()
  scroll.scroll_to(200.0)
  let calls = []
  let window = @ui.Window::new(@ui.App::new())
  window.draw(
    colored_list(
      scroll,
      calls,
      container=@ui.div().h(100.0).w(200.0).border(1.0).px(10.0).py(9.0),
    ).into_any(),
    400.0,
    300.0,
    1.0,
  )
  // 内容：上边框 1 + 上内边距 9 + 20000 + 下内边距 9 + 下边框 1，可视 100
  assert_eq(scroll.max_offset(), 19920.0)
  // 第 0 行顶边在 10 - 200；裁剪区域是边框以内 [1, 99)
  assert_eq(calls, [(9, 15)])
  let row = bounds_of(window, color(9))
  assert_eq(row.y, -10.0)
  assert_eq(row.x, 11.0)
  assert_eq(row.width, 178.0)
  assert_eq(row.height, 20.0)
}

///|
test "uniform_list：高度按全部行算，可以被 max_h 限住" {
  let scroll = @ui.ScrollHandle::new()
  let calls = []
  let window = @ui.Window::new(@ui.App::new())
  let list = (count : Int32) => {
    @ui.div()
    .w(200.0)
    .child(
      @ui.div().max_h(100.0).p(4.0).bg(color(5000))
      |> @ui.uniform_list(scroll, count, 20.0, (start, end) => {
        calls.push((start, end))
        Array::makei(end - start, i => {
          @ui.div().h_full().bg(color((start + i).reinterpret_as_uint()))
        })
      }),
    )
  }
  window.draw(list(2).into_any(), 400.0, 300.0, 1.0)
  assert_eq(bounds_of(window, color(5000)).height, 48.0)
  assert_eq(scroll.max_offset(), 0.0)
  window.draw(list(50).into_any(), 400.0, 300.0, 1.0)
  assert_eq(bounds_of(window, color(5000)).height, 100.0)
  assert_eq(scroll.max_offset(), 908.0)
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

///|
/// 标题、1000 行的列表（可视 90 高、行高 20）和页脚；每行一个测量叶子，键是行号。
fn counted_page(
  scroll : @ui.ScrollHandle,
  counts : Map[String, Int32],
) -> @ui.Div {
  @ui.div()
  .flex_col()
  .child(@ui.div().h(20.0).child(counted("header", counts)))
  .child(
    @ui.div().h(90.0)
    |> @ui.uniform_list(scroll, 1000, 20.0, (start, end) => {
      Array::makei(end - start, i => {
        let row = start + i
        @ui.div()
        .h_full()
        .bg(color(row.reinterpret_as_uint()))
        .child(counted("row-\{row}", counts))
      })
    }),
  )
  .child(counted("footer", counts))
}

///|
test "uniform_list：滚动不到一行时哪里都不测量，行跟着偏移走" {
  let counts = Map([])
  let scroll = @ui.ScrollHandle::new()
  let window = @ui.Window::new(@ui.App::new())
  frame(window, counted_page(scroll, counts))
  assert_eq(measured_keys(Map([]), counts), [
    "row-0", "row-1", "row-2", "row-3", "row-4", "footer", "header",
  ])
  let before = copy_counts(counts)
  // 往下滚 5：可视范围 [5, 95) 还是第 0~4 行
  wheel_at(window, 50.0, 50.0, -5.0)
  assert_eq(scroll.offset(), 5.0)
  assert_true(window.is_dirty())
  frame(window, counted_page(scroll, counts))
  assert_eq(measured_keys(before, counts), [])
  assert_eq(bounds_of(window, color(0)).y, 15.0)
  assert_eq(bounds_of(window, color(1)).y, 35.0)
  assert_eq(bounds_of(window, color(4)).y, 95.0)
}

///|
test "uniform_list：滚动正好一行时只测量新露出来的那一行" {
  let counts = Map([])
  let scroll = @ui.ScrollHandle::new()
  let window = @ui.Window::new(@ui.App::new())
  frame(window, counted_page(scroll, counts))
  let before = copy_counts(counts)
  // 往下滚 20：可视范围 [20, 110)，第 1~5 行
  wheel_at(window, 50.0, 50.0, -20.0)
  frame(window, counted_page(scroll, counts))
  assert_eq(measured_keys(before, counts), ["row-5"])
  assert_eq(bounds_of(window, color(1)).y, 20.0)
  assert_eq(bounds_of(window, color(5)).y, 100.0)
  assert_eq(opaque_quads(window), 5)
}
