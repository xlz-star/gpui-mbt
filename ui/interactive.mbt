// Div 的交互链式方法：事件处理、状态样式、焦点和按键。
// 事件处理函数的类型是 `(事件, Window, App) -> Unit`；在视图里通常用
// `cx.listener(...)` 生成，事件到来时在视图实体的更新中执行。

///|
/// 元素编号：同一父元素下应唯一，用于跨帧识别元素（点击需要）。
pub fn Div::id(self : Div, id : String) -> Div {
  self.interactivity.id = Some(id)
  self
}

///|
pub fn Div::on_mouse_down(
  self : Div,
  button : MouseButton,
  handler : (MouseDownEvent, Window, App) -> Unit,
) -> Div {
  self.interactivity.mouse_down.push((button, handler))
  self
}

///|
pub fn Div::on_mouse_up(
  self : Div,
  button : MouseButton,
  handler : (MouseUpEvent, Window, App) -> Unit,
) -> Div {
  self.interactivity.mouse_up.push((button, handler))
  self
}

///|
pub fn Div::on_mouse_move(
  self : Div,
  handler : (MouseMoveEvent, Window, App) -> Unit,
) -> Div {
  self.interactivity.mouse_move.push(handler)
  self
}

///|
pub fn Div::on_scroll_wheel(
  self : Div,
  handler : (ScrollWheelEvent, Window, App) -> Unit,
) -> Div {
  self.interactivity.scroll_wheel.push(handler)
  self
}

///|
/// 左键点击。元素必须先用 `id` 命名。
pub fn Div::on_click(
  self : Div,
  handler : (ClickEvent, Window, App) -> Unit,
) -> Div {
  self.interactivity.click.push(handler)
  self
}

///|
/// 鼠标悬停时的外观。
pub fn Div::hover(self : Div, f : (StyleRefinement) -> StyleRefinement) -> Div {
  self.interactivity.hover = Some(f(StyleRefinement::new()))
  self
}

///|
/// 左键按住且鼠标仍在元素上时的外观。
pub fn Div::active(self : Div, f : (StyleRefinement) -> StyleRefinement) -> Div {
  self.interactivity.active = Some(f(StyleRefinement::new()))
  self
}

///|
/// 元素获得焦点时的外观（需要 `track_focus`）。
pub fn Div::focus(self : Div, f : (StyleRefinement) -> StyleRefinement) -> Div {
  self.interactivity.focus_style = Some(f(StyleRefinement::new()))
  self
}

///|
pub fn Div::cursor(self : Div, cursor : CursorStyle) -> Div {
  self.interactivity.cursor = Some(cursor)
  self
}

///|
pub fn Div::cursor_pointer(self : Div) -> Div {
  self.cursor(Pointer)
}

///|
/// 挡住下层元素：鼠标在本元素上时，下层元素不算悬停，也收不到冒泡的鼠标事件。
pub fn Div::occlude(self : Div) -> Div {
  self.interactivity.occlude = true
  self
}

///|
/// 让元素可以获得焦点：鼠标按下时获得焦点，获得焦点后按键从这里开始分发。
pub fn Div::track_focus(self : Div, handle : FocusHandle) -> Div {
  self.interactivity.focus = Some(handle)
  self
}

///|
/// 按键上下文：带 `context` 的按键绑定只在焦点位于本元素内时生效。
pub fn Div::key_context(self : Div, context : String) -> Div {
  self.interactivity.key_context = Some(context)
  self
}

///|
/// 焦点位于本元素内时的按键处理，从内向外冒泡，`window.stop_propagation()` 停止。
pub fn Div::on_key_down(
  self : Div,
  handler : (KeyDownEvent, Window, App) -> Unit,
) -> Div {
  self.interactivity.key_down.push(handler)
  self
}

///|
/// 焦点位于本元素内时处理动作 `action`。
pub fn Div::on_action(
  self : Div,
  action : Action,
  handler : (Window, App) -> Unit,
) -> Div {
  self.interactivity.actions.push((action, handler))
  self
}
