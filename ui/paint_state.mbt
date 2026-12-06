// 绘制阶段沿元素树传下去的状态：继承的文字颜色、组的悬停和按下。

///|
/// 绘制阶段继承到的文字颜色：外层有状态样式改了文字颜色（`StyleRefinement::
/// text_color`）或者自己设了颜色时取最近的那个，否则是布局时继承到的
/// `fallback`。文字和没自己设颜色的图标在绘制时用它。
pub fn Window::inherited_text_color(
  self : Window,
  fallback : @scene.Rgba,
) -> @scene.Rgba {
  match self.paint_text_colors.last() {
    Some(color) => color
    None => fallback
  }
}

///|
fn Window::push_group(
  self : Window,
  name : String,
  hitbox : HitboxId,
  global_id : String,
) -> Unit {
  match self.groups.get(name) {
    Some(stack) => stack.push((hitbox, global_id))
    None => self.groups.set(name, [(hitbox, global_id)])
  }
}

///|
fn Window::pop_group(self : Window, name : String) -> Unit {
  if self.groups.get(name) is Some(stack) {
    stack.pop() |> ignore
  }
}

///|
/// 外层名为 `name` 的最近的组（命中区域, 全局元素编号）；只在绘制阶段有效。
fn Window::group(self : Window, name : String) -> (HitboxId, String)? {
  match self.groups.get(name) {
    Some(stack) => stack.last()
    None => None
  }
}

///|
/// 外层名为 `name` 的组是否被鼠标悬停，见 `Div::group`。只在绘制阶段有效。
pub fn Window::is_group_hovered(self : Window, name : String) -> Bool {
  match self.group(name) {
    Some((hitbox, _)) => self.is_hovered(hitbox)
    None => false
  }
}

///|
/// 外层名为 `name` 的组是否被左键按住、鼠标仍在组上。只在绘制阶段有效。
pub fn Window::is_group_active(self : Window, name : String) -> Bool {
  match self.group(name) {
    Some((hitbox, global_id)) =>
      self.is_hovered(hitbox) && self.is_activated(global_id)
    None => false
  }
}
