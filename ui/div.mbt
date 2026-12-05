///|
/// 纵向滚动位置。由调用方持有并跨帧保留，交给 `Div::overflow_y_scroll`。
struct ScrollHandle {
  /// 内容向上滚过的距离（逻辑像素），范围 [0, max_offset]。
  mut offset : Float
  /// 上一帧布局得到的最大滚动距离：内容高度减去可视高度。
  mut max_offset : Float
}

///|
pub fn ScrollHandle::new() -> ScrollHandle {
  { offset: 0.0, max_offset: 0.0, }
}

///|
pub fn ScrollHandle::offset(self : ScrollHandle) -> Float {
  self.offset
}

///|
pub fn ScrollHandle::max_offset(self : ScrollHandle) -> Float {
  self.max_offset
}

///|
/// 滚动到 `offset`；超出范围的部分在下一帧布局后收回到 [0, max_offset]。
pub fn ScrollHandle::scroll_to(self : ScrollHandle, offset : Float) -> Unit {
  self.offset = offset.max(0.0)
}

///|
pub fn ScrollHandle::scroll_by(self : ScrollHandle, delta : Float) -> Unit {
  self.scroll_to(self.offset + delta)
}

///|
/// 通用容器：flex / 块级布局、背景、边框、圆角、阴影、裁剪和纵向滚动。
/// 样式用链式方法设置，每个方法都修改自身并返回自身。
struct Div {
  style : Style
  children : Array[AnyElement]
  mut scroll : ScrollHandle?
  /// 本帧的布局节点；滚动时用它读取内容高度。
  mut layout_id : LayoutId
}

///|
pub fn div() -> Div {
  { style: Style::new(), children: [], scroll: None, layout_id: LayoutId(-1), }
}

///|
pub fn Div::style(self : Div) -> Style {
  self.style
}

///|
pub impl IntoElement for Div with fn into_any(self) {
  AnyElement::new(self)
}

///|
pub extend Div with IntoElement::{into_any}

///|
pub impl ParentElement for Div with fn add_children(self, children) {
  self.children.append(children)
}

///|
pub fn[E : IntoElement] Div::child(self : Div, child : E) -> Div {
  self.children.push(child.into_any())
  self
}

///|
pub fn[E : IntoElement] Div::children(self : Div, children : Array[E]) -> Div {
  for child in children {
    self.children.push(child.into_any())
  }
  self
}

///|
pub impl Element for Div with fn request_layout(self, window) {
  let ids = []
  window.with_text_style(self.style.text, () => {
    for child in self.children {
      ids.push(child.request_layout(window))
    }
  })
  self.layout_id = window.request_layout(self.style, ids)
  self.layout_id
}

///|
pub impl Element for Div with fn prepaint(self, bounds, window) {
  let mut offset : Float = 0.0
  if self.scroll is Some(scroll) {
    // 内容高度 = 最低的子元素底边 + 底部内边距和边框（布局位置相对本元素顶边）
    let mut content_bottom : Float = 0.0
    for child in self.children {
      let layout = window.layout(child.layout_id)
      content_bottom = content_bottom.max(layout.y + layout.height)
    }
    let content_height = content_bottom +
      self.style.padding.bottom +
      self.style.border_widths.bottom
    scroll.max_offset = (content_height - bounds.height).max(0.0)
    scroll.offset = scroll.offset.min(scroll.max_offset)
    offset = scroll.offset
  }
  for child in self.children {
    child.prepaint_at(bounds.x, bounds.y - offset, window)
  }
}

///|
pub impl Element for Div with fn paint(self, bounds, window) {
  let style = self.style
  if style.display is None {
    return
  }
  for shadow in style.box_shadows {
    window.paint_shadow(bounds, style.corner_radii, shadow)
  }
  let has_border = style.border_widths.top > 0.0 ||
    style.border_widths.right > 0.0 ||
    style.border_widths.bottom > 0.0 ||
    style.border_widths.left > 0.0
  if style.background is Some(_) || has_border {
    window.paint_quad(
      bounds,
      background=style.background.unwrap_or(@scene.transparent),
      border_color=style.border_color,
      border_widths=style.border_widths,
      corner_radii=style.corner_radii,
    )
  }
  let paint_children = () => {
    for child in self.children {
      child.paint(window)
    }
  }
  if style.overflow_x is Visible && style.overflow_y is Visible {
    paint_children()
  } else {
    // 裁剪到边框以内
    let b = style.border_widths
    window.with_content_mask(
      @scene.Bounds::new(
        bounds.x + b.left,
        bounds.y + b.top,
        bounds.width - b.left - b.right,
        bounds.height - b.top - b.bottom,
      ),
      paint_children,
    )
  }
}
