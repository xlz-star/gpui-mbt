// 跨帧保存的元素状态：动画播放进度、数值过渡、弹簧等，按键记在窗口里。
// 本帧用到的记进 `next_element_states`，帧末替换 `element_states`：某一帧
// 没用到的状态就此丢弃。沿用的缓存视图里的状态在重放时接着保留，见
// `Window::replay_phase`。

///|
priv enum ElementState {
  AnimationSlot(AnimationState)
  TransitionSlot(ValueTransition)
  SpringSlot(SpringTransition)
  /// 关键帧开始播放的时间
  KeyframesSlot(Double)
  PresenceSlot(PresenceState)
  SequenceSlot(SequenceState)
  RevealSlot(RevealState)
}

///|
/// 当前元素路径下 `id` 的 `kind` 类状态的键。
fn Window::state_key(self : Window, id : String, kind : String) -> String {
  if self.element_ids.is_empty() {
    "\{id}#\{kind}"
  } else {
    "\{self.global_element_id()}/\{id}#\{kind}"
  }
}

///|
/// 按键取本帧的元素状态：本帧第一次用到时沿用上一帧的，都没有时为 `None`。
fn Window::element_state(self : Window, key : String) -> ElementState? {
  match self.next_element_states.get(key) {
    Some(state) => Some(state)
    None =>
      match self.element_states.get(key) {
        Some(state) => {
          self.next_element_states.set(key, state)
          self.caches.states.push(key)
          Some(state)
        }
        None => None
      }
  }
}

///|
/// 设置本帧的元素状态。
fn Window::set_element_state(
  self : Window,
  key : String,
  state : ElementState,
) -> Unit {
  if !self.next_element_states.contains(key) {
    self.caches.states.push(key)
  }
  self.next_element_states.set(key, state)
}
