///|
test "本地图片路径：绝对路径、file://、相对基准目录；别的协议和没有基准目录的相对路径不认" {
  let base = Some("/base/doc")
  assert_eq(local_image_path("/a/b.png", None), Some("/a/b.png"))
  assert_eq(local_image_path("/a/../b.png", None), Some("/b.png"))
  assert_eq(local_image_path("a/b.png", base), Some("/base/doc/a/b.png"))
  assert_eq(local_image_path("./a.png", base), Some("/base/doc/a.png"))
  assert_eq(local_image_path("../x/y.png", base), Some("/base/x/y.png"))
  assert_eq(local_image_path("a/b.png", None), None)
  assert_eq(local_image_path("", base), None)
  assert_eq(local_image_path("https://e.com/a.png", base), None)
  assert_eq(local_image_path("data:image/png;base64,AAAA", base), None)
  assert_eq(local_image_path("//cdn.example.com/a.png", base), None)
  if @host.WINDOWS {
    assert_eq(
      local_image_path("file:///D:/a%20b.png", base),
      Some("D:/a b.png"),
    )
    assert_eq(
      local_image_path("C:\\图片\\a.png", base),
      Some("C:/图片/a.png"),
    )
    assert_eq(
      local_image_path("../../x.png", Some("C:\\docs")),
      Some("C:/x.png"),
    )
    assert_eq(local_image_path("file://remote/share/img.png", base), None)
    assert_eq(local_image_path("\\\\remote\\share\\img.png", base), None)
  }
  assert_eq(
    local_image_path("file:///tmp/a%20b.png", None),
    Some("/tmp/a b.png"),
  )
  assert_eq(
    local_image_path("FILE://localhost/tmp/a.png", None),
    Some("/tmp/a.png"),
  )
  // 查询和片段去掉；`%XX` 是 UTF-8，不完整的转义原样保留
  assert_eq(
    local_image_path("pic.png?raw=1#x", base),
    Some("/base/doc/pic.png"),
  )
  assert_eq(
    local_image_path("%E4%B8%AD%E6%96%87.png", base),
    Some("/base/doc/中文.png"),
  )
  assert_eq(local_image_path("100%.png", base), Some("/base/doc/100%.png"))
  assert_eq(local_image_path("%E4%B8.png", base), Some("/base/doc/%E4%B8.png"))
  // 路径里的冒号不是协议头
  assert_eq(
    local_image_path("dir/a:b.png", base),
    Some("/base/doc/dir/a:b.png"),
  )
}

///|
test "HTML 块里的 <img>：只有标签和注释时取出，有别的文字时不取" {
  assert_eq(
    html_images(
      "<p align=\"center\">\n  <img src=\"a.png\" alt=\"x\" width=100>\n</p>\n",
    ),
    Some([("a.png", "x")]),
  )
  assert_eq(html_images("<img src='b.png'/>"), Some([("b.png", "")]))
  assert_eq(html_images("<IMG SRC=c.png>"), Some([("c.png", "")]))
  assert_eq(
    html_images(
      "<!-- 徽标 --><a href=\"x\"><img alt=\"a > b\" src=\"d.png\"></a>",
    ),
    Some([("d.png", "a > b")]),
  )
  // `data-src` 不是 `src`
  assert_eq(html_images("<img data-src=\"x\" src=\"y\">"), Some([("y", "")]))
  assert_eq(
    html_images("<img src=\"1.png\"> <img src=\"2.png\">"),
    Some([("1.png", ""), ("2.png", "")]),
  )
  assert_eq(html_images("<div>说明 <img src=\"a\"></div>"), None)
  assert_eq(html_images("<div></div>"), None)
  assert_eq(html_images("<img src=\"a"), None)
}

///|
test "只有注释的 HTML 块不显示" {
  assert_true(is_comment_only("<!-- toc -->\n"))
  assert_true(is_comment_only("<!-- a -->\n<!-- b -->\n"))
  assert_false(is_comment_only("<!-- a --> 文字"))
  assert_false(is_comment_only("<!-- 没关"))
  assert_false(is_comment_only("<div></div>"))
}

///|
test "代码块缓存：代码没变沿用同一份，变了重算；追加后面的内容不动已定型的代码块" {
  let style = MarkdownStyle::default()
  let markdown = Markdown::new("```moonbit\nfn a() {}\n```\n\n后面")
  markdown.render(style) |> ignore
  let first = markdown.codes.get("b0").unwrap()
  assert_true(first.highlighter is Some(_))
  assert_eq(first.label, "moonbit")
  markdown.append("一段\n\n再来一段")
  markdown.render(style) |> ignore
  assert_true(physical_equal(markdown.codes.get("b0").unwrap(), first))
  // 按块渲染用同一份缓存
  markdown.render_item(1, style) |> ignore
  assert_true(physical_equal(markdown.codes.get("b0").unwrap(), first))
  // 流式：代码块还没写完时，每次追加代码都变，缓存跟着换
  let streaming = Markdown::new("")
  streaming.append("```ts\nconst a")
  streaming.render(style) |> ignore
  let before = streaming.codes.get("b0").unwrap()
  assert_eq(before.source, "const a")
  streaming.append(" = 1\n")
  streaming.render(style) |> ignore
  let after = streaming.codes.get("b0").unwrap()
  assert_false(physical_equal(before, after))
  assert_eq(after.source, "const a = 1")
  // 不认识的语言没有高亮结果，制表符展开成 4 个空格
  let plain = Markdown::new("```nosuch\n\tx\n```\n")
  plain.render(style) |> ignore
  let entry = plain.codes.get("b0").unwrap()
  assert_true(entry.highlighter is None)
  assert_eq(entry.source, "    x")
}
