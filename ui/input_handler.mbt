///|
/// 文字输入元素交给窗口的输入处理器，平台的输入法和键入的字符经由它修改文本。
/// 范围都是元素文本里的 UTF-16 偏移 `(起点, 终点)`。
pub(all) struct InputHandler {
  /// 用 `text` 替换 `range`，结束预编辑。`range` 省略时替换预编辑区，
  /// 没有预编辑区时替换选区。
  replace_text : ((Int32, Int32)?, String) -> Unit
  /// 用 `text` 替换 `range`（省略时规则同上），并把它标成预编辑区；
  /// `selected` 是预编辑文字内的选区（相对 `text`），省略时光标放在末尾。
  /// `text` 为空表示取消预编辑。
  replace_and_mark_text : ((Int32, Int32)?, String, (Int32, Int32)?) -> Unit
  /// 光标（有预编辑时为预编辑区起点）在窗口中的矩形，逻辑像素；输入法据此摆放候选框。
  cursor_bounds : () -> @scene.Bounds?
}

///|
/// 在绘制阶段登记输入处理器：`focus` 获得焦点时，后续的键入字符和输入法事件交给它。
pub fn Window::handle_input(
  self : Window,
  focus : FocusHandle,
  handler : InputHandler,
) -> Unit {
  if focus.is_focused(self) {
    self.next_input_handler = Some((focus.id, handler))
  }
}

///|
/// 上一帧登记的输入处理器；登记它的元素之后失去焦点时不再生效。
fn Window::active_input_handler(self : Window) -> InputHandler? {
  match self.input_handler {
    Some((id, handler)) if self.focused == Some(id) => Some(handler)
    _ => None
  }
}

///|
/// 当前是否有获得焦点的文字输入元素；平台层据此开关输入法。
pub fn Window::accepts_text_input(self : Window) -> Bool {
  self.active_input_handler() is Some(_)
}

///|
/// 输入法的预编辑文字变化：`text` 为空表示预编辑结束；`selected` 是预编辑文字内
/// 的选区（UTF-16 偏移）。没有获得焦点的输入元素时忽略。
pub fn Window::dispatch_ime_preedit(
  self : Window,
  text : String,
  selected : (Int32, Int32)?,
) -> Unit {
  if self.active_input_handler() is Some(handler) {
    self.app.update(() => (handler.replace_and_mark_text)(None, text, selected))
  }
}

///|
/// 输入法提交文字：替换预编辑区（没有时替换选区）。
pub fn Window::dispatch_ime_commit(self : Window, text : String) -> Unit {
  if self.active_input_handler() is Some(handler) {
    self.app.update(() => (handler.replace_text)(None, text))
  }
}

///|
/// 获得焦点的输入元素的光标矩形（逻辑像素），用于摆放输入法候选框。
pub fn Window::ime_cursor_bounds(self : Window) -> @scene.Bounds? {
  match self.active_input_handler() {
    Some(handler) => (handler.cursor_bounds)()
    None => None
  }
}

///|
/// 键入的字符能否直接插入文本：排除控制字符（退格、回车、方向键产生的私有区字符等）。
fn is_printable(text : String) -> Bool {
  !text.is_empty() &&
  text
  .iter()
  .all(c => {
    let code = c.to_int()
    code >= 0x20 && code != 0x7F && !(code >= 0xF700 && code <= 0xF8FF)
  })
}
