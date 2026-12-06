// 标签内部的白盒测试，移植自 gpui-kit `label.rs` 的单元测试：高亮区间（不分大小写、
// 重叠的也算、`Prefix` 只看开头、主文字和副文字两段），区间用 UTF-16 偏移。

///|
test "高亮区间：没有搜索词、没有副文字时一个区间也没有" {
  let label = Label::new("Hello World")
  assert_eq(label.highlight_ranges("Hello World"), [])
  assert_eq(
    Label::new("Hello World").highlights("xyz").highlight_ranges("Hello World"),
    [],
  )
  assert_eq(
    Label::new("Hello World").highlights("").highlight_ranges("Hello World"),
    [],
  )
}

///|
test "高亮区间：有副文字时先是主文字、副文字两段（副文字带前面的空格）" {
  let label = Label::new("Hello").secondary("World")
  assert_eq(label.full_text(), "Hello World")
  assert_eq(label.highlight_ranges("Hello World"), [(0, 5), (5, 11)])
}

///|
test "高亮区间：不分大小写，找出所有出现的地方" {
  assert_eq(
    Label::new("Hello World")
    .highlights("WORLD")
    .highlight_ranges("Hello World"),
    [(6, 11)],
  )
  assert_eq(
    Label::new("Hello Hello Hello")
    .highlights("Hello")
    .highlight_ranges("Hello Hello Hello"),
    [(0, 5), (6, 11), (12, 17)],
  )
}

///|
test "高亮区间：搜索词和副文字叠在一起：匹配在主文字、副文字里，或者跨过两段" {
  let text = "Hello World"
  assert_eq(
    Label::new("Hello")
    .secondary("World")
    .highlights("llo")
    .highlight_ranges(text),
    [(0, 5), (5, 11), (2, 5)],
  )
  assert_eq(
    Label::new("Hello")
    .secondary("World")
    .highlights("World")
    .highlight_ranges(text),
    [(0, 5), (5, 11), (6, 11)],
  )
  assert_eq(
    Label::new("Hello")
    .secondary("World")
    .highlights("o W")
    .highlight_ranges(text),
    [(0, 5), (5, 11), (4, 7)],
  )
}

///|
test "高亮区间：互相重叠的匹配都算，中文按 UTF-16 偏移" {
  assert_eq(Label::new("aaaa").highlights("aa").highlight_ranges("aaaa"), [
    (0, 2),
    (1, 3),
    (2, 4),
  ])
  let text = "你好世界，Hello World"
  assert_eq(Label::new(text).highlights("世界").highlight_ranges(text), [
    (2, 4),
  ])
}

///|
test "高亮区间：主文字和副文字组合起来的 Unicode，区间是 UTF-16 偏移" {
  let label = Label::new("é🙂").secondary("世界").highlights("🙂 世")
  let text = label.full_text()
  assert_eq(text, "é🙂 世界")
  // 主文字 é🙂 占 3 个单元，副文字 “ 世界” 占 3 个，匹配 “🙂 世” 从 1 到 5
  assert_eq(label.highlight_ranges(text), [(0, 3), (3, 6), (1, 5)])
  let label = label.highlights_match(Prefix("É"))
  assert_eq(label.highlight_ranges(text), [(0, 3), (3, 6), (0, 1)])
}

///|
test "高亮区间：Prefix 只匹配整段文字的开头，不分大小写" {
  assert_eq(
    Label::new("aaaa").highlights_match(Prefix("aa")).highlight_ranges("aaaa"),
    [(0, 2)],
  )
  assert_eq(
    Label::new("Hello Hello")
    .highlights_match(Full("Hello"))
    .highlight_ranges("Hello Hello")
    .length(),
    2,
  )
  assert_eq(
    Label::new("Hello Hello")
    .highlights_match(Prefix("Hello"))
    .highlight_ranges("Hello Hello"),
    [(0, 5)],
  )
  assert_eq(
    Label::new("Hello hello HELLO")
    .highlights_match(Prefix("hello"))
    .highlight_ranges("Hello hello HELLO"),
    [(0, 5)],
  )
  // 不在开头、没有、空串都没有区间
  assert_eq(
    Label::new("Hello World")
    .highlights_match(Prefix("xyz"))
    .highlight_ranges("Hello World"),
    [],
  )
  assert_eq(
    Label::new("Hello World")
    .highlights_match(Prefix(""))
    .highlight_ranges("Hello World"),
    [],
  )
  assert_eq(
    Label::new("xyz Hello abc Hello")
    .highlights_match(Prefix("Hello"))
    .highlight_ranges("xyz Hello abc Hello"),
    [],
  )
  // 有副文字：主文字、副文字两段，再加开头的匹配
  assert_eq(
    Label::new("Hello")
    .secondary("Hello World")
    .highlights_match(Prefix("Hello"))
    .highlight_ranges("Hello Hello World"),
    [(0, 5), (5, 17), (0, 5)],
  )
  assert_eq(
    Label::new("abc")
    .secondary("def abc def")
    .highlights_match(Prefix("abc"))
    .highlight_ranges("abc def abc def"),
    [(0, 3), (3, 15), (0, 3)],
  )
  assert_eq(
    Label::new("你好世界你好")
    .highlights_match(Prefix("你好"))
    .highlight_ranges("你好世界你好"),
    [(0, 2)],
  )
  assert_eq(
    Label::new("abababab")
    .highlights_match(Prefix("abab"))
    .highlight_ranges("abababab"),
    [(0, 4)],
  )
}

///|
test "匹配方式：is_prefix 和 as_str" {
  assert_true(HighlightsMatch::Prefix("test").is_prefix())
  assert_false(HighlightsMatch::Full("test").is_prefix())
  assert_eq(HighlightsMatch::Prefix("test").as_str(), "test")
  assert_eq(HighlightsMatch::Full("test").as_str(), "test")
}

///|
test "着色：遮盖了的标签没有着色区间，副文字、匹配的着色按先后叠起来" {
  let masked = Label::new("é🙂")
    .secondary("世界")
    .highlights("🙂 世")
    .masked(true)
  assert_true(masked.measure_highlights(masked.full_text()) is None)
  // 没有副文字也没有搜索词：不用着色
  assert_true(Label::new("Hello").measure_highlights("Hello") is None)
  let colors = Theme::global().colors
  // 副文字 muted，搜索词盖在上面成蓝色；主文字什么也不设，不进结果
  let label = Label::new("Hello").secondary("World").highlights("o W")
  guard label.measure_highlights("Hello World") is Some(segments) else {
    fail("应该有着色区间")
  }
  assert_eq(segments, [
    (4, 7, @ui.HighlightStyle::new(color=colors.blue)),
    (7, 11, @ui.HighlightStyle::new(color=colors.muted_foreground)),
  ])
}

///|
test "合并着色区间：互相重叠的按先后叠样式，输出排好序、互不重叠，紧挨着样式一样的并成一段，什么也没设的不要" {
  let red = @scene.rgb(0xFF0000U)
  let green = @scene.rgb(0x00FF00U)
  let combined = combine_highlights([
    (0, 6, @ui.HighlightStyle::new(color=red)),
    (4, 8, @ui.HighlightStyle::new(color=green)),
    (10, 12, @ui.HighlightStyle::new()),
    (3, 3, @ui.HighlightStyle::new(color=green)),
  ])
  assert_eq(combined, [
    (0, 4, @ui.HighlightStyle::new(color=red)),
    (4, 8, @ui.HighlightStyle::new(color=green)),
  ])
}
