// 深色色板：背景接近黑色，侧栏和卡片浅一档；绿色是新增和完成，红色是删除
// 和出错，黄色是权限，蓝色是发送和进行中。

///|
/// 窗口背景色（对话区）。
pub let background : @scene.Rgba = @scene.rgb(0x0C0C0EU)

///|
/// 侧栏、右面板
let panel_bg : @scene.Rgba = @scene.rgb(0x131316U)

///|
/// 卡片、输入框
let surface : @scene.Rgba = @scene.rgb(0x1A1A1EU)

///|
/// 悬停、选中、用户消息气泡
let surface_hover : @scene.Rgba = @scene.rgb(0x26262BU)

///|
let border : @scene.Rgba = @scene.rgb(0x27272AU)

///|
let border_strong : @scene.Rgba = @scene.rgb(0x3F3F46U)

///|
let text_primary : @scene.Rgba = @scene.rgb(0xE4E4E7U)

///|
let text_muted : @scene.Rgba = @scene.rgb(0xA1A1AAU)

///|
let text_subtle : @scene.Rgba = @scene.rgb(0x71717AU)

///|
let accent : @scene.Rgba = @scene.rgb(0x3B82F6U)

///|
let accent_hover : @scene.Rgba = @scene.rgb(0x2563EBU)

///|
/// 蓝色、红色底上的文字和图标
let on_accent : @scene.Rgba = @scene.rgb(0xFFFFFFU)

///|
let success : @scene.Rgba = @scene.rgb(0x22C55EU)

///|
let danger : @scene.Rgba = @scene.rgb(0xEF4444U)

///|
let danger_hover : @scene.Rgba = @scene.rgb(0xDC2626U)

///|
let warning : @scene.Rgba = @scene.rgb(0xEAB308U)

///|
/// 选中文字的底色
let selection : @scene.Rgba = @scene.rgba(0x3B82F659U)

///|
/// 用户消息里的 `@` 引用和命令
let mention : @scene.Rgba = @scene.rgb(0x93C5FDU)

///|
/// agent 回复的 Markdown
let markdown_style : @markdown.MarkdownStyle = {
  text: text_primary,
  muted: text_muted,
  link: @scene.rgb(0x60A5FAU),
  code: text_primary,
  code_background: surface_hover,
  block_background: panel_bg,
  border,
  font_size: 14.0,
  line_height: 22.0,
  code_font_size: 13.0,
  code_line_height: 20.0,
  block_gap: 12.0,
}

///|
/// 代码的语法高亮配色（文件页、diff）
let syntax_theme : @highlight.Theme = @highlight.Theme::dark()
