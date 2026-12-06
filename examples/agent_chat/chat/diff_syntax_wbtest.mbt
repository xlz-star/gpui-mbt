///|
test "diff 语法高亮：新的一侧接着上下文行算，跨行字符串里新增的行仍是字符串；删除的行按旧的一侧算" {
  let fixture = [
    "diff --git a/m.py b/m.py", "--- a/m.py", "+++ b/m.py", "@@ -1,4 +1,5 @@", " def f():",
    "     \"\"\"说明", "+    新加的一行", "     \"\"\"", "-    return 1",
    "+    return 2",
  ]
  let file = parse_diff(fixture[:])[0]
  let index = (prefix : String, kind : LineKind) => {
    let mut found = -1
    for i, line in file.lines {
      if line.kind == kind && line.text.has_prefix(prefix) {
        found = i
      }
    }
    found
  }
  let added = file.syntax_tokens(index("    新加", Added))
  assert_true(added.iter().any(span => span.token is String))
  let removed = file.syntax_tokens(index("    return 1", Removed))
  assert_true(removed.iter().any(span => span.token is Keyword))
  assert_true(removed.iter().any(span => span.token is Number))
  // 不认识的语言没有高亮
  let plain = parse_diff(
      ["diff --git a/x.zzz b/x.zzz", "@@ -1 +1 @@", "-a", "+b"][:],
    )[0]
  assert_eq(plain.syntax_tokens(2).length(), 0)
}

///|
test "diff 语法高亮：改动从文档字符串中间开始时，有全文就按全文算，结尾的引号不会被当成开头" {
  let old = "def f():\n    \"\"\"说明。\n\n    更多。\n    \"\"\"\n    count = 42\n\nif x:\n    pass\n"
  let new = "def f():\n    \"\"\"说明。\n\n    更多。\n    \"\"\"\n    count = 7\n\nif x:\n    pass\n"
  let fixture = [
    "diff --git a/m.py b/m.py", "--- a/m.py", "+++ b/m.py", "@@ -3,6 +3,6 @@", "",
    "     更多。", "     \"\"\"", "-    count = 42", "+    count = 7", "", " if x:",
  ]
  let file = parse_diff(fixture[:])[0]
  let last = file.lines.length() - 1
  assert_eq(file.lines[last].text, "if x:")
  // 只看 diff 里的行：`"""` 被当成字符串开头，`if` 也成了字符串
  assert_true(file.syntax_tokens(last).iter().any(span => span.token is String))
  file.sources = Loaded(Some(old), Some(new))
  file.syntax = None
  assert_true(
    file.syntax_tokens(last).iter().any(span => span.token is Keyword),
  )
  let removed = file.syntax_tokens(last - 3)
  assert_true(file.lines[last - 3].kind is Removed)
  assert_true(removed.iter().any(span => span.token is Number))
}

///|
test "取全文的输出：按标记拆开，取不到的是 None，制表符展开，空文件是空串" {
  let out = parse_sources(
    ["\u{1}", "a\tb", "c", "", "\u{2}", "\u{1}", "", "\u{1}", "x"][:],
  )
  assert_eq(out, [Some("a   b\nc\n"), None, Some(""), Some("x")])
}
