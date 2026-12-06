///|
test "路径识别：文件名、扩展名（大小写不敏感）、点开头的文件" {
  assert_eq(@highlight.language_for_path("src/main.mbt"), Some("moonbit"))
  assert_eq(@highlight.language_for_path("/a/b/App.TSX"), Some("tsx"))
  assert_eq(@highlight.language_for_path("a.test.ts"), Some("typescript"))
  assert_eq(@highlight.language_for_path("Dockerfile"), Some("dockerfile"))
  assert_eq(
    @highlight.language_for_path("x/Dockerfile.dev"),
    Some("dockerfile"),
  )
  assert_eq(@highlight.language_for_path("Makefile"), Some("shell"))
  assert_eq(@highlight.language_for_path("CMakeLists.txt"), Some("cmake"))
  assert_eq(@highlight.language_for_path("moon.pkg"), Some("moonbit"))
  assert_eq(@highlight.language_for_path(".zshrc"), Some("shell"))
  assert_eq(@highlight.language_for_path("a/b.d/readme.md"), Some("markdown"))
  // 点开头的文件没有扩展名；`.gitignore` 不是 `gitignore` 语言
  assert_eq(@highlight.language_for_path(".gitignore"), None)
  // 目录名里的点不是扩展名
  assert_eq(@highlight.language_for_path("a.rs/LICENSE"), None)
  assert_eq(@highlight.language_for_path("notes.txt"), None)
  assert_eq(@highlight.language_for_path("trailing."), None)
  assert_eq(@highlight.language_for_path(""), None)
  assert_eq(@highlight.language_for_path("dir/"), None)
}

///|
test "围栏识别：别名、写法变体、不着色的名字" {
  let f = @highlight.language_for_fence
  assert_eq(f("ts"), Some("typescript"))
  assert_eq(f("TypeScript"), Some("typescript"))
  assert_eq(f("js"), Some("javascript"))
  assert_eq(f("sh"), Some("shell"))
  assert_eq(f("bash"), Some("shell"))
  assert_eq(f("zsh"), Some("shell"))
  assert_eq(f("console"), Some("shell"))
  assert_eq(f("rs"), Some("rust"))
  assert_eq(f("py"), Some("python"))
  assert_eq(f("mbt"), Some("moonbit"))
  assert_eq(f("yml"), Some("yaml"))
  assert_eq(f("jsonc"), Some("json"))
  assert_eq(f("patch"), Some("diff"))
  assert_eq(f("c++"), Some("cpp"))
  assert_eq(f("c#"), Some("csharp"))
  // 信息串里语言名之后的内容、前缀和花括号写法
  assert_eq(f("ts title=\"a.ts\""), Some("typescript"))
  assert_eq(f("  rust,no_run"), Some("rust"))
  assert_eq(f("ts{1,3}"), Some("typescript"))
  assert_eq(f("language-python"), Some("python"))
  assert_eq(f("{.python .numberLines}"), Some("python"))
  assert_eq(f("json:package.json"), Some("json"))
  // 不着色
  assert_eq(f(""), None)
  assert_eq(f("   "), None)
  assert_eq(f("text"), None)
  assert_eq(f("plaintext"), None)
  assert_eq(f("log"), None)
  assert_eq(f("mermaid"), None)
  assert_eq(f("no-such-language"), None)
}

///|
test "样式名归并：多个样式名取最要紧的，不认识的忽略" {
  let from = @highlight.Token::from_style
  assert_eq(from("keyword"), Some(Keyword))
  assert_eq(from("variable-3"), Some(Type))
  assert_eq(from("tag bracket"), Some(Punctuation))
  assert_eq(from("tag error"), Some(Error))
  // JSON 的键
  assert_eq(from("string property"), Some(Property))
  assert_eq(from("property string"), Some(Property))
  assert_eq(from("header header-2"), Some(Heading))
  assert_eq(from("builtin compilation"), Some(Builtin))
  assert_eq(from("def strong"), Some(Definition))
  assert_eq(from("apl-null"), None)
  assert_eq(from("function apl-null"), None)
  assert_eq(from(""), None)
}

///|
/// 第 `line` 行里各区间对应的文字。
fn texts(
  highlighter : @highlight.Highlighter,
  line : Int32,
) -> Array[(String, @highlight.Token)] {
  let text = highlighter.line_text(line)
  highlighter
  .tokens(line)
  .map(span => {
    (text.clamped_view(start=span.start, end=span.end).to_owned(), span.token)
  })
}

///|
test "偏移是 UTF-16 单位：中文、emoji 之后的区间位置不错" {
  let source = "let 变量😀 = 1 // 注释😀尾\nlet s = \"你好😀\" + 2\n"
  let highlighter = @highlight.Highlighter::new("moonbit", source).unwrap()
  let line0 = texts(highlighter, 0)
  assert_true(line0.contains(("1", Number)))
  assert_true(line0.contains(("// 注释😀尾", Comment)))
  let line1 = texts(highlighter, 1)
  assert_true(line1.contains(("\"你好😀\"", String)))
  assert_true(line1.contains(("2", Number)))
  // 绝对偏移 = 行起点 + 行内偏移，截出来还是同一段文字
  let (start, end) = highlighter.line_range(1)
  assert_eq(
    source.clamped_view(start~, end~).to_owned(),
    "let s = \"你好😀\" + 2",
  )
  for span in highlighter.tokens(1) {
    if span.token == Number {
      assert_eq(
        source
        .clamped_view(start=start + span.start, end=start + span.end)
        .to_owned(),
        "2",
      )
    }
  }
}

///|
test "不认识的语言返回 None" {
  assert_true(@highlight.Highlighter::new("no-such-language", "x") is None)
  assert_true(@highlight.tokenize("no-such-language", "x") is None)
  assert_true(@highlight.tokenize("moonbit", "fn main {}\n") is Some(_))
}

///|
test "分行：\\n、\\r\\n、\\r，行数和模式一致，越界返回空" {
  for
    source in [
      "", "a", "a\n", "a\nb", "a\r\nb\r\n", "a\rb\r", "a\n\n\nb", "\r\n\r\n", "a\r\r\nb",
    ] {
    let highlighter = @highlight.Highlighter::new("moonbit", source).unwrap()
    let lines = @highlight.tokenize("moonbit", source).unwrap()
    assert_eq(highlighter.line_count(), lines.length(), msg=source.escape())
    for i in 0..<highlighter.line_count() {
      assert_eq(highlighter.tokens(i), lines[i])
    }
  }
  let highlighter = @highlight.Highlighter::new("moonbit", "a\r\nb").unwrap()
  assert_eq(highlighter.line_text(0).to_owned(), "a")
  assert_eq(highlighter.line_text(1).to_owned(), "b")
  assert_eq(highlighter.line_range(-1), (0, 0))
  assert_eq(highlighter.line_range(2), (0, 0))
  assert_eq(highlighter.tokens(2), [])
  assert_eq(highlighter.tokens(-1), [])
}

///|
test "按需计算：先要靠后的行、再要前面的行，结果都和整篇一致（跨过块注释）" {
  // 100 行之后开始一个块注释，到 400 行才结束：前缀只算到注释中间时，
  // 这些行也得是注释
  let builder = StringBuilder()
  for i in 0..<100 {
    builder.write_string("let a\{i} = \{i}\n")
  }
  builder.write_string("/* 注释开始\n")
  for i in 0..<300 {
    builder.write_string("let b\{i} = 1 // 在注释里\n")
  }
  builder.write_string("*/\n")
  for i in 0..<400 {
    builder.write_string("let c\{i} = \"s\"\n")
  }
  let source = builder.to_string()
  let whole = @highlight.tokenize("javascript", source).unwrap()
  // 访问顺序故意不单调
  for order in [[250, 0, 130, 399, 400, 700], [0, 1, 2, 129, 130, 260, 1000]] {
    let highlighter = @highlight.Highlighter::new("javascript", source).unwrap()
    assert_eq(highlighter.line_count(), whole.length())
    for line in order {
      guard line < whole.length() else { continue }
      assert_eq(highlighter.tokens(line), whole[line], msg="第 \{line} 行")
    }
    for line in 0..<whole.length() {
      assert_eq(highlighter.tokens(line), whole[line], msg="第 \{line} 行")
    }
  }
  // 注释中间的行：整行是注释
  let inside = whole[200]
  assert_eq(inside.length(), 1)
  assert_eq(inside[0].token, Comment)
}
