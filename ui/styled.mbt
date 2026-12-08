// Div 的样式链式方法。命名沿用 GPUI / Tailwind，长度参数单位是逻辑像素。

///|
/// 改样式后返回自身，便于链式调用。
fn Div::update(self : Div, f : (Style) -> Unit) -> Div {
  f(self.style)
  self
}

// ---- 布局方式 ----

///|
pub fn Div::flex(self : Div) -> Div {
  self.update(s => s.display = Flex)
}

///|
/// 横向 flex（主轴为水平方向）。
pub fn Div::flex_row(self : Div) -> Div {
  self.update(s => {
    s.display = Flex
    s.flex_direction = Row
  })
}

///|
/// 纵向 flex（主轴为垂直方向）。
pub fn Div::flex_col(self : Div) -> Div {
  self.update(s => {
    s.display = Flex
    s.flex_direction = Column
  })
}

///|
pub fn Div::flex_wrap(self : Div) -> Div {
  self.update(s => s.flex_wrap = true)
}

///|
/// 占满剩余空间：可增长、可收缩、基准尺寸为 0。
pub fn Div::flex_1(self : Div) -> Div {
  self.update(s => {
    s.flex_grow = 1.0
    s.flex_shrink = 1.0
    s.flex_basis = Fraction(0.0)
  })
}

///|
pub fn Div::flex_grow(self : Div) -> Div {
  self.update(s => s.flex_grow = 1.0)
}

///|
/// 不随容器收缩。
pub fn Div::flex_none(self : Div) -> Div {
  self.update(s => {
    s.flex_grow = 0.0
    s.flex_shrink = 0.0
  })
}

///|
/// 不参与布局，也不绘制。
pub fn Div::hidden(self : Div) -> Div {
  self.update(s => s.display = None)
}

// ---- 对齐 ----

///|
pub fn Div::items_start(self : Div) -> Div {
  self.update(s => s.align_items = Some(Start))
}

///|
pub fn Div::items_center(self : Div) -> Div {
  self.update(s => s.align_items = Some(Center))
}

///|
pub fn Div::items_end(self : Div) -> Div {
  self.update(s => s.align_items = Some(End))
}

///|
pub fn Div::items_stretch(self : Div) -> Div {
  self.update(s => s.align_items = Some(Stretch))
}

///|
pub fn Div::self_center(self : Div) -> Div {
  self.update(s => s.align_self = Some(Center))
}

///|
pub fn Div::justify_start(self : Div) -> Div {
  self.update(s => s.justify_content = Some(Start))
}

///|
pub fn Div::justify_center(self : Div) -> Div {
  self.update(s => s.justify_content = Some(Center))
}

///|
pub fn Div::justify_end(self : Div) -> Div {
  self.update(s => s.justify_content = Some(End))
}

///|
pub fn Div::justify_between(self : Div) -> Div {
  self.update(s => s.justify_content = Some(SpaceBetween))
}

///|
pub fn Div::justify_around(self : Div) -> Div {
  self.update(s => s.justify_content = Some(SpaceAround))
}

///|
/// 子元素之间的间距（两个方向）。
pub fn Div::gap(self : Div, gap : Float) -> Div {
  self.update(s => {
    s.gap_x = gap
    s.gap_y = gap
  })
}

///|
pub fn Div::gap_x(self : Div, gap : Float) -> Div {
  self.update(s => s.gap_x = gap)
}

///|
pub fn Div::gap_y(self : Div, gap : Float) -> Div {
  self.update(s => s.gap_y = gap)
}

// ---- 尺寸 ----

///|
pub fn Div::w(self : Div, width : Float) -> Div {
  self.update(s => s.width = Px(width))
}

///|
pub fn Div::h(self : Div, height : Float) -> Div {
  self.update(s => s.height = Px(height))
}

///|
pub fn Div::size(self : Div, size : Float) -> Div {
  self.update(s => {
    s.width = Px(size)
    s.height = Px(size)
  })
}

///|
pub fn Div::w_full(self : Div) -> Div {
  self.update(s => s.width = Fraction(1.0))
}

///|
pub fn Div::h_full(self : Div) -> Div {
  self.update(s => s.height = Fraction(1.0))
}

///|
/// 宽度取父元素宽度的 `fraction` 倍（与 GPUI 的 `w(relative(f))` 相同）。
pub fn Div::w_relative(self : Div, fraction : Float) -> Div {
  self.update(s => s.width = Fraction(fraction))
}

///|
/// 高度取父元素高度的 `fraction` 倍。
pub fn Div::h_relative(self : Div, fraction : Float) -> Div {
  self.update(s => s.height = Fraction(fraction))
}

///|
pub fn Div::size_full(self : Div) -> Div {
  self.update(s => {
    s.width = Fraction(1.0)
    s.height = Fraction(1.0)
  })
}

///|
pub fn Div::min_w(self : Div, width : Float) -> Div {
  self.update(s => s.min_width = Px(width))
}

///|
pub fn Div::min_h(self : Div, height : Float) -> Div {
  self.update(s => s.min_height = Px(height))
}

///|
pub fn Div::max_w(self : Div, width : Float) -> Div {
  self.update(s => s.max_width = Px(width))
}

///|
pub fn Div::max_h(self : Div, height : Float) -> Div {
  self.update(s => s.max_height = Px(height))
}

// ---- 内边距 ----

///|
pub fn Div::p(self : Div, padding : Float) -> Div {
  self.update(s => s.padding = @scene.Edges::all(padding))
}

///|
pub fn Div::px(self : Div, padding : Float) -> Div {
  self.update(s => s.padding = { ..s.padding, left: padding, right: padding, })
}

///|
pub fn Div::py(self : Div, padding : Float) -> Div {
  self.update(s => s.padding = { ..s.padding, top: padding, bottom: padding, })
}

///|
pub fn Div::pt(self : Div, padding : Float) -> Div {
  self.update(s => s.padding = { ..s.padding, top: padding, })
}

///|
pub fn Div::pb(self : Div, padding : Float) -> Div {
  self.update(s => s.padding = { ..s.padding, bottom: padding, })
}

///|
pub fn Div::pl(self : Div, padding : Float) -> Div {
  self.update(s => s.padding = { ..s.padding, left: padding, })
}

///|
pub fn Div::pr(self : Div, padding : Float) -> Div {
  self.update(s => s.padding = { ..s.padding, right: padding, })
}

// ---- 外边距 ----

///|
pub fn Div::m(self : Div, margin : Float) -> Div {
  self.update(s => s.margin = Sides::all(Px(margin)))
}

///|
pub fn Div::mx(self : Div, margin : Float) -> Div {
  self.update(s => {
    s.margin = { ..s.margin, left: Px(margin), right: Px(margin), }
  })
}

///|
pub fn Div::my(self : Div, margin : Float) -> Div {
  self.update(s => {
    s.margin = { ..s.margin, top: Px(margin), bottom: Px(margin), }
  })
}

///|
pub fn Div::mt(self : Div, margin : Float) -> Div {
  self.update(s => s.margin = { ..s.margin, top: Px(margin), })
}

///|
pub fn Div::mb(self : Div, margin : Float) -> Div {
  self.update(s => s.margin = { ..s.margin, bottom: Px(margin), })
}

///|
/// 左外边距自动：在 flex 行里把元素推到最右侧。
pub fn Div::ml_auto(self : Div) -> Div {
  self.update(s => s.margin = { ..s.margin, left: Auto, })
}

///|
/// 左右外边距自动：平分剩下的宽度。块级容器里的子元素靠它居中，`self_center` 只
/// 对 flex 项起作用。
pub fn Div::mx_auto(self : Div) -> Div {
  self.update(s => s.margin = { ..s.margin, left: Auto, right: Auto, })
}

// ---- 定位 ----

///|
/// 绝对定位：相对最近的父元素，用 `top` / `left` 等设置偏移。
pub fn Div::absolute(self : Div) -> Div {
  self.update(s => s.position = Absolute)
}

///|
pub fn Div::top(self : Div, offset : Float) -> Div {
  self.update(s => s.inset = { ..s.inset, top: Px(offset), })
}

///|
pub fn Div::left(self : Div, offset : Float) -> Div {
  self.update(s => s.inset = { ..s.inset, left: Px(offset), })
}

///|
pub fn Div::right(self : Div, offset : Float) -> Div {
  self.update(s => s.inset = { ..s.inset, right: Px(offset), })
}

///|
/// 左边离父元素左边父元素宽度的 `fraction` 倍。
pub fn Div::left_relative(self : Div, fraction : Float) -> Div {
  self.update(s => s.inset = { ..s.inset, left: Fraction(fraction), })
}

///|
/// 右边离父元素右边父元素宽度的 `fraction` 倍。
pub fn Div::right_relative(self : Div, fraction : Float) -> Div {
  self.update(s => s.inset = { ..s.inset, right: Fraction(fraction), })
}

///|
pub fn Div::bottom(self : Div, offset : Float) -> Div {
  self.update(s => s.inset = { ..s.inset, bottom: Px(offset), })
}

///|
/// 底边贴着父元素的顶边（`bottom: 100%`），配合 `absolute()` 把弹出层放在父
/// 元素上方。
pub fn Div::bottom_full(self : Div) -> Div {
  self.update(s => s.inset = { ..s.inset, bottom: Fraction(1.0), })
}

///|
/// 顶边贴着父元素的底边（`top: 100%`），配合 `absolute()` 把弹出层放在父元素
/// 下方。
pub fn Div::top_full(self : Div) -> Div {
  self.update(s => s.inset = { ..s.inset, top: Fraction(1.0), })
}

// ---- 外观 ----

///|
pub fn[B : @scene.IntoBackground] Div::bg(self : Div, color : B) -> Div {
  self.update(s => s.background = Some(color.into_background()))
}

///|
/// 整个元素（含阴影和子元素）的不透明度，0 到 1，嵌套时相乘。只影响绘制，
/// 布局和鼠标命中不变。
pub fn Div::opacity(self : Div, opacity : Float) -> Div {
  self.update(s => s.opacity = opacity)
}

///|
/// 平移（逻辑像素）。变换只影响绘制和鼠标命中，不影响布局；以元素中心为
/// 原点，几次调用按调用顺序组合，与 CSS 的 `transform` 相同。
pub fn Div::translate(self : Div, x : Float, y : Float) -> Div {
  self.transform(@scene.Transform::translate(x, y))
}

///|
/// 以元素中心为原点等比缩放，见 `Div::translate`。
pub fn Div::scale(self : Div, factor : Float) -> Div {
  self.transform(@scene.Transform::scale(factor, factor))
}

///|
/// 以元素中心为原点分别缩放宽和高，见 `Div::translate`。
pub fn Div::scale_xy(self : Div, x : Float, y : Float) -> Div {
  self.transform(@scene.Transform::scale(x, y))
}

///|
/// 以元素中心为原点顺时针旋转 `radians` 弧度，见 `Div::translate`。
pub fn Div::rotate(self : Div, radians : Float) -> Div {
  self.transform(@scene.Transform::rotate(radians))
}

///|
/// 追加任意仿射变换（以元素中心为原点），见 `Div::translate`。
pub fn Div::transform(self : Div, transform : @scene.Transform) -> Div {
  self.update(s => s.transform = transform.then(s.transform))
}

///|
/// 按 `MotionTransform` 平移、旋转、缩放（以元素中心为原点），不透明度乘上
/// 它的 `opacity`。配合 `Window::transition` 或 `Window::spring` 做组合动画。
pub fn Div::motion_transform(self : Div, motion : MotionTransform) -> Div {
  self
  .transform(motion.to_transform())
  .update(s => s.opacity = s.opacity * motion.opacity)
}

///|
/// 四边边框宽度；颜色用 `border_color` 设置。
pub fn Div::border(self : Div, width : Float) -> Div {
  self.update(s => s.border_widths = @scene.Edges::all(width))
}

///|
pub fn Div::border_t(self : Div, width : Float) -> Div {
  self.update(s => s.border_widths = { ..s.border_widths, top: width, })
}

///|
pub fn Div::border_b(self : Div, width : Float) -> Div {
  self.update(s => s.border_widths = { ..s.border_widths, bottom: width, })
}

///|
pub fn Div::border_r(self : Div, width : Float) -> Div {
  self.update(s => s.border_widths = { ..s.border_widths, right: width, })
}

///|
pub fn Div::border_l(self : Div, width : Float) -> Div {
  self.update(s => s.border_widths = { ..s.border_widths, left: width, })
}

///|
pub fn Div::border_color(self : Div, color : @scene.Rgba) -> Div {
  self.update(s => s.border_color = color)
}

///|
pub fn Div::rounded(self : Div, radius : Float) -> Div {
  self.update(s => s.corner_radii = @scene.Corners::all(radius))
}

///|
pub fn Div::corner_radii(self : Div, radii : @scene.Corners) -> Div {
  self.update(s => s.corner_radii = radii)
}

///|
/// 追加一层盒阴影；可多次调用叠加。
pub fn Div::shadow(
  self : Div,
  color : @scene.Rgba,
  offset_x~ : Float = 0.0,
  offset_y~ : Float = 0.0,
  blur~ : Float = 0.0,
  spread~ : Float = 0.0,
) -> Div {
  self.update(s => {
    s.box_shadows.push({ color, offset_x, offset_y, blur, spread, })
  })
}

///|
pub fn Div::shadow_sm(self : Div) -> Div {
  self.shadow(@scene.rgba(0x0000001AU), offset_y=1.0, blur=1.5)
}

///|
pub fn Div::shadow_md(self : Div) -> Div {
  self.shadow(@scene.rgba(0x0000001AU), offset_y=4.0, blur=4.0, spread=-1.0)
}

///|
pub fn Div::shadow_lg(self : Div) -> Div {
  self.shadow(@scene.rgba(0x0000001FU), offset_y=10.0, blur=10.0, spread=-3.0)
}

// ---- 溢出 ----

///|
/// 裁剪超出边框的子元素（矩形裁剪，不跟随圆角）。
pub fn Div::overflow_hidden(self : Div) -> Div {
  self.update(s => {
    s.overflow_x = Hidden
    s.overflow_y = Hidden
  })
}

///|
/// 文字只排一行，超出宽度时截短并在末尾加省略号（由子孙的文字元素和富文本
/// 继承，与 GPUI 的 `truncate` 相同：不换行加省略号），同时裁剪超出边框的
/// 内容。在横排的 flex 容器里要能缩窄时配合 `min_w(0.0)`。
pub fn Div::truncate(self : Div) -> Div {
  self.update(s => {
    s.text.nowrap = Some(true)
    s.text.ellipsis = Some(true)
    s.overflow_x = Hidden
    s.overflow_y = Hidden
  })
}

///|
/// 文字不换行（由子孙的文字元素和富文本继承）：排成一行，宽度是内容的
/// 宽度，超出元素的部分要靠 `overflow_hidden` 裁剪，或配合 `text_ellipsis`
/// 截短。与 GPUI 的 `whitespace_nowrap` 相同。
pub fn Div::whitespace_nowrap(self : Div) -> Div {
  self.update(s => s.text.nowrap = Some(true))
}

///|
/// 文字按元素宽度自动换行（默认）；用来取消祖先的 `whitespace_nowrap`。
pub fn Div::whitespace_normal(self : Div) -> Div {
  self.update(s => s.text.nowrap = Some(false))
}

///|
/// 文字超出宽度时截短并在末尾加省略号（由子孙继承，与 GPUI 的
/// `text_ellipsis` 相同）；不加这一项时，不换行的文字超出部分只被裁剪。
pub fn Div::text_ellipsis(self : Div) -> Div {
  self.update(s => s.text.ellipsis = Some(true))
}

///|
/// 文字超出宽度时只裁剪、不加省略号（默认）；用来取消祖先的 `text_ellipsis`。
pub fn Div::text_clip(self : Div) -> Div {
  self.update(s => s.text.ellipsis = Some(false))
}

///|
/// 文字每一行靠左（默认，由子孙继承）。
pub fn Div::text_left(self : Div) -> Div {
  self.update(s => s.text.align = Some(Left))
}

///|
/// 文字每一行在文字元素的宽度里居中（由子孙继承）。
pub fn Div::text_center(self : Div) -> Div {
  self.update(s => s.text.align = Some(Center))
}

///|
/// 文字每一行靠右（由子孙继承）。
pub fn Div::text_right(self : Div) -> Div {
  self.update(s => s.text.align = Some(Right))
}

///|
/// 纵向可滚动：内容不撑大元素，超出部分裁剪，滚动位置由 `handle` 控制。
pub fn Div::overflow_y_scroll(self : Div, handle : ScrollHandle) -> Div {
  self.scroll = Some(handle)
  self.update(s => {
    s.overflow_x = Hidden
    s.overflow_y = Scroll
  })
}

///|
/// 横向可滚动：内容不撑大元素，超出部分裁剪，横向滚动位置由 `handle` 控制。
/// 竖着的滚轮不拨动它（交给外层），只有横向的滚轮分量（`delta_x`）才滚。
pub fn Div::overflow_x_scroll(self : Div, handle : ScrollHandle) -> Div {
  self.scroll = Some(handle)
  self.update(s => {
    s.overflow_x = Scroll
    s.overflow_y = Hidden
  })
}

///|
/// 横纵两个方向都可滚动，滚动位置由 `handle` 控制。
pub fn Div::overflow_scroll(self : Div, handle : ScrollHandle) -> Div {
  self.scroll = Some(handle)
  self.update(s => {
    s.overflow_x = Scroll
    s.overflow_y = Scroll
  })
}

///|
/// 可滚动的元素不画滚动条滑块（内容超出时也不画）：菜单栏、标签条这类自己
/// 处理滚动提示的容器用。滚动本身不受影响。
pub fn Div::hide_scrollbars(self : Div) -> Div {
  self.scrollbars_hidden = true
  self
}

// ---- 文字（由子孙元素继承） ----

///|
pub fn Div::text_color(self : Div, color : @scene.Rgba) -> Div {
  self.update(s => s.text.color = Some(color))
}

///|
pub fn Div::text_size(self : Div, size : Float) -> Div {
  self.update(s => s.text.font_size = Some(size))
}

///|
pub fn Div::line_height(self : Div, height : Float) -> Div {
  self.update(s => s.text.line_height = Some(height))
}

///|
/// 字重：400 常规，600 半粗，700 粗体。
pub fn Div::font_weight(self : Div, weight : Int32) -> Div {
  self.update(s => s.text.weight = Some(weight))
}

///|
pub fn Div::font_family(self : Div, family : String) -> Div {
  self.update(s => s.text.family = Some(family))
}

///|
/// 斜体（由子孙元素继承）。
pub fn Div::italic(self : Div) -> Div {
  self.update(s => s.text.italic = Some(true))
}

///|
/// 下划线（由子孙元素继承）。
pub fn Div::underline(self : Div) -> Div {
  self.update(s => s.text.underline = Some(true))
}

///|
/// 删除线（由子孙元素继承）。
pub fn Div::line_through(self : Div) -> Div {
  self.update(s => s.text.strikethrough = Some(true))
}
