// 提示气泡，外观移植自 gpui-kit 的 `tooltip.rs`（Apache-2.0）：鼠标在元素上
// 停留 500 毫秒后，在元素下方显示一行说明，150 毫秒淡入；按下鼠标或移开就
// 收起。gpui-kit 会按窗口边缘翻转位置，这里固定放在下方、左边对齐。

///|
priv struct TooltipState {
  /// 鼠标进入的时间，不在元素上时为 `None`
  mut hovered_at : Double?
  /// 按下鼠标后到移开之前不再显示
  mut dismissed : Bool
}

///|
let tooltip_states : @ui.KeyedState[TooltipState] = @ui.KeyedState::new()

///|
/// 鼠标停留多久后显示，毫秒。
let tooltip_delay : Double = 500.0

///|
/// 给元素加提示文字。`id` 在同一个父元素下要唯一，用来跨帧记住鼠标什么时候
/// 进入的。要在 `render` 里调用（需要 `window`）。
pub fn with_tooltip(
  element : @ui.Div,
  id : String,
  text : String,
  window : @ui.Window,
) -> @ui.Div {
  let state = window.use_keyed_state(tooltip_states, id + "#tooltip", () => {
    hovered_at: None,
    dismissed: false,
  })
  element
  .on_hover((hovered, window, app) => {
    if hovered {
      state.hovered_at = Some(app.now())
    } else {
      state.hovered_at = None
      state.dismissed = false
    }
    window.refresh()
  })
  .on_mouse_down(Left, (_, window, _) => {
    if state.hovered_at is Some(_) && !state.dismissed {
      state.dismissed = true
      window.refresh()
    }
  })
  |> ignore
  guard state.hovered_at is Some(since) &&
    !state.dismissed &&
    window.mouse_position() is Some(_) else {
    return element
  }
  let shown_at = since + tooltip_delay
  if window.app().now() < shown_at {
    window.request_frame_at(shown_at)
    return element
  }
  element.child(@ui.deferred(tooltip_bubble(text)))
}

///|
/// 气泡本身。外层是一个很宽的透明容器，气泡按内容定宽：直接定位在元素下方
/// 的话，可用宽度只有元素那么宽，短按钮的提示会被折成很多行。
fn tooltip_bubble(text : String) -> @ui.AnyElement {
  let theme = Theme::global()
  let c = theme.colors
  let bubble = @ui.div()
    .flex_none()
    .max_w(rem(20.0))
    .bg(theme.tokens.popover)
    .text_color(c.popover_foreground)
    .border(1.0)
    .border_color(c.border)
    .shadow_md()
    .rounded(theme.radius)
    .py(rem(0.125))
    .px(rem(0.5))
    .text_size(rem(0.875))
    .line_height(rem(1.25))
    .font_weight(400)
    .child(text)
    |> @ui.with_animation("tooltip-enter", @ui.Animation::new(150.0), (d, t) => {
      d.opacity(t)
    })
  @ui.div()
  .absolute()
  .top_full()
  .left(0.0)
  .w(4000.0)
  .pt(6.0)
  .flex()
  .flex_row()
  .items_start()
  .child(bubble)
  .into_any()
}
