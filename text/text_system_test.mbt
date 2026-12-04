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
