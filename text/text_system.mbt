///|
/// 文本样式。尺寸单位是逻辑像素。
#derive(Eq, Hash, Debug)
pub(all) struct TextStyle {
  font_size : Float
  line_height : Float
  /// 字体族名；空字符串表示系统默认字体，`monospace` 表示等宽字体。
  family : String
  /// 字重，400 为常规，700 为粗体。
  weight : Int32
  /// 斜体。
  italic : Bool
  /// 下划线，位置和粗细取自字体（`post` 表）。
  underline : Bool
  /// 删除线，位置和粗细取自字体（`OS/2` 表）。
  strikethrough : Bool
}

///|
/// 等宽字体的族名（macOS 上是 SF Mono），用作 `TextStyle` 的 `family`。
pub let monospace : String = "monospace"

///|
/// `line_height` 省略时取字号的 1.4 倍。
pub fn TextStyle::new(
  font_size~ : Float = 14.0,
  line_height? : Float,
  family~ : String = "",
  weight~ : Int32 = 400,
  italic~ : Bool = false,
  underline~ : Bool = false,
  strikethrough~ : Bool = false,
) -> TextStyle {
  {
    font_size,
    line_height: line_height.unwrap_or(font_size * 1.4),
    family,
    weight,
    italic,
    underline,
    strikethrough,
  }
}

///|
/// 一段文字里的一部分及其样式（富文本）：从上一段的末尾开始，长 `len`
/// （UTF-16）。`style` 里只有字体族、字重、斜体、下划线和删除线生效，字号和
/// 行高取整段文字的样式。
#derive(Eq, Hash, Debug)
pub(all) struct TextRun {
  len : Int32
  style : TextStyle
}

///|
/// 塑形缓存的键：塑形结果与折行宽度无关，改宽度时只需重新折行。
#derive(Eq, Hash)
priv struct ShapeKey {
  text : String
  style : TextStyle
  runs : Array[TextRun]
}

///|
/// 排版缓存的键。没有换行宽度时 `wrap_width` 为 -1。
#derive(Eq, Hash)
priv struct LayoutKey {
  text : String
  style : TextStyle
  runs : Array[TextRun]
  wrap_width : Float
}

///|
priv struct LaidLine {
  /// 行顶相对文本块顶部的距离（逻辑像素）。
  top : Float
  /// 基线相对文本块顶部的距离（逻辑像素）。
  baseline : Float
  /// 绘制时字形 x 要减去的量：从左到右的行贴左边缘，从右到左的行贴右边缘
  /// （有折行宽度时取折行宽度，即容器宽度；否则取最宽一行）。
  x : Float
  /// 所在段落从右到左（段落方向由第一个强方向字符决定）。
  rtl : Bool
  /// 本行的可见宽度（行尾空格不算），对齐用。
  width : Float
  /// 本行所在段落在整段文本中的起点（UTF-16 偏移）。
  offset : Int32
  /// 本行第一个字符的偏移（UTF-16，相对整段文本）。
  start : Int32
  /// 按显示顺序（从左到右）排列的字形；`start` / `end` 相对段落。从右到左的
  /// 字形（bidi level 为奇数）逻辑起点在右边。
  glyphs : ArrayView[@cosmic.LayoutGlyph]
  /// 下划线、删除线覆盖的字形区段（下标指向 `glyphs`）。
  decorations : Array[@cosmic.DecorationSpan]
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
/// 文字的水平对齐方式：每一行在容器宽度里靠左、居中或靠右。
#derive(Eq, Debug)
pub(all) enum TextAlign {
  Left
  Center
  Right
}

///|
/// 宽 `line_width` 的一行在宽 `box_width` 的容器里按 `align` 摆放时，要向右挪多远
/// （逻辑像素）。与 GPUI 相同，行比容器宽时不钳到 0：居中的行两边各溢出一半，
/// 靠右的行露出末尾，由外层的裁剪区域截掉。
pub fn line_align_offset(
  line_width : Float,
  box_width : Float,
  align : TextAlign,
) -> Float {
  let free = box_width - line_width
  match align {
    Left => 0.0
    Center => free / 2.0
    Right => free
  }
}

///|
/// 第 `line` 行在宽 `box_width` 的容器里按 `align` 摆放时要向右挪多远（逻辑
/// 像素）；越界的行不挪。
pub fn TextLayout::align_offset(
  self : TextLayout,
  line : Int32,
  box_width : Float,
  align : TextAlign,
) -> Float {
  if line >= 0 && line < self.lines.length() {
    line_align_offset(self.lines[line].width, box_width, align)
  } else {
    0.0
  }
}

///|
/// 纵坐标 `y`（相对文本块顶部，逻辑像素）落在第几行；超出范围的取第一行或
/// 最后一行。
pub fn TextLayout::line_at(self : TextLayout, y : Float) -> Int32 {
  let last = self.lines.length() - 1
  if last < 0 {
    return 0
  }
  (y / self.line_height).floor().to_int().clamp(min=0, max=last)
}

///|
/// 行高。
pub fn TextLayout::line_height(self : TextLayout) -> Float {
  self.line_height
}

///|
/// 第 `line` 行的可见宽度（行尾空格不算）；越界为 0。
pub fn TextLayout::line_width(self : TextLayout, line : Int32) -> Float {
  if line >= 0 && line < self.lines.length() {
    self.lines[line].width
  } else {
    0.0
  }
}

///|
/// 文本偏移 `index`（UTF-16）处的光标位置：(x, 所在行的行顶 y)，相对文本块左上角。
/// 落在换行处的偏移算到下一行行首。从右到左的文字里，字符的起点在字形右边。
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
  guard !line.glyphs.is_empty() else { return 0.0 }
  // 偏移正好在某个字形末尾时光标贴着该字形的逻辑终点
  let mut after : Float? = None
  let mut left = line.glyphs[0].x
  let mut right = left
  for g in line.glyphs {
    let start = line.offset + g.start
    let end = line.offset + g.end
    let rtl = g.level % 2 == 1
    if index >= start && index < end {
      // 一个字形对应多个字符（连字等）时按比例分
      let along = g.w *
        Float::from_int(index - start) /
        Float::from_int(end - start)
      return (if rtl { g.x + g.w - along } else { g.x + along }) - line.x
    }
    if index == end {
      after = Some(if rtl { g.x } else { g.x + g.w })
    }
    left = left.min(g.x)
    right = right.max(g.x + g.w)
  }
  if after is Some(x) {
    return x - line.x
  }
  // 不在本行任何字形上（折行处被吞掉的空格等）：取行的逻辑起点或终点
  let at_start = index <= line.start
  (if at_start != line.rtl { left } else { right }) - line.x
}

///|
/// 离 (`x`, `y`)（相对文本块左上角）最近的光标位置，返回文本偏移（UTF-16）。
/// 取水平方向最近的字形：点在它的逻辑前半部分时光标落在字形前，后半部分时
/// 落在字形后（从右到左的字形，前半部分在右边）。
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
  guard !line.glyphs.is_empty() else { return line.start }
  let mut best = line.glyphs[0]
  let mut best_distance = @float.infinity
  for g in line.glyphs {
    let left = g.x - line.x
    let distance = if x < left {
      left - x
    } else if x > left + g.w {
      x - left - g.w
    } else {
      0.0
    }
    if distance < best_distance {
      best = g
      best_distance = distance
    }
  }
  let left_half = x < best.x - line.x + best.w / 2.0
  let rtl = best.level % 2 == 1
  line.offset + (if left_half != rtl { best.start } else { best.end })
}

///|
/// 文本区间 [`start`, `end`)（UTF-16 偏移）在每一行上占的矩形，相对文本块
/// 左上角，高度是行高。一行里取落在区间内的字形从最左到最右的范围；区间在
/// 某行没有字形时不出矩形。
pub fn TextLayout::range_bounds(
  self : TextLayout,
  start : Int32,
  end : Int32,
) -> Array[@scene.Bounds] {
  let out = []
  for line in self.lines {
    let mut left = @float.infinity
    let mut right = -@float.infinity
    for g in line.glyphs {
      if line.offset + g.start < end && line.offset + g.end > start {
        left = left.min(g.x)
        right = right.max(g.x + g.w)
      }
    }
    if right > left {
      out.push(
        @scene.Bounds::new(
          left - line.x,
          line.top,
          right - left,
          self.line_height,
        ),
      )
    }
  }
  out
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
  shapes : FrameCache[ShapeKey, @cosmic.Buffer]
  layouts : FrameCache[LayoutKey, TextLayout]
  /// 本帧 `layout` 用到的排版键，按调用顺序（有重复）；`finish_frame` 时清空
  usage : Array[LayoutKey]
  /// 还没加载的回退字体，文本里第一次出现它覆盖的字符时才加载（见
  /// `load_system_fonts`）
  pending_fonts : Array[PendingFont]
  /// 默认字体的 `trak` 字距表，见 `tracking.mbt`
  mut tracking : Tracking?
  /// 斜体字体：第一次排斜体文字时才加载
  pending_italic : Array[String]
  /// 已加载的字体里有没有某个字符的字形，按需查过的记在这里；加载新字体时
  /// 清空
  coverage : @hashmap.HashMap[Int32, Bool]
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
    usage: [],
    pending_fonts: [],
    tracking: None,
    pending_italic: [],
    coverage: @hashmap.HashMap([]),
  }
}

///|
/// 加载一份字体文件（TTF / OTF / TTC）。
pub fn TextSystem::load_font(self : TextSystem, data : Bytes) -> Unit {
  self.font_system = self.font_system.load_font_data(data)
  self.coverage.clear()
}

///|
/// 已加载的字体里有没有 `code` 的字形。
fn TextSystem::has_glyph(self : TextSystem, code : Int32) -> Bool {
  if self.coverage.get(code) is Some(found) {
    return found
  }
  let found = self.font_system
    .fonts()
    .iter()
    .any(font => {
      font
      .charmap_proxy()
      .materialize(font.font())
      .map(code.reinterpret_as_uint()) !=
      0
    })
  self.coverage.set(code, found)
  found
}

///|
/// 已加载的字体数（TTC 中的每个字体各算一个）。
pub fn TextSystem::font_count(self : TextSystem) -> Int32 {
  self.font_system.fonts().length()
}

///|
/// 塑形属性。光学字号取字号（macOS 上逻辑像素就是 pt），带 `opsz` 轴的字体
/// （SF）按它选字形；默认字体带 `trak` 表时按字号加字距。两者都是 CoreText
/// 的默认行为，缺了的话小字号会明显偏紧（12 px 时窄约 13%）。`metadata` 会
/// 原样带到字形上，绘制富文本时按它取颜色。
fn TextSystem::attrs(
  self : TextSystem,
  style : TextStyle,
  metadata~ : Int32 = 0,
) -> @cosmic.Attrs {
  let family : @cosmic.Family = if style.family.is_empty() {
    self.default_family
  } else if style.family == monospace {
    Monospace
  } else {
    Name(style.family)
  }
  let attrs = @cosmic.Attrs::with_metadata(metadata)
    .family(family)
    .weight(@cosmic.Weight::new(style.weight))
    .optical_size(style.font_size)
  let attrs = if style.italic { attrs.style(Italic) } else { attrs }
  let attrs = if style.underline { attrs.underline(Single) } else { attrs }
  let attrs = if style.strikethrough { attrs.strikethrough() } else { attrs }
  match self.tracking {
    Some(tracking) if style.family.is_empty() =>
      attrs.letter_spacing(
        Float::from_double(tracking.em_at(style.font_size.to_double())),
      )
    _ => attrs
  }
}

///|
/// 排版 `text`。给出 `wrap_width` 时自动换行：断点取自 UAX #14（拉丁文字在
/// 词间断开，汉字之间可以断开，避头尾由断行算法处理），一个词比整行还宽时
/// 在字形之间断开；行尾空格不计入宽度。混排方向按 UAX #9 逐行重排。
///
/// `runs` 非空时是富文本：各部分按自己的样式塑形，字形带上所在部分的序号
/// （从 1 开始），`paint` 按序号取颜色；没覆盖到的末尾用 `style`。
///
/// 同一帧或上一帧排过的相同文本直接复用；只有宽度变了时复用塑形结果，只重新折行。
pub fn TextSystem::layout(
  self : TextSystem,
  text : String,
  style : TextStyle,
  wrap_width? : Float,
  runs~ : Array[TextRun] = [],
) -> TextLayout {
  let key = { text, style, runs, wrap_width: wrap_width.unwrap_or(-1.0), }
  self.usage.push(key)
  self.layouts.get_or_insert(key, () => {
    let shaped = self.shapes.get_or_insert({ text, style, runs, }, () => {
      self.shape(text, style, runs)
    })
    self.lay_out(shaped, text, style.line_height, wrap_width)
  })
}

///|
/// 单行排版（与 GPUI 的 `truncate` 相同）：只排第一行、不折行，宽度超过
/// `max_width` 时截短并在末尾加 `ellipsis`；原文不止一行时总是带省略号。截断
/// 点按字形簇的逻辑顺序累加前进宽度求出，从右到左的文字同样适用；截断处的
/// 空白去掉。不给 `max_width` 时不截短。`runs` 同 `layout`，截掉的部分一起去掉，
/// 省略号用 `style`。
pub fn TextSystem::layout_truncated(
  self : TextSystem,
  text : String,
  style : TextStyle,
  max_width? : Float,
  ellipsis~ : String = "…",
  runs~ : Array[TextRun] = [],
) -> TextLayout {
  let mut line_end = 0
  while line_end < text.length() &&
        text[line_end] != '\n' &&
        text[line_end] != '\r' {
    line_end += 1
  }
  let more = line_end < text.length()
  let first = if more {
    text.clamped_view(end=line_end).to_owned()
  } else {
    text
  }
  let full = self.layout(first, style, runs=clip_runs(runs, line_end))
  guard max_width is Some(max_width) else {
    return if more {
      self.layout(first + ellipsis, style, runs=clip_runs(runs, line_end))
    } else {
      full
    }
  }
  if !more && full.width <= max_width {
    return full
  }
  let available = max_width - self.layout(ellipsis, style).width
  // 字形按簇的逻辑起点排好；同一簇的几个字形（组合符号、连字）宽度合在一起
  let glyphs : Array[(Int32, Int32, Float)] = []
  for line in full.lines {
    for g in line.glyphs {
      glyphs.push((g.start, g.end, g.w))
    }
  }
  glyphs.sort_by((a, b) => a.0.compare(b.0))
  let mut used : Float = 0.0
  let mut cut = 0
  let mut i = 0
  while i < glyphs.length() {
    let start = glyphs[i].0
    let mut end = start
    let mut width : Float = 0.0
    let mut j = i
    while j < glyphs.length() && glyphs[j].0 == start {
      end = end.max(glyphs[j].1)
      width += glyphs[j].2
      j += 1
    }
    if used + width > available {
      break
    }
    used += width
    cut = end
    i = j
  }
  while cut > 0 && is_blank_unit(first, cut - 1) {
    cut -= 1
  }
  self.layout(
    first.clamped_view(end=cut).to_owned() + ellipsis,
    style,
    runs=clip_runs(runs, cut),
  )
}

///|
/// `runs` 只留下覆盖前 `length` 个 UTF-16 单位的部分。
fn clip_runs(runs : Array[TextRun], length : Int32) -> Array[TextRun] {
  let out = []
  let mut pos = 0
  for run in runs {
    if pos >= length {
      break
    }
    let len = run.len.min(length - pos)
    out.push({ ..run, len, })
    pos += len
  }
  out
}

///|
/// 用 moon_cosmic 塑形（不限宽）。返回的 Buffer 换宽度重新折行时复用塑形结果。
fn TextSystem::shape(
  self : TextSystem,
  text : String,
  style : TextStyle,
  runs : Array[TextRun],
) -> @cosmic.Buffer {
  self.load_pending_fonts(text)
  if style.italic || runs.iter().any(run => run.style.italic) {
    for path in self.pending_italic {
      self.load_font_file(path) |> ignore
    }
    self.pending_italic.clear()
  }
  let buffer = @cosmic.Buffer::new(
    @cosmic.Metrics::new(style.font_size, style.line_height),
  ).set_wrap(WordOrGlyph)
  let buffer = if runs.is_empty() {
    buffer.set_text(text, @cosmic.AttrsList::new(self.attrs(style)), Advanced)
  } else {
    // 多段落的富文本要用 `set_rich_text`：`set_text` 把同一份分段样式套在
    // 每个段落上
    let spans = []
    let mut start = 0
    for i, run in runs {
      let end = (start + run.len).min(text.length())
      let run_style = {
        ..run.style,
        font_size: style.font_size,
        line_height: style.line_height,
      }
      spans.push(
        (
          text.clamped_view(start~, end~).to_owned(),
          self.attrs(run_style, metadata=i + 1),
        ),
      )
      start = end
    }
    if start < text.length() {
      spans.push((text.clamped_view(start~).to_owned(), self.attrs(style)))
    }
    buffer.set_rich_text(spans, self.attrs(style), Advanced, None)
  }
  buffer.layout_all_with_font_system(self.font_system)
}

///|
/// 加载 `text` 用得到、还没加载的回退字体：字符在它的范围里，而且已加载的字体
/// 都没有这个字形；U+FE0F 要求前一个字符按 emoji 显示，见到它就加载 emoji 字体。
fn TextSystem::load_pending_fonts(self : TextSystem, text : String) -> Unit {
  let mut i = 0
  while i < self.pending_fonts.length() {
    let font = self.pending_fonts[i]
    let needed = text
      .iter()
      .any(c => {
        let code = c.to_int()
        (font.covers)(code) && (code == 0xFE0F || !self.has_glyph(code))
      })
    if needed {
      self.pending_fonts.remove(i) |> ignore
      self.load_font_file(font.path) |> ignore
    } else {
      i += 1
    }
  }
}

///|
fn is_blank_unit(text : String, index : Int32) -> Bool {
  guard index >= 0 && index < text.length() else { return false }
  match text.code_unit_at(index) {
    // 空格、制表符、不换行空格、全角空格
    0x20 | 0x09 | 0xA0 | 0x3000 => true
    _ => false
  }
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
/// 按 `wrap_width` 折行并排成行；所有行等高。从左到右的行贴左边缘，从右到左
/// 的行贴右边缘：有折行宽度时是容器的右边缘，否则是最宽一行的右边缘。
fn TextSystem::lay_out(
  self : TextSystem,
  shaped : @cosmic.Buffer,
  text : String,
  line_height : Float,
  wrap_width : Float?,
) -> TextLayout {
  let runs = shaped
    .set_size(wrap_width, None)
    .layout_all_with_font_system(self.font_system)
    .layout_runs()
    .to_array()
  // 先求每行的范围和可见宽度（行尾空格不算），最宽的一行决定右边缘
  let extents : Array[(Float, Float)] = []
  let widths : Array[Float] = []
  let mut width : Float = 0.0
  for run in runs {
    let mut left = @float.infinity
    let mut right = -@float.infinity
    let mut visible_left = @float.infinity
    let mut visible_right = -@float.infinity
    for g in run.glyphs {
      left = left.min(g.x)
      right = right.max(g.x + g.w)
      if !is_blank_unit(run.text, g.start) {
        visible_left = visible_left.min(g.x)
        visible_right = visible_right.max(g.x + g.w)
      }
    }
    let line_width : Float = if visible_right < visible_left {
      0.0
    } else if run.rtl {
      right - visible_left
    } else {
      visible_right - left
    }
    width = width.max(line_width)
    extents.push((left, right))
    widths.push(line_width)
  }
  // 文本元素按自己的宽度折行，从右到左的行要贴元素的右边缘，而不是最宽
  // 一行的右边缘；只求最小内容宽度（折行宽度 0）时退回最宽一行
  let right_edge = match wrap_width {
    Some(w) => w.max(width)
    None => width
  }
  let lines = []
  // 段落之间隔着换行符；按顺序在原文里找出每个段落的起点
  let mut paragraph = -1
  let mut paragraph_len = 0
  let mut offset = 0
  for i, run in runs {
    if run.line_i != paragraph {
      if paragraph >= 0 {
        offset = skip_line_ending(text, offset + paragraph_len)
      }
      paragraph = run.line_i
      paragraph_len = run.text.length()
    }
    let top = Float::from_int(i) * line_height
    let (left, right) = extents[i]
    let x : Float = if run.glyphs.is_empty() {
      0.0
    } else if run.rtl {
      right - right_edge
    } else {
      left
    }
    let mut start = if run.glyphs.is_empty() {
      offset
    } else {
      offset + paragraph_len
    }
    for g in run.glyphs {
      start = start.min(offset + g.start)
    }
    lines.push({
      top,
      baseline: top + run.line_y - run.line_top,
      x,
      width: widths[i],
      rtl: run.rtl,
      offset,
      start,
      glyphs: run.glyphs[:],
      decorations: run.decorations,
    })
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
  self.usage.clear()
}

///|
/// 本帧到目前为止用到的排版，见 `TextSystem::usage_since`。
struct TextUsage {
  keys : Array[LayoutKey]
}

///|
/// 本帧使用记录的当前位置。
pub fn TextSystem::usage_mark(self : TextSystem) -> Int32 {
  self.usage.length()
}

///|
/// 从 `mark` 到现在 `layout` 用到的排版。界面沿用上一帧的绘制结果、没有重新
/// 排版时，用 `retain_usage` 让这些排版留在缓存里。
pub fn TextSystem::usage_since(self : TextSystem, mark : Int32) -> TextUsage {
  { keys: self.usage[mark:].to_owned(), }
}

///|
/// 把 `usage` 里的排版和它们的塑形结果标成本帧用过，并记进本帧的使用记录。
/// 已经不在缓存里的不会重新生成。
pub fn TextSystem::retain_usage(self : TextSystem, usage : TextUsage) -> Unit {
  for key in usage.keys {
    self.layouts.retain(key)
    self.shapes.retain({ text: key.text, style: key.style, runs: key.runs, })
    self.usage.push(key)
  }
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
/// 字形按设备像素光栅化（带 1/4 像素的水平子像素定位），保证高分屏下清晰；
/// 下划线和删除线画成矩形，竖直方向对齐到设备像素，粗细至少 1 个设备像素。
///
/// 富文本里第 i 部分（从 1 开始，见 `layout` 的 `runs`）的字形用
/// `run_colors[i - 1]`，其余用 `color`。`align` 让每一行在宽 `box_width`（逻辑
/// 像素）的容器里靠左、居中或靠右，`box_width` 为 0 且靠左时不挪。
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
  run_colors~ : Array[@scene.Rgba] = [],
  align~ : TextAlign = Left,
  box_width~ : Float = 0.0,
) -> Unit {
  let glyph_color = (glyph : @cosmic.LayoutGlyph) => {
    let run = glyph.metadata
    if run > 0 && run <= run_colors.length() {
      run_colors[run - 1]
    } else {
      color
    }
  }
  for line in layout.lines {
    // 对齐：每一行按自己的宽度在 `box_width` 里靠左、居中或靠右
    let shift = line_align_offset(line.width, box_width, align) * scale
    let x = x + shift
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
        scene.insert_polychrome_sprite(
          @scene.PolychromeSprite::new(bounds, g.tile, content_mask~),
        )
      } else {
        scene.insert_sprite(
          @scene.MonochromeSprite::new(
            bounds,
            glyph_color(glyph),
            g.tile,
            content_mask~,
          ),
        )
      }
    }
    // 回退字体（英文用 SF、汉字用苹方）会把一段装饰拆成几个区段，各带各的字体
    // 度量；相邻且装饰相同的区段合成一条线，度量取第一段的，和浏览器一样
    let spans = line.decorations
    let mut i = 0
    while i < spans.length() {
      let first = spans[i]
      let mut end = first.glyph_end
      i += 1
      while i < spans.length() &&
            spans[i].glyph_start == end &&
            spans[i].data.text_decoration == first.data.text_decoration {
        end = spans[i].glyph_end
        i += 1
      }
      paint_decoration(
        scene,
        line,
        first,
        first.glyph_start,
        end,
        x,
        y,
        scale,
        if first.glyph_start < line.glyphs.length() {
          glyph_color(line.glyphs[first.glyph_start])
        } else {
          color
        },
        content_mask,
      )
    }
  }
}

///|
/// 画 `glyphs[glyph_start:glyph_end]` 下面的装饰线，度量取自 `span`。
fn paint_decoration(
  scene : @scene.Scene,
  line : LaidLine,
  span : @cosmic.DecorationSpan,
  glyph_start : Int32,
  glyph_end : Int32,
  x : Float,
  y : Float,
  scale : Float,
  color : @scene.Rgba,
  content_mask : @scene.ContentMask,
) -> Unit {
  let start = glyph_start.clamp(min=0, max=line.glyphs.length())
  let end = glyph_end.clamp(min=start, max=line.glyphs.length())
  guard end > start else { return }
  let mut left = line.glyphs[start].x
  let mut right = left
  for g in line.glyphs[start:end] {
    left = left.min(g.x)
    right = right.max(g.x + g.w)
  }
  let data = span.data
  let size = span.font_size
  // 偏移是线顶相对基线的距离（向上为正，单位 em），与 moon_cosmic 的渲染一致
  let rect = (metrics : @cosmic.DecorationMetrics) => {
    let top = (y + (line.baseline - metrics.offset * size) * scale).round()
    let thickness = (metrics.thickness * size * scale).round().max(1.0)
    scene.insert_quad(
      @scene.Quad::new(
        @scene.Bounds::new(
          x + (left - line.x) * scale,
          top,
          (right - left) * scale,
          thickness,
        ),
        background=Solid(color),
        content_mask~,
      ),
    )
  }
  if !(data.text_decoration.underline is None) {
    rect(data.underline_metrics)
  }
  if data.text_decoration.strikethrough {
    rect(data.strikethrough_metrics)
  }
}
