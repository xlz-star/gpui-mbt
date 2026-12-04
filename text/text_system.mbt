///|
/// 文本样式。尺寸单位是逻辑像素。
#derive(Eq, Hash, Debug)
pub(all) struct TextStyle {
  font_size : Float
  line_height : Float
  /// 字体族名；空字符串表示系统默认字体。
  family : String
  /// 字重，400 为常规，700 为粗体。
  weight : Int32
}

///|
/// `line_height` 省略时取字号的 1.4 倍。
pub fn TextStyle::new(
  font_size~ : Float = 14.0,
  line_height? : Float,
  family~ : String = "",
  weight~ : Int32 = 400,
) -> TextStyle {
  {
    font_size,
    line_height: line_height.unwrap_or(font_size * 1.4),
    family,
    weight,
  }
}

///|
/// 塑形缓存的键：塑形结果与折行宽度无关，改宽度时只需重新折行。
#derive(Eq, Hash)
priv struct ShapeKey {
  text : String
  style : TextStyle
}

///|
/// 排版缓存的键。没有换行宽度时 `wrap_width` 为 -1。
#derive(Eq, Hash)
priv struct LayoutKey {
  text : String
  style : TextStyle
  wrap_width : Float
}

///|
/// 一个硬换行段落的塑形结果（不限宽，一行到底）。
priv struct ShapedLine {
  text : String
  glyphs : Array[@cosmic.LayoutGlyph]
  /// 基线到行顶的距离。
  ascent : Float
  width : Float
}

///|
priv struct LaidLine {
  /// 基线相对文本块顶部的距离（逻辑像素）。
  baseline : Float
  /// 行首字形在塑形结果中的 x；绘制时减去它，让每行从左边缘开始。
  x : Float
  glyphs : ArrayView[@cosmic.LayoutGlyph]
}

///|
/// 排好版的一段文本，可多次绘制。坐标和尺寸都是逻辑像素。
struct TextLayout {
  lines : Array[LaidLine]
  width : Float
  height : Float
}

///|
/// 所有行中最宽的一行的宽度。
pub fn TextLayout::width(self : TextLayout) -> Float {
  self.width
}

///|
/// 行数乘行高。
pub fn TextLayout::height(self : TextLayout) -> Float {
  self.height
}

///|
/// 视觉行数（自动换行后的行数）。
pub fn TextLayout::line_count(self : TextLayout) -> Int32 {
  self.lines.length()
}

///|
/// 字形在图集里的位置，以及相对绘制原点的偏移（设备像素）。
priv struct GlyphTile {
  tile : @scene.AtlasTile
  left : Int32
  top : Int32
}

///|
/// 文本系统：字体管理、塑形和折行（各自带缓存）、把字形光栅化进图集并生成精灵。
///
/// 塑形和排版缓存按帧轮换，见 `FrameCache`。
struct TextSystem {
  mut font_system : @cosmic.FontSystem
  /// 系统默认字体族；没加载到系统字体时用通用无衬线族。
  mut default_family : @cosmic.Family
  scaler : @cosmic.SwashCache
  /// 光栅化结果缓存；`None` 表示该字形没有可绘制的像素（空格等）。
  glyphs : @hashmap.HashMap[@cosmic.CacheKey, GlyphTile?]
  shapes : FrameCache[ShapeKey, Array[ShapedLine]]
  layouts : FrameCache[LayoutKey, TextLayout]
}

///|
pub fn TextSystem::new() -> TextSystem {
  {
    font_system: @cosmic.FontSystem::new().set_fallback_profile(MacOS),
    default_family: SansSerif,
    scaler: @cosmic.SwashCache::new(),
    glyphs: @hashmap.HashMap([]),
    shapes: FrameCache::new(),
    layouts: FrameCache::new(),
  }
}

///|
/// 加载一份字体文件（TTF / OTF / TTC）。
pub fn TextSystem::load_font(self : TextSystem, data : Bytes) -> Unit {
  self.font_system = self.font_system.load_font_data(data)
}

///|
/// 已加载的字体数（TTC 中的每个字体各算一个）。
pub fn TextSystem::font_count(self : TextSystem) -> Int32 {
  self.font_system.fonts().length()
}

///|
fn TextSystem::attrs(self : TextSystem, style : TextStyle) -> @cosmic.Attrs {
  let family : @cosmic.Family = if style.family.is_empty() {
    self.default_family
  } else {
    Name(style.family)
  }
  @cosmic.Attrs::new().family(family).weight(@cosmic.Weight::new(style.weight))
}

///|
/// 排版 `text`。给出 `wrap_width` 时自动换行（断点规则见 `wrap_glyphs`）。
/// 同一帧或上一帧排过的相同文本直接复用；只有宽度变了时复用塑形结果，只重新折行。
pub fn TextSystem::layout(
  self : TextSystem,
  text : String,
  style : TextStyle,
  wrap_width? : Float,
) -> TextLayout {
  self.layouts.get_or_insert(
    { text, style, wrap_width: wrap_width.unwrap_or(-1.0), },
    () => {
      let shaped = self.shapes.get_or_insert({ text, style, }, () => {
        self.shape(text, style)
      })
      lay_out(shaped, style.line_height, wrap_width)
    },
  )
}

///|
/// 用 moon_cosmic 塑形，不限宽。
///
/// 不用 moon_cosmic 的折行：它只在空格处断开，连续的汉字无法换行。
fn TextSystem::shape(
  self : TextSystem,
  text : String,
  style : TextStyle,
) -> Array[ShapedLine] {
  let buffer = @cosmic.Buffer::new(
      @cosmic.Metrics::new(style.font_size, style.line_height),
    )
    .set_wrap(None)
    .set_text(text, @cosmic.AttrsList::new(self.attrs(style)), Advanced)
    .layout_all_with_font_system(self.font_system)
  buffer
  .layout_runs()
  .map(run => {
    text: run.text,
    glyphs: run.glyphs,
    ascent: run.line_y - run.line_top,
    width: run.line_w,
  })
  .to_array()
}

///|
/// 把塑形结果按 `wrap_width` 折行并排成行；所有行等高。
fn lay_out(
  shaped : Array[ShapedLine],
  line_height : Float,
  wrap_width : Float?,
) -> TextLayout {
  let lines = []
  let mut width : Float = 0.0
  for paragraph in shaped {
    let wrapped = match wrap_width {
      Some(max_width) =>
        wrap_glyphs(paragraph.text, paragraph.glyphs, max_width)
      None =>
        [
          {
            start: 0,
            end: paragraph.glyphs.length(),
            x: 0.0,
            width: paragraph.width,
          },
        ]
    }
    for line in wrapped {
      let top = Float::from_int(lines.length()) * line_height
      lines.push({
        baseline: top + paragraph.ascent,
        x: line.x,
        glyphs: paragraph.glyphs[line.start:line.end],
      })
      width = width.max(line.width)
    }
  }
  { lines, width, height: Float::from_int(lines.length()) * line_height, }
}

///|
/// 结束一帧：上一帧之后再没用到的塑形和排版结果从缓存里移除。
pub fn TextSystem::finish_frame(self : TextSystem) -> Unit {
  self.shapes.finish_frame()
  self.layouts.finish_frame()
}

///|
/// 取字形在图集里的位置，第一次用到时光栅化并放进图集。
fn TextSystem::glyph_tile(
  self : TextSystem,
  atlas : @scene.Atlas,
  key : @cosmic.CacheKey,
) -> GlyphTile? {
  if self.glyphs.get(key) is Some(cached) {
    return cached
  }
  let tile = match self.scaler.get_image_uncached(self.font_system, key) {
    // 彩色字形（emoji 等）要走彩色精灵管线，目前不绘制
    Some(image) if image.content() is Mask => {
      let placement = image.placement()
      let width = placement.width.reinterpret_as_int()
      let height = placement.height.reinterpret_as_int()
      atlas
      .insert(width, height, image.data()[:])
      .map(tile => { tile, left: placement.left, top: placement.top, })
    }
    _ => None
  }
  self.glyphs.set(key, tile)
  tile
}

///|
/// 把 `layout` 画进 `scene`：左上角位于设备像素 (`x`, `y`)，`scale` 为缩放系数。
/// 字形按设备像素光栅化（带 1/4 像素的水平子像素定位），保证高分屏下清晰。
pub fn TextSystem::paint(
  self : TextSystem,
  layout : TextLayout,
  scene : @scene.Scene,
  atlas : @scene.Atlas,
  x : Float,
  y : Float,
  scale : Float,
  color : @scene.Rgba,
  content_mask~ : @scene.Bounds = @scene.unbounded,
) -> Unit {
  for line in layout.lines {
    let origin = (x - line.x * scale, y + line.baseline * scale)
    for glyph in line.glyphs {
      let physical = glyph.physical(origin, scale)
      guard self.glyph_tile(atlas, physical.cache_key) is Some(g) else {
        continue
      }
      scene.insert_sprite({
        bounds: @scene.Bounds::new(
          Float::from_int(physical.x + g.left),
          Float::from_int(physical.y - g.top),
          Float::from_int(g.tile.width),
          Float::from_int(g.tile.height),
        ),
        content_mask,
        color,
        tile: g.tile,
      })
    }
  }
}
