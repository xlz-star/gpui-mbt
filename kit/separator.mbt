// 分隔线，移植自 gpui-kit 的 `separator.rs`（Apache-2.0）：横线或竖线，
// 实线或虚线（4 像素线段、2 像素间隔），横线可以在中间带一段说明文字。

///|
pub struct Separator {
  priv vertical : Bool
  priv mut dashed : Bool
  priv mut label : String?
  priv mut color : @scene.Rgba?
}

///|
/// 横线，占满父元素的宽度。
pub fn Separator::horizontal() -> Separator {
  { vertical: false, dashed: false, label: None, color: None, }
}

///|
/// 竖线，占满父元素的高度。
pub fn Separator::vertical() -> Separator {
  { vertical: true, dashed: false, label: None, color: None, }
}

///|
pub fn Separator::dashed(self : Separator) -> Separator {
  self.dashed = true
  self
}

///|
/// 横线中间的说明文字。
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
pub impl @ui.IntoElement for Separator with fn into_any(self) {
  @ui.component(self)
}

///|
/// 一段线：实线是一个 1 像素宽的色块，虚线按 4 + 2 像素画短色块。
fn Separator::line(self : Separator, color : @scene.Rgba) -> @ui.AnyElement {
  let vertical = self.vertical
  if !self.dashed {
    let line = @ui.div().flex_none().bg(color)
    if vertical {
      line.w(1.0).h_full() |> ignore
    } else {
      line.h(1.0).flex_1() |> ignore
    }
    return line.into_any()
  }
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
  if vertical {
    canvas.w(1.0).flex_1() |> ignore
  } else {
    canvas.h(1.0).flex_1() |> ignore
  }
  canvas.into_any()
}

///|
pub impl @ui.RenderOnce for Separator with fn render(self, _window, _app) {
  let theme = Theme::global()
  let color = self.color.unwrap_or(theme.colors.border)
  if self.vertical {
    return v_flex().flex_none().h_full().child(self.line(color)).into_any()
  }
  let root = h_flex().flex_none().w_full().child(self.line(color))
  if self.label is Some(label) {
    root
    .child(
      @ui.div()
      .flex_none()
      .px(rem(0.5))
      .py(rem(0.25))
      .text_size(rem(0.75))
      .bg(theme.tokens.background)
      .text_color(theme.colors.muted_foreground)
      .child(label),
    )
    .child(self.line(color))
    |> ignore
  }
  root.into_any()
}
