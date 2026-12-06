// 标签栏，移植自 gpui-kit 的 `tab/tab.rs`、`tab_bar.rs`（Apache-2.0）的
// 五种样式：Tab（浏览器式）、Outline、Pill、Segmented（分段控件）、
// Underline。gpui-kit 里选中标记会滑到新标签，这里直接切换。选中项由调用方
// 保存，点击标签或在标签栏里按左右方向键时调用 `on_click(下标)`。

///|
#derive(Eq, Debug)
pub(all) enum TabVariant {
  Tab
  Outline
  Pill
  Segmented
  Underline
}

///|
priv struct TabStyle {
  fg : @scene.Rgba
  bg : @scene.Background
  inner_bg : @scene.Background
  border_color : @scene.Rgba
  shadow : Bool
}

///|
fn TabVariant::height(self : TabVariant, size : Size) -> Float {
  let underline = self is Underline
  match size {
    XSmall => if underline { 26.0 } else { 20.0 }
    Small => if underline { 30.0 } else { 24.0 }
    Large => if underline { 44.0 } else { 36.0 }
    _ => if underline { 36.0 } else { 32.0 }
  }
}

///|
fn TabVariant::inner_height(self : TabVariant, size : Size) -> Float {
  match (size, self) {
    (XSmall, Segmented) => 16.0
    (XSmall, Underline) => 20.0
    (XSmall, _) => 18.0
    (Small, Segmented) => 18.0
    (Small, _) => 22.0
    (Large, Segmented) => 28.0
    (Large, Underline) => 32.0
    (Large, _) => 36.0
    (_, Tab) => 30.0
    (_, Segmented) => 24.0
    (_, _) => 26.0
  }
}

///|
fn TabVariant::padding_x(self : TabVariant, size : Size) -> Float {
  if self is Underline {
    return 0.0
  }
  match size {
    XSmall => 8.0
    Small => 10.0
    Large => 16.0
    _ => 12.0
  }
}

///|
/// 下划线样式里内层上下的留白（上，下）。
fn TabVariant::inner_margins(self : TabVariant, size : Size) -> (Float, Float) {
  if !(self is Underline) {
    return (0.0, 0.0)
  }
  match size {
    XSmall => (1.0, 2.0)
    Small => (2.0, 3.0)
    Large => (5.0, 6.0)
    _ => (3.0, 4.0)
  }
}

///|
fn TabVariant::radius(self : TabVariant, size : Size) -> Float {
  let theme = Theme::global()
  match self {
    Outline | Pill => theme.radius_full()
    Segmented =>
      match size {
        XSmall | Small => theme.radius
        _ => theme.radius_lg
      }
    _ => 0.0
  }
}

///|
fn TabVariant::style(
  self : TabVariant,
  selected : Bool,
  hovered : Bool,
  disabled : Bool,
) -> TabStyle {
  let c = Theme::global().colors
  let t = Theme::global().tokens
  let clear = @scene.transparent
  let clear_bg : @scene.Background = Solid(clear)
  let base = {
    fg: c.tab_foreground,
    bg: clear_bg,
    inner_bg: clear_bg,
    border_color: clear,
    shadow: false,
  }
  if disabled {
    return match self {
      Tab =>
        {
          ..base,
          fg: c.muted_foreground,
          border_color: if selected {
            c.border
          } else {
            clear
          },
        }
      Outline =>
        {
          ..base,
          fg: c.muted_foreground,
          border_color: if selected {
            c.primary
          } else {
            c.border
          },
        }
      Pill =>
        if selected {
          {
            ..base,
            fg: c.primary_foreground.opacity(0.5),
            bg: Solid(c.primary.opacity(0.5)),
          }
        } else {
          { ..base, fg: c.muted_foreground, }
        }
      Segmented =>
        {
          ..base,
          fg: c.muted_foreground,
          bg: t.tab_bar.background,
          inner_bg: if selected {
            t.background.background
          } else {
            clear_bg
          },
        }
      Underline =>
        {
          ..base,
          fg: c.muted_foreground,
          border_color: if selected {
            c.border
          } else {
            clear
          },
        }
    }
  }
  if selected {
    return match self {
      Tab =>
        {
          ..base,
          fg: c.tab_active_foreground,
          bg: t.tab_active.background,
          border_color: c.border,
        }
      Outline => { ..base, fg: c.primary, border_color: c.primary, }
      Pill => { ..base, fg: c.primary_foreground, bg: t.primary.background, }
      Segmented =>
        {
          ..base,
          fg: c.tab_active_foreground,
          inner_bg: t.background.background,
          shadow: true,
        }
      Underline =>
        { ..base, fg: c.tab_active_foreground, border_color: c.primary, }
    }
  }
  if hovered {
    return match self {
      Tab | Segmented | Underline => { ..base, fg: c.tab_active_foreground, }
      Outline =>
        {
          ..base,
          fg: c.secondary_foreground,
          bg: t.secondary_hover.background,
          border_color: c.border,
        }
      Pill =>
        { ..base, fg: c.secondary_foreground, bg: t.secondary.background, }
    }
  }
  match self {
    Outline => { ..base, border_color: c.border, }
    Pill => { ..base, fg: c.foreground, }
    _ => base
  }
}

///|
/// 一个标签：文字，可带图标，可禁用。
pub struct Tab {
  priv label : String
  priv mut icon : @icons.IconName?
  priv mut disabled : Bool
}

///|
pub fn Tab::new(label : String) -> Tab {
  { label, icon: None, disabled: false, }
}

///|
pub fn Tab::icon(self : Tab, icon : @icons.IconName) -> Tab {
  self.icon = Some(icon)
  self
}

///|
pub fn Tab::disabled(self : Tab, disabled : Bool) -> Tab {
  self.disabled = disabled
  self
}

///|
pub struct TabBar {
  priv id : String
  priv tabs : Array[Tab]
  priv mut variant : TabVariant
  priv mut size : Size
  priv mut selected : Int32
  priv mut on_click : ((Int32, @ui.Window, @ui.App) -> Unit)?
}

///|
/// 新建标签栏，默认是 Tab 样式、选中第 0 个。
pub fn TabBar::new(id : String) -> TabBar {
  { id, tabs: [], variant: Tab, size: Medium, selected: 0, on_click: None, }
}

///|
pub fn TabBar::child(self : TabBar, tab : Tab) -> TabBar {
  self.tabs.push(tab)
  self
}

///|
pub fn TabBar::children(self : TabBar, tabs : Array[Tab]) -> TabBar {
  self.tabs.append(tabs)
  self
}

///|
pub fn TabBar::with_variant(self : TabBar, variant : TabVariant) -> TabBar {
  self.variant = variant
  self
}

///|
pub fn TabBar::outline(self : TabBar) -> TabBar {
  self.with_variant(Outline)
}

///|
pub fn TabBar::pill(self : TabBar) -> TabBar {
  self.with_variant(Pill)
}

///|
pub fn TabBar::segmented(self : TabBar) -> TabBar {
  self.with_variant(Segmented)
}

///|
pub fn TabBar::underline(self : TabBar) -> TabBar {
  self.with_variant(Underline)
}

///|
pub fn TabBar::with_size(self : TabBar, size : Size) -> TabBar {
  self.size = size
  self
}

///|
pub fn TabBar::small(self : TabBar) -> TabBar {
  self.with_size(Small)
}

///|
pub fn TabBar::large(self : TabBar) -> TabBar {
  self.with_size(Large)
}

///|
pub fn TabBar::selected_index(self : TabBar, index : Int32) -> TabBar {
  self.selected = index
  self
}

///|
pub fn TabBar::on_click(
  self : TabBar,
  handler : (Int32, @ui.Window, @ui.App) -> Unit,
) -> TabBar {
  self.on_click = Some(handler)
  self
}

///|
pub impl @ui.IntoElement for TabBar with fn into_any(self) {
  @ui.component(self)
}

///|
/// 从 `from` 起往 `step` 方向找下一个没禁用的标签，绕回开头。
fn TabBar::step(self : TabBar, from : Int32, step : Int32) -> Int32? {
  let n = self.tabs.length()
  for k in 1..<=n {
    let i = ((from + step * k) % n + n) % n
    if !self.tabs[i].disabled {
      return Some(i)
    }
  }
  None
}

///|
pub impl @ui.RenderOnce for TabBar with fn render(self, window, _app) {
  let theme = Theme::global()
  let c = theme.colors
  let variant = self.variant
  let size = self.size
  let text_size = match size {
    XSmall => rem(0.75)
    Large => rem(1.0)
    _ => rem(0.875)
  }
  let bar = h_flex()
    .id(self.id)
    .flex_none()
    .key_context("KitTabBar")
    .text_size(text_size)
    .line_height(text_size * 1.25)
    .font_weight(500)
  match variant {
    Tab =>
      bar.bg(theme.tokens.tab_bar).border_b(1.0).border_color(c.border)
      |> ignore
    Outline => bar.gap(8.0) |> ignore
    Pill => bar.gap(4.0) |> ignore
    Segmented => {
      let padding_x : Float = match size {
        XSmall => 2.0
        Small => 3.0
        _ => 4.0
      }
      bar
      .bg(theme.tokens.tab_bar_segmented)
      .px(padding_x)
      .gap(2.0)
      .rounded(variant.radius(size))
      |> ignore
    }
    Underline =>
      bar.gap(
        match size {
          XSmall => 10.0
          Small => 12.0
          Large => 20.0
          _ => 16.0
        },
      )
      |> ignore
  }
  let handles = window.with_element_id(Some(self.id), () => {
    self.tabs.mapi((i, _) => window.use_focus_handle("tab-\{i}"))
  })
  let radius = variant.radius(size)
  let (margin_top, margin_bottom) = variant.inner_margins(size)
  for i, tab in self.tabs {
    let selected = i == self.selected
    let style = variant.style(selected, false, tab.disabled)
    let outer = h_flex()
      .id("tab-\{i}")
      .flex_none()
      .h(variant.height(size))
      .bg(style.bg)
      .text_color(style.fg)
      .border_color(style.border_color)
      .rounded(radius)
    match variant {
      Tab => outer.border_l(1.0).border_r(1.0) |> ignore
      Outline => outer.border(1.0) |> ignore
      Underline => outer.border_b(2.0) |> ignore
      _ => ()
    }
    let inner = h_flex()
      .h(variant.inner_height(size))
      .px(variant.padding_x(size))
      .gap(rem(0.375))
      .bg(style.inner_bg)
      .rounded(if variant is Segmented { (radius - 2.0).max(0.0) } else { 0.0 })
      .mt(margin_top)
      .mb(margin_bottom)
    if style.shadow {
      raised_shadow(inner) |> ignore
    }
    if tab.icon is Some(icon) {
      inner.child(@icons.icon(icon).size(size.icon_size())) |> ignore
    }
    inner.child(tab.label) |> ignore
    outer.child(inner) |> ignore
    if !tab.disabled {
      if !selected {
        let hovered = variant.style(false, true, false)
        outer.hover(s => {
          s
          .bg(hovered.bg)
          .text_color(hovered.fg)
          .border_color(hovered.border_color)
        })
        |> ignore
      }
      let focus = handles[i].tab_stop(selected)
      outer.track_focus(focus) |> ignore
      if self.on_click is Some(on_click) {
        outer.on_click((_, window, app) => on_click(i, window, app)) |> ignore
      }
      if focus.is_focus_visible(window) {
        focus_ring(outer, radius~) |> ignore
      }
    }
    bar.child(outer) |> ignore
  }
  if self.on_click is Some(on_click) {
    let go = (direction : Int32) => {
      (window : @ui.Window, app : @ui.App) => {
        if self.step(self.selected, direction) is Some(next) {
          handles[next].focus(window)
          on_click(next, window, app)
        }
      }
    }
    bar.on_action(select_next, go(1)).on_action(select_prev, go(-1)) |> ignore
  }
  bar.into_any()
}
