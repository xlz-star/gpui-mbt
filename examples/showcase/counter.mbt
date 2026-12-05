///|
/// 计数器窗口的逻辑尺寸。
pub let counter_width : Float = 420.0

///|
pub let counter_height : Float = 300.0

///|
pub let increment : @ui.Action = @ui.action("counter::increment")

///|
pub let decrement : @ui.Action = @ui.action("counter::decrement")

///|
pub let reset : @ui.Action = @ui.action("counter::reset")

///|
/// 触发获得焦点的按钮。
pub let press : @ui.Action = @ui.action("counter::press")

///|
/// 计数器的按键：焦点在计数器内时 `+` / `=` / 上箭头加一，`-` / 下箭头减一，
/// `r` 清零；焦点在按钮上时回车或空格触发按钮。
pub fn bind_counter_keys(app : @ui.App) -> Unit {
  app.bind_keys([
    @ui.KeyBinding::new("=", increment, context="Counter"),
    @ui.KeyBinding::new("+", increment, context="Counter"),
    @ui.KeyBinding::new("up", increment, context="Counter"),
    @ui.KeyBinding::new("-", decrement, context="Counter"),
    @ui.KeyBinding::new("down", decrement, context="Counter"),
    @ui.KeyBinding::new("r", reset, context="Counter"),
    @ui.KeyBinding::new("enter", press, context="CounterButton"),
    @ui.KeyBinding::new("space", press, context="CounterButton"),
  ])
}

///|
/// 计数器视图：三个按钮，支持鼠标点击、按键绑定和 Tab 切换焦点。
pub struct Counter {
  mut count : Int32
  focus : @ui.FocusHandle
  decrement_focus : @ui.FocusHandle
  reset_focus : @ui.FocusHandle
  increment_focus : @ui.FocusHandle
}

///|
pub fn Counter::new(cx : @ui.Context[Counter]) -> Counter {
  {
    count: 0,
    focus: cx.focus_handle(),
    decrement_focus: cx.focus_handle().tab_stop(true),
    reset_focus: cx.focus_handle().tab_stop(true),
    increment_focus: cx.focus_handle().tab_stop(true),
  }
}

///|
pub fn Counter::count(self : Counter) -> Int32 {
  self.count
}

///|
fn Counter::add(
  self : Counter,
  delta : Int32,
  cx : @ui.Context[Counter],
) -> Unit {
  self.count += delta
  cx.notify()
}

///|
fn Counter::clear(self : Counter, cx : @ui.Context[Counter]) -> Unit {
  self.count = 0
  cx.notify()
}

///|
/// 计数器按钮：点击或获得焦点时按回车 / 空格都调用 `on_press`。
fn counter_button(
  id : String,
  label : String,
  focus : @ui.FocusHandle,
  on_press : (@ui.Window, @ui.App) -> Unit,
) -> @ui.Div {
  @ui.div()
  .id(id)
  .w(88.0)
  .h(40.0)
  .flex_row()
  .items_center()
  .justify_center()
  .rounded(10.0)
  .border(2.0)
  .border_color(@scene.rgb(0xE2E8F0U))
  .bg(@scene.rgb(0xFFFFFFU))
  .text_size(16.0)
  .font_weight(600)
  .text_color(@scene.rgb(0x1E293BU))
  .cursor_pointer()
  .hover(s => s.bg(@scene.rgb(0xF1F5F9U)))
  .active(s => s.bg(@scene.rgb(0xE2E8F0U)))
  .focus(s => s.border_color(@scene.rgb(0x2563EBU)))
  .shadow_sm()
  .track_focus(focus)
  .key_context("CounterButton")
  .on_click((_, window, app) => on_press(window, app))
  .on_action(press, on_press)
  .child(label)
}

///|
pub impl @ui.Render for Counter with fn render(self, window, cx) {
  // 没有元素获得焦点时按键只到根节点，计数器的按键绑定不生效；先把焦点给自己
  if window.focused_id() is None {
    self.focus.focus(window)
  }
  let count_color = if self.count < 0 {
    @scene.rgb(0xDC2626U)
  } else {
    @scene.rgb(0x0F172AU)
  }
  @ui.div()
  .size_full()
  .flex_col()
  .items_center()
  .justify_center()
  .gap(16.0)
  .bg(@scene.rgb(0xF8FAFCU))
  .track_focus(self.focus)
  .key_context("Counter")
  .on_action(increment, cx.handler((this, _, cx) => this.add(1, cx)))
  .on_action(decrement, cx.handler((this, _, cx) => this.add(-1, cx)))
  .on_action(reset, cx.handler((this, _, cx) => this.clear(cx)))
  .child(
    @ui.div()
    .text_size(64.0)
    .font_weight(700)
    .text_color(count_color)
    .child("\{self.count}"),
  )
  .child(
    @ui.div()
    .flex_row()
    .gap(12.0)
    .child(
      counter_button(
        "decrement",
        "减一 −",
        self.decrement_focus,
        cx.handler((this, _, cx) => this.add(-1, cx)),
      ),
    )
    .child(
      counter_button(
        "reset",
        "清零",
        self.reset_focus,
        cx.handler((this, _, cx) => this.clear(cx)),
      ),
    )
    .child(
      counter_button(
        "increment",
        "加一 +",
        self.increment_focus,
        cx.handler((this, _, cx) => this.add(1, cx)),
      ),
    ),
  )
  .child(
    @ui.div()
    .text_size(12.0)
    .text_color(@scene.rgb(0x64748BU))
    .child("按 + / − / R 改数；Tab 切换按钮，回车或空格触发"),
  )
  .into_any()
}
