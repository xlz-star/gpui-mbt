// 背景：纯色或两个色标的线性渐变，语义与 GPUI 的 `Background`、
// `linear_gradient`、`linear_color_stop` 相同（Apache-2.0）。

///|
/// 渐变在哪个颜色空间里插值。
#derive(Eq, Debug)
pub(all) enum ColorSpace {
  /// 直接在 sRGB 编码值上插值，与 CSS 渐变的默认行为一致
  Srgb
  /// 转到 Oklab 里插值：中间色在感知上更均匀，不会像 sRGB 插值那样发灰
  Oklab
}

///|
/// 渐变的一个色标：`percentage` 是色标在渐变线上的位置，0 是起点、1 是终点。
#derive(Eq, Debug)
pub(all) struct LinearColorStop {
  color : Rgba
  percentage : Float
}

///|
pub fn linear_color_stop(color : Rgba, percentage : Float) -> LinearColorStop {
  { color, percentage, }
}

///|
/// 填充的背景。
///
/// 渐变角度的约定与 CSS 一致：0 度自下向上，90 度自左向右，180 度自上向下，
/// 顺时针增大。渐变线上的位置 t 按 GPUI 的方式算：把方向向量里较短的那一维
/// 按框的宽高比缩小，沿缩小后的方向投影，再除以方向更靠近的那条边的边长
/// （方向偏水平取宽，否则取高），所以对非正方形的框，对角方向的渐变不是
/// CSS 那种角到角。`from.percentage` 之前是起点色，`to.percentage` 之后是
/// 终点色；两者相等时是一条硬边。
#derive(Eq, Debug)
pub(all) enum Background {
  Solid(Rgba)
  LinearGradient(
    angle~ : Float,
    from~ : LinearColorStop,
    to~ : LinearColorStop,
    color_space~ : ColorSpace,
  )
}

///|
/// 可以当作背景使用的值，让 `Div::bg`、`Window::paint_quad` 这类接口既收
/// 纯色（`Rgba`）也收渐变（`Background`）。
pub(open) trait IntoBackground {
  fn into_background(Self) -> Background
}

///|
pub impl IntoBackground for Rgba with fn into_background(self) {
  Solid(self)
}

///|
pub impl IntoBackground for Background with fn into_background(self) {
  self
}

///|
/// 在 sRGB 空间里插值的线性渐变；`angle` 是角度（度），见 `Background`。
/// 要换颜色空间用 `Background::color_space`。
pub fn linear_gradient(
  angle : Float,
  from : LinearColorStop,
  to : LinearColorStop,
) -> Background {
  LinearGradient(angle~, from~, to~, color_space=Srgb)
}

///|
/// 换渐变的插值颜色空间；纯色不受影响。
pub fn Background::color_space(
  self : Background,
  color_space : ColorSpace,
) -> Background {
  match self {
    Solid(_) => self
    LinearGradient(angle~, from~, to~, ..) =>
      LinearGradient(angle~, from~, to~, color_space~)
  }
}

///|
/// 每个颜色的不透明度都乘以 `factor`（渐变的两个色标各乘一次）。
pub fn Background::opacity(self : Background, factor : Float) -> Background {
  match self {
    Solid(color) => Solid(color.opacity(factor))
    LinearGradient(angle~, from~, to~, color_space~) =>
      LinearGradient(
        angle~,
        from={ ..from, color: from.color.opacity(factor), },
        to={ ..to, color: to.color.opacity(factor), },
        color_space~,
      )
  }
}

///|
/// 是不是完全透明：纯色的 alpha 为 0，或者渐变的两个色标都是。
pub fn Background::is_transparent(self : Background) -> Bool {
  match self {
    Solid(color) => color.a <= 0.0
    LinearGradient(from~, to~, ..) => from.color.a <= 0.0 && to.color.a <= 0.0
  }
}
