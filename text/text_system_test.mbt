///|
fn system_text() -> @text.TextSystem {
  let text = @text.TextSystem::new()
  assert_true(text.load_system_fonts() > 0) catch {
    _ => abort("没有系统字体")
  }
  text
}

///|
test "加载系统字体：SF 和苹方（或备用中文字体）都在" {
  let text = @text.TextSystem::new()
  assert_eq(text.load_system_fonts(), 2)
}

///|
test "按宽度自动换行，行高决定总高度" {
  let text = system_text()
  let style = @text.TextStyle::new(font_size=14.0, line_height=20.0)
  let content = "敏捷的棕色狐狸跳过了懒狗 The quick brown fox jumps over the lazy dog"
  let single = text.layout(content, style)
  assert_eq(single.line_count(), 1)
  assert_eq(single.height(), 20.0)
  let wrapped = text.layout(content, style, wrap_width=120.0)
  assert_true(wrapped.line_count() >= 3)
  assert_true(wrapped.width() <= 120.0)
  assert_eq(wrapped.height(), 20.0 * Float::from_int(wrapped.line_count()))
}

///|
test "中文接在拉丁单词后面继续排，不会被当成一个整词挪到下一行" {
  let text = system_text()
  let style = @text.TextStyle::new(font_size=14.0, line_height=20.0)
  let content = "moon_cosmic 排版字形按设备像素光栅化后放进图集再由显卡绘制"
  let full = text.layout(content, style).width()
  // 宽度够放下拉丁单词加十几个汉字：正确折行只需两行，
  // 只在空格处断开则会变成三行（单词独占一行，汉字再被硬拆）
  let wrapped = text.layout(content, style, wrap_width=full * 0.6)
  assert_eq(wrapped.line_count(), 2)
  assert_true(wrapped.width() <= full * 0.6)
}

///|
test "单词比整行还宽时在字形之间断开" {
  let text = system_text()
  let style = @text.TextStyle::new(font_size=14.0, line_height=20.0)
  let layout = text.layout(
    "Supercalifragilisticexpialidocious",
    style,
    wrap_width=60.0,
  )
  assert_true(layout.line_count() >= 3)
  assert_true(layout.width() <= 60.0)
}

///|
test "排版缓存：同帧和下一帧复用结果，连续两帧没用到就丢弃" {
  let text = system_text()
  let style = @text.TextStyle::new()
  let first = text.layout("缓存 cache", style)
  assert_true(physical_equal(text.layout("缓存 cache", style), first))
  // 样式不同不能复用
  assert_false(
    physical_equal(
      text.layout("缓存 cache", @text.TextStyle::new(weight=700)),
      first,
    ),
  )
  text.finish_frame()
  assert_true(physical_equal(text.layout("缓存 cache", style), first))
  text.finish_frame()
  text.finish_frame()
  assert_false(physical_equal(text.layout("缓存 cache", style), first))
}

///|
test "同一字形只光栅化一次：重复绘制不再写图集" {
  let text = system_text()
  let atlas = @scene.Atlas::new(page_size=256)
  let scene = @scene.Scene::new()
  let layout = text.layout("aaa 中中", @text.TextStyle::new(font_size=16.0))
  text.paint(layout, scene, atlas, 0.0, 0.0, 1.0, @scene.rgb(0))
  let version = atlas.page_version(0)
  // 空格没有像素，不生成精灵
  assert_eq(scene.sprites().length(), 5)
  text.paint(layout, scene, atlas, 0.0, 40.0, 1.0, @scene.rgb(0))
  assert_eq(atlas.page_version(0), version)
  assert_eq(scene.sprites().length(), 10)
}

///|
test "光标位置：偏移越大 x 越大，点回同一位置得到同一偏移" {
  let text = system_text()
  let style = @text.TextStyle::new(font_size=14.0, line_height=20.0)
  let content = "ab汉字👍🏽c"
  let layout = text.layout(content, style)
  assert_eq(layout.position_for_index(0), (0.0, 0.0))
  let mut previous : Float = 0.0
  // 字形边界：a b 汉 字 👍🏽（两个代理对）c
  for index in [1, 2, 3, 4, 8, 9] {
    let (x, y) = layout.position_for_index(index)
    assert_true(x > previous)
    assert_eq(y, 0.0)
    // 点在光标位置右边一点，落回同一偏移
    assert_eq(layout.index_for_position(x + 0.5, 10.0), index)
    previous = x
  }
  assert_eq(layout.position_for_index(content.length()).0, layout.width())
  // 超出两端时取最近的端点
  assert_eq(layout.index_for_position(-10.0, 10.0), 0)
  assert_eq(layout.index_for_position(1000.0, 10.0), content.length())
}

///|
test "光标位置：换行符后的偏移在下一行行首，按 y 选行" {
  let text = system_text()
  let style = @text.TextStyle::new(font_size=14.0, line_height=20.0)
  let layout = text.layout("abc\nde", style)
  assert_eq(layout.position_for_index(4), (0.0, 20.0))
  assert_eq(layout.position_for_index(6).1, 20.0)
  assert_eq(layout.index_for_position(1000.0, 5.0), 3)
  assert_eq(layout.index_for_position(1000.0, 25.0), 6)
  assert_eq(layout.index_for_position(-1.0, 25.0), 4)
}

///|
test "彩色 emoji：字体在第一次遇到 emoji 时才加载，emoji 画成彩色精灵、文字仍是单色精灵" {
  let text = system_text()
  let fonts_before = text.font_count()
  let style = @text.TextStyle::new(font_size=20.0, line_height=24.0)
  text.layout("没有表情 plain", style) |> ignore
  assert_eq(text.font_count(), fonts_before)
  let layout = text.layout("好👍", style)
  assert_true(text.font_count() > fonts_before)
  let scene = @scene.Scene::new()
  let atlas = @scene.Atlas::new()
  text.paint(layout, scene, atlas, 0.0, 0.0, 2.0, @scene.rgb(0x000000U))
  assert_eq(scene.sprites().length(), 1)
  assert_eq(scene.polychrome_sprites().length(), 1)
  assert_eq(atlas.page_count(), 1)
  assert_eq(atlas.color_page_count(), 1)
  // emoji 和汉字差不多高，按设备像素光栅化
  let emoji = scene.polychrome_sprites()[0].bounds
  assert_true(emoji.height >= 30.0 && emoji.height <= 50.0)
  // 和同一行的汉字上下对齐：竖直中心相差不到 8 个设备像素
  let han = scene.sprites()[0].bounds
  let center = (b : @scene.Bounds) => b.y + b.height / 2.0
  assert_true((center(emoji) - center(han)).abs() < 8.0)
}

///|
test "小字号按 opsz 和 trak 排版：宽度与 CoreText 一致" {
  let text = system_text()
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
    let style = @text.TextStyle::new(font_size=size, line_height=size * 1.2F)
    let width = text.layout(sentence, style).width()
    assert_true(
      (width - expected).abs() < 0.5F,
      msg="\{size}px: \{width} vs \{expected}",
    )
  }
}
