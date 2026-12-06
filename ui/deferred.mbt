// 置顶绘制（与 GPUI 的 `deferred` 相同）：元素照常参与布局，但预绘制和绘制
// 推迟到整棵树之后，所以画在所有元素上面，命中区域也在最上层，并且不受祖先
// 的裁剪。下拉菜单、弹出框、提示都用它。

///|
/// 推迟预绘制和绘制的元素，`Deferred` 预绘制时登记。
priv struct DeferredDraw {
  child : AnyElement
  bounds : @scene.Bounds
  /// 所在的布局树：缓存视图里的元素属于缓存视图自己的布局树
  layout : LayoutState
  /// 原位置的元素编号路径
  element_ids : Array[String]
  /// 原位置所在的视图，见 `Window::current_view`
  view : Int32
  /// 原位置的变换：跟着祖先平移、缩放、旋转，但不受祖先的裁剪
  transform : @scene.Transform
  /// 原位置的键盘分发节点，推迟绘制的内容挂在它下面
  mut dispatch_parent : Int32
}

///|
/// 置顶绘制的元素，见 `deferred`。
struct Deferred {
  child : AnyElement
  /// 本帧登记在窗口里的下标
  mut index : Int32
}

///|
/// 让 `child` 画在其它元素上面：位置照常由布局决定（一般配合 `absolute()`
/// 相对父元素定位），但等整棵树画完后才预绘制和绘制，不受祖先的裁剪，命中
/// 区域也在最上层。推迟的元素里再有推迟的元素时，里面的画在更上面。
///
/// 缓存视图里有推迟的元素时，这一帧的录制不沿用：弹出层打开期间，所在的缓存
/// 视图每帧重画。
pub fn[E : IntoElement] deferred(child : E) -> Deferred {
  { child: child.into_any(), index: -1, }
}

///|
pub impl IntoElement for Deferred with fn into_any(self) {
  AnyElement::new(self)
}

///|
pub impl Element for Deferred with fn request_layout(self, window) {
  self.child.request_layout(window)
}

///|
pub impl Element for Deferred with fn prepaint(self, bounds, window) {
  self.index = window.deferred_draws.length()
  window.deferred_draws.push({
    child: self.child,
    bounds,
    layout: window.layout_state,
    element_ids: window.element_ids.copy(),
    view: window.current_view,
    transform: window.transform,
    dispatch_parent: 0,
  })
}

///|
pub impl Element for Deferred with fn paint(self, _bounds, window) {
  if self.index >= 0 {
    window.deferred_draws[self.index].dispatch_parent = window.dispatch_current
  }
}

///|
fn Window::enter_element_path(self : Window, ids : Array[String]) -> Unit {
  self.element_ids.clear()
  for id in ids {
    self.element_ids.push(id)
  }
}

///|
/// 整棵树预绘制完后，按登记顺序预绘制推迟的元素；它们里面再推迟的元素追加
/// 在末尾，接着处理。
fn Window::prepaint_deferred(self : Window) -> Unit {
  let layout = self.layout_state
  for i = 0; i < self.deferred_draws.length(); i = i + 1 {
    let draw = self.deferred_draws[i]
    self.layout_state = draw.layout
    self.enter_element_path(draw.element_ids)
    self.current_view = draw.view
    draw.child.bounds = draw.bounds
    self.with_absolute_transform(draw.transform, () => {
      draw.child.element.prepaint(draw.bounds, self)
    })
  }
  self.element_ids.clear()
  self.current_view = -1
  self.layout_state = layout
}

///|
/// 整棵树绘制完后，按预绘制的顺序绘制推迟的元素。
fn Window::paint_deferred(self : Window) -> Unit {
  for i = 0; i < self.deferred_draws.length(); i = i + 1 {
    let draw = self.deferred_draws[i]
    self.enter_element_path(draw.element_ids)
    self.current_view = draw.view
    self.dispatch_current = draw.dispatch_parent
    self.with_absolute_transform(draw.transform, () => draw.child.paint(self))
  }
  self.element_ids.clear()
  self.current_view = -1
  self.dispatch_current = 0
}
