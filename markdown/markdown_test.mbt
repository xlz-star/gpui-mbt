///|
fn click(window : @ui.Window, x : Float, y : Float) -> Unit {
  let position : @ui.Point = { x, y, }
  window.dispatch_mouse_event(
    Down({ button: Left, position, modifiers: @ui.Modifiers::none(), }),
  )
  window.dispatch_mouse_event(
    Up({ button: Left, position, modifiers: @ui.Modifiers::none(), }),
  )
}

///|
test "渲染：点链接调用 on_link，代码块的复制按钮把代码写进剪贴板" {
  let app = @ui.App::new()
  guard app.text_system().load_system_fonts() > 0 else {
    abort("没有系统字体")
  }
  let copied = Ref("")
  app.set_clipboard(() => None, text => copied.val = text)
  let window = @ui.Window::new(app)
  let markdown = @markdown.Markdown::new(
    "[链接](https://example.com)\n\n```\ncode\n```\n",
  )
  let opened = []
  let style = @markdown.MarkdownStyle::default()
  let draw = () => {
    window.draw(
      @ui.div()
      .id("doc")
      .w(400.0)
      .child(markdown.render(style, on_link=(url, _, _) => opened.push(url)))
      .into_any(),
      400.0,
      300.0,
      1.0,
    )
  }
  draw()
  // 第一段占一行（行高 22），隔 12 是代码块：外框 1，标题栏高 32，复制按钮
  // 24 见方，离右边框 4
  click(window, 10.0, 11.0)
  assert_eq(opened, ["https://example.com"])
  draw()
  click(window, 383.0, 51.0)
  assert_eq(copied.val, "code")
  // 代码块里不是链接
  click(window, 20.0, 80.0)
  assert_eq(opened.length(), 1)
}
