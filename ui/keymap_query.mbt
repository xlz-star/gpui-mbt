// 按动作反查按键绑定，菜单、提示气泡、快捷键提示用它显示快捷键（与 GPUI 的
// `highest_precedence_binding_for_action`、`..._in`、`..._in_context` 相同）。
// 优先级和 GPUI 的 `Keymap::bindings_for_input` 一致：按绑定的深度（`binding_depth`，
// 绑定的上下文谓词生效的最深层数）排，没有上下文的绑定算在最深处，压过所有有上下文的；同一个
// 深度，后登记的优先。
//
// 绑到 `no_action()`（GPUI 的 `NoAction`）的绑定不分发任何动作，还盖住同一个键上
// 优先级排在它后面的绑定（`resolve_bindings`）；反查只报告按这个键真会触发
// 它的绑定，被别的绑定盖住的不报告。

///|
/// 按键 `keystroke` 在 `score_of`（每个绑定的优先级，负数表示不生效）下依次会
/// 触发的绑定：按优先级从高到低，同优先级后登记的在前（与 GPUI 的
/// `Keymap::bindings_for_input` 相同）。遇到第一个绑到 `no_action()` 的绑定就
/// 截断：它自己不触发，排在它后面的（上下文更浅的，或同一层先登记的）都被它
/// 盖住；排在它前面的（上下文更深的，或同一层后登记的）照常触发。
fn resolve_bindings(
  bindings : Array[KeyBinding],
  keystroke : Keystroke,
  score_of : (KeyBinding) -> Int32,
) -> Array[KeyBinding] {
  let found : Array[(Int32, Int32, KeyBinding)] = []
  for i, binding in bindings {
    if !binding.keystroke.matches(keystroke) {
      continue
    }
    let score = score_of(binding)
    if score >= 0 {
      found.push((score, i, binding))
    }
  }
  found.sort_by((a, b) => {
    if a.0 != b.0 {
      b.0.compare(a.0)
    } else {
      b.1.compare(a.1)
    }
  })
  let resolved = []
  for entry in found {
    if entry.2.action.is_no_action() {
      break
    }
    resolved.push(entry.2)
  }
  resolved
}

///|
/// 按 `binding` 的键，真会触发它吗：在 `score_of` 的优先级下，这个键的第一个
/// 绑定就是 `binding` 的动作（没有被别的绑定或 `NoAction` 盖住）。
fn is_dispatched(
  bindings : Array[KeyBinding],
  binding : KeyBinding,
  score_of : (KeyBinding) -> Int32,
) -> Bool {
  let resolved = resolve_bindings(bindings, binding.keystroke, score_of)
  resolved.length() > 0 && resolved[0].action == binding.action
}

///|
/// 绑到 `action` 的、真会被触发的绑定里最该显示的一个：后登记的优先（用户的绑定
/// 在默认绑定之后登记，所以盖过默认的，与 GPUI 的
/// `highest_precedence_binding_for_action` 相同）。
fn best_binding(
  bindings : Array[KeyBinding],
  action : Action,
  score_of : (KeyBinding) -> Int32,
) -> KeyBinding? {
  for i = bindings.length() - 1; i >= 0; i = i - 1 {
    let binding = bindings[i]
    if binding.action == action &&
      score_of(binding) >= 0 &&
      is_dispatched(bindings, binding, score_of) {
      return Some(binding)
    }
  }
  None
}

///|
/// 沿 `path` 生效的 `action` 绑定里优先级最高的一个。
fn Window::best_binding_on_path(
  self : Window,
  action : Action,
  path : Array[Int32],
) -> KeyBinding? {
  let stack = self.context_stack(path)
  best_binding(self.app.bindings, action, binding => {
    binding_depth(binding, stack)
  })
}

///|
/// 焦点在当前位置时，按哪个键会触发 `action`：生效、没有被盖住的绑定里优先级
/// 最高的一个。按的是上一次画出来的元素树，所以在渲染、预绘制、绘制期间也能用。
pub fn Window::binding_for_action(
  self : Window,
  action : Action,
) -> KeyBinding? {
  self.best_binding_on_path(action, self.focus_path())
}

///|
/// 假设焦点在 `handle` 上时，按哪个键会触发 `action`。菜单项按菜单打开前的
/// 焦点位置显示快捷键时用它；`handle` 不在上一次画出来的元素树里时只看不带
/// 上下文的绑定。
pub fn Window::binding_for_action_in(
  self : Window,
  action : Action,
  handle : FocusHandle,
) -> KeyBinding? {
  self.best_binding_on_path(action, self.dispatch_path_from(Some(handle.id())))
}

///|
/// 在按键上下文 `context` 里按哪个键会触发 `action`，不看元素树：上下文栈只有
/// `context` 这一层（`KeyContext::parse` 的写法，比如 `"Editor mode=full"`），
/// `None` 时是空栈（只有不带上下文的绑定生效）。被盖住的绑定不报告，规则同
/// `binding_for_action`。`context` 写法不合法时中止。
pub fn App::binding_for_action_in_context(
  self : App,
  action : Action,
  context : String?,
) -> KeyBinding? {
  let stack = match context {
    Some(source) =>
      [
        KeyContext::parse(source) catch {
          InvalidSyntax(message) =>
            abort("invalid key context \"\{source}\": \{message}")
        },
      ]
    None => []
  }
  best_binding(self.bindings, action, binding => binding_depth(binding, stack))
}

///|
/// 绑定到 `action` 的全部按键绑定，后登记的（优先的）在前。不看上下文，只排除
/// 被后面登记的 `NoAction` 绑定禁用的：同一个键、`NoAction` 没有上下文，或者它的
/// 上下文谓词包含这个绑定的谓词（`KeyBindingContextPredicate::is_superset`：
/// 禁用 `Editor` 同时禁用 `Editor && mode == full`，反过来不行）。
pub fn App::bindings_for_action(
  self : App,
  action : Action,
) -> Array[KeyBinding] {
  let found = []
  for i = self.bindings.length() - 1; i >= 0; i = i - 1 {
    let binding = self.bindings[i]
    if binding.action != action {
      continue
    }
    let mut disabled = false
    for j in (i + 1)..<self.bindings.length() {
      let later = self.bindings[j]
      if later.action.is_no_action() &&
        later.keystroke == binding.keystroke &&
        disabled_binding_matches_context(later, binding) {
        disabled = true
        break
      }
    }
    if !disabled {
      found.push(binding)
    }
  }
  found
}

///|
/// 禁用绑定 `disabled` 管不管得到 `binding`（GPUI 的
/// `disabled_binding_matches_context`）：没有上下文的禁用绑定管所有绑定，有上下文
/// 的只管上下文谓词被它包含的绑定。
fn disabled_binding_matches_context(
  disabled : KeyBinding,
  binding : KeyBinding,
) -> Bool {
  match (disabled.context_predicate, binding.context_predicate) {
    (None, _) => true
    (Some(_), None) => false
    (Some(disabled_predicate), Some(predicate)) =>
      disabled_predicate.is_superset(predicate)
  }
}
