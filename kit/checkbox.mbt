// 复选框，移植自 gpui-kit 的 `checkbox.rs`（Apache-2.0）：方框 + 标签，
// 勾和横线按弹簧淡入淡出。选中状态由调用方保存，点击或获得焦点时按空格
// 调用 `on_click(下一个状态)`。

///|
pub struct Checkbox {
  priv id : String
  priv mut label : String?
  priv children : Array[@ui.AnyElement]
  priv mut checked : Bool
  priv mut indeterminate : Bool
  priv mut disabled : Bool
  priv mut size : Size
  priv mut focus_ring : Bool
  priv mut tab_stop : Bool
  priv mut tooltip : String?
  priv mut on_click : ((Bool, @ui.Window, @ui.App) -> Unit)?
}

///|
/// 新建复选框。`id` 在同一个父元素下要唯一。
pub fn Checkbox::new(id : String) -> Checkbox {
  {
    id,
    label: None,
    children: [],
    checked: false,
    indeterminate: false,
    disabled: false,
    size: Medium,
    focus_ring: true,
    tab_stop: true,
    tooltip: None,
    on_click: None,
  }
}

///|
pub fn Checkbox::label(self : Checkbox, label : String) -> Checkbox {
  self.label = Some(label)
  self
}

///|
/// 标签下面的说明等任意子元素。
pub fn[E : @ui.IntoElement] Checkbox::child(
  self : Checkbox,
  child : E,
) -> Checkbox {
  self.children.push(child.into_any())
  self
}

///|
pub fn Checkbox::checked(self : Checkbox, checked : Bool) -> Checkbox {
  self.checked = checked
  self
}

///|
/// 半选（显示横线），优先于 `checked`。点击后变成选中。
pub fn Checkbox::indeterminate(
  self : Checkbox,
  indeterminate : Bool,
) -> Checkbox {
  self.indeterminate = indeterminate
  self
}

///|
pub fn Checkbox::disabled(self : Checkbox, disabled : Bool) -> Checkbox {
  self.disabled = disabled
  self
}

///|
pub fn Checkbox::with_size(self : Checkbox, size : Size) -> Checkbox {
  self.size = size
  self
}

///|
pub fn Checkbox::small(self : Checkbox) -> Checkbox {
  self.with_size(Small)
}

///|
pub fn Checkbox::large(self : Checkbox) -> Checkbox {
  self.with_size(Large)
}

///|
pub fn Checkbox::focus_ring(self : Checkbox, enabled : Bool) -> Checkbox {
  self.focus_ring = enabled
  self
}

///|
pub fn Checkbox::tab_stop(self : Checkbox, tab_stop : Bool) -> Checkbox {
  self.tab_stop = tab_stop
  self
}

///|
pub fn Checkbox::tooltip(self : Checkbox, tooltip : String) -> Checkbox {
  self.tooltip = Some(tooltip)
  self
}

///|
/// 点击或按空格时调用，参数是下一个状态（半选时为真）。
pub fn Checkbox::on_click(
  self : Checkbox,
  handler : (Bool, @ui.Window, @ui.App) -> Unit,
) -> Checkbox {
  self.on_click = Some(handler)
  self
}

///|
pub impl @ui.IntoElement for Checkbox with fn into_any(self) {
  @ui.component(self)
}

///|
/// 方框、圆框的边长。
fn indicator_size(size : Size) -> Float {
  match size {
    XSmall => rem(0.75)
    Small => rem(0.875)
    Large => rem(1.125)
    _ => rem(1.0)
  }
}

///|
let check_marks : @ui.KeyedState[@icons.IconName] = @ui.KeyedState::new()

///|
/// 方框、圆框里的勾：按弹簧淡入淡出；淡出期间保留原来的图标，不会一取消
/// 勾选就消失。
fn check_mark(
  id : String,
  size : Size,
  mark : @icons.IconName?,
  disabled : Bool,
  window : @ui.Window,
) -> @ui.Div {
  let theme = Theme::global()
  let shown = window.use_keyed_state(check_marks, id + "#mark-icon", () => {
    mark.unwrap_or(Check)
  })
  let shown = match mark {
    Some(name) if name != shown => {
      window.set_keyed_state(check_marks, id + "#mark-icon", name)
      name
    }
    _ => shown
  }
  let opacity = window.spring(
    id + "#mark",
    if mark is Some(_) {
      Float::from_double(1.0)
    } else {
      0.0
    },
    theme.motion.spring_control,
  )
  let mark_size = match size {
    XSmall => rem(0.5)
    Small => rem(0.625)
    Large => rem(0.875)
    _ => rem(0.75)
  }
  let color = if disabled {
    theme.colors.primary_foreground.opacity(0.5)
  } else {
    theme.colors.primary_foreground
  }
  let holder = @ui.div().absolute().top(1.0).left(1.0).size(mark_size)
  if opacity > 0.0 {
    holder
    .opacity(opacity)
    .child(@icons.icon(shown).size(mark_size).text_color(color))
    |> ignore
  }
  holder
}

///|
pub impl @ui.RenderOnce for Checkbox with fn render(self, window, _app) {
  let theme = Theme::global()
  let c = theme.colors
  let filled = self.indeterminate || self.checked
  let has_content = self.label is Some(_) || !self.children.is_empty()
  let box_size = indicator_size(self.size)
  let text_size = match self.size {
    Px(_) => Size::Medium.input_text_size()
    size => size.input_text_size()
  }
  let root = h_flex()
    .id(self.id)
    .gap(rem(0.5))
    .items_start()
    .text_size(text_size)
    .line_height(text_size)
    .text_color(if self.disabled { c.muted_foreground } else { c.foreground })
    .rounded(theme.radius * 0.5)
  let indicator = @ui.div()
    .size(box_size)
    .flex_none()
    .border(1.0)
    .rounded(theme.radius.min(4.0))
  if has_content {
    indicator.mt(box_size * 0.125) |> ignore
  }
  if self.disabled {
    let faded = if filled {
      c.primary.opacity(0.5)
    } else {
      c.input.opacity(0.5)
    }
    indicator.border_color(faded) |> ignore
    if filled {
      indicator.bg(faded) |> ignore
    } else {
      indicator.bg(theme.input_background()) |> ignore
    }
  } else if filled {
    indicator.border_color(c.primary).bg(theme.tokens.primary) |> ignore
  } else {
    indicator.border_color(c.input).bg(theme.input_background()) |> ignore
  }
  let mark : @icons.IconName? = if self.indeterminate {
    Some(Minus)
  } else if self.checked {
    Some(Check)
  } else {
    None
  }
  indicator.child(check_mark(self.id, self.size, mark, self.disabled, window))
  |> ignore
  root.child(indicator) |> ignore
  if has_content {
    let column = v_flex()
      .flex_1()
      .min_w(0.0)
      .overflow_hidden()
      .line_height(text_size * 1.25)
      .gap(rem(0.25))
    if self.label is Some(label) {
      column.child(label) |> ignore
    }
    root.child(column.children(self.children)) |> ignore
  }
  if !self.disabled {
    let focus = window.use_focus_handle(self.id).tab_stop(self.tab_stop)
    root.track_focus(focus).key_context("KitToggle") |> ignore
    if self.on_click is Some(handler) {
      let next = self.indeterminate || !self.checked
      root
      .on_click((_, window, app) => handler(next, window, app))
      .on_action(toggle, (window, app) => handler(next, window, app))
      |> ignore
    }
    if self.focus_ring && focus.is_focus_visible(window) {
      focus_ring(root, radius=theme.radius * 0.5) |> ignore
    }
  }
  match self.tooltip {
    Some(text) => with_tooltip(root, self.id, text, window).into_any()
    None => root.into_any()
  }
}
