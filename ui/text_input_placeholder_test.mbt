///|
test "set_placeholder：换占位文字并重绘；内容为空时显示新的文字，有内容时不显示" {
  let (app, window, input) = input_window()
  assert_eq(input.read(app).placeholder(), "")
  input.update(app, (state, cx) => state.set_placeholder("xy", cx))
  assert_true(window.is_dirty())
  redraw_form(window)
  let two = window.scene().sprites().length()
  assert_eq(input.read(app).placeholder(), "xy")
  assert_true(two >= 2)
  // 换成更长的：多出来的字形都画出来
  input.update(app, (state, cx) => state.set_placeholder("xyxyxy", cx))
  redraw_form(window)
  assert_eq(window.scene().sprites().length(), two + 4)
  // 和现在一样：不重绘
  assert_false(window.is_dirty())
  input.update(app, (state, cx) => state.set_placeholder("xyxyxy", cx))
  assert_false(window.is_dirty())
  // 有内容时显示内容，占位文字不画
  input.update(app, (state, cx) => state.set_text("a", cx))
  redraw_form(window)
  assert_eq(window.scene().sprites().length(), 1)
  // 清空后又显示占位文字
  input.update(app, (state, cx) => state.set_text("", cx))
  redraw_form(window)
  assert_eq(window.scene().sprites().length(), two + 4)
  // 换成空串：什么也不显示
  input.update(app, (state, cx) => state.set_placeholder("", cx))
  redraw_form(window)
  assert_eq(window.scene().sprites().length(), 0)
}

///|
test "set_placeholder：多行输入框的高度按新的占位文字折行" {
  let app = fonts()
  let window = @ui.Window::new(app)
  let input = app.new_entity(cx => {
    @ui.TextInput::new(cx, multiline=true, max_lines=4, placeholder="x")
  })
  window.set_root(app.new_entity(_ => Form::{ input, }))
  redraw_form(window)
  let one_line = window.scene().sprites().length()
  assert_eq(one_line, 1)
  // 换成很长的占位文字：300 宽的框里折成多行，字形都画出来
  let long = "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
  input.update(app, (state, cx) => state.set_placeholder(long, cx))
  redraw_form(window)
  assert_eq(window.scene().sprites().length(), long.length())
}
