// 组件共用的样式，移植自 gpui-kit 的 `styled.rs`（Apache-2.0）：横排、竖排
// 容器，焦点环，弹层、通知、凸起控件的阴影。阴影的模糊半径照 gpui-kit 取
// Tailwind 的一半：CSS 的模糊半径是高斯标准差的两倍，这里的着色器（和 GPUI
// 一样）直接拿它当标准差。

///|
/// 横排、垂直居中的 flex 容器。
pub fn h_flex() -> @ui.Div {
  @ui.div().flex().flex_row().items_center()
}

///|
/// 竖排的 flex 容器。
pub fn v_flex() -> @ui.Div {
  @ui.div().flex().flex_col()
}

///|
/// 焦点环的宽度。
let focus_ring_width : Float = 3.0

///|
/// 主题关掉焦点环（`Theme::focus_ring` 为假）时，没有边框的元素在哪里画一条
/// 1 像素的焦点线。
pub(all) enum FocusLine {
  /// 画在元素边上，用 `ring` 色。适合没有底色、内容离边有距离的元素
  Edge
  /// 往里缩一点，用给定的颜色。适合有底色的元素（`ring` 色可能和底色接近），
  /// 一般给元素自己的文字颜色
  Inside(@scene.Rgba)
  /// 画在元素外面一点，用 `ring` 色。适合没有内边距的元素（画在边上会碰到文字）
  Outside
}

///|
/// 给获得焦点的控件加上组件库统一的焦点外观：边框染成 `ring` 色，边框外画
/// 一圈半透明的焦点环。`radius` 是元素自己的圆角（四角不同时给 `corners`），
/// `border` 是边框宽度，焦点环据此贴着边框外沿。
///
/// 焦点环画在元素外面，裁剪内容的祖先会把它切掉：给它留几个像素，或者不要
/// 裁剪。主题关掉焦点环时只染边框；没有边框的元素按 `line` 画一条 1 像素的线。
pub fn focus_ring(
  element : @ui.Div,
  radius~ : Float,
  corners? : @scene.Corners,
  border~ : Float = 0.0,
  line~ : FocusLine = Edge,
) -> @ui.Div {
  let theme = Theme::global()
  let ring = theme.colors.ring
  let corners = corners.unwrap_or(@scene.Corners::all(radius))
  // 和元素的圆角同心：往外扩 `d` 时圆角加 `d`，往里缩时减（不小于 0）
  let grow = (d : Float) => @scene.Corners::{
    top_left: (corners.top_left + d).max(0.0),
    top_right: (corners.top_right + d).max(0.0),
    bottom_right: (corners.bottom_right + d).max(0.0),
    bottom_left: (corners.bottom_left + d).max(0.0),
  }
  if theme.focus_ring {
    let outset = focus_ring_width + border
    return element
      .border_color(ring)
      .child(
        @ui.div()
        .flex_none()
        .absolute()
        .top(-outset)
        .left(-outset)
        .right(-outset)
        .bottom(-outset)
        .border(focus_ring_width)
        .border_color(ring.opacity(0.5))
        .corner_radii(grow(focus_ring_width)),
      )
  }
  if border > 0.0 {
    return element.border_color(ring)
  }
  let gap = rem(0.125)
  let (color, inset) : (@scene.Rgba, Float) = match line {
    Edge => (ring, 0.0)
    Inside(color) => (color, gap)
    Outside => (ring, -gap)
  }
  element.child(
    @ui.div()
    .flex_none()
    .absolute()
    .top(inset)
    .left(inset)
    .right(inset)
    .bottom(inset)
    .border(1.0)
    .border_color(color)
    .corner_radii(grow(-inset)),
  )
}

///|
fn with_alpha(color : @scene.Rgba, alpha : Float) -> @scene.Rgba {
  { ..color, a: alpha, }
}

///|
/// 带不透明度的黑色。
fn black(alpha : Float) -> @scene.Rgba {
  { r: 0.0, g: 0.0, b: 0.0, a: alpha, }
}

///|
/// 弹层的阴影（shadcn/ui 的 1 像素描边 + `shadow-md`），`strength` 是 0 到 1
/// 的浓度，入场动画时逐渐加深，静止时为 1。描边是半透明的阴影层而不是边框：
/// 下面的阴影能透过它，边缘和阴影看起来是一体的。
pub fn popover_shadow(element : @ui.Div, strength~ : Float = 1.0) -> @ui.Div {
  let strength = strength.clamp(min=0.0, max=1.0)
  let ring = with_alpha(Theme::global().colors.foreground, 0.1 * strength)
  let ink = black(0.1 * strength)
  element
  .shadow(ring, blur=0.0, spread=1.0)
  .shadow(ink, offset_y=4.0, blur=3.0, spread=-1.0)
  .shadow(ink, offset_y=2.0, blur=2.0, spread=-2.0)
}

///|
/// 通知卡片的阴影（shadcn/ui 的 `shadow-lg`），比弹层更高；没有描边层，通知
/// 自己画 1 像素边框。
pub fn toast_shadow(element : @ui.Div, strength~ : Float = 1.0) -> @ui.Div {
  let ink = black(0.1 * strength.clamp(min=0.0, max=1.0))
  element
  .shadow(ink, offset_y=10.0, blur=7.5, spread=-3.0)
  .shadow(ink, offset_y=4.0, blur=3.0, spread=-4.0)
}

///|
/// 凸起控件的阴影（shadcn/ui 的 `shadow-sm`），例如分段标签栏里选中的那一格。
pub fn raised_shadow(element : @ui.Div) -> @ui.Div {
  let ink = black(0.1)
  element
  .shadow(ink, offset_y=1.0, blur=1.5)
  .shadow(ink, offset_y=1.0, blur=1.0, spread=-1.0)
}

///|
/// 控件的轻微阴影（Tailwind 的 `shadow-xs`）。
fn shadow_xs(element : @ui.Div) -> @ui.Div {
  element.shadow(black(0.05), offset_y=1.0, blur=1.0)
}

///|
/// 弹层外观：底色、文字颜色、阴影和圆角。弹出框、菜单、下拉列表共用它，
/// 外观不会各自走样。
pub fn popover_style(element : @ui.Div) -> @ui.Div {
  let theme = Theme::global()
  popover_shadow(
    element
    .bg(theme.colors.popover)
    .text_color(theme.colors.popover_foreground)
    .rounded(theme.radius),
  )
}

///|
/// 输入框类控件的底色：深色主题是半透明的输入框颜色，浅色主题就是背景色。
pub fn Theme::input_background(self : Theme) -> @scene.Rgba {
  if self.is_dark() {
    mix_oklab(self.colors.input, @scene.transparent, 0.3)
  } else {
    self.colors.background
  }
}
