///|
test "通知正文：取第一行有字的文字，去掉 Markdown 标记；问题取最后一行，跳过代码块" {
  assert_eq(excerpt_line("\n## 改好了\n\n- 细节"), "改好了")
  assert_eq(excerpt_line("> 引用的话\n正文"), "引用的话")
  assert_eq(
    excerpt_line(
      "改了两处。\n要不要我顺便补测试？\n```\nlet x = 1\n```\n",
      last=true,
    ),
    "要不要我顺便补测试？",
  )
  assert_eq(excerpt_line("```\n只有代码\n```"), "")
  let long = "长".repeat(100)
  assert_eq(excerpt_line(long), "长".repeat(80) + "…")
  // 行内标记：代码、粗体去掉，链接只留文字；单个下划线（标识符里的）保留
  assert_eq(
    excerpt_line(
      "改了 `src/app.py` 里的**计数**，见 [文档](https://x.y)。",
    ),
    "改了 src/app.py 里的计数，见 文档。",
  )
  assert_eq(
    excerpt_line("`retry_count` 和 [没闭合"),
    "retry_count 和 [没闭合",
  )
}
