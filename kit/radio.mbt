// 单选框和单选组，移植自 gpui-kit 的 `radio.rs`（Apache-2.0）。单选组里
// 只有选中的那一项参与 Tab 切换，方向键在组内换选中项，焦点跟着走。

///|
pub struct Radio {
  priv id : String
  priv mut label : String?
  priv children : Array[@ui.AnyElement]
  priv mut checked : Bool
  priv mut disabled : Bool
  priv mut size : Size
  priv mut focus_ring : Bool
  priv mut tab_stop : Bool
  priv mut on_click : ((Bool, @ui.Window, @ui.App) -> Unit)?
}

///|
/// 新建单选框。`id` 在同一个父元素下要唯一。
pub fn Radio::new(id : String) -> Radio {
  {
    id,
    label: None,
    children: [],
    checked: false,
    disabled: false,
    size: Medium,
    focus_ring: true,
    tab_stop: true,
    on_click: None,
  }
}

///|
pub fn Radio::label(self : Radio, label : String) -> Radio {
  self.label = Some(label)
  self
}

///|
pub fn[E : @ui.IntoElement] Radio::child(self : Radio, child : E) -> Radio {
  self.children.push(child.into_any())
  self
}

///|
pub fn Radio::checked(self : Radio, checked : Bool) -> Radio {
  self.checked = checked
  self
}

///|
pub fn Radio::disabled(self : Radio, disabled : Bool) -> Radio {
  self.disabled = disabled
  self
}

///|
pub fn Radio::with_size(self : Radio, size : Size) -> Radio {
  self.size = size
  self
}

///|
pub fn Radio::small(self : Radio) -> Radio {
  self.with_size(Small)
}

///|
pub fn Radio::large(self : Radio) -> Radio {
  self.with_size(Large)
}

///|
pub fn Radio::focus_ring(self : Radio, enabled : Bool) -> Radio {
  self.focus_ring = enabled
  self
}

///|
pub fn Radio::tab_stop(self : Radio, tab_stop : Bool) -> Radio {
  self.tab_stop = tab_stop
  self
}

///|
/// 点击或按空格时调用，参数总是真（单选框只能选中，不能点掉）。
pub fn Radio::on_click(
  self : Radio,
  handler : (Bool, @ui.Window, @ui.App) -> Unit,
) -> Radio {
  self.on_click = Some(handler)
  self
}

///|
pub impl @ui.IntoElement for Radio with fn into_any(self) {
  @ui.component(self)
}

///|
pub impl @ui.RenderOnce for Radio with fn render(self, window, _app) {
  let theme = Theme::global()
  let c = theme.colors
  let checked = self.checked
  let disabled = self.disabled
  let has_content = self.label is Some(_) || !self.children.is_empty()
  let dot_size = indicator_size(self.size)
  let text_size = match self.size {
    Px(_) => Size::Medium.input_text_size()
    size => size.input_text_size()
  }
  let (border, bg) = if checked {
    (c.primary, c.primary)
  } else {
    (c.input, c.input.opacity(0.5))
  }
  let (border, bg) = if disabled {
    (border.opacity(0.5), bg.opacity(0.5))
  } else {
    (border, bg)
  }
  let root = h_flex()
    .id(self.id)
    .gap_x(rem(0.5))
    .items_start()
    .text_size(text_size)
    .line_height(text_size)
    .text_color(if disabled { c.muted_foreground } else { c.foreground })
    .rounded(theme.radius * 0.5)
  let indicator = @ui.div()
    .size(dot_size)
    .flex_none()
    .rounded(theme.radius_full())
    .border(1.0)
    .border_color(border)
    .bg(
      if !checked {
        @scene.Background::Solid(theme.input_background())
      } else if disabled {
        @scene.Background::Solid(bg)
      } else {
        theme.tokens.primary.background
      },
    )
    .child(
      check_mark(
        self.id,
        self.size,
        if checked {
          Some(Check)
        } else {
          None
        },
        disabled,
        window,
      ),
    )
  if has_content {
    indicator.mt(dot_size * 0.125) |> ignore
  }
  root.child(indicator) |> ignore
  if has_content {
    let column = v_flex()
      .flex_1()
      .min_w(0.0)
      .line_height(text_size * 1.25)
      .gap(rem(0.25))
    if self.label is Some(label) {
      column.child(label) |> ignore
    }
    root.child(column.children(self.children)) |> ignore
  }
  if !disabled {
    let focus = window.use_focus_handle(self.id).tab_stop(self.tab_stop)
    root.track_focus(focus).key_context("KitToggle") |> ignore
    if self.on_click is Some(handler) {
      root
      .on_click((_, window, app) => handler(true, window, app))
      .on_action(toggle, (window, app) => handler(true, window, app))
      |> ignore
    }
    if self.focus_ring && focus.is_focus_visible(window) {
      focus_ring(root, radius=theme.radius * 0.5) |> ignore
    }
  }
  root.into_any()
}

///|
/// 单选组：一组互斥的单选框，竖排（默认）或横排。选中项由调用方保存，
/// 点击某一项、或在组内按方向键时调用 `on_change(下标)`。
pub struct RadioGroup {
  priv id : String
  priv radios : Array[Radio]
  priv mut selected : Int32?
  priv mut horizontal : Bool
  priv mut disabled : Bool
  priv mut on_change : ((Int32, @ui.Window, @ui.App) -> Unit)?
}

///|
pub fn RadioGroup::new(id : String) -> RadioGroup {
  {
    id,
    radios: [],
    selected: None,
    horizontal: false,
    disabled: false,
    on_change: None,
  }
}

///|
pub fn RadioGroup::child(self : RadioGroup, radio : Radio) -> RadioGroup {
  self.radios.push(radio)
  self
}

///|
pub fn RadioGroup::children(
  self : RadioGroup,
  radios : Array[Radio],
) -> RadioGroup {
  self.radios.append(radios)
  self
}

///|
pub fn RadioGroup::selected_index(
  self : RadioGroup,
  index : Int32?,
) -> RadioGroup {
  self.selected = index
  self
}

///|
pub fn RadioGroup::horizontal(self : RadioGroup) -> RadioGroup {
  self.horizontal = true
  self
}

///|
pub fn RadioGroup::disabled(self : RadioGroup, disabled : Bool) -> RadioGroup {
  self.disabled = disabled
  self
}

///|
pub fn RadioGroup::on_change(
  self : RadioGroup,
  handler : (Int32, @ui.Window, @ui.App) -> Unit,
) -> RadioGroup {
  self.on_change = Some(handler)
  self
}

///|
pub impl @ui.IntoElement for RadioGroup with fn into_any(self) {
  @ui.component(self)
}

///|
/// 从 `from` 起往 `step` 方向找下一个没禁用的项，绕回开头；都禁用时为 `None`。
fn RadioGroup::step(self : RadioGroup, from : Int32, step : Int32) -> Int32? {
  let n = self.radios.length()
  for k in 1..<=n {
    let i = ((from + step * k) % n + n) % n
    if !self.radios[i].disabled {
      return Some(i)
    }
  }
  None
}

///|
pub impl @ui.RenderOnce for RadioGroup with fn render(self, window, _app) {
  let root = @ui.div().id(self.id).flex().key_context("KitRadioGroup")
  if self.horizontal {
    root.flex_row().flex_wrap().gap_x(rem(1.0)).gap_y(rem(0.5)) |> ignore
  } else {
    root.flex_col().gap(rem(0.75)) |> ignore
  }
  // 单选框的焦点句柄按“组 id / 单选框 id”保存：这里取到的和单选框渲染时
  // 取到的是同一个，方向键换选中项时可以把焦点移过去
  let handles = window.with_element_id(Some(self.id), () => {
    self.radios.map(radio => window.use_focus_handle(radio.id))
  })
  let tab_index = match self.selected {
    Some(i) => i
    None => self.step(-1, 1).unwrap_or(0)
  }
  for i, radio in self.radios {
    radio.checked = self.selected == Some(i)
    radio.tab_stop = i == tab_index
    if self.disabled {
      radio.disabled = true
    }
    if self.on_change is Some(on_change) {
      radio.on_click = Some((_, window, app) => on_change(i, window, app))
    }
    root.child(radio) |> ignore
  }
  if !self.disabled && self.on_change is Some(on_change) {
    let go = (direction : Int32) => {
      (window : @ui.Window, app : @ui.App) => {
        if self.step(self.selected.unwrap_or(-1), direction) is Some(next) {
          handles[next].focus(window)
          on_change(next, window, app)
        }
      }
    }
    root.on_action(select_next, go(1)).on_action(select_prev, go(-1)) |> ignore
  }
  root.into_any()
}
