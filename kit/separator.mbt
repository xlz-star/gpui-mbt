// 分隔线，移植自 gpui-kit 的 `separator.rs`（Apache-2.0）：横线或竖线，实线或虚线
// （4 像素线段、2 像素间隔），可以在中间带一段说明文字。线是一个绝对定位的 1 像素
// 元素，铺在容器里居中；说明文字压在线上，用背景色盖住线，所以文字两边看起来是
// 断开的。容器本身没有内容撑出来的尺寸，横线的宽度取决于它所在的布局（块里占满、
// 横排的 flex 里是 0），竖线占满父元素的高度；用 `refine` 设外边距、宽高。

///|
/// 线的样式。
#derive(Eq, Debug)
pub(all) enum SeparatorStyle {
  Solid
  Dashed
}

///|
pub struct Separator {
  priv vertical : Bool
  priv mut line_style : SeparatorStyle
  priv mut label : String?
  priv mut color : @scene.Rgba?
  priv mut refine : ((@ui.Div) -> @ui.Div)?
}

///|
/// 横线。
pub fn Separator::horizontal() -> Separator {
  {
    vertical: false,
    line_style: Solid,
    label: None,
    color: None,
    refine: None,
  }
}

///|
/// 竖线，占满父元素的高度。
pub fn Separator::vertical() -> Separator {
  { vertical: true, line_style: Solid, label: None, color: None, refine: None, }
}

///|
/// 虚线的竖线。
pub fn Separator::vertical_dashed() -> Separator {
  Separator::vertical().dashed()
}

///|
/// 虚线的横线。
pub fn Separator::horizontal_dashed() -> Separator {
  Separator::horizontal().dashed()
}

///|
pub fn Separator::dashed(self : Separator) -> Separator {
  self.line_style = Dashed
  self
}

///|
/// 线中间的说明文字，压在线上、盖住那一段线。
pub fn Separator::label(self : Separator, label : String) -> Separator {
  self.label = Some(label)
  self
}

///|
/// 线的颜色，默认是主题的边框色。
pub fn Separator::color(self : Separator, color : @scene.Rgba) -> Separator {
  self.color = Some(color)
  self
}

///|
/// 在分隔线容器自己的样式之后再追加样式。
pub fn Separator::refine(
  self : Separator,
  f : (@ui.Div) -> @ui.Div,
) -> Separator {
  self.refine = Some(f)
  self
}

///|
pub impl @ui.IntoElement for Separator with fn into_any(self) {
  @ui.component(self)
}

///|
/// 铺满容器的那一条 1 像素的线：竖线 1 像素宽、占满高度，横线 1 像素高、占满宽度。
fn Separator::line_base(vertical : Bool) -> @ui.Div {
  let line = @ui.div().absolute()
  if vertical {
    line.w(1.0).h_full() |> ignore
  } else {
    line.h(1.0).w_full() |> ignore
  }
  line
}

///|
/// 虚线：沿线每隔 6 像素画一段 4 像素长的色块。
fn Separator::dashed_line(
  vertical : Bool,
  color : @scene.Rgba,
) -> @ui.AnyElement {
  let paint = (bounds : @scene.Bounds, window : @ui.Window) => {
    let length = if vertical { bounds.height } else { bounds.width }
    let mut offset : Float = 0.0
    while offset < length {
      let dash = (length - offset).min(4.0)
      let segment = if vertical {
        @scene.Bounds::new(bounds.x, bounds.y + offset, 1.0, dash)
      } else {
        @scene.Bounds::new(bounds.x + offset, bounds.y, dash, 1.0)
      }
      window.paint_quad(segment, background=color)
      offset = offset + 6.0
    }
  }
  let canvas = @ui.canvas(paint)
  let holder = Separator::line_base(vertical).flex()
  if vertical {
    canvas.w(1.0).flex_1() |> ignore
    holder.flex_col() |> ignore
  } else {
    canvas.h(1.0).flex_1() |> ignore
  }
  holder.child(canvas).into_any()
}

///|
pub impl @ui.RenderOnce for Separator with fn render(self, _window, _app) {
  let theme = Theme::global()
  let color = self.color.unwrap_or(theme.colors.border)
  let root = @ui.div()
  if self.vertical {
    root.h_full() |> ignore
  }
  root.flex().flex_none().items_center().justify_center() |> ignore
  if self.refine is Some(f) {
    f(root) |> ignore
  }
  match self.line_style {
    Solid => root.child(Separator::line_base(self.vertical).bg(color)) |> ignore
    Dashed => root.child(Separator::dashed_line(self.vertical, color)) |> ignore
  }
  if self.label is Some(label) {
    root.child(
      @ui.div()
      .px(rem(0.5))
      .py(rem(0.25))
      .text_size(rem(0.75))
      .bg(theme.tokens.background)
      .text_color(theme.colors.muted_foreground)
      .child(label),
    )
    |> ignore
  }
  root.into_any()
}
