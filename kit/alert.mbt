// 提示条，移植自 gpui-kit 的 `alert.rs`（Apache-2.0）：图标、标题、正文，
// 可以带关闭按钮；`banner` 是贴边的横幅样式（没有圆角、不显示标题）。
// gpui-kit 的正文支持 Markdown，这里是纯文字。

///|
#derive(Eq, Debug)
pub(all) enum AlertVariant {
  Default
  Info
  Success
  Warning
  Error
}

///|
fn AlertVariant::fg(self : AlertVariant) -> @scene.Rgba {
  let c = Theme::global().colors
  match self {
    Default => c.foreground
    Info => c.info
    Success => c.success
    Warning => c.warning
    Error => c.danger
  }
}

///|
fn AlertVariant::bg(self : AlertVariant) -> @scene.Rgba {
  let c = Theme::global().colors
  match self {
    Default => c.background
    Info => mix_oklab(c.info, transparent_white, 0.04)
    Success => mix_oklab(c.success, transparent_white, 0.04)
    Warning => mix_oklab(c.warning, transparent_white, 0.04)
    Error => mix_oklab(c.danger, transparent_white, 0.04)
  }
}

///|
fn AlertVariant::border(self : AlertVariant) -> @scene.Rgba {
  let c = Theme::global().colors
  match self {
    Default => c.border
    Info => mix_oklab(c.info, transparent_white, 0.3)
    Success => mix_oklab(c.success, transparent_white, 0.3)
    Warning => mix_oklab(c.warning, transparent_white, 0.3)
    Error => mix_oklab(c.danger, transparent_white, 0.3)
  }
}

///|
fn AlertVariant::icon(self : AlertVariant) -> @icons.IconName {
  match self {
    Default | Info => Info
    Success => CircleCheck
    Warning => TriangleExclamationPoint
    Error => CircleX
  }
}

///|
pub struct Alert {
  priv id : String
  priv message : String
  priv mut variant : AlertVariant
  priv mut title : String?
  priv mut icon : @icons.IconName?
  priv mut size : Size
  priv mut banner : Bool
  priv mut on_close : ((@ui.Window, @ui.App) -> Unit)?
}

///|
pub fn Alert::new(id : String, message : String) -> Alert {
  {
    id,
    message,
    variant: Default,
    title: None,
    icon: None,
    size: Medium,
    banner: false,
    on_close: None,
  }
}

///|
pub fn Alert::info(id : String, message : String) -> Alert {
  Alert::new(id, message).with_variant(Info)
}

///|
pub fn Alert::success(id : String, message : String) -> Alert {
  Alert::new(id, message).with_variant(Success)
}

///|
pub fn Alert::warning(id : String, message : String) -> Alert {
  Alert::new(id, message).with_variant(Warning)
}

///|
pub fn Alert::error(id : String, message : String) -> Alert {
  Alert::new(id, message).with_variant(Error)
}

///|
pub fn Alert::with_variant(self : Alert, variant : AlertVariant) -> Alert {
  self.variant = variant
  self
}

///|
pub fn Alert::title(self : Alert, title : String) -> Alert {
  self.title = Some(title)
  self
}

///|
/// 换一个图标，默认按样式取（信息、对勾、三角、叉）。
pub fn Alert::icon(self : Alert, icon : @icons.IconName) -> Alert {
  self.icon = Some(icon)
  self
}

///|
pub fn Alert::with_size(self : Alert, size : Size) -> Alert {
  self.size = size
  self
}

///|
pub fn Alert::small(self : Alert) -> Alert {
  self.with_size(Small)
}

///|
pub fn Alert::large(self : Alert) -> Alert {
  self.with_size(Large)
}

///|
/// 横幅样式：没有圆角，内容垂直居中，不显示标题。
pub fn Alert::banner(self : Alert) -> Alert {
  self.banner = true
  self
}

///|
/// 显示关闭按钮，点了调用 `handler`（由调用方把提示条去掉）。
pub fn Alert::on_close(
  self : Alert,
  handler : (@ui.Window, @ui.App) -> Unit,
) -> Alert {
  self.on_close = Some(handler)
  self
}

///|
pub impl @ui.IntoElement for Alert with fn into_any(self) {
  @ui.component(self)
}

///|
pub impl @ui.RenderOnce for Alert with fn render(self, _window, _app) {
  let theme = Theme::global()
  let (radius, padding_x, padding_y, gap) : (Float, Float, Float, Float) = match
    self.size {
    XSmall => (theme.radius, 12.0, 6.0, 6.0)
    Small => (theme.radius, 12.0, 8.0, 6.0)
    Large => (theme.radius_lg, 20.0, 14.0, 12.0)
    _ => (theme.radius, 16.0, 10.0, 12.0)
  }
  let bg = self.variant.bg()
  let text_size = rem(0.875)
  let root = h_flex()
    .id(self.id)
    .w_full()
    .text_color(self.variant.fg())
    .bg(bg)
    .px(padding_x)
    .py(padding_y)
    .gap(gap)
    .justify_between()
    .text_size(text_size)
    .line_height(text_size * 1.5)
    .border(1.0)
    .border_color(self.variant.border())
  if !self.banner {
    root.rounded(radius).items_start() |> ignore
  }
  let icon = @ui.div()
    .flex_none()
    .child(@icons.icon(self.icon.unwrap_or(self.variant.icon())))
  if !self.banner {
    // 图标和第一行文字对齐
    icon.mt((text_size * 1.5 - 16.0) / 2.0) |> ignore
  }
  let body = v_flex().flex_1().min_w(0.0).overflow_hidden()
  if !self.banner && self.title is Some(title) {
    body.child(@ui.div().w_full().truncate().font_weight(600).child(title))
    |> ignore
  }
  body.child(self.message) |> ignore
  let content = h_flex().flex_1().min_w(0.0).gap(gap).child(icon).child(body)
  if !self.banner {
    content.items_start() |> ignore
  }
  root.child(content) |> ignore
  if self.on_close is Some(handler) {
    root.child(
      @ui.div()
      .id("close")
      .flex_none()
      .p(rem(0.125))
      .rounded(theme.radius)
      .hover(s => s.bg(bg.opacity(0.8)))
      .active(s => s.bg(bg.opacity(0.9)))
      .on_click((_, window, app) => handler(window, app))
      .child(@icons.icon(X).size(Size::Medium.icon_size())),
    )
    |> ignore
  }
  root.into_any()
}
