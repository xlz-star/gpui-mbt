// 弹出框，外观移植自 gpui-kit 的 `popover.rs`（Apache-2.0）：点触发元素
// 打开，内容画在所有元素上面（不受祖先裁剪），点外面或再点触发元素关闭。
// 打开状态按 id 跨帧保存在窗口里；gpui-kit 会按窗口边缘翻转位置、打开时
// 把焦点移进内容，这里固定放在触发元素下方（或上方），不移焦点。

///|
/// 弹出框放在触发元素的哪一边，和哪一侧对齐。
#derive(Eq, Debug)
pub(all) enum PopoverAnchor {
  /// 下方，左边对齐
  BottomLeft
  /// 下方，右边对齐
  BottomRight
  /// 上方，左边对齐
  TopLeft
  /// 上方，右边对齐
  TopRight
}

///|
let popover_open : @ui.KeyedState[Ref[Bool]] = @ui.KeyedState::new()

///|
pub struct Popover {
  priv id : String
  priv mut trigger : @ui.AnyElement?
  priv mut content : ((@ui.Window, @ui.App) -> @ui.AnyElement)?
  priv mut anchor : PopoverAnchor
  priv mut padded : Bool
}

///|
/// 新建弹出框。`id` 在同一个父元素下要唯一，打开状态按它保存。
pub fn Popover::new(id : String) -> Popover {
  { id, trigger: None, content: None, anchor: BottomLeft, padded: true, }
}

///|
/// 触发元素，一般是一个按钮（不用给它设 `on_click`）。
pub fn[E : @ui.IntoElement] Popover::trigger(
  self : Popover,
  trigger : E,
) -> Popover {
  self.trigger = Some(trigger.into_any())
  self
}

///|
/// 打开时显示的内容，打开期间每帧调用。
pub fn Popover::content(
  self : Popover,
  content : (@ui.Window, @ui.App) -> @ui.AnyElement,
) -> Popover {
  self.content = Some(content)
  self
}

///|
pub fn Popover::anchor(self : Popover, anchor : PopoverAnchor) -> Popover {
  self.anchor = anchor
  self
}

///|
/// 内容四周不留内边距（默认 0.75 rem），菜单这类自己排版的内容用。
pub fn Popover::no_padding(self : Popover) -> Popover {
  self.padded = false
  self
}

///|
pub impl @ui.IntoElement for Popover with fn into_any(self) {
  @ui.component(self)
}

///|
pub impl @ui.RenderOnce for Popover with fn render(self, window, _app) {
  let open = window.use_keyed_state(popover_open, self.id + "#popover", () => {
    Ref(false)
  })
  // 触发元素的范围在绘制时记下：点到外面时用它判断按下的是不是触发元素，免得
  // “点外面关闭”和“点触发元素切换”先后执行又打开。记录用的画布叠在触发元素
  // 上，没有命中区域，不挡点击
  let trigger_bounds : Ref[@scene.Bounds?] = Ref(None)
  let root = @ui.div()
    .id(self.id)
    .flex()
    .flex_none()
    .on_click((_, window, _) => {
      open.val = !open.val
      window.refresh()
    })
  if self.trigger is Some(trigger) {
    root.child(trigger) |> ignore
  }
  root.child(
    @ui.div()
    .absolute()
    .top(0.0)
    .left(0.0)
    .size_full()
    .flex()
    .child(
      @ui.canvas((bounds, _) => trigger_bounds.val = Some(bounds)).flex_1(),
    ),
  )
  |> ignore
  guard open.val && self.content is Some(content) else {
    return root.into_any()
  }
  let panel = popover_style(@ui.div().flex_none().occlude())
    .on_mouse_down_out((e, window, _) => {
      let on_trigger = trigger_bounds.val is Some(b) &&
        b.contains(e.position.x, e.position.y)
      if !on_trigger {
        open.val = false
        window.refresh()
      }
    })
    .child(content(window, window.app()))
  if self.padded {
    panel.p(rem(0.75)) |> ignore
  }
  // 外层是很宽的透明容器，内容按自己的宽度排，不会被挤到触发元素那么窄
  let holder = @ui.div().absolute().w(4000.0).flex().flex_row()
  match self.anchor {
    BottomLeft => holder.top_full().left(0.0).pt(4.0).justify_start() |> ignore
    BottomRight => holder.top_full().right(0.0).pt(4.0).justify_end() |> ignore
    TopLeft => holder.bottom_full().left(0.0).pb(4.0).justify_start() |> ignore
    TopRight => holder.bottom_full().right(0.0).pb(4.0).justify_end() |> ignore
  }
  match self.anchor {
    BottomLeft | BottomRight => holder.items_start() |> ignore
    TopLeft | TopRight => holder.items_end() |> ignore
  }
  root.child(@ui.deferred(holder.child(panel))).into_any()
}
