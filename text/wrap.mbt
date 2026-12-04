///|
/// 折行结果中的一行：`glyphs[start:end]`，行首字形的 x 为 `x`，可见宽度为 `width`。
priv struct WrappedLine {
  start : Int32
  end : Int32
  x : Float
  width : Float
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
/// 把一行塑形结果（只含从左到右的字形）按 `max_width` 折成多行。
///
/// 断点取自 UAX #14：拉丁文字在词间断开，汉字之间可以任意断开，
/// 避头尾等规则由断行算法处理。一个词比整行还宽时退化为在字形之间断开。
/// 行尾空格不计入宽度，也不会触发折行。
fn wrap_glyphs(
  text : String,
  glyphs : Array[@cosmic.LayoutGlyph],
  max_width : Float,
) -> Array[WrappedLine] {
  let n = glyphs.length()
  let lines : Array[WrappedLine] = []
  if n == 0 {
    lines.push({ start: 0, end: 0, x: 0.0, width: 0.0, })
    return lines
  }
  let breaks = @linebreak.linebreaks(text)
  let mut break_i = 0
  let mut line_start = 0
  let mut line_x = glyphs[0].x
  // 本行内最近一个可断开的位置：在它前面断行
  let mut candidate = -1
  let push = (start : Int32, end : Int32, x : Float) => {
    let mut right = x
    for k in start..<end {
      let g = glyphs[k]
      if !is_blank_unit(text, g.start) {
        right = right.max(g.x + g.w)
      }
    }
    lines.push({ start, end, x, width: right - x, })
  }
  let mut i = 0
  while i < n {
    let g = glyphs[i]
    while break_i < breaks.length() && breaks[break_i].0 < g.start {
      break_i += 1
    }
    if i > line_start &&
      glyphs[i - 1].start != g.start &&
      break_i < breaks.length() &&
      breaks[break_i].0 == g.start &&
      !(breaks[break_i].1 is Prohibited) {
      candidate = i
    }
    if i > line_start &&
      !is_blank_unit(text, g.start) &&
      g.x + g.w - line_x > max_width {
      let cut = if candidate > line_start { candidate } else { i }
      push(line_start, cut, line_x)
      line_start = cut
      line_x = glyphs[cut].x
      candidate = -1
      // 断在更早的位置时，剩下的字形可能仍然超宽，重新检查当前字形
      continue
    }
    i += 1
  }
  push(line_start, n, line_x)
  lines
}
