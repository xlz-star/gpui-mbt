// 标签（小块状文字），移植自 gpui-kit 的 `tag.rs`（Apache-2.0）。

///|
#derive(Eq, Debug)
pub(all) enum TagVariant {
  Primary
  Secondary
  Danger
  Success
  Warning
  Info
  /// Tailwind 色系名（`blue`、`emerald`……），浅色主题用 50 / 200 / 600 级，
  /// 深色主题用 950 / 800 / 300 级
  Color(String)
  Custom(color~ : @scene.Rgba, foreground~ : @scene.Rgba, border~ : @scene.Rgba)
}

///|
/// Tailwind 色系 `name` 的 `scale` 级颜色；不认识的色系退回中性灰。
fn palette_color(name : String, scale : Int32) -> @scene.Rgba {
  match parse_color("\{name}-\{scale}") {
    Some(color) => color
    None => parse_color("neutral-\{scale}").unwrap_or(@scene.transparent)
  }
}

///|
fn TagVariant::bg(self : TagVariant) -> @scene.Rgba {
  let theme = Theme::global()
  let c = theme.colors
  match self {
    Primary => c.primary
    Secondary => c.secondary
    Danger => c.danger
    Success => c.success
    Warning => c.warning
    Info => c.info
    Color(name) =>
      if theme.is_dark() {
        palette_color(name, 950).opacity(0.5)
      } else {
        palette_color(name, 50)
      }
    Custom(color~, ..) => color
  }
}

///|
fn TagVariant::border(self : TagVariant) -> @scene.Rgba {
  let theme = Theme::global()
  let c = theme.colors
  match self {
    Primary => c.primary
    Secondary => c.border
    Danger => c.danger
    Success => c.success
    Warning => c.warning
    Info => c.info
    Color(name) =>
      if theme.is_dark() {
        palette_color(name, 800).opacity(0.5)
      } else {
        palette_color(name, 200)
      }
    Custom(border~, ..) => border
  }
}

///|
fn TagVariant::fg(self : TagVariant, outline : Bool) -> @scene.Rgba {
  let theme = Theme::global()
  let c = theme.colors
  match self {
    Primary => if outline { c.primary } else { c.primary_foreground }
    Secondary =>
      if outline {
        c.muted_foreground
      } else {
        c.secondary_foreground
      }
    Danger => if outline { c.danger } else { c.danger_foreground }
    Success => if outline { c.success } else { c.success_foreground }
    Warning => if outline { c.warning } else { c.warning_foreground }
    Info => if outline { c.info } else { c.info_foreground }
    Color(name) => palette_color(name, if theme.is_dark() { 300 } else { 600 })
    Custom(foreground~, ..) => foreground
  }
}

///|
pub struct Tag {
  priv children : Array[@ui.AnyElement]
  priv mut variant : TagVariant
  priv mut outline : Bool
  priv mut size : Size
  priv mut rounded : Float?
}

///|
/// 次要样式的标签。
pub fn Tag::new() -> Tag {
  {
    children: [],
    variant: Secondary,
    outline: false,
    size: Medium,
    rounded: None,
  }
}

///|
pub fn Tag::with_variant(self : Tag, variant : TagVariant) -> Tag {
  self.variant = variant
  self
}

///|
pub fn Tag::primary(self : Tag) -> Tag {
  self.with_variant(Primary)
}

///|
pub fn Tag::secondary(self : Tag) -> Tag {
  self.with_variant(Secondary)
}

///|
pub fn Tag::danger(self : Tag) -> Tag {
  self.with_variant(Danger)
}

///|
pub fn Tag::success(self : Tag) -> Tag {
  self.with_variant(Success)
}

///|
pub fn Tag::warning(self : Tag) -> Tag {
  self.with_variant(Warning)
}

///|
pub fn Tag::info(self : Tag) -> Tag {
  self.with_variant(Info)
}

///|
/// Tailwind 色系的标签，见 `TagVariant::Color`。
pub fn Tag::color(self : Tag, name : String) -> Tag {
  self.with_variant(Color(name))
}

///|
/// 透明底，只有边框和文字有颜色。
pub fn Tag::outline(self : Tag) -> Tag {
  self.outline = true
  self
}

///|
/// 圆角，默认取主题圆角（小号取一半）。
pub fn Tag::rounded(self : Tag, radius : Float) -> Tag {
  self.rounded = Some(radius)
  self
}

///|
pub fn Tag::with_size(self : Tag, size : Size) -> Tag {
  self.size = size
  self
}

///|
pub fn Tag::small(self : Tag) -> Tag {
  self.with_size(Small)
}

///|
pub fn Tag::large(self : Tag) -> Tag {
  self.with_size(Large)
}

///|
pub fn[E : @ui.IntoElement] Tag::child(self : Tag, child : E) -> Tag {
  self.children.push(child.into_any())
  self
}

///|
pub impl @ui.IntoElement for Tag with fn into_any(self) {
  @ui.component(self)
}

///|
pub impl @ui.RenderOnce for Tag with fn render(self, _window, _app) {
  let theme = Theme::global()
  let small = self.size is (XSmall | Small)
  let radius = match self.rounded {
    Some(r) => r
    None => if small { theme.radius / 2.0 } else { theme.radius }
  }
  let text_size = match self.size {
    XSmall | Small => rem(0.625)
    Large => rem(0.875)
    _ => rem(0.75)
  }
  let tag = h_flex()
    .flex_none()
    .border(1.0)
    .text_size(text_size)
    .line_height(text_size * 1.25)
    .bg(if self.outline { @scene.transparent } else { self.variant.bg() })
    .text_color(self.variant.fg(self.outline))
    .border_color(self.variant.border())
    .rounded(radius)
    .children(self.children)
  if small {
    tag.px(rem(0.375)).py(rem(0.125)) |> ignore
  } else {
    tag.px(rem(0.625)).py(rem(0.25)) |> ignore
  }
  tag.into_any()
}
