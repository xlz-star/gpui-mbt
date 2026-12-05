///|
/// 文字元素：单一样式，样式和颜色继承自祖先元素；宽度受限时自动换行。
struct Text {
  content : String
  mut resolved : ResolvedText
  mut layout : @text.TextLayout?
}

///|
pub fn text(content : String) -> Text {
  { content, resolved: default_text, layout: None, }
}

///|
pub impl IntoElement for Text with fn into_any(self) {
  AnyElement::new(self)
}

///|
pub extend Text with IntoElement::{into_any}

///|
/// 字符串直接作为文字子元素。
pub impl IntoElement for String with fn into_any(self) {
  AnyElement::new(text(self))
}

///|
pub impl Element for Text with fn request_layout(self, window) {
  let resolved = window.text_style()
  self.resolved = resolved
  let text_system = window.text_system()
  let content = self.content
  window.request_measured_layout(
    Style::new(),
    (known_width, known_height, available_width, _) => {
      let wrap_width = match known_width {
        Some(w) => Some(w)
        None =>
          match available_width {
            Definite(w) => Some(w)
            // 在每个断点都换行，得到最长的不可断片段宽度
            MinContent => Some(0.0)
            MaxContent => None
          }
      }
      let layout = text_system.layout(content, resolved.style, wrap_width?)
      // 向上取整：布局会把尺寸取整，宽度被截短会在绘制时多折出一行
      (
        known_width.unwrap_or(layout.width().ceil()),
        known_height.unwrap_or(layout.height().ceil()),
      )
    },
    key=text_measure_key(content, resolved.style),
  )
}

///|
/// 文字的测量结果只取决于内容和文字样式（颜色不影响尺寸）。
fn text_measure_key(content : String, style : @text.TextStyle) -> String {
  "\{style.font_size}\u{1}\{style.line_height}\u{1}\{style.weight}\u{1}\{style.family}\u{1}\{content}"
}

///|
pub impl Element for Text with fn prepaint(self, bounds, window) {
  self.layout = Some(
    window
    .text_system()
    .layout(self.content, self.resolved.style, wrap_width=bounds.width),
  )
}

///|
pub impl Element for Text with fn paint(self, bounds, window) {
  if self.layout is Some(layout) {
    window.paint_text(layout, bounds.x, bounds.y, self.resolved.color)
  }
}
