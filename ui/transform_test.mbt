///|
/// 记下按下位置的方块：100x100，放在 (100, 100)。
fn target(log : Array[@ui.Point]) -> @ui.Div {
  @ui.div()
  .id("target")
  .absolute()
  .left(100.0)
  .top(100.0)
  .size(100.0)
  .on_mouse_down(Left, (e, _, _) => log.push(e.position))
}

///|
test "放大的元素按变换后的范围命中，事件位置换回局部坐标" {
  let window = @ui.Window::new(@ui.App::new())
  let log = []
  // 以中心 (150, 150) 放大 2 倍：窗口里覆盖 (50, 50) 到 (250, 250)
  frame(window, @ui.div().size_full().child(target(log).scale(2.0)))
  press_at(window, 60.0, 60.0)
  release_at(window, 60.0, 60.0)
  assert_eq(log.length(), 1)
  // (60, 60) 对应局部的 (105, 105)
  assert_true(
    (log[0].x - 105.0).abs() < 0.01 && (log[0].y - 105.0).abs() < 0.01,
  )
  press_at(window, 40.0, 40.0)
  assert_eq(log.length(), 1)
}

///|
test "旋转的元素：包围盒里但在形状外的点不命中" {
  let window = @ui.Window::new(@ui.App::new())
  let log = []
  frame(
    window,
    @ui.div().size_full().child(target(log).rotate(3.14159265 / 4.0)),
  )
  // 中心命中
  press_at(window, 150.0, 150.0)
  assert_eq(log.length(), 1)
  // 原来的角 (102, 102) 转走了，落在菱形外
  press_at(window, 102.0, 102.0)
  assert_eq(log.length(), 1)
  // 菱形的上顶点附近（中心往上 65）在形状里，原来的方块却没覆盖到它
  press_at(window, 150.0, 88.0)
  assert_eq(log.length(), 2)
}

///|
test "平移只影响绘制和命中，不影响布局" {
  let window = @ui.Window::new(@ui.App::new())
  let log = []
  let moved = @ui.div()
    .size(50.0)
    .translate(200.0, 0.0)
    .on_mouse_down(Left, (e, _, _) => log.push(e.position))
  let follower = @ui.div().size(50.0).into_any()
  frame(window, @ui.div().size_full().flex_row().child(moved).child(follower))
  // 布局位置不变：后面的元素仍紧跟在平移前的位置后面
  assert_eq(follower.bounds().x, 50.0)
  press_at(window, 210.0, 10.0)
  assert_eq(log.length(), 1)
  assert_true((log[0].x - 10.0).abs() < 0.01)
  press_at(window, 10.0, 10.0)
  assert_eq(log.length(), 1)
}

///|
test "变换后元素的图元带着变换，子元素的变换叠加在父元素上" {
  let window = @ui.Window::new(@ui.App::new())
  let red = @scene.rgb(0xFF0000U)
  frame(
    window,
    @ui.div()
    .size(100.0)
    .translate(10.0, 0.0)
    .child(@ui.div().size(20.0).bg(red).translate(0.0, 5.0)),
  )
  let quads = window.scene().quads()
  assert_eq(quads.length(), 1)
  let (x, y) = quads[0].transform.apply(0.0, 0.0)
  assert_true((x - 10.0).abs() < 0.01 && (y - 5.0).abs() < 0.01)
}

///|
test "motion_transform 组合平移、旋转、缩放并乘上不透明度" {
  let window = @ui.Window::new(@ui.App::new())
  frame(
    window,
    @ui.div()
    .size(20.0)
    .bg(@scene.rgb(0x00FF00U))
    .motion_transform({
      ..@ui.MotionTransform::identity(),
      translate_x: 30.0,
      scale_x: 2.0,
      opacity: 0.5,
    }),
  )
  let quad = window.scene().quads()[0]
  assert_true(quad.background is Solid(c) && (c.a - 0.5).abs() < 0.001)
  // 以中心 (10, 10) 横向放大 2 倍再右移 30：左边缘从 0 到 30 - 10 = 20
  let (x, _) = quad.transform.apply(0.0, 0.0)
  assert_true((x - 20.0).abs() < 0.01)
}
