// 组件尺寸，移植自 gpui-kit 的 `sizing.rs`（Apache-2.0）。gpui-kit 里按
// Tailwind 写的尺寸（`h_8`、`px_2p5`、`text_sm`）以 rem 为单位，这里用
// `rem(n)` 按主题的基准字号换算；直接写像素的保持像素。

///|
/// 组件尺寸：四档，或者直接给像素（`Px`，含义由各组件决定，按钮是高度）。
#derive(Eq, Debug)
pub(all) enum Size {
  XSmall
  Small
  Medium
  Large
  Px(Float)
}

///|
/// `n` 个 rem 的逻辑像素数，rem 取主题的基准字号（默认 16）。
pub fn rem(n : Float) -> Float {
  n * Theme::global().font_size
}

///|
/// 尺寸的简写：`xs`、`sm`、`md`、`lg`，直接给像素时是 `custom`。
pub fn Size::as_str(self : Size) -> String {
  match self {
    XSmall => "xs"
    Small => "sm"
    Medium => "md"
    Large => "lg"
    Px(_) => "custom"
  }
}

///|
/// 由简写或全名得到尺寸，不区分大小写；不认识时为 `Medium`。
pub fn Size::from_str(name : String) -> Size {
  match name.to_lower() {
    "xs" | "xsmall" => XSmall
    "sm" | "small" => Small
    "md" | "medium" => Medium
    "lg" | "large" => Large
    _ => Medium
  }
}

///|
/// 小一档；直接给像素时取它的 0.2 倍（与 gpui-kit 相同）。
pub fn Size::smaller(self : Size) -> Size {
  match self {
    XSmall | Small => XSmall
    Medium => Small
    Large => Medium
    Px(v) => Px(v * 0.2)
  }
}

///|
/// 大一档；直接给像素时取它的 1.2 倍。
pub fn Size::larger(self : Size) -> Size {
  match self {
    XSmall => Small
    Small => Medium
    Medium | Large => Large
    Px(v) => Px(v * 1.2)
  }
}

///|
/// 输入框（以及下拉框等同高的控件）左右内边距。
pub fn Size::input_px(self : Size) -> Float {
  match self {
    Large => 12.0
    Medium => 10.0
    Small => 8.0
    XSmall => 4.0
    Px(_) => 8.0
  }
}

///|
/// 输入框上下内边距。
pub fn Size::input_py(self : Size) -> Float {
  match self {
    Large => 10.0
    Medium => 8.0
    Small => 2.0
    XSmall => 0.0
    Px(_) => 2.0
  }
}

///|
/// 输入框高度。
pub fn Size::input_height(self : Size) -> Float {
  match self {
    Large => rem(2.75)
    Medium => rem(2.0)
    Small => rem(1.5)
    XSmall => rem(1.25)
    Px(v) => v
  }
}

///|
/// 输入框的字号。
pub fn Size::input_text_size(self : Size) -> Float {
  match self {
    XSmall => rem(0.75)
    Small | Medium => rem(0.875)
    Large => rem(1.0)
    Px(v) => v * 0.875
  }
}

///|
/// 按钮的字号。
pub fn Size::button_text_size(self : Size) -> Float {
  match self {
    XSmall => rem(0.75)
    Small | Medium => rem(0.875)
    _ => rem(1.0)
  }
}

///|
/// 图标边长。
pub fn Size::icon_size(self : Size) -> Float {
  match self {
    XSmall => rem(0.75)
    Small => rem(0.875)
    Medium => rem(1.0)
    Large => rem(1.5)
    Px(v) => v
  }
}

///|
/// 列表、菜单里一行的上下内边距。
pub fn Size::list_py(self : Size) -> Float {
  match self {
    Large => rem(0.5)
    Small => rem(0.125)
    _ => rem(0.25)
  }
}

///|
/// 表格一行的高度。
pub fn Size::table_row_height(self : Size) -> Float {
  match self {
    Px(v) => v
    XSmall => 26.0
    Small => 30.0
    Large => 40.0
    Medium => 32.0
  }
}
