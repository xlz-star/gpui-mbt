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
/// 鼠标进入（参数为真）、离开（为假）元素时调用，与 GPUI 的 `on_hover` 相同。
/// 只在鼠标移动时判断：元素自己挪到鼠标下面或挪走时，要等下一次移动才调用。
pub fn Div::on_hover(self : Div, handler : (Bool, Window, App) -> Unit) -> Div {
  self.interactivity.hover_listeners.push(handler)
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
/// 鼠标在本元素外按下时调用（捕获阶段，任意按键），用来在点外面时关闭弹出
/// 层。处理里调用 `window.stop_propagation()` 的话，这次按下只用来关闭，不
/// 再传给下面的元素（点打开它的按钮时不会关了又打开）。
pub fn Div::on_mouse_down_out(
  self : Div,
  handler : (MouseDownEvent, Window, App) -> Unit,
) -> Div {
  self.interactivity.mouse_down_out.push(handler)
  self
}

///|
/// 拖动：左键在本元素上按下时收到 `Start`，按住移动时收到 `Move`（鼠标移出
/// 元素也会收到），松开时收到 `End`。拖动期间的鼠标事件不再传给其它元素，
/// 光标保持本元素的 `cursor`。元素必须先用 `id` 命名。
pub fn Div::on_drag(
  self : Div,
  handler : (DragEvent, Window, App) -> Unit,
) -> Div {
  self.interactivity.drag.push(handler)
  self
}

///|
/// 鼠标悬停时的外观。
pub fn Div::hover(self : Div, f : (StyleRefinement) -> StyleRefinement) -> Div {
  self.interactivity.hover = Some(f(StyleRefinement::new()))
  self
}

///|
/// 系统文件（访达、桌面里的文件）拖在元素上方时的外观，用法同 `hover`。拖文件
/// 期间 `hover` 不生效，只有 `drag_over` 生效；元素和它的外层元素都算被拖过。
pub fn Div::drag_over(
  self : Div,
  f : (StyleRefinement) -> StyleRefinement,
) -> Div {
  self.interactivity.drag_over = Some(f(StyleRefinement::new()))
  self
}

///|
/// 把系统文件放到元素上时调用，拿到放下的路径列表。只交给鼠标下最内层登记了
/// `on_drop` 的元素，外层的收不到，没有登记的元素也收不到。
pub fn Div::on_drop(
  self : Div,
  handler : (DropEvent, Window, App) -> Unit,
) -> Div {
  self.interactivity.drop.push(handler)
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
/// 把元素设为名为 `name` 的组：里面的元素可以用 `group_hover`、`group_active`
/// 按它的悬停、按下状态改外观（与 GPUI 的 `group` 相同）。同名的组嵌套时，
/// 里面的元素看最近的那个。
pub fn Div::group(self : Div, name : String) -> Div {
  self.interactivity.group = Some(name)
  self
}

///|
/// 外层名为 `group` 的组被鼠标悬停时的外观。
pub fn Div::group_hover(
  self : Div,
  group : String,
  f : (StyleRefinement) -> StyleRefinement,
) -> Div {
  self.interactivity.group_hover = Some((group, f(StyleRefinement::new())))
  self
}

///|
/// 外层名为 `group` 的组被左键按住、鼠标仍在组上时的外观。
pub fn Div::group_active(
  self : Div,
  group : String,
  f : (StyleRefinement) -> StyleRefinement,
) -> Div {
  self.interactivity.group_active = Some((group, f(StyleRefinement::new())))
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
/// 按键上下文：带 `context` 的按键绑定只在焦点位于本元素内时生效。可以写多个，
/// 用空格隔开（`"TextInput ChatMenu"`），同一个元素上的几个上下文优先级相同，
/// 按键冲突时后登记的绑定优先。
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

///|
/// 焦点位于本元素内时，在 `on_action` 之前拦截动作 `action`：从外向内调用，
/// 处理里调用 `window.stop_propagation()` 才算处理掉，内层和 `on_action` 都
/// 收不到；不停止时照常交给焦点元素。例如输入框外层在粘贴时先看剪贴板里有没有
/// 图片。
pub fn Div::capture_action(
  self : Div,
  action : Action,
  handler : (Window, App) -> Unit,
) -> Div {
  self.interactivity.capture_actions.push((action, handler))
  self
}
