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
  /// 段落在整段文本中的起点（UTF-16 偏移）；字形的 `start` / `end` 相对段落。
  offset : Int32
  glyphs : Array[@cosmic.LayoutGlyph]
  /// 基线到行顶的距离。
  ascent : Float
  width : Float
}

///|
priv struct LaidLine {
  /// 行顶相对文本块顶部的距离（逻辑像素）。
  top : Float
  /// 基线相对文本块顶部的距离（逻辑像素）。
  baseline : Float
  /// 行首字形在塑形结果中的 x；绘制时减去它，让每行从左边缘开始。
  x : Float
  /// 本行所在段落在整段文本中的起点（UTF-16 偏移）。
  offset : Int32
  /// 本行覆盖的文本范围（UTF-16 偏移，相对整段文本）。
  start : Int32
  end : Int32
  glyphs : ArrayView[@cosmic.LayoutGlyph]
}

///|
/// 排好版的一段文本，可多次绘制。坐标和尺寸都是逻辑像素。
struct TextLayout {
  lines : Array[LaidLine]
  width : Float
  height : Float
  line_height : Float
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
/// 行高。
pub fn TextLayout::line_height(self : TextLayout) -> Float {
  self.line_height
}

///|
/// 文本偏移 `index`（UTF-16）处的光标位置：(x, 所在行的行顶 y)，相对文本块左上角。
/// 落在换行处的偏移算到下一行行首。
pub fn TextLayout::position_for_index(
  self : TextLayout,
  index : Int32,
) -> (Float, Float) {
  guard !self.lines.is_empty() else { return (0.0, 0.0) }
  let mut line = self.lines[0]
  for l in self.lines {
    if l.start <= index {
      line = l
    }
  }
  (line_x_for_index(line, index), line.top)
}

///|
fn line_x_for_index(line : LaidLine, index : Int32) -> Float {
  for g in line.glyphs {
    let start = line.offset + g.start
    let end = line.offset + g.end
    if index < start {
      return g.x - line.x
    }
    if index < end {
      // 一个字形对应多个字符（连字等）时按比例分
      let ratio = Float::from_int(index - start) / Float::from_int(end - start)
      return g.x - line.x + g.w * ratio
    }
  }
  match line.glyphs.last() {
    Some(g) => g.x - line.x + g.w
    None => 0.0
  }
}

///|
/// 离 (`x`, `y`)（相对文本块左上角）最近的光标位置，返回文本偏移（UTF-16）。
/// 点在字形左半边时光标落在字形前，右半边时落在字形后。
pub fn TextLayout::index_for_position(
  self : TextLayout,
  x : Float,
  y : Float,
) -> Int32 {
  guard !self.lines.is_empty() else { return 0 }
  let row = if self.line_height > 0.0 {
    (y / self.line_height).floor().to_int()
  } else {
    0
  }
  let line = self.lines[row.clamp(min=0, max=self.lines.length() - 1)]
  for g in line.glyphs {
    if x < g.x - line.x + g.w / 2.0 {
      return line.offset + g.start
    }
  }
  line.end
}

///|
/// 字形在图集里的位置，以及相对绘制原点的偏移（设备像素）。`color` 为真时
/// 图块在图集的彩色页（emoji 等彩色字形），绘制时不着色。
priv struct GlyphTile {
  tile : @scene.AtlasTile
  left : Int32
  top : Int32
  color : Bool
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
  /// 彩色 emoji 字体的路径。字体很大（macOS 上约 190 MB），文本里第一次出现
  /// emoji 时才加载
  mut emoji_font : String?
  /// 默认字体的 `trak` 字距表，见 `tracking.mbt`
  mut tracking : Tracking?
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
    emoji_font: None,
    tracking: None,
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
/// 塑形属性。光学字号取字号（macOS 上逻辑像素就是 pt），带 `opsz` 轴的字体
/// （SF）按它选字形；默认字体带 `trak` 表时按字号加字距。两者都是 CoreText
/// 的默认行为，缺了的话小字号会明显偏紧（12 px 时窄约 13%）。
fn TextSystem::attrs(self : TextSystem, style : TextStyle) -> @cosmic.Attrs {
  let family : @cosmic.Family = if style.family.is_empty() {
    self.default_family
  } else {
    Name(style.family)
  }
  let attrs = @cosmic.Attrs::new()
    .family(family)
    .weight(@cosmic.Weight::new(style.weight))
    .optical_size(style.font_size)
  match self.tracking {
    Some(tracking) if style.family.is_empty() =>
      attrs.letter_spacing(
        Float::from_double(tracking.em_at(style.font_size.to_double())),
      )
    _ => attrs
  }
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
  if self.emoji_font is Some(path) && contains_emoji(text) {
    self.emoji_font = None
    self.load_font_file(path) |> ignore
  }
  let buffer = @cosmic.Buffer::new(
      @cosmic.Metrics::new(style.font_size, style.line_height),
    )
    .set_wrap(None)
    .set_text(text, @cosmic.AttrsList::new(self.attrs(style)), Advanced)
    .layout_all_with_font_system(self.font_system)
  // 段落之间隔着换行符；按顺序在原文里找出每个段落的起点
  let mut offset = 0
  buffer
  .layout_runs()
  .map(run => {
    let start = offset
    offset = skip_line_ending(text, start + run.text.length())
    {
      text: run.text,
      offset: start,
      glyphs: run.glyphs,
      ascent: run.line_y - run.line_top,
      width: run.line_w,
    }
  })
  .to_array()
}

///|
/// 跳过 `text` 在 `i` 处的一个换行符（`\r\n`、`\r` 或 `\n`）。
fn skip_line_ending(text : String, i : Int32) -> Int32 {
  if i < text.length() && text[i] == '\r' {
    if i + 1 < text.length() && text[i + 1] == '\n' {
      i + 2
    } else {
      i + 1
    }
  } else if i < text.length() && text[i] == '\n' {
    i + 1
  } else {
    i
  }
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
      let glyphs = paragraph.glyphs[line.start:line.end]
      let (start, end) = match (glyphs.get(0), glyphs.last()) {
        (Some(first), Some(last)) =>
          (paragraph.offset + first.start, paragraph.offset + last.end)
        _ => (paragraph.offset, paragraph.offset)
      }
      lines.push({
        top,
        baseline: top + paragraph.ascent,
        x: line.x,
        offset: paragraph.offset,
        start,
        end,
        glyphs,
      })
      width = width.max(line.width)
    }
  }
  {
    lines,
    width,
    height: Float::from_int(lines.length()) * line_height,
    line_height,
  }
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
    Some(image) => {
      let placement = image.placement()
      let width = placement.width.reinterpret_as_int()
      let height = placement.height.reinterpret_as_int()
      let (tile, color) = match image.content() {
        Mask => (atlas.insert(width, height, image.data()[:]), false)
        // emoji 等彩色字形：RGBA（sRGB 编码、非预乘）放进彩色页
        Color => (atlas.insert_color(width, height, image.data()[:]), true)
        SubpixelMask => (None, false)
      }
      // sbix 位图的原点在左下角（originOffsetY 是位图底边相对基线的偏移），
      // moon_swash 直接把它当成了顶边，位图会整个画到基线下面；换算成顶边
      // 到基线的距离。macOS 上的彩色位图字体只有 sbix（Apple Color Emoji）
      let top = match image.source() {
        ColorBitmap(_) => placement.top + height
        _ => placement.top
      }
      tile.map(tile => { tile, left: placement.left, top, color, })
    }
    None => None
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
  content_mask~ : @scene.ContentMask = @scene.unmasked,
) -> Unit {
  for line in layout.lines {
    let origin = (x - line.x * scale, y + line.baseline * scale)
    for glyph in line.glyphs {
      let physical = glyph.physical(origin, scale)
      guard self.glyph_tile(atlas, physical.cache_key) is Some(g) else {
        continue
      }
      let bounds = @scene.Bounds::new(
        Float::from_int(physical.x + g.left),
        Float::from_int(physical.y - g.top),
        Float::from_int(g.tile.width),
        Float::from_int(g.tile.height),
      )
      if g.color {
        scene.insert_polychrome_sprite({ bounds, content_mask, tile: g.tile, })
      } else {
        scene.insert_sprite({ bounds, content_mask, color, tile: g.tile, })
      }
    }
  }
}

///|
/// 文本里有没有通常按 emoji 显示的字符（表情、符号、旗帜、肤色、ZWJ 序列等）。
fn contains_emoji(text : String) -> Bool {
  text
  .iter()
  .any(c => {
    let code = c.to_int()
    (code >= 0x1F000 && code <= 0x1FAFF) ||
    (code >= 0x2600 && code <= 0x27BF) ||
    (code >= 0x2B00 && code <= 0x2BFF) ||
    (code >= 0x2300 && code <= 0x23FF) ||
    code == 0xFE0F
  })
}
