// 侧栏导航用的线条图标：24x24 画布，2 px 圆头描边。颜色在绘制时按文字颜色
// 着色，只看 alpha：要镂空的地方不能靠白色填充遮住，只能不画。

///|
fn icon(body : String) -> String {
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"black\" stroke-width=\"2\" stroke-linecap=\"round\" stroke-linejoin=\"round\">" +
  body +
  "</svg>"
}

///|
/// 概览：房子。
let icon_overview : String = icon(
  "<path d=\"M3 11 L12 4 L21 11\"/><path d=\"M5 10 V20 H19 V10\"/><path d=\"M10 20 V14 H14 V20\"/>",
)

///|
/// 组件：四宫格。
let icon_components : String = icon(
  "<rect x=\"4\" y=\"4\" width=\"6\" height=\"6\" rx=\"1\"/><rect x=\"14\" y=\"4\" width=\"6\" height=\"6\" rx=\"1\"/><rect x=\"4\" y=\"14\" width=\"6\" height=\"6\" rx=\"1\"/><rect x=\"14\" y=\"14\" width=\"6\" height=\"6\" rx=\"1\"/>",
)

///|
/// 布局：带侧栏的窗口。
let icon_layout : String = icon(
  "<rect x=\"3\" y=\"4\" width=\"18\" height=\"16\" rx=\"2\"/><path d=\"M9 4 V20\"/><path d=\"M9 10 H21\"/>",
)

///|
/// 文字：字母 T。
let icon_typography : String = icon(
  "<path d=\"M5 6 V4 H19 V6\"/><path d=\"M12 4 V20\"/><path d=\"M9 20 H15\"/>",
)

///|
/// 设置：三条滑杆，旋钮两侧的线断开。
let icon_settings : String = icon(
  "<path d=\"M4 6 H7 M11 6 H20 M4 12 H13 M17 12 H20 M4 18 H6 M10 18 H20\"/><circle cx=\"9\" cy=\"6\" r=\"2\"/><circle cx=\"15\" cy=\"12\" r=\"2\"/><circle cx=\"8\" cy=\"18\" r=\"2\"/>",
)
