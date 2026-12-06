// 滑块，外观移植自 gpui-kit 的 `slider.rs`（Apache-2.0）：6 像素高的圆角
// 轨道，已选部分用 `slider_bar` 色，16 像素的圆形滑钮。值由调用方保存：
// 在轨道上按下、拖动，或获得焦点后按方向键时调用 `on_change(新值)`。
// gpui-kit 还支持竖向和范围滑块，这里只有横向单值。

///|
pub struct Slider {
  priv id : String
  priv mut value : Double
  priv mut min : Double
  priv mut max : Double
  priv mut step : Double
  priv mut disabled : Bool
  priv mut tab_stop : Bool
  priv mut bar_color : @scene.Rgba?
  priv mut on_change : ((Double, @ui.Window, @ui.App) -> Unit)?
}

///|
/// 新建滑块，范围 0 到 100、步长 1。`id` 在同一个父元素下要唯一。
pub fn Slider::new(id : String) -> Slider {
  {
    id,
    value: 0.0,
    min: 0.0,
    max: 100.0,
    step: 1.0,
    disabled: false,
    tab_stop: true,
    bar_color: None,
    on_change: None,
  }
}

///|
pub fn Slider::value(self : Slider, value : Double) -> Slider {
  self.value = value
  self
}

///|
pub fn Slider::min(self : Slider, min : Double) -> Slider {
  self.min = min
  self
}

///|
pub fn Slider::max(self : Slider, max : Double) -> Slider {
  self.max = max
  self
}

///|
/// 步长：拖动时取整到它的倍数，方向键每次走一步。
pub fn Slider::step(self : Slider, step : Double) -> Slider {
  self.step = step
  self
}

///|
pub fn Slider::disabled(self : Slider, disabled : Bool) -> Slider {
  self.disabled = disabled
  self
}

///|
pub fn Slider::tab_stop(self : Slider, tab_stop : Bool) -> Slider {
  self.tab_stop = tab_stop
  self
}

///|
/// 已选部分和滑钮边框的颜色，默认是主题的 `slider_bar`。
pub fn Slider::bar_color(self : Slider, color : @scene.Rgba) -> Slider {
  self.bar_color = Some(color)
  self
}

///|
pub fn Slider::on_change(
  self : Slider,
  handler : (Double, @ui.Window, @ui.App) -> Unit,
) -> Slider {
  self.on_change = Some(handler)
  self
}

///|
/// 把值限制在范围内并取整到步长。
fn Slider::snap(self : Slider, value : Double) -> Double {
  let value = value.clamp(min=self.min, max=self.max)
  if self.step <= 0.0 {
    return value
  }
  let snapped = self.min + ((value - self.min) / self.step).round() * self.step
  snapped.clamp(min=self.min, max=self.max)
}

///|
/// 值在范围里的比例，0 到 1。
fn Slider::fraction(self : Slider) -> Double {
  if self.max <= self.min {
    return 0.0
  }
  ((self.value - self.min) / (self.max - self.min)).clamp(min=0.0, max=1.0)
}

///|
pub impl @ui.IntoElement for Slider with fn into_any(self) {
  @ui.component(self)
}

///|
pub impl @ui.RenderOnce for Slider with fn render(self, window, _app) {
  let theme = Theme::global()
  let c = theme.colors
  let bar : @scene.Background = match self.bar_color {
    Some(color) => Solid(color)
    None => theme.tokens.slider_bar.background
  }
  let bar = if self.disabled { bar.opacity(0.5) } else { bar }
  let thumb_bg = theme.tokens.slider_thumb.background
  let radius = theme.radius_full()
  let fraction = Float::from_double(self.fraction())
  let focus = window
    .use_focus_handle(self.id)
    .tab_stop(self.tab_stop && !self.disabled)
  let focused = !self.disabled && focus.is_focus_visible(window)
  let ring = c.ring.opacity(0.5)
  // 轨道的位置在绘制时记下，拖动时按它把鼠标位置换算成值
  let track : Ref[@scene.Bounds?] = Ref(None)
  let paint = (bounds : @scene.Bounds, window : @ui.Window) => {
    track.val = Some(bounds)
    let corners = @scene.Corners::all(radius.min(bounds.height / 2.0))
    window.paint_quad(bounds, background=bar.opacity(0.2), corner_radii=corners)
    let filled = bounds.width * fraction
    if filled > 0.0 {
      window.paint_quad(
        @scene.Bounds::new(bounds.x, bounds.y, filled, bounds.height),
        background=bar,
        corner_radii=corners,
      )
    }
    // 滑钮：16 像素，1 像素的半透明 bar 色描边，中心在已选部分的末端
    let size : Float = 16.0
    let thumb = @scene.Bounds::new(
      bounds.x + filled - size / 2.0,
      bounds.y + (bounds.height - size) / 2.0,
      size,
      size,
    )
    let round = (b : @scene.Bounds) => {
      @scene.Corners::all(radius.min(b.width / 2.0))
    }
    if focused {
      let outer = thumb.dilate(3.0)
      window.paint_quad(
        outer,
        background=@scene.transparent,
        border_color=ring,
        border_widths=@scene.Edges::all(3.0),
        corner_radii=round(outer),
      )
    }
    window.paint_quad(
      thumb,
      background=bar.opacity(0.5),
      corner_radii=round(thumb),
    )
    let inner = thumb.dilate(-1.0)
    window.paint_quad(inner, background=thumb_bg, corner_radii=round(inner))
  }
  let root = h_flex()
    .id(self.id)
    .w_full()
    .h(rem(1.5))
    .child(@ui.canvas(paint).h(6.0).flex_1())
  if !self.disabled {
    root.track_focus(focus).key_context("KitSlider") |> ignore
    if self.on_change is Some(on_change) {
      let set_at = (x : Float, window : @ui.Window, app : @ui.App) => {
        guard track.val is Some(b) && b.width > 0.0 else { return }
        let t = ((x - b.x) / b.width).clamp(min=0.0, max=1.0).to_double()
        // 拖动期间监听者可能还是按下那一帧的，`self.value` 不一定是最新值，
        // 不拿它比较，每次移动都报告
        on_change(self.snap(self.min + t * (self.max - self.min)), window, app)
      }
      let nudge = (direction : Double) => {
        (window : @ui.Window, app : @ui.App) => {
          let step = if self.step > 0.0 {
            self.step
          } else {
            (self.max - self.min) / 100.0
          }
          let value = self.snap(self.value + direction * step)
          if value != self.value {
            on_change(value, window, app)
          }
        }
      }
      root
      .on_drag((event, window, app) => {
        match event {
          Start(p) => set_at(p.x, window, app)
          Move(position~, ..) => set_at(position.x, window, app)
          End => ()
        }
      })
      .on_action(increase, nudge(1.0))
      .on_action(decrease, nudge(-1.0))
      |> ignore
    }
  }
  root.into_any()
}
