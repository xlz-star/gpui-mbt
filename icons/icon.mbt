///|
/// 图标元素：默认 16 px、不随 flex 伸缩，颜色继承文字颜色；`size`、
/// `text_color` 可以再改。
pub fn icon(name : IconName) -> @ui.Svg {
  @ui.svg(name.svg()).size(16.0).flex_none()
}
