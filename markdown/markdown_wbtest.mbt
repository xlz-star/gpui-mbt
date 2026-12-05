///|
let sample : String =
  #|# 标题
  #|
  #|第一段，**粗体**、*斜体*和 `code`，[链接](https://example.com)。
  #|第二行
  #|
  #|- 一
  #|- 二
  #|  - 嵌套
  #|- [x] 做完了
  #|
  #|1. a
  #|2. b
  #|
  #|```moonbit
  #|fn main {
  #|  println(1)
  #|}
  #|```
  #|
  #|| a | b |
  #||:--|--:|
  #|| 1 | 2 |
  #|
  #|> 引用
  #|续行
  #|
  #|设置标题
  #|---
  #|
  #|最后一段没有换行

///|
fn html(blocks : Array[@moonmd.Block]) -> String {
  @moonmd.Document::of_blocks(blocks, flavor=chat_flavor).html()
}

///|
fn feed(text : String, size : Int32) -> Markdown {
  let markdown = Markdown::new("")
  let mut i = 0
  while i < text.length() {
    let j = (i + size).min(text.length())
    markdown.append(text.clamped_view(start=i, end=j).to_owned())
    i = j
  }
  markdown
}

///|
test "流式：任意切块追加，结果和整篇解析相同；前面的块都已定型" {
  let whole = @moonmd.parse(sample, flavor=chat_flavor)
  for size in [1, 2, 3, 5, 8, 13, 64, 10000] {
    let markdown = feed(sample, size)
    assert_eq(html(markdown.blocks()), whole.html())
    // 最后一行没写完：它和它前面的一块（完整的行里的最后一块）还没定型
    assert_eq(markdown.settled.length(), whole.blocks().length() - 2)
    assert_false(markdown.whole)
  }
}

///|
test "没写完的一行不据此定型：`#`、`***` 写完后可能是上一段的续行" {
  let text = "段落\n#5 不是标题\n***强调***\n\n下一段\n"
  let whole = @moonmd.parse(text, flavor=chat_flavor).html()
  assert_true(whole.contains("#5 不是标题"))
  for size in [1, 2, 3] {
    assert_eq(html(feed(text, size).blocks()), whole)
  }
}

///|
test "链接引用定义出现后整篇重新解析，前面的引用照样成为链接" {
  let text = "看 [文档][d]\n\n下一段\n\n[d]: https://example.com\n"
  let whole = @moonmd.parse(text, flavor=chat_flavor).html()
  assert_true(whole.contains("<a href=\"https://example.com\">文档</a>"))
  for size in [1, 3, 7] {
    let markdown = feed(text, size)
    assert_eq(html(markdown.blocks()), whole)
    assert_true(markdown.whole)
  }
}

///|
test "行首定位：\\n、\\r\\n、\\r 都算换行" {
  assert_eq(line_start("a\nb\r\nc\rd", 1), 0)
  assert_eq(line_start("a\nb\r\nc\rd", 2), 2)
  assert_eq(line_start("a\nb\r\nc\rd", 3), 5)
  assert_eq(line_start("a\nb\r\nc\rd", 4), 7)
}
