///|
fn fonts() -> @ui.App {
  let app = @ui.App::new()
  guard app.text_system().load_system_fonts() > 0 else {
    abort("没有系统字体")
  }
  app
}

///|
fn png_source(key : String, width : Int32, height : Int32) -> @ui.ImageSource {
  let image = @moonimage.Image::of(
    width,
    height,
    Rgba8,
    Bytes::make(width * height * 4, b'\xFF'),
  ) catch {
    _ => abort("构造图片失败")
  }
  let bytes = @moonimage.encode(image, Png) catch { _ => abort("编码失败") }
  Data(key~, bytes~)
}

///|
/// 在 `width` 宽的窗口里画整篇文档。
fn draw(
  window : @ui.Window,
  markdown : @markdown.Markdown,
  width : Float,
  style~ : @markdown.MarkdownStyle = @markdown.MarkdownStyle::default(),
  on_link? : (String, @ui.Window, @ui.App) -> Unit,
  syntax? : @highlight.Theme,
  base_dir? : String,
  resolve_image? : (String) -> @ui.ImageSource?,
  is_file_ref? : (String) -> Bool,
  on_file_ref? : (String, @ui.Window, @ui.App) -> Unit,
) -> Unit {
  window.draw(
    @ui.div()
    .id("doc")
    .w(width)
    .child(
      markdown.render(
        style,
        on_link?,
        syntax?,
        base_dir?,
        resolve_image?,
        is_file_ref?,
        on_file_ref?,
      ),
    )
    .into_any(),
    width,
    600.0,
    1.0,
  )
}

///|
fn hover(window : @ui.Window, x : Float, y : Float) -> Unit {
  window.dispatch_mouse_event(
    Move({ position: { x, y, }, modifiers: @ui.Modifiers::none(), }),
  )
}

///|
/// 颜色为 `color` 的文字精灵。
fn sprites_of(
  window : @ui.Window,
  color : @scene.Rgba,
) -> Array[@scene.MonochromeSprite] {
  window.scene().sprites().filter(s => s.color == color)
}

///|
/// 只给关键字着色的配色：其余的 token 不着色，数关键字的精灵不会混进别的。
let marker : @scene.Rgba = @scene.rgb(0x123456U)

///|
fn keywords_only() -> @highlight.Theme {
  @highlight.Theme::new(token => {
    match token {
      Keyword => Some(@ui.HighlightStyle::new(color=marker))
      _ => None
    }
  })
}

///|
test "代码块：认识围栏里的语言时按语法着色，不认识的保持原样" {
  let app = fonts()
  let window = @ui.Window::new(app)
  let known = @markdown.Markdown::new(
    "```moonbit\nfn main {\n  let x = 1\n}\n```\n",
  )
  draw(window, known, 400.0, syntax=keywords_only())
  // `fn`、`let` 是关键字，每个字一个精灵
  assert_eq(sprites_of(window, marker).length(), 5)
  // 别名、围栏信息串里语言名之后的内容
  let aliased = @markdown.Markdown::new(
    "```mbt title=\"a.mbt\"\nfn main {}\n```\n",
  )
  draw(window, aliased, 400.0, syntax=keywords_only())
  assert_eq(sprites_of(window, marker).length(), 2)
  for info in ["nosuchlang", "", "text"] {
    let plain = @markdown.Markdown::new(
      "```\{info}\nfn main {\n  let x = 1\n}\n```\n",
    )
    draw(window, plain, 400.0, syntax=keywords_only())
    assert_eq(sprites_of(window, marker).length(), 0, msg=info)
  }
}

///|
test "代码块：不指定配色时跟着代码块的底色选深色或浅色" {
  let app = fonts()
  let window = @ui.Window::new(app)
  let markdown = @markdown.Markdown::new("```moonbit\nfn a() {}\n```\n")
  let dark : @markdown.MarkdownStyle = {
    ..@markdown.MarkdownStyle::default(),
    block_background: @scene.rgb(0x131316U),
  }
  let color_of = (theme : @highlight.Theme) => {
    theme.style(Keyword).unwrap().color.unwrap()
  }
  let dark_keyword = color_of(@highlight.Theme::dark())
  let light_keyword = color_of(@highlight.Theme::light())
  draw(window, markdown, 400.0, style=dark)
  assert_true(sprites_of(window, dark_keyword).length() >= 2)
  assert_eq(sprites_of(window, light_keyword).length(), 0)
  draw(window, markdown, 400.0)
  assert_true(sprites_of(window, light_keyword).length() >= 2)
  assert_eq(sprites_of(window, dark_keyword).length(), 0)
}

///|
test "整篇渲染和按项渲染的结果一致；超过 60 行的代码块切成几项，跨段的块注释着色不错；注释块不显示" {
  let app = fonts()
  let code = StringBuilder()
  for i in 0..<150 {
    // 第 58 行到第 62 行是一个块注释，跨过第一、二段的分界（第 60 行）
    if i == 58 {
      code.write_string("/* 注释开始\n")
    } else if i > 58 && i < 62 {
      code.write_string("  注释里的 const x = \"s\"\n")
    } else if i == 62 {
      code.write_string("*/\n")
    } else {
      code.write_string("const a\{i} = \{i} // 行\n")
    }
  }
  let source = "# 标题\n\n<!-- toc -->\n\n第一段，`code`。\n\n```ts\n\{code}```\n\n- 一\n- 二\n"
  let markdown = @markdown.Markdown::new(source)
  // 标题、注释、段落、代码块（60 + 60 + 30 行三项）、列表
  assert_eq(markdown.item_count(), 7)
  let whole = @ui.Window::new(app)
  let style = @markdown.MarkdownStyle::default()
  whole.draw(
    @ui.div().id("doc").w(400.0).child(markdown.render(style)).into_any(),
    400.0,
    4000.0,
    1.0,
  )
  let items = @ui.Window::new(app)
  let column = @ui.div()
    .w(400.0)
    .flex_col()
    .text_color(style.text)
    .text_size(style.font_size)
    .line_height(style.line_height)
  for i in 0..<markdown.item_count() {
    column.child(markdown.render_item(i, style)) |> ignore
  }
  // 越界是空元素
  column.child(markdown.render_item(99, style)) |> ignore
  items.draw(@ui.div().id("doc").child(column).into_any(), 400.0, 4000.0, 1.0)
  let describe = (window : @ui.Window) => {
    window.scene().sprites().map(s => (s.bounds, s.color))
  }
  assert_eq(describe(items), describe(whole))
  // 代码块的外框：整块一个，切开后三段首尾相连、总高度相同
  let frames = items
    .scene()
    .quads()
    .filter(q => q.bounds.width == 400.0)
    .map(q => q.bounds)
  let whole_frame = whole
    .scene()
    .quads()
    .filter(q => q.bounds.width == 400.0)
    .map(q => q.bounds)[0]
  assert_eq(frames.length(), 3)
  assert_eq(frames[0].y, whole_frame.y)
  assert_eq(frames[0].y + frames[0].height, frames[1].y)
  assert_eq(frames[1].y + frames[1].height, frames[2].y)
  assert_eq(frames[2].y + frames[2].height, whole_frame.y + whole_frame.height)
  // 块注释里的字是注释色，不是 `const` 的关键字色
  let comment = @highlight.Theme::light().style(Comment).unwrap().color.unwrap()
  assert_true(
    items.scene().sprites().filter(s => s.color == comment).length() > 30,
  )
  markdown.append("\n\n最后一段")
  assert_eq(markdown.item_count(), 8)
}

///|
test "图片：缩到容器宽度、保持宽高比，窄的图片不放大；一行的几张图片排在一起" {
  let app = fonts()
  let window = @ui.Window::new(app)
  let sources = {
    "wide.png": png_source("wide", 800, 400),
    "small.png": png_source("small", 40, 20),
  }
  let markdown = @markdown.Markdown::new(
    "前面的文字\n![大图](wide.png)\n后面的文字\n\n![a](small.png) ![b](small.png)\n",
  )
  let resolve = (dest : String) => sources.get(dest)
  draw(window, markdown, 300.0, resolve_image=resolve)
  app.wait_background()
  draw(window, markdown, 300.0, resolve_image=resolve)
  let images = window.scene().images().map(i => i.bounds)
  assert_eq(images.length(), 3)
  // 800x400 缩成 300x150，靠左
  assert_eq(images[0].x, 0.0)
  assert_eq(images[0].width, 300.0)
  assert_eq(images[0].height, 150.0)
  // 图片前后的文字各一段：图片在两段文字之间
  let lines = window.scene().sprites().map(s => s.bounds.y)
  assert_true(lines.iter().any(y => y < images[0].y))
  assert_true(lines.iter().any(y => y > images[0].y + images[0].height))
  // 两张小图原尺寸、同一行，间距 6
  assert_eq(images[1].width, 40.0)
  assert_eq(images[1].height, 20.0)
  assert_eq(images[2].y, images[1].y)
  assert_eq(images[2].x, images[1].x + 40.0 + 6.0)
}

///|
test "图片：认不出来、解码失败时显示成 alt 文字的链接，点击交给 on_link；图片本身点击也走 on_link" {
  let app = fonts()
  let window = @ui.Window::new(app)
  let broken : @ui.ImageSource = Data(key="broken", bytes=b"not an image")
  let good = png_source("good", 40, 20)
  let markdown = @markdown.Markdown::new(
    "![网络图](https://example.com/a.png)\n\n![坏图](broken.png)\n\n[![徽章](good.png)](https://example.com/page)\n",
  )
  let opened = []
  let resolve = (dest : String) => {
    match dest {
      "broken.png" => Some(broken)
      "good.png" => Some(good)
      _ => None
    }
  }
  let redraw = () => {
    draw(window, markdown, 400.0, resolve_image=resolve, on_link=(url, _, _) => {
      opened.push(url)
    })
  }
  redraw()
  app.wait_background()
  redraw()
  // 只有好图显示成图片
  let images = window.scene().images()
  assert_eq(images.length(), 1)
  let link = @markdown.MarkdownStyle::default().link
  // “网络图”“坏图”两段替代文字各自是链接颜色的文字，一个字一个精灵
  assert_eq(sprites_of(window, link).length(), 5)
  let rows = sprites_of(window, link).map(s => s.bounds)
  click(window, rows[0].x + 2.0, rows[0].y + 5.0)
  click(window, rows[3].x + 2.0, rows[3].y + 5.0)
  // 图片外面的链接：点图片打开链接的地址
  let image = images[0].bounds
  click(window, image.x + 5.0, image.y + 5.0)
  assert_eq(opened, [
    "https://example.com/a.png", "broken.png", "https://example.com/page",
  ])
}

///|
test "图片：本地文件按基准目录解析，直接显示" {
  let app = fonts()
  let window = @ui.Window::new(app)
  let dir = @host.absolute_path(
    @env.current_dir().unwrap(),
    "markdown_images_\{@env.now()}",
  )
  @fs.create_dir(dir)
  let image = @moonimage.Image::of(
    60,
    30,
    Rgba8,
    Bytes::make(60 * 30 * 4, b'\xFF'),
  ) catch {
    _ => abort("构造图片失败")
  }
  @fs.write_bytes_to_file(
    "\{dir}/pic one.png",
    @moonimage.encode(image, Png) catch {
      _ => abort("编码失败")
    },
  ) catch {
    _ => abort("写不了测试图片")
  }
  // 绝对路径、相对基准目录（含 `..` 和 `%20` 转义）
  let url_dir = dir
    .replace_all(old="%", new="%25")
    .replace_all(old=" ", new="%20")
    .replace_all(old="#", new="%23")
  let markdown = @markdown.Markdown::new(
    "![a](\{url_dir}/pic%20one.png)\n\n![b](sub/../pic%20one.png)\n\n![c](missing/none.png)\n",
  )
  draw(window, markdown, 300.0, base_dir=dir)
  app.wait_background()
  draw(window, markdown, 300.0, base_dir=dir)
  let images = window
    .scene()
    .images()
    .map(i => (i.bounds.width, i.bounds.height))
  // 第三张不存在：解码失败，显示 alt 文字
  assert_eq(images, [(60.0, 30.0), (60.0, 30.0)])
  @fs.remove_file("\{dir}/pic one.png")
  @fs.remove_dir(dir)
}

///|
test "HTML 块里只有 <img> 时显示成图片，有别的文字时照原文显示" {
  let app = fonts()
  let window = @ui.Window::new(app)
  let logo = png_source("logo", 100, 50)
  let resolve = (dest : String) => {
    if dest == "logo.png" {
      Some(logo)
    } else {
      None
    }
  }
  let markdown = @markdown.Markdown::new(
    "<p align=\"center\">\n  <img src=\"logo.png\" alt=\"徽标\">\n</p>\n\n<div>说明 <img src=\"logo.png\"></div>\n",
  )
  draw(window, markdown, 300.0, resolve_image=resolve)
  app.wait_background()
  draw(window, markdown, 300.0, resolve_image=resolve)
  assert_eq(window.scene().images().length(), 1)
  // 第二块有标签以外的文字：原文显示，`<div>` 的字也画出来了
  assert_true(window.scene().sprites().length() > 10)
}

///|
test "行内代码是文件名时可以点开：链接样式、悬停变色，其余的行内代码和普通链接不受影响" {
  let app = fonts()
  let window = @ui.Window::new(app)
  let markdown = @markdown.Markdown::new(
    "看 `src/main.mbt` 和 `println`，还有 [文档](docs/a.md)。",
  )
  let files = []
  let links = []
  let redraw = () => {
    draw(
      window,
      markdown,
      400.0,
      on_link=(url, _, _) => links.push(url),
      is_file_ref=text => text.contains("."),
      on_file_ref=(text, _, _) => files.push(text),
    )
  }
  redraw()
  let style = @markdown.MarkdownStyle::default()
  // 链接颜色的文字：`src/main.mbt`（12 个字）和“文档”（2 个字）
  let linked = sprites_of(window, style.link)
  assert_eq(linked.length(), 14)
  let file = linked[0].bounds
  // 悬停：文件名换悬停色，手形光标，普通链接和别的行内代码不变
  hover(window, file.x + 2.0, file.y + 5.0)
  assert_true(window.cursor_style() is Pointer)
  redraw()
  assert_eq(sprites_of(window, style.link).length(), 2)
  assert_eq(
    window
    .scene()
    .sprites()
    .filter(s => {
      s.color != style.text && s.color != style.link && s.color != style.code
    })
    .length(),
    12,
  )
  click(window, file.x + 2.0, file.y + 5.0)
  assert_eq(files, ["src/main.mbt"])
  // `println` 不是文件名：不可点
  let plain = window.scene().sprites().filter(s => s.color == style.code)
  assert_true(plain.length() >= 7)
  hover(window, plain[0].bounds.x + 2.0, plain[0].bounds.y + 5.0)
  assert_false(window.cursor_style() is Pointer)
  click(window, plain[0].bounds.x + 2.0, plain[0].bounds.y + 5.0)
  assert_eq(files, ["src/main.mbt"])
  // 普通链接照旧走 on_link
  let doc = linked[12].bounds
  click(window, doc.x + 2.0, doc.y + 5.0)
  assert_eq(links, ["docs/a.md"])
}

///|
test "行内代码：没给 on_file_ref 时不可点；链接文字里的行内代码不单独可点" {
  let app = fonts()
  let window = @ui.Window::new(app)
  let markdown = @markdown.Markdown::new("`a.md` [`b.md`](x)")
  let files = []
  draw(window, markdown, 400.0, is_file_ref=_ => true)
  let style = @markdown.MarkdownStyle::default()
  // 只有链接里的 `b.md` 是链接颜色
  assert_eq(sprites_of(window, style.link).length(), 4)
  draw(window, markdown, 400.0, is_file_ref=_ => true, on_file_ref=(text, _, _) => {
    files.push(text)
  })
  // `a.md` 也变成链接颜色，`b.md` 还是一个链接（4 个字），一共 8 个字
  assert_eq(sprites_of(window, style.link).length(), 8)
}
