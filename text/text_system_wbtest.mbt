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

///|
fn loaded_system_text() -> TextSystem raise {
  let text = TextSystem::new()
  assert_true(text.load_system_fonts() > 0)
  text
}

///|
test "加载系统字体：UI 字体、等宽字体和中文字体都在" {
  let text = TextSystem::new()
  let loaded = text.load_system_fonts()
  match current_os {
    // SF、SF Mono 和苹方（或备用中文字体）
    Apple => assert_eq(loaded, 3)
    // Segoe UI、Consolas、微软雅黑，各自的粗体，再加符号字体
    Win32 => assert_true(loaded >= 3)
    // 装了哪些字体取决于系统，至少有 fontconfig 的默认无衬线字体
    Linux => assert_true(loaded > 0)
  }
}

///|
test "小字号按 opsz 和 trak 排版：宽度与 CoreText 一致" {
  guard current_os is Apple else { return }
  let text = loaded_system_text()
  let sentence = "The quick brown fox jumps over the lazy dog"
  // CoreText（CTLineGetTypographicBounds）对同一句话、同一字体的实测宽度
  for
    case in [
      (12.0F, 252.36F),
      (13.0F, 270.12F),
      (17.0F, 338.95F),
      (28.0F, 530.46F),
    ] {
    let (size, expected) = case
    let style = TextStyle::new(font_size=size, line_height=size * 1.2F)
    let width = text.layout(sentence, style).width()
    assert_true(
      (width - expected).abs() < 0.5F,
      msg="\{size}px: \{width} vs \{expected}",
    )
  }
}

///|
test "macOS：希伯来文字体在第一次遇到希伯来文时才加载" {
  // SF 没有希伯来文；Segoe UI 和 Linux 常见的默认字体有，不必另加
  guard current_os is Apple else { return }
  let text = loaded_system_text()
  let before = text.font_count()
  text.layout("abc", TextStyle::new()) |> ignore
  assert_eq(text.font_count(), before)
  text.layout("שלום עולם", TextStyle::new()) |> ignore
  assert_true(text.font_count() > before)
}

///|
test "emoji 字体：“✓”“★”“⚠”有现成字形时不加载" {
  // Linux 上字形有没有取决于装了哪些字体
  guard !(current_os is Linux) else { return }
  let text = loaded_system_text()
  let base = text.font_count()
  text.layout("✓ 读代码\n★ 改代码 ⚠ 注意", TextStyle::new())
  |> ignore
  assert_eq(text.font_count(), base)
}

///|
test "彩色 emoji 字符：表情、旗帜和默认按 emoji 呈现的符号算，默认按文字呈现的符号不算" {
  assert_true(is_color_emoji(0x1F44D)) // 👍
  assert_true(is_color_emoji(0x1F1E8)) // 旗帜用的区域指示符
  assert_true(is_color_emoji(0x2705)) // ✅
  assert_true(is_color_emoji(0x2B50)) // ⭐
  assert_true(is_color_emoji(0xFE0F)) // 要求 emoji 呈现
  assert_false(is_color_emoji(0x2713)) // ✓
  assert_false(is_color_emoji(0x2605)) // ★
  assert_false(is_color_emoji(0x26A0)) // ⚠
  assert_false(is_color_emoji(0x2764)) // ❤ 没有 U+FE0F 时按文字呈现
  assert_false(is_color_emoji(0x4E2D))
}

///|
test "回退字体的查询单位：各种文字各查各的，中日韩文字按大段合并" {
  assert_true(fallback_block(0x05D0) != fallback_block(0x0627)) // 希伯来文、阿拉伯文
  assert_true(fallback_block(0x05D0) != fallback_block(0x0416)) // 希伯来文、西里尔文
  assert_eq(fallback_block(0x05D0), fallback_block(0x05EA))
  assert_eq(fallback_block(0x4E00), fallback_block(0x4FFF))
  // 中日韩文字的单位编号取负，不会和 128 码点一段的单位混在一起
  assert_true(fallback_block(0x4E2D) < 0)
  assert_true(fallback_block(0x05D0) > 0)
}

///|
test "回退字体：控制字符、零宽字符、变体选择符和私用区不找回退字体" {
  assert_false(needs_fallback_font(0x85))
  assert_false(needs_fallback_font(0x200D))
  assert_false(needs_fallback_font(0xFE0F))
  assert_false(needs_fallback_font(0xE000))
  assert_true(needs_fallback_font(0x05D0))
  assert_true(needs_fallback_font(0x4E2D))
  assert_true(needs_fallback_font(0x1F600))
}

///|
test "Windows 字体候选路径：按文件名的优先顺序，同名的先找系统目录" {
  let source = windows_source(["C:\\Windows\\Fonts", "C:\\Users\\a\\Fonts"], [
    "msyh.ttc", "simsun.ttc",
  ])
  guard source is Files(paths) else { abort("应该是候选文件") }
  assert_eq(paths, [
    "C:\\Windows\\Fonts\\msyh.ttc", "C:\\Users\\a\\Fonts\\msyh.ttc", "C:\\Windows\\Fonts\\simsun.ttc",
    "C:\\Users\\a\\Fonts\\simsun.ttc",
  ])
}
