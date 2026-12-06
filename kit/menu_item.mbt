// 菜单项的底层元素，移植自 gpui-kit 的 `menu/menu_item.rs`（Apache-2.0）：一行
// 横排的内容，选中（鼠标悬停或键盘移到）时画高亮底色，禁用时文字变灰，危险项
// 用危险色。弹出菜单（`popup_menu.mbt`）用它画每一项。
//
// gpui-kit 的菜单项还带无障碍角色、序号这类信息；这里的框架没有无障碍树，
// 不移植。

///|
/// 勾选标记画在标签的哪一边（gpui-kit 的 `Side`）。
#derive(Eq, Debug)
pub(all) enum MenuCheckSide {
  /// 左边：勾选标记顶替图标的位置
  Left
  /// 右边：标签后面
  Right
}

///|
fn MenuCheckSide::is_left(self : MenuCheckSide) -> Bool {
  self == Left
}

///|
/// 量出所在元素范围的探针：绝对定位铺满父元素，预绘制时把边框盒交给 `record`。
/// 菜单要在整棵树预绘制完之后（`Positioner` 此时才定位）用到本帧的菜单、菜单项
/// 范围，上一帧的位置不够用：菜单刚打开、或者被挤动的那一帧就会错位。探针
/// 不画任何东西，也没有命中区域。
priv struct MenuProbe {
  record : (@scene.Bounds) -> Unit
}

///|
fn MenuProbe::new(record : (@scene.Bounds) -> Unit) -> @ui.AnyElement {
  @ui.AnyElement::new(MenuProbe::{ record, })
}

///|
impl @ui.Element for MenuProbe with fn request_layout(_self, window) {
  let style = @ui.Style::new()
  style.position = Absolute
  style.inset = @ui.Sides::all(Px(0.0))
  window.request_layout(style, [])
}

///|
impl @ui.Element for MenuProbe with fn prepaint(self, bounds, _window) {
  (self.record)(bounds)
}

///|
impl @ui.Element for MenuProbe with fn paint(_self, _bounds, _window) {

}

///|
/// 一个菜单项：横排的容器，悬停回调、点击回调、选中高亮。
priv struct MenuItemElement {
  id : String
  mut disabled : Bool
  mut danger : Bool
  mut selected : Bool
  mut on_click : ((@ui.ClickEvent, @ui.Window, @ui.App) -> Unit)?
  mut on_hover : ((Bool, @ui.Window, @ui.App) -> Unit)?
  mut refine : ((@ui.Div) -> @ui.Div)?
  children : Array[@ui.AnyElement]
}

///|
fn MenuItemElement::new(id : String) -> MenuItemElement {
  {
    id,
    disabled: false,
    danger: false,
    selected: false,
    on_click: None,
    on_hover: None,
    refine: None,
    children: [],
  }
}

///|
/// 选中的菜单项：画高亮底色。
fn MenuItemElement::selected(
  self : MenuItemElement,
  selected : Bool,
) -> MenuItemElement {
  self.selected = selected
  self
}

///|
/// 危险项：高亮和文字用危险色。
fn MenuItemElement::danger(
  self : MenuItemElement,
  danger : Bool,
) -> MenuItemElement {
  self.danger = danger
  self
}

///|
fn MenuItemElement::disabled(
  self : MenuItemElement,
  disabled : Bool,
) -> MenuItemElement {
  self.disabled = disabled
  self
}

///|
/// 点击回调。禁用的菜单项不响应点击。
fn MenuItemElement::on_click(
  self : MenuItemElement,
  handler : (@ui.ClickEvent, @ui.Window, @ui.App) -> Unit,
) -> MenuItemElement {
  self.on_click = Some(handler)
  self
}

///|
/// 鼠标进入（真）、离开（假）菜单项。禁用的菜单项也会调用：菜单靠它让选中项
/// 跟着鼠标走。
fn MenuItemElement::on_hover(
  self : MenuItemElement,
  handler : (Bool, @ui.Window, @ui.App) -> Unit,
) -> MenuItemElement {
  self.on_hover = Some(handler)
  self
}

///|
/// 在默认样式之后再追加样式；多次调用按顺序叠加。
fn MenuItemElement::refine(
  self : MenuItemElement,
  f : (@ui.Div) -> @ui.Div,
) -> MenuItemElement {
  let previous = self.refine
  self.refine = Some(div => {
    let div = match previous {
      Some(previous) => previous(div)
      None => div
    }
    f(div)
  })
  self
}

///|
fn[E : @ui.IntoElement] MenuItemElement::child(
  self : MenuItemElement,
  child : E,
) -> MenuItemElement {
  self.children.push(child.into_any())
  self
}

///|
/// 选中项的底色和文字颜色：危险项用 12% 的危险色，其余用主题的强调色。
fn menu_highlight(danger : Bool) -> (@scene.Background, @scene.Rgba) {
  let theme = Theme::global()
  if danger {
    (Solid(theme.colors.danger.opacity(0.12)), theme.colors.danger)
  } else {
    (theme.tokens.accent.background, theme.colors.accent_foreground)
  }
}

///|
/// 生成菜单项的容器。
///
/// gpui-kit 里悬停和选中是两套样式，这里只有“选中”一套：鼠标移到哪一项，菜单
/// 就把选中项换成它（见 `PopupMenu` 的悬停处理）。键盘移动选中项时，鼠标停着
/// 的那一项因此不会再亮着，不会出现两项同时高亮。
fn MenuItemElement::build(self : MenuItemElement, app : @ui.App) -> @ui.Div {
  let theme = Theme::global()
  // 图标栏在起点边：从右往左时整行反过来排
  let item = h_flex()
    .flex_row_dir(app)
    .id(self.id)
    .gap_x(4.0)
    .py(4.0)
    .px(8.0)
    .text_size(rem(1.0))
    .text_color(theme.colors.foreground)
    .justify_between()
  if self.refine is Some(refine) {
    refine(item) |> ignore
  }
  if self.on_hover is Some(handler) {
    item.on_hover(handler) |> ignore
  }
  if self.disabled {
    item.text_color(theme.colors.muted_foreground) |> ignore
  } else {
    let (highlight_bg, highlight_fg) = menu_highlight(self.danger)
    if self.danger {
      item.text_color(theme.colors.danger) |> ignore
    }
    if self.selected {
      item.bg(highlight_bg).text_color(highlight_fg) |> ignore
    }
    if self.on_click is Some(handler) {
      // 按下不再往外传：外面的触发元素、可拖动的区域不该把它当成自己的按下
      item
      .on_mouse_down(Left, (_, window, _) => window.stop_propagation())
      .on_click(handler)
      |> ignore
    }
  }
  item.children(self.children)
}
