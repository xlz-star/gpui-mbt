///|
/// 等高行的虚拟列表，见 `uniform_list`。
priv struct UniformList {
  container : Div
  scroll : ScrollHandle
  item_count : Int32
  item_height : Float
  render : (Int32, Int32) -> Array[AnyElement]
  /// 本帧构建了哪些行 [start, end)
  mut rendered : (Int32, Int32)
  /// 装着行的块，prepaint 时据此找到行的位置
  mut rows : AnyElement?
}

///|
/// 行内容里 [`top`, `bottom`) 范围（逻辑像素，从第一行顶边算起）碰到的行
/// [start, end)，限制在 [0, `count`) 里。
fn rows_in(
  top : Float,
  bottom : Float,
  count : Int32,
  height : Float,
) -> (Int32, Int32) {
  let h = height.to_double()
  let start = (top.to_double() / h).floor().to_int()
  let start = if start < 0 { 0 } else if start > count { count } else { start }
  let end = (bottom.to_double() / h).ceil().to_int()
  let end = if end < start { start } else if end > count { count } else { end }
  (start, end)
}

///|
impl Element for UniformList with fn request_layout(self, window) {
  let style = self.container.style
  let view_top = self.scroll.rows_view_top.unwrap_or(
    -(style.border_widths.top + style.padding.top),
  )
  let top = self.scroll.offset + view_top
  // 可视区域不会比窗口高：按窗口高度构建，窗口变大时也不缺行
  let (_, window_height, _) = window.last_frame
  let (start, end) = rows_in(
    top,
    top + window_height,
    self.item_count,
    self.item_height,
  )
  self.rendered = (start, end)
  // 前面跳过的行用上内边距占位，总高度撑出滚动范围
  let rows = div()
    .flex_none()
    .h(Float::from_int(self.item_count) * self.item_height)
    .pt(Float::from_int(start) * self.item_height)
  if start < end {
    for item in (self.render)(start, end) {
      rows.child(div().flex_none().h(self.item_height).child(item)) |> ignore
    }
  }
  let rows = rows.into_any()
  self.rows = Some(rows)
  self.container.child(rows) |> ignore
  Element::request_layout(self.container, window)
}

///|
impl Element for UniformList with fn prepaint(self, bounds, window) {
  Element::prepaint(self.container, bounds, window)
  guard self.rows is Some(rows) else { return }
  let visible = window.content_mask().bounds.intersect(bounds)
  if visible.is_empty() {
    return
  }
  // 实际可视区域在行内容里的范围。滚动偏移刚被收回、行前面的子元素或外层
  // 裁剪改变了行的位置时，构建的行可能没盖住它：记下位置，马上补画一帧
  let top = visible.y - rows.bounds().y
  self.scroll.rows_view_top = Some(top - self.scroll.offset)
  let (start, end) = rows_in(
    top,
    top + visible.height,
    self.item_count,
    self.item_height,
  )
  if start < end && (start < self.rendered.0 || end > self.rendered.1) {
    window.redraw_view(window.current_view)
  }
}

///|
impl Element for UniformList with fn paint(self, bounds, window) {
  Element::paint(self.container, bounds, window)
}

///|
/// 把 `container` 变成纵向滚动的虚拟列表（与 GPUI 的 `uniform_list` 相同）：
/// 一共 `item_count` 行，每行高 `item_height` 逻辑像素，每帧只调用
/// `render(start, end)` 构建滚到可见范围里的行 [start, end)。滚动位置存在
/// `scroll` 里。
///
/// 每行放进一个 `item_height` 高的块里，行之间没有间距（需要的话算进行高）。
/// 行接在 `container` 已有的子元素后面，`container` 保持默认的块级或纵向 flex。
///
/// 例：`div().flex_1() |> uniform_list(scroll, 10000, 32.0, (start, end) => Array::makei(end - start, i => row(start + i)))`
pub fn[E : IntoElement] uniform_list(
  container : Div,
  scroll : ScrollHandle,
  item_count : Int32,
  item_height : Float,
  render : (Int32, Int32) -> Array[E],
) -> AnyElement {
  guard item_height > 0.0 else { abort("uniform_list 的行高必须大于 0") }
  AnyElement::new(UniformList::{
    container: container.overflow_y_scroll(scroll),
    scroll,
    item_count,
    item_height,
    render: (start, end) => render(start, end).map(e => e.into_any()),
    rendered: (0, 0),
    rows: None,
  })
}
