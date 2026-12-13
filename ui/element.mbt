///|
/// 布局树中的节点编号，由 `Window::request_layout` 等分配，只在当前帧有效。
#derive(Eq, Debug)
pub struct LayoutId(Int32)

///|
/// 元素：每帧重新构建，按三个阶段参与绘制。
///
/// 1. `request_layout`：向窗口登记布局节点（子元素先登记），返回节点编号。
/// 2. `prepaint`：布局已算好，`bounds` 是元素在窗口中的位置（逻辑像素）；
///    在这里确定子元素位置、滚动偏移、文字折行等。
/// 3. `paint`：往场景里写图元。
///
/// 元素本身是可变对象，阶段之间需要传递的状态直接存在字段里。
pub(open) trait Element {
  fn request_layout(Self, Window) -> LayoutId
  fn prepaint(Self, @scene.Bounds, Window) -> Unit
  fn paint(Self, @scene.Bounds, Window) -> Unit
}

///|
/// 能转换成元素的值（`Div`、字符串、组件等）。
pub(open) trait IntoElement {
  fn into_any(Self) -> AnyElement
}

///|
/// 有子元素的元素。
pub(open) trait ParentElement {
  /// 在末尾追加子元素。
  fn add_children(Self, Array[AnyElement]) -> Unit
}

///|
/// 类型擦除后的元素，记录本帧的布局节点和位置。
struct AnyElement {
  element : &Element
  mut layout_id : LayoutId
  mut bounds : @scene.Bounds
  /// 单独布局时（`layout_as_root`）节点所在的布局树；在父元素的布局里时为 `None`
  mut root : LayoutRoot?
}

///|
let empty_bounds : @scene.Bounds = @scene.Bounds::new(0.0, 0.0, 0.0, 0.0)

///|
pub fn[E : Element] AnyElement::new(element : E) -> AnyElement {
  {
    element: element as &Element,
    layout_id: LayoutId(-1),
    bounds: empty_bounds,
    root: None,
  }
}

///|
pub impl IntoElement for AnyElement with fn into_any(self) {
  self
}

///|
/// 第一阶段：登记布局节点。
pub fn AnyElement::request_layout(
  self : AnyElement,
  window : Window,
) -> LayoutId {
  let id = self.element.request_layout(window)
  self.layout_id = id
  self.root = None
  id
}

///|
/// 第二阶段：父元素左上角在 (`x`, `y`)（窗口坐标，逻辑像素）时，
/// 按布局结果（相对父元素左上角）算出本元素的位置并执行 `prepaint`。
///
/// 单独布局过的元素（`layout_as_root`）的父元素是它的根容器：(`x`, `y`) 是根
/// 容器的左上角，可以每帧不同，不影响布局。
pub fn AnyElement::prepaint_at(
  self : AnyElement,
  x : Float,
  y : Float,
  window : Window,
) -> Unit {
  guard self.root is Some(root) else { return self.place(x, y, window) }
  let outer = window.layout_state
  window.layout_state = root.state
  window.parent_bounds.push(@scene.Bounds::new(x, y, root.width, root.height))
  self.place(x, y, window)
  window.parent_bounds.pop() |> ignore
  window.layout_state = outer
}

///|
fn AnyElement::place(
  self : AnyElement,
  x : Float,
  y : Float,
  window : Window,
) -> Unit {
  let layout = window.layout(self.layout_id)
  self.bounds = @scene.Bounds::new(
    x + layout.x,
    y + layout.y,
    layout.width,
    layout.height,
  )
  self.element.prepaint(self.bounds, window)
}

///|
/// 第二阶段的另一种写法：按布局结果算出来的位置 `bounds` 预绘制，再整体挪开
/// (`dx`, `dy`)。元素的边界、它的子元素和登记的命中区域都在挪开后的位置上，
/// 布局不变。包装元素直接交回子元素的布局节点（自己不占布局节点）、又要让
/// 子元素偏离布局位置时用，例如回弹（`kit` 的 `ScrollBounce`）。
pub fn AnyElement::prepaint_offset(
  self : AnyElement,
  bounds : @scene.Bounds,
  dx : Float,
  dy : Float,
  window : Window,
) -> Unit {
  self.bounds = @scene.Bounds::new(
    bounds.x + dx,
    bounds.y + dy,
    bounds.width,
    bounds.height,
  )
  self.element.prepaint(self.bounds, window)
}

///|
/// 第三阶段：绘制。
pub fn AnyElement::paint(self : AnyElement, window : Window) -> Unit {
  self.element.paint(self.bounds, window)
}

///|
/// 本帧 `prepaint` 后的位置（逻辑像素）。
pub fn AnyElement::bounds(self : AnyElement) -> @scene.Bounds {
  self.bounds
}

///|
/// 有状态的视图：作为实体保存在 `App` 里，每帧在自己的更新中调用 `render`
/// 生成元素树。`cx.notify()` 后渲染过它的窗口会重绘。
pub(open) trait Render {
  fn render(Self, Window, Context[Self]) -> AnyElement
}

///|
/// 无状态组件：用一次就丢，`render` 把自己展开成元素树。
pub(open) trait RenderOnce {
  fn render(Self, Window, App) -> AnyElement
}

///|
/// 在布局阶段才展开的元素：视图和组件都通过它接入元素树。
priv struct Lazy {
  build : (Window) -> AnyElement
  /// 视图的实体编号；组件是 -1
  view : Int32
  mut child : AnyElement?
}

///|
/// 视图在元素编号路径里占的一段（与 GPUI 的 `ElementId::View` 相同）：同一种
/// 视图的几个实例各自的按下、动画等状态不会混在一起。组件没有这一段。
fn Lazy::path_id(self : Lazy) -> String? {
  if self.view >= 0 {
    Some("view-\{self.view}")
  } else {
    None
  }
}

///|
impl Element for Lazy with fn request_layout(self, window) {
  window.with_element_id(self.path_id(), () => {
    let child = (self.build)(window)
    self.child = Some(child)
    let id = child.request_layout(window)
    // 视图的节点就是它的子元素的节点：子元素没有编号时，按视图在编号路径里的
    // 那一段配对（见 `layout_nodes.mbt`）
    if self.view >= 0 {
      window.key_layout_node(id)
    }
    id
  })
}

///|
impl Element for Lazy with fn prepaint(self, bounds, window) {
  if self.child is Some(child) {
    window.with_element_id(self.path_id(), () => {
      window.in_view(self.view, () => {
        // 子元素的布局节点就是本元素的节点，位置相同
        child.bounds = bounds
        child.element.prepaint(bounds, window)
      })
    })
  }
}

///|
impl Element for Lazy with fn paint(self, _bounds, window) {
  if self.child is Some(child) {
    window.with_element_id(self.path_id(), () => {
      window.in_view(self.view, () => child.paint(window))
    })
  }
}

///|
/// 把视图实体接入元素树；每次绘制都会调用它的 `render`。
pub fn[V : Render] view(entity : Entity[V]) -> AnyElement {
  AnyElement::new(Lazy::{
    build: window => {
      window.record_view(entity.id)
      entity.update(window.app, (state, cx) => Render::render(state, window, cx))
    },
    view: entity.id,
    child: None,
  })
}

///|
pub impl[V : Render] IntoElement for Entity[V] with fn into_any(self) {
  view(self)
}

///|
/// 把组件接入元素树。
pub fn[C : RenderOnce] component(component : C) -> AnyElement {
  AnyElement::new(Lazy::{
    build: window => RenderOnce::render(component, window, window.app),
    view: -1,
    child: None,
  })
}
