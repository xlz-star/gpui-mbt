// 快捷键提示，移植自 gpui-kit 的 `kbd.rs`（Apache-2.0），按 macOS 的写法
// 显示：修饰键按 ⌃⌥⇧⌘ 的顺序用符号，字母大写，方向键、回车等用符号。

///|
pub struct Kbd {
  priv text : String
  priv mut outline : Bool
}

///|
/// 显示一个按键组合。
pub fn Kbd::new(keystroke : @ui.Keystroke) -> Kbd {
  { text: Kbd::format(keystroke), outline: false, }
}

///|
/// 按 `KeyBinding` 的写法解析（`cmd-shift-p`）后显示。
pub fn Kbd::parse(source : String) -> Kbd {
  Kbd::new(@ui.Keystroke::parse(source))
}

///|
/// 直接显示给定的文字，用于不是单个按键组合的提示（`⌘1–9`、`↑↓`）。
pub fn Kbd::label(text : String) -> Kbd {
  { text, outline: false, }
}

///|
/// 描边样式：背景色底加边框。
pub fn Kbd::outline(self : Kbd) -> Kbd {
  self.outline = true
  self
}

///|
/// 按键组合的 macOS 写法，例如 `cmd-shift-p` 为 `⇧⌘P`。
pub fn Kbd::format(keystroke : @ui.Keystroke) -> String {
  let m = keystroke.modifiers
  let out = StringBuilder()
  if m.control {
    out.write_string("⌃")
  }
  if m.alt {
    out.write_string("⌥")
  }
  if m.shift {
    out.write_string("⇧")
  }
  if m.platform {
    out.write_string("⌘")
  }
  let key = keystroke.key
  let name = match key {
    "space" => "Space"
    "backspace" | "delete" => "⌫"
    "escape" => "⎋"
    "enter" => "⏎"
    "tab" => "⇥"
    "pagedown" => "Page Down"
    "pageup" => "Page Up"
    "home" => "Home"
    "end" => "End"
    "left" => "←"
    "right" => "→"
    "up" => "↑"
    "down" => "↓"
    _ => key.to_upper()
  }
  out.write_string(name)
  out.to_string()
}

///|
pub impl @ui.IntoElement for Kbd with fn into_any(self) {
  @ui.component(self)
}

///|
pub impl @ui.RenderOnce for Kbd with fn render(self, _window, _app) {
  let theme = Theme::global()
  let c = theme.colors
  let text_size = rem(0.75)
  let kbd = h_flex()
    .flex_none()
    .justify_center()
    .text_color(c.muted_foreground)
    .bg(if self.outline { theme.tokens.background } else { theme.tokens.muted })
    .py(rem(0.125))
    .px(rem(0.25))
    .min_w(rem(1.25))
    .rounded(theme.radius / 2.0)
    .text_size(text_size)
    .line_height(text_size)
    .child(self.text)
  if self.outline {
    kbd.border(1.0).border_color(c.border) |> ignore
  }
  kbd.into_any()
}
