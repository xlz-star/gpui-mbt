// 提示条、提示气泡里的文字：纯文字，或者当作 Markdown 渲染。对应 gpui-kit 的
// `Text`（`String` 或 `TextView`）。

///|
/// 一段文字：`Plain` 原样显示，`Markdown` 解析后渲染（标题、列表、代码、
/// 链接、引用等，见 `@markdown`）。
#derive(Eq, Debug)
pub(all) enum RichText {
  Plain(String)
  Markdown(String)
}

///|
/// 原文。
pub fn RichText::source(self : RichText) -> String {
  match self {
    Plain(text) => text
    Markdown(source) => source
  }
}

///|
/// 解析好的 Markdown，按调用方的 id 跨帧保存：原文没变时不重新解析。
let markdown_docs : @ui.KeyedState[Ref[(String, @markdown.Markdown)]] = @ui.KeyedState::new()

///|
/// 画出这段文字。`id` 在同一个父元素下要唯一（Markdown 的解析结果按它保存）。
/// `color` 是文字颜色，`size` 和 `line_height` 是字号和行高，`paragraph_gap`
/// 是 Markdown 段落之间的距离（gpui-kit 的 `TextViewStyle::paragraph_gap`）。
/// 要在 `render` 里调用（需要 `window`）。
pub fn RichText::render(
  self : RichText,
  window : @ui.Window,
  id : String,
  color : @scene.Rgba,
  size : Float,
  line_height : Float,
  paragraph_gap : Float,
) -> @ui.AnyElement {
  match self {
    Plain(text) => @ui.text(text).into_any()
    Markdown(source) => {
      let slot = window.use_keyed_state(markdown_docs, id + "#markdown", () => {
        Ref((source, @markdown.Markdown::new(source)))
      })
      if slot.val.0 != source {
        slot.val = (source, @markdown.Markdown::new(source))
      }
      let c = Theme::global().colors
      let style : @markdown.MarkdownStyle = {
        text: color,
        muted: color.opacity(0.7),
        link: c.link,
        code: color,
        code_background: color.opacity(0.12),
        block_background: color.opacity(0.08),
        border: c.border,
        font_size: size,
        line_height,
        code_font_size: size * 0.93,
        code_line_height: line_height,
        block_gap: paragraph_gap,
      }
      slot.val.1.render(style).into_any()
    }
  }
}
