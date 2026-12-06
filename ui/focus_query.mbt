// 焦点查询。

///|
/// 焦点句柄编号为 `id` 的元素这一帧是不是在元素树里（按上一帧的键盘分发树）。
/// 焦点还指着一个已经被移除的元素时为假；根层据此决定退场之后把焦点还给谁。
pub fn Window::is_focus_rendered(self : Window, id : Int32) -> Bool {
  self.focus_node(id) is Some(_)
}

///|
/// 当前获得焦点的焦点句柄（与 GPUI 的 `window.focused(cx)` 相同），没有焦点时为
/// `None`。焦点元素在上一帧的键盘分发树里时返回它登记的那个句柄；不在时返回
/// 编号相同的句柄，聚焦、判断焦点和按动作查绑定都和原句柄一样。
pub fn Window::focused_handle(self : Window) -> FocusHandle? {
  guard self.focused is Some(id) else { return None }
  match self.focus_node(id) {
    Some(node) =>
      match self.dispatch_nodes[node].focus {
        Some(handle) => Some(handle)
        None => Some({ id, tab_index: 0, tab_stop: false, })
      }
    None => Some({ id, tab_index: 0, tab_stop: false, })
  }
}
