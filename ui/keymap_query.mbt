// 按动作反查按键绑定，菜单、提示气泡、快捷键提示用它显示快捷键（与 GPUI 的
// `highest_precedence_binding_for_action`、`..._in`、`..._in_context` 相同）。
// 优先级和按键分发一致：上下文所在的元素离焦点越近越优先，同等时后登记的优先，
// 没有上下文的绑定最低。

///|
/// 沿 `path` 生效的 `action` 绑定里优先级最高的一个。
fn Window::best_binding_on_path(
  self : Window,
  action : Action,
  path : Array[Int32],
) -> KeyBinding? {
  let mut best : (Int32, KeyBinding)? = None
  for binding in self.app.bindings {
    if binding.action != action {
      continue
    }
    let score = self.binding_score(binding, path)
    if score < 0 {
      continue
    }
    match best {
      Some((kept, _)) if kept > score => ()
      _ => best = Some((score, binding))
    }
  }
  best.map(entry => entry.1)
}

///|
/// 焦点在当前位置时，按哪个键会触发 `action`：生效的绑定里优先级最高的一个。
/// 按的是上一帧的元素树。
pub fn Window::binding_for_action(
  self : Window,
  action : Action,
) -> KeyBinding? {
  self.best_binding_on_path(action, self.focus_path())
}

///|
/// 假设焦点在 `handle` 上时，按哪个键会触发 `action`。菜单项按菜单打开前的
/// 焦点位置显示快捷键时用它；`handle` 不在上一帧的元素树里时只看不带上下文的
/// 绑定。
pub fn Window::binding_for_action_in(
  self : Window,
  action : Action,
  handle : FocusHandle,
) -> KeyBinding? {
  self.best_binding_on_path(action, self.dispatch_path_from(Some(handle.id())))
}

///|
/// 在按键上下文 `context` 里按哪个键会触发 `action`，不看元素树：`context` 为
/// `None` 时只看不带上下文的（全局）绑定；否则上下文就是它的绑定优先于不带
/// 上下文的。同等时后登记的优先。
pub fn App::binding_for_action_in_context(
  self : App,
  action : Action,
  context : String?,
) -> KeyBinding? {
  let mut best : (Int32, KeyBinding)? = None
  for binding in self.bindings {
    if binding.action != action {
      continue
    }
    let score = match (binding.context, context) {
      (None, _) => 0
      (Some(own), Some(wanted)) if own == wanted => 1
      _ => -1
    }
    if score < 0 {
      continue
    }
    match best {
      Some((kept, _)) if kept > score => ()
      _ => best = Some((score, binding))
    }
  }
  best.map(entry => entry.1)
}

///|
/// 绑定到 `action` 的全部按键绑定，后登记的（优先的）在前。
pub fn App::bindings_for_action(
  self : App,
  action : Action,
) -> Array[KeyBinding] {
  let found = []
  for i = self.bindings.length() - 1; i >= 0; i = i - 1 {
    if self.bindings[i].action == action {
      found.push(self.bindings[i])
    }
  }
  found
}
