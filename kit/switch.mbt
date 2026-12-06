// 开关，移植自 gpui-kit 的 `switch.rs`（Apache-2.0）：圆角轨道里的滑块按
// 弹簧滑到另一端。状态由调用方保存，点击或按空格时调用 `on_click(下一个状态)`。

///|
/// 标签在开关的哪一边。
#derive(Eq, Debug)
pub(all) enum LabelSide {
  Left
  Right
}

///|
pub struct Switch {
  priv id : String
  priv mut label : String?
  priv mut label_side : LabelSide
  priv mut checked : Bool
  priv mut disabled : Bool
  priv mut size : Size
  priv mut color : @scene.Rgba?
  priv mut focus_ring : Bool
  priv mut tab_stop : Bool
  priv mut tooltip : String?
  priv mut on_click : ((Bool, @ui.Window, @ui.App) -> Unit)?
}

///|
/// 新建开关。`id` 在同一个父元素下要唯一。
pub fn Switch::new(id : String) -> Switch {
  {
    id,
    label: None,
    label_side: Right,
    checked: false,
    disabled: false,
    size: Medium,
    color: None,
    focus_ring: true,
    tab_stop: true,
    tooltip: None,
    on_click: None,
  }
}

///|
pub fn Switch::label(self : Switch, label : String) -> Switch {
  self.label = Some(label)
  self
}

///|
pub fn Switch::label_side(self : Switch, side : LabelSide) -> Switch {
  self.label_side = side
  self
}

///|
pub fn Switch::checked(self : Switch, checked : Bool) -> Switch {
  self.checked = checked
  self
}

///|
pub fn Switch::disabled(self : Switch, disabled : Bool) -> Switch {
  self.disabled = disabled
  self
}

///|
pub fn Switch::with_size(self : Switch, size : Size) -> Switch {
  self.size = size
  self
}

///|
pub fn Switch::small(self : Switch) -> Switch {
  self.with_size(Small)
}

///|
pub fn Switch::large(self : Switch) -> Switch {
  self.with_size(Large)
}

///|
/// 打开时轨道的颜色，默认是主题的主色。
pub fn Switch::color(self : Switch, color : @scene.Rgba) -> Switch {
  self.color = Some(color)
  self
}

///|
pub fn Switch::focus_ring(self : Switch, enabled : Bool) -> Switch {
  self.focus_ring = enabled
  self
}

///|
pub fn Switch::tab_stop(self : Switch, tab_stop : Bool) -> Switch {
  self.tab_stop = tab_stop
  self
}

///|
pub fn Switch::tooltip(self : Switch, tooltip : String) -> Switch {
  self.tooltip = Some(tooltip)
  self
}

///|
pub fn Switch::on_click(
  self : Switch,
  handler : (Bool, @ui.Window, @ui.App) -> Unit,
) -> Switch {
  self.on_click = Some(handler)
  self
}

///|
pub impl @ui.IntoElement for Switch with fn into_any(self) {
  @ui.component(self)
}

///|
pub impl @ui.RenderOnce for Switch with fn render(self, window, _app) {
  let theme = Theme::global()
  let c = theme.colors
  let checked = self.checked
  let on_color : @scene.Background = match self.color {
    Some(color) => Solid(color)
    None => theme.tokens.primary.background
  }
  let track_color = if checked {
    on_color
  } else {
    theme.tokens.switch.background
  }
  let track_color = if self.disabled {
    track_color.opacity(0.5)
  } else {
    track_color
  }
  let (width, height) : (Float, Float) = match self.size {
    XSmall | Small => (28.0, 16.0)
    Large => (44.0, 24.0)
    _ => (36.0, 20.0)
  }
  let thumb_size : Float = match self.size {
    XSmall | Small => 12.0
    Large => 20.0
    _ => 16.0
  }
  let inset : Float = 2.0
  let radius = if theme.radius >= 4.0 { height } else { theme.radius }
  let thumb_x = window.spring(
    self.id + "#thumb",
    if checked {
      width - thumb_size - inset * 2.0
    } else {
      0.0
    },
    theme.motion.spring_move,
  )
  let track = h_flex()
    .w(width)
    .h(height)
    .flex_none()
    .rounded(radius)
    .border(1.0)
    .border_color(@scene.transparent)
    .p(inset - 1.0)
    .bg(track_color)
    .child(
      @ui.div()
      .size(thumb_size)
      .flex_none()
      .rounded(radius)
      .bg(theme.tokens.switch_thumb)
      .translate(thumb_x, 0.0),
    )
  let root = h_flex()
    .id(self.id)
    .gap(rem(0.5))
    .items_start()
    .text_color(if self.disabled { c.muted_foreground } else { c.foreground })
  let label = match self.label {
    Some(text) => {
      let size = match self.size {
        Px(_) => Size::Medium
        size => size
      }
      Some(
        @ui.div()
        .min_w(0.0)
        .text_size(size.input_text_size())
        .line_height(height)
        .child(text),
      )
    }
    None => None
  }
  match (label, self.label_side) {
    (Some(label), Left) => root.child(label).child(track) |> ignore
    (Some(label), Right) => root.child(track).child(label) |> ignore
    (None, _) => root.child(track) |> ignore
  }
  if !self.disabled {
    let focus = window.use_focus_handle(self.id).tab_stop(self.tab_stop)
    root.track_focus(focus).key_context("KitToggle") |> ignore
    if self.on_click is Some(handler) {
      root
      .on_click((_, window, app) => handler(!checked, window, app))
      .on_action(toggle, (window, app) => handler(!checked, window, app))
      |> ignore
    }
    if self.focus_ring && focus.is_focus_visible(window) {
      focus_ring(track, radius~, border=1.0) |> ignore
    }
  }
  match self.tooltip {
    Some(text) => with_tooltip(root, self.id, text, window).into_any()
    None => root.into_any()
  }
}
