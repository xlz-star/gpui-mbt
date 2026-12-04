///|
test "只改折行宽度时复用塑形结果，只新增排版条目" {
  let text = TextSystem::new()
  assert_true(text.load_system_fonts() > 0)
  let style = TextStyle::new()
  let content = "排版缓存 layout cache 测试"
  let narrow = text.layout(content, style, wrap_width=60.0)
  let wide = text.layout(content, style, wrap_width=500.0)
  assert_true(narrow.line_count() > 1)
  assert_eq(wide.line_count(), 1)
  assert_eq(text.shapes.current.length(), 1)
  assert_eq(text.layouts.current.length(), 2)
}
