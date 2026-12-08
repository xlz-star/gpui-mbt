// 文字叶子的测量：GPUI 文本元素（gpui-pre 0.3.15 src/elements/text.rs 的
// TextMeasure::measure，外加 src/taffy.rs 的 snap_measured_size_to_device_pixels）
// 的确定性替身。和 Rust 一侧（tools/taffy_conformance/src/text.rs）是同一段计算，两边
// 都按双精度算，运算顺序相同。
//
// - 已知的宽度和高度都给了：原样返回。
// - 折行宽度：已知的宽度，其次是确定的可用宽度；最小内容宽度和最大内容宽度都不限宽，
//   整段排成一行。
// - 词逐个放进当前行，放不下就换行；宽度是各行宽度的最大值，高度是行数乘行高。
// - 两个方向都向上取整到整像素（GPUI 在缩放系数 1 下的做法）。

///|
/// 一次布局用例里的文字叶子：每个词的宽度、词间距、行高（像素）。
pub(all) struct Text {
  words : Array[Double]
  space : Double
  line_height : Double
}

///|
fn text_measure(
  known : @geometry.Size[Double?],
  available : @geometry.Size[@geometry.AvailableSpace],
  text : Text,
) -> @geometry.Size[Double] {
  let wrap : Double? = match known.width {
    Some(w) => Some(w)
    None =>
      match available.width {
        @geometry.AvailDefinite(v) => Some(v)
        @geometry.AvailMinContent | @geometry.AvailMaxContent => None
      }
  }
  let mut line = 0.0
  let mut on_line = 0
  let mut rows = 0
  let mut widest = 0.0
  for w in text.words {
    if on_line > 0 && wrap is Some(m) && line + text.space + w > m {
      widest = Double::max(widest, line)
      rows += 1
      line = w
      on_line = 1
    } else {
      line = if on_line == 0 { w } else { line + text.space + w }
      on_line += 1
    }
  }
  if on_line > 0 || rows == 0 {
    widest = Double::max(widest, line)
    rows += 1
  }
  let width = match known.width {
    Some(w) => w
    None => widest.ceil()
  }
  let height = match known.height {
    Some(h) => h
    None => rows.to_double() * text.line_height
  }
  {
    width: Double::max(width, 0.0).ceil(),
    height: Double::max(height, 0.0).ceil(),
  }
}
