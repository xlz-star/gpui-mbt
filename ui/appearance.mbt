// 系统外观（浅色、深色）。平台层创建窗口时读一次，系统设置变了再更新。

///|
#derive(Eq, Debug)
pub(all) enum WindowAppearance {
  Light
  Dark
}

///|
/// 窗口当前的系统外观。
pub fn Window::appearance(self : Window) -> WindowAppearance {
  self.appearance
}

///|
/// 平台层读到系统外观时调用：变了就通知观察者并整窗重绘。
pub fn Window::set_appearance(
  self : Window,
  appearance : WindowAppearance,
) -> Unit {
  guard self.appearance != appearance else { return }
  self.appearance = appearance
  self.app.update(() => {
    for entry in self.appearance_observers.copy() {
      (entry.1)(appearance, self, self.app)
    }
  })
  self.refresh()
}

///|
/// 系统外观变化时调用 `f`，参数是新的外观（与 GPUI 的
/// `observe_window_appearance` 相同）。
pub fn Window::observe_appearance(
  self : Window,
  f : (WindowAppearance, Window, App) -> Unit,
) -> Subscription {
  let key = self.app.next_id()
  self.appearance_observers.push((key, f))
  {
    cancel: Some(() => self.appearance_observers.retain(entry => entry.0 != key)),
  }
}

///|
/// 最近一次输入是不是键盘（鼠标按下之后为假）。按钮、复选框这类点击触发的
/// 控件只在键盘操作时显示焦点环，与 CSS 的 `:focus-visible` 相同。
pub fn Window::last_input_was_keyboard(self : Window) -> Bool {
  self.keyboard_input
}

///|
/// 记下这次输入的方式；变了而且有元素获得焦点时重绘，焦点环跟着出现或消失。
fn Window::set_input_modality(self : Window, keyboard : Bool) -> Unit {
  if self.keyboard_input != keyboard {
    self.keyboard_input = keyboard
    if self.focused is Some(_) {
      self.refresh()
    }
  }
}

///|
/// 刷新应用的所有窗口（下一帧全部重画），例如换了主题之后。
pub fn App::refresh_windows(self : App) -> Unit {
  for window in self.windows {
    window.refresh()
  }
}
