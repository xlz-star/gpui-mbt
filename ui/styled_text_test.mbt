///|
test "StyledText：区间按覆盖的样式着色，底色画在文字后面，点击区间调用处理函数" {
  let app = fonts()
  let window = @ui.Window::new(app)
  let log = []
  // "docs" 在 4..8，"code" 在 13..17
  let content = "see docs and code"
  let tree = () => {
    @ui.div()
    .text_color(color(1))
    .child(
      @ui.styled_text(content)
      .highlight(4, 8, @ui.HighlightStyle::new(color=color(2)))
      .highlight(13, 17, @ui.HighlightStyle::new(background=color(3)))
      .on_click("text", [(4, 8)], (i, _, _) => log.push(i)),
    )
  }
  frame(window, tree())
  let scene = window.scene()
  assert_eq(scene.sprites().iter().filter(s => s.color == color(2)).count(), 4)
  assert_eq(scene.sprites().iter().filter(s => s.color == color(1)).count(), 10)
  let layout = app.text_system().layout(content, @ui.default_text.style)
  let code = layout.range_bounds(13, 17)[0]
  let background = scene
    .quads()
    .iter()
    .filter(q => q.background == Solid(color(3)))
    .collect()
  assert_eq(background.length(), 1)
  assert_true(
    background[0].bounds.x < code.x && background[0].bounds.width > code.width,
  )
  // 底色先画，字在上面
  assert_true(scene.batches()[0].kind is Quad)
  let docs = layout.range_bounds(4, 8)[0]
  let (x, y) = (docs.x + docs.width / 2.0, docs.y + 5.0)
  move_to(window, x, y)
  assert_true(window.cursor_style() is Pointer)
  press_at(window, x, y)
  // 中途重绘，按下状态按元素编号对上
  frame(window, tree())
  release_at(window, x, y)
  // 区间外按下、在区间上松开不算
  press_at(window, 2.0, y)
  release_at(window, x, y)
  assert_eq(log, [0])
}

///|
test "StyledText：设了 hover_color 后，鼠标在可点击区间上时区间的文字换成悬停色，移开恢复" {
  let app = fonts()
  let window = @ui.Window::new(app)
  // "docs" 在 4..8
  let content = "see docs and code"
  let tree = () => {
    @ui.div()
    .text_color(color(1))
    .child(
      @ui.styled_text(content)
      .highlight(4, 8, @ui.HighlightStyle::new(color=color(2)))
      .on_click("text", [(4, 8)], (_, _, _) => ())
      .hover_color(color(4)),
    )
  }
  let count = (c : @scene.Rgba) => {
    window.scene().sprites().iter().filter(s => s.color == c).count()
  }
  frame(window, tree())
  assert_eq(count(color(2)), 4)
  assert_eq(count(color(4)), 0)
  let layout = app.text_system().layout(content, @ui.default_text.style)
  let docs = layout.range_bounds(4, 8)[0]
  move_to(window, docs.x + docs.width / 2.0, docs.y + 5.0)
  frame(window, tree())
  assert_eq(count(color(2)), 0)
  assert_eq(count(color(4)), 4)
  // 其余的文字不变
  assert_eq(count(color(1)), 10)
  move_to(window, 300.0, 200.0)
  frame(window, tree())
  assert_eq(count(color(2)), 4)
  assert_eq(count(color(4)), 0)
}
