// 弹出框、提示气泡、提示条、快捷键提示的行为测试：打开、关闭、焦点、翻转、
// 延迟、宽限期、接替、快捷键文字、Markdown。画出来的东西靠底色认：给内容一个
// 独一无二的底色，再从场景里按底色找它的位置。

///|
/// 带假时钟、登记了组件按键的窗口。`motion` 为假时关掉动态效果（动画直接到终点），
/// 为真时动画按假时钟走；`fonts` 为真时加载系统字体（要量文字尺寸时用）。
fn overlay_env(
  motion~ : Bool = false,
  fonts~ : Bool = false,
) -> (@ui.App, @ui.Window, Ref[Double]) {
  let app = @ui.App::new()
  if fonts {
    app.text_system().load_system_fonts() |> ignore
  }
  @kit.setup(app)
  @kit.Theme::change(Light, app)
  // 提示的默认值是全局的：每个测试从 gpui-kit 的默认值开始
  @kit.TooltipDefaults::new().install(app)
  let now = Ref(0.0)
  app.set_clock(() => now.val)
  app.set_reduce_motion(!motion)
  (app, @ui.Window::new(app), now)
}

///|
fn overlay_frame(
  window : @ui.Window,
  root : @ui.Div,
  width~ : Float = 400.0,
  height~ : Float = 300.0,
) -> Unit {
  window.draw(root.into_any(), width, height, 1.0)
}

///|
/// 一整个窗口大的横排容器，子元素按内容定宽、贴着左上角排。
fn overlay_row(width~ : Float = 400.0, height~ : Float = 300.0) -> @ui.Div {
  @ui.div().w(width).h(height).flex().flex_row().items_start()
}

///|
fn overlay_move(window : @ui.Window, x : Float, y : Float) -> Unit {
  window.dispatch_mouse_event(
    Move({ position: { x, y, }, modifiers: @ui.Modifiers::none(), }),
  )
}

///|
fn overlay_press(
  window : @ui.Window,
  x : Float,
  y : Float,
  button~ : @ui.MouseButton = Left,
) -> Unit {
  window.dispatch_mouse_event(
    Down({ button, position: { x, y, }, modifiers: @ui.Modifiers::none(), }),
  )
}

///|
fn overlay_release(
  window : @ui.Window,
  x : Float,
  y : Float,
  button~ : @ui.MouseButton = Left,
) -> Unit {
  window.dispatch_mouse_event(
    Up({ button, position: { x, y, }, modifiers: @ui.Modifiers::none(), }),
  )
}

///|
fn overlay_click(
  window : @ui.Window,
  x : Float,
  y : Float,
  button~ : @ui.MouseButton = Left,
) -> Unit {
  overlay_press(window, x, y, button~)
  overlay_release(window, x, y, button~)
}

///|
/// 把假时钟拨快 `ms` 毫秒，调用到点的定时器，并让到点要重画的窗口标脏。
fn overlay_tick(
  app : @ui.App,
  now : Ref[Double],
  window : @ui.Window,
  ms : Double,
) -> Unit {
  now.val = now.val + ms
  app.poll_background() |> ignore
  window.advance_time() |> ignore
}

///|
/// 场景里底色是 `color` 的方块（取最后画的一个）。
fn overlay_quad(window : @ui.Window, color : @scene.Rgba) -> @scene.Bounds? {
  let mut found = None
  for q in window.scene().quads() {
    if q.background == Solid(color) {
      found = Some(q.bounds)
    }
  }
  found
}

///|
/// 同 `overlay_quad`，但只算没被裁掉的部分：气泡在渐变大小的容器里被裁剪时，
/// 看得见的宽度才是它这一刻的宽度。
fn overlay_visible(window : @ui.Window, color : @scene.Rgba) -> @scene.Bounds? {
  let mut found = None
  for q in window.scene().quads() {
    if q.background == Solid(color) {
      found = Some(q.bounds.intersect(q.content_mask.bounds))
    }
  }
  found
}

///|
fn overlay_shown(window : @ui.Window, color : @scene.Rgba) -> Bool {
  overlay_quad(window, color) is Some(_)
}

///|
/// 内容是固定大小色块的弹出框。
fn overlay_popover(
  id : String,
  color : @scene.Rgba,
  size~ : Float = 60.0,
) -> @kit.Popover {
  @kit.Popover::new(id)
  .trigger(@kit.Button::new(id + "-trigger").label("打开"))
  .content((_, _) => @ui.div().w(size).h(size).bg(color).into_any())
}

///|
test "弹出框：点触发元素打开、再点关闭；点外面、按 Esc 关闭；回调只报告真正的变化" {
  let (_, window, _) = overlay_env()
  let marker = @scene.rgb(0x123456U)
  let changes : Array[Bool] = []
  let root = () => {
    overlay_row().child(
      overlay_popover("p", marker).on_open_change((open, _, _) => {
        changes.push(open)
      }),
    )
  }
  overlay_frame(window, root())
  assert_false(overlay_shown(window, marker))
  overlay_click(window, 10.0, 10.0)
  overlay_frame(window, root())
  assert_true(overlay_shown(window, marker))
  // 再点触发元素：“点外面关闭”先执行，随后的切换不再把它打开
  overlay_click(window, 10.0, 10.0)
  overlay_frame(window, root())
  assert_false(overlay_shown(window, marker))
  overlay_click(window, 10.0, 10.0)
  overlay_frame(window, root())
  assert_true(overlay_shown(window, marker))
  overlay_click(window, 350.0, 250.0)
  overlay_frame(window, root())
  assert_false(overlay_shown(window, marker))
  overlay_click(window, 10.0, 10.0)
  overlay_frame(window, root())
  assert_true(overlay_shown(window, marker))
  // Esc：焦点已经移进内容，内容里的 Cancel 关闭它
  window.dispatch_key_down({
    keystroke: @ui.Keystroke::parse("escape"),
    is_held: false,
  })
  |> ignore
  overlay_frame(window, root())
  assert_false(overlay_shown(window, marker))
  assert_eq(changes, [true, false, true, false, true, false])
}

///|
test "弹出框：点内容不会把它关掉；点内容里的按钮照常响应" {
  let (_, window, _) = overlay_env()
  let marker = @scene.rgb(0x223344U)
  let clicks = Ref(0)
  let root = () => {
    overlay_row().child(
      @kit.Popover::new("p")
      .trigger(@kit.Button::new("t").label("打开"))
      .content((_, _) => {
        @ui.div()
        .w(120.0)
        .h(60.0)
        .bg(marker)
        .child(
          @kit.Button::new("inner")
          .label("内部")
          .on_click((_, _) => clicks.val += 1),
        )
        .into_any()
      }),
    )
  }
  overlay_frame(window, root())
  overlay_click(window, 10.0, 10.0)
  overlay_frame(window, root())
  let content = overlay_quad(window, marker).unwrap()
  // 点内容的空白处、再点里面的按钮
  overlay_click(
    window,
    content.x + content.width - 4.0,
    content.y + content.height - 4.0,
  )
  overlay_frame(window, root())
  assert_true(overlay_shown(window, marker))
  overlay_click(window, content.x + 10.0, content.y + 10.0)
  overlay_frame(window, root())
  assert_true(overlay_shown(window, marker))
  assert_eq(clicks.val, 1)
}

///|
test "弹出框：触发元素上回车、空格切换；焦点移进内容，Esc 关闭后焦点回到触发元素" {
  let (_, window, _) = overlay_env()
  let marker = @scene.rgb(0x334455U)
  let states : Array[@kit.PopoverState] = []
  let root = () => {
    overlay_row().child(
      @kit.Popover::new("p")
      .trigger(@kit.Button::new("t").label("打开"))
      .content_with_state((state, _, _) => {
        if states.is_empty() {
          states.push(state)
        }
        @ui.div().w(60.0).h(60.0).bg(marker).into_any()
      }),
    )
  }
  let key = (source : String) => {
    window.dispatch_key_down({
      keystroke: @ui.Keystroke::parse(source),
      is_held: false,
    })
    |> ignore
    overlay_frame(window, root())
  }
  overlay_frame(window, root())
  // Tab 让触发按钮拿到焦点；打开前没有元素有焦点
  assert_true(window.focused_id() is None)
  key("tab")
  let trigger_focus = window.focused_id()
  assert_true(trigger_focus is Some(_))
  key("enter")
  assert_true(overlay_shown(window, marker))
  assert_true(states[0].focus_handle().is_focused(window))
  assert_true(window.focused_id() != trigger_focus)
  // 内容里按回车、空格不会切换（留给里面的控件）
  key("enter")
  key("space")
  assert_true(overlay_shown(window, marker))
  key("escape")
  assert_false(overlay_shown(window, marker))
  assert_eq(window.focused_id(), trigger_focus)
  // 焦点回到触发元素之后，空格又能打开
  key("space")
  assert_true(overlay_shown(window, marker))
  key("escape")
  assert_eq(window.focused_id(), trigger_focus)
}

///|
test "弹出框：用鼠标点开时按钮拿到焦点，Esc 关闭后焦点还给它，再按空格又能打开" {
  let (_, window, _) = overlay_env()
  let marker = @scene.rgb(0x445566U)
  let root = () => overlay_row().child(overlay_popover("p", marker))
  overlay_frame(window, root())
  assert_true(window.focused_id() is None)
  overlay_click(window, 10.0, 10.0)
  overlay_frame(window, root())
  assert_true(overlay_shown(window, marker))
  let key = (source : String) => {
    window.dispatch_key_down({
      keystroke: @ui.Keystroke::parse(source),
      is_held: false,
    })
    |> ignore
    overlay_frame(window, root())
  }
  key("escape")
  assert_false(overlay_shown(window, marker))
  key("space")
  assert_true(overlay_shown(window, marker))
}

///|
test "弹出框：触发元素不能聚焦、打开前没有焦点时，关闭后也没有（不能停在已经消失的内容上）" {
  let (_, window, _) = overlay_env()
  let marker = @scene.rgb(0x445567U)
  let root = () => {
    overlay_row().child(
      @kit.Popover::new("p")
      .trigger(@ui.div().w(40.0).h(20.0))
      .content((_, _) => @ui.div().w(60.0).h(60.0).bg(marker).into_any()),
    )
  }
  overlay_frame(window, root())
  assert_true(window.focused_id() is None)
  overlay_click(window, 10.0, 10.0)
  overlay_frame(window, root())
  assert_true(overlay_shown(window, marker))
  // 打开后焦点在内容里
  assert_true(window.focused_id() is Some(_))
  overlay_click(window, 390.0, 290.0)
  overlay_frame(window, root())
  assert_false(overlay_shown(window, marker))
  assert_true(window.focused_id() is None)
}

///|
test "弹出框：track_focus 指定的句柄在打开时拿到焦点，关闭后焦点还回去" {
  let (app, window, _) = overlay_env()
  let marker = @scene.rgb(0x445568U)
  let inner = app.focus_handle()
  let root = () => {
    overlay_row().child(
      @kit.Popover::new("p")
      .track_focus(inner)
      .trigger(@kit.Button::new("t").label("开"))
      .content((_, _) => {
        @ui.div().w(60.0).h(60.0).bg(marker).track_focus(inner).into_any()
      }),
    )
  }
  overlay_frame(window, root())
  overlay_frame(window, root())
  window.dispatch_key_down({
    keystroke: @ui.Keystroke::parse("tab"),
    is_held: false,
  })
  |> ignore
  overlay_frame(window, root())
  let trigger_focus = window.focused_id()
  window.dispatch_key_down({
    keystroke: @ui.Keystroke::parse("enter"),
    is_held: false,
  })
  |> ignore
  overlay_frame(window, root())
  assert_true(overlay_shown(window, marker))
  assert_eq(window.focused_id(), Some(inner.id()))
  window.dispatch_key_down({
    keystroke: @ui.Keystroke::parse("escape"),
    is_held: false,
  })
  |> ignore
  overlay_frame(window, root())
  assert_false(overlay_shown(window, marker))
  assert_eq(window.focused_id(), trigger_focus)
}

///|
/// 触发元素是 `at` 处 40x40 的方块，弹出框内容是 60x60 的色块、没有外观（没有
/// 内边距），默认打开。返回内容的左上角，窗口大小 `size`。
fn overlay_anchor_origin(
  anchor : @ui.Anchor,
  offset? : Float,
  arrow~ : Bool = false,
  flip~ : Bool = true,
  at~ : (Float, Float) = (200.0, 200.0),
  size~ : (Float, Float) = (800.0, 600.0),
) -> (Float, Float)? {
  let (_, window, _) = overlay_env()
  let marker = @scene.rgb(0x654321U)
  let popover = @kit.Popover::new("p")
    .anchor(anchor)
    .appearance(false)
    .arrow(arrow)
    .flip(flip)
    .default_open(true)
    .trigger(@ui.div().w(40.0).h(40.0))
    .content((_, _) => @ui.div().w(60.0).h(60.0).bg(marker).into_any())
  if offset is Some(gap) {
    popover.offset(gap) |> ignore
  }
  let root = @ui.div()
    .size_full()
    .child(@ui.div().absolute().left(at.0).top(at.1).child(popover))
  overlay_frame(window, root, width=size.0, height=size.1)
  overlay_quad(window, marker).map(b => (b.x, b.y))
}

///|
test "弹出框：锚角贴在触发元素的各条边上，间距沿向外的方向（默认 0.25rem）" {
  // 弹出框自己的 TopLeft 在触发元素下方、左边对齐，默认间距 4
  assert_eq(overlay_anchor_origin(TopLeft), Some((200.0, 244.0)))
  let cases : Array[(@ui.Anchor, Float, Float)] = [
    (BottomLeft, 200.0, 128.0),
    (BottomCenter, 190.0, 128.0),
    (BottomRight, 180.0, 128.0),
    (TopLeft, 200.0, 252.0),
    (TopCenter, 190.0, 252.0),
    (TopRight, 180.0, 252.0),
    (RightCenter, 128.0, 190.0),
    (LeftCenter, 252.0, 190.0),
  ]
  for case in cases {
    let (anchor, x, y) = case
    assert_eq(overlay_anchor_origin(anchor, offset=12.0), Some((x, y)))
  }
}

///|
test "弹出框：箭头占的位置算进间距，不改变对齐；没有箭头时回到原位" {
  // 触发元素下边 48，加间距 12，再加箭头长度 6
  assert_eq(
    overlay_anchor_origin(TopLeft, offset=12.0, arrow=true, at=(200.0, 8.0)),
    Some((200.0, 66.0)),
  )
  assert_eq(
    overlay_anchor_origin(TopRight, offset=12.0, at=(200.0, 8.0)),
    Some((180.0, 60.0)),
  )
}

///|
test "弹出框：靠近窗口边缘时翻到对侧、再平移收进窗口；flip(false) 只平移（gpui-kit 的行为）" {
  // 下方放不下：翻到上方，间距照旧
  assert_eq(
    overlay_anchor_origin(TopLeft, at=(200.0, 540.0)),
    Some((200.0, 476.0)),
  )
  // 只平移：顶到窗口下边留 8 像素边距的位置，盖住触发元素
  assert_eq(
    overlay_anchor_origin(TopLeft, at=(200.0, 540.0), flip=false),
    Some((200.0, 532.0)),
  )
  // 上方放不下：翻到下方（有箭头时间距加上箭头长度）
  assert_eq(
    overlay_anchor_origin(
      BottomCenter,
      offset=12.0,
      arrow=true,
      at=(200.0, 8.0),
    ),
    Some((190.0, 66.0)),
  )
  // 不翻时夹在窗口边距上，不会落到触发元素下面
  assert_eq(
    overlay_anchor_origin(
      BottomCenter,
      offset=12.0,
      arrow=true,
      at=(200.0, 8.0),
      flip=false,
    ),
    Some((190.0, 8.0)),
  )
  // 右边放不下：向左平移，留 8 像素边距
  assert_eq(
    overlay_anchor_origin(TopLeft, at=(380.0, 100.0), size=(400.0, 600.0)),
    Some((332.0, 144.0)),
  )
  // 两个方向都放不下：先翻再平移
  assert_eq(
    overlay_anchor_origin(TopLeft, at=(380.0, 560.0), size=(400.0, 600.0)),
    Some((332.0, 496.0)),
  )
}

///|
test "弹出框：boundary 把弹出框限制在分栏里，翻侧和平移都按它的边" {
  let (_, window, _) = overlay_env()
  let marker = @scene.rgb(0x654322U)
  let root = () => {
    @ui.div()
    .size_full()
    .child(
      @ui.div()
      .absolute()
      .left(150.0)
      .top(250.0)
      .child(
        @kit.Popover::new("p")
        .appearance(false)
        .default_open(true)
        .boundary(@scene.Bounds::new(100.0, 100.0, 200.0, 200.0))
        .trigger(@ui.div().w(40.0).h(40.0))
        .content((_, _) => @ui.div().w(60.0).h(60.0).bg(marker).into_any()),
      ),
    )
  }
  overlay_frame(window, root(), width=800.0, height=600.0)
  // 下方到 354，超出分栏的下边 300：翻到上方（窗口里下方是放得下的）
  let b = overlay_quad(window, marker).unwrap()
  assert_eq((b.x, b.y), (150.0, 186.0))
}

///|
test "弹出框：全局布局方向是从右到左时锚角左右对调，弹出框和触发元素的右边对齐" {
  let marker = @scene.rgb(0x654323U)
  let make = (anchor : @ui.Anchor) => {
    @ui.div()
    .size_full()
    .child(
      @ui.div()
      .absolute()
      .left(200.0)
      .top(100.0)
      .child(
        @kit.Popover::new("p")
        .appearance(false)
        .offset(0.0)
        .default_open(true)
        .anchor(anchor)
        .trigger(@ui.div().w(40.0).h(40.0))
        .content((_, _) => @ui.div().w(60.0).h(20.0).bg(marker).into_any()),
      ),
    )
  }
  let left_of = (direction : @ui.LayoutDirection, anchor : @ui.Anchor) => {
    let (app, window, _) = overlay_env()
    direction.set_global(app)
    overlay_frame(window, make(anchor), width=800.0, height=600.0)
    overlay_quad(window, marker).map(b => b.x)
  }
  // 触发元素 200..240，弹出框 60 宽：左对齐是 200，右对齐是 180
  assert_eq(left_of(Ltr, TopLeft), Some(200.0))
  assert_eq(left_of(Rtl, TopLeft), Some(180.0))
  // 锚角写的是起点边、终点边：从右到左时 `TopRight` 回到左对齐
  assert_eq(left_of(Ltr, TopRight), Some(180.0))
  assert_eq(left_of(Rtl, TopRight), Some(200.0))
}

///|
test "弹出框：trigger_style 改的是排进父元素布局、弹出框锚定的那个容器" {
  let (_, window, _) = overlay_env()
  let marker = @scene.rgb(0x654324U)
  let make = (styled : Bool) => {
    let popover = @kit.Popover::new("p")
      .appearance(false)
      .offset(0.0)
      .anchor(TopRight)
      .default_open(true)
      .trigger(@ui.div().w(40.0).h(40.0))
      .content((_, _) => @ui.div().w(20.0).h(20.0).bg(marker).into_any())
    if styled {
      popover.trigger_style(d => d.w_full()) |> ignore
    }
    @ui.div()
    .size_full()
    .child(
      @kit.h_flex().absolute().left(100.0).top(100.0).w(200.0).child(popover),
    )
  }
  overlay_frame(window, make(false), width=800.0, height=600.0)
  // 容器只包着 40 宽的触发元素：弹出框右边贴在 140
  assert_eq(
    overlay_quad(window, marker).map(b => (b.x, b.y)),
    Some((120.0, 140.0)),
  )
  overlay_frame(window, make(true), width=800.0, height=600.0)
  // w_full 让容器撑满 200 宽的一行：弹出框右边贴在 300
  assert_eq(
    overlay_quad(window, marker).map(b => (b.x, b.y)),
    Some((280.0, 140.0)),
  )
}

///|
test "弹出框：mouse_button 指定哪个键切换；overlay_closable(false) 时点外面不关，Esc 照样关" {
  let (_, window, _) = overlay_env()
  let marker = @scene.rgb(0x654325U)
  let root = () => {
    overlay_row().child(
      overlay_popover("p", marker).mouse_button(Right).overlay_closable(false),
    )
  }
  overlay_frame(window, root())
  overlay_click(window, 10.0, 10.0)
  overlay_frame(window, root())
  assert_false(overlay_shown(window, marker))
  overlay_click(window, 10.0, 10.0, button=Right)
  overlay_frame(window, root())
  assert_true(overlay_shown(window, marker))
  overlay_click(window, 350.0, 250.0)
  overlay_frame(window, root())
  assert_true(overlay_shown(window, marker))
  window.dispatch_key_down({
    keystroke: @ui.Keystroke::parse("escape"),
    is_held: false,
  })
  |> ignore
  overlay_frame(window, root())
  assert_false(overlay_shown(window, marker))
}

///|
test "弹出框：受控时 open 说了算，用户操作只通过 on_open_change 报告，受控同步不报告" {
  let (_, window, _) = overlay_env()
  let marker = @scene.rgb(0x654326U)
  let open = Ref(true)
  let changes : Array[Bool] = []
  let root = () => {
    overlay_row().child(
      overlay_popover("p", marker)
      .open(open.val)
      .on_open_change((next, _, _) => changes.push(next)),
    )
  }
  overlay_frame(window, root())
  assert_true(overlay_shown(window, marker))
  // 点外面：报告要关，但调用方没改状态，下一帧还是打开的
  overlay_click(window, 350.0, 250.0)
  overlay_frame(window, root())
  assert_eq(changes, [false])
  assert_true(overlay_shown(window, marker))
  // 调用方同意：改成关，不再报告
  open.val = false
  overlay_frame(window, root())
  assert_false(overlay_shown(window, marker))
  assert_eq(changes, [false])
  // 受控地打开：焦点同样移进内容
  open.val = true
  overlay_frame(window, root())
  assert_true(overlay_shown(window, marker))
  assert_eq(changes, [false])
}

///|
test "弹出框：default_open 不用操作就打开；内容里拿到的状态可以关掉自己" {
  let (_, window, _) = overlay_env()
  let marker = @scene.rgb(0x654327U)
  let root = () => {
    overlay_row().child(
      @kit.Popover::new("p")
      .default_open(true)
      .trigger(@kit.Button::new("t").label("开"))
      .content_with_state((state, _, _) => {
        @ui.component(
          @kit.Button::new("close")
          .label("关闭")
          .on_click((window, _) => state.dismiss(window))
          .refine(d => d.bg(marker)),
        )
      }),
    )
  }
  overlay_frame(window, root())
  overlay_frame(window, root())
  let button = overlay_quad(window, marker).unwrap()
  overlay_click(window, button.x + 5.0, button.y + 5.0)
  overlay_frame(window, root())
  assert_false(overlay_shown(window, marker))
}

///|
test "弹出框：trigger_with 让触发元素知道弹出框是否打开" {
  let (_, window, _) = overlay_env()
  let seen : Array[Bool] = []
  let root = () => {
    overlay_row().child(
      @kit.Popover::new("p")
      .trigger_with((open, _, _) => {
        seen.push(open)
        @ui.component(@kit.Button::new("t").label("开").selected(open))
      })
      .content((_, _) => @ui.div().w(40.0).h(40.0).into_any()),
    )
  }
  overlay_frame(window, root())
  assert_eq(seen.last(), Some(false))
  overlay_click(window, 10.0, 10.0)
  overlay_frame(window, root())
  assert_eq(seen.last(), Some(true))
}

///|
test "弹出框：里面再打开的弹出框画在外面也不算点外面；两个都点外面才一起关" {
  let (app, window, _) = overlay_env()
  let outer_color = @scene.rgb(0x112211U)
  let inner_trigger = @scene.rgb(0x112222U)
  let inner_color = @scene.rgb(0x112233U)
  let root = () => {
    overlay_row().child(
      @kit.Popover::new("outer")
      .appearance(false)
      .offset(0.0)
      .trigger(@ui.div().w(40.0).h(20.0))
      .content((_, _) => {
        @ui.div()
        .w(40.0)
        .h(40.0)
        .bg(outer_color)
        .child(
          @kit.Popover::new("inner")
          .appearance(false)
          .offset(0.0)
          .trigger(@ui.div().w(20.0).h(20.0).bg(inner_trigger))
          .content((_, _) => {
            @ui.div().w(120.0).h(120.0).bg(inner_color).into_any()
          }),
        )
        .into_any()
      }),
    )
  }
  overlay_frame(window, root())
  overlay_click(window, 20.0, 10.0)
  overlay_frame(window, root())
  let outer = overlay_quad(window, outer_color).unwrap()
  let trigger = overlay_quad(window, inner_trigger).unwrap()
  overlay_click(window, trigger.x + 10.0, trigger.y + 10.0)
  overlay_frame(window, root())
  let inner = overlay_quad(window, inner_color).unwrap()
  // 落在里面那个弹出框上、又在外面那个的范围之外
  let x = inner.x + inner.width - 2.0
  let y = inner.y + 2.0
  assert_false(outer.contains(x, y))
  overlay_click(window, x, y)
  app.poll_background() |> ignore
  overlay_frame(window, root())
  assert_true(overlay_shown(window, inner_color))
  assert_true(overlay_shown(window, outer_color))
  // 两个都按不到的地方：一起关
  overlay_click(window, 350.0, 280.0)
  app.poll_background() |> ignore
  overlay_frame(window, root())
  assert_false(overlay_shown(window, inner_color))
  assert_false(overlay_shown(window, outer_color))
}

///|
test "弹层登记：打开时登记、关闭时撤销；后登记的让先登记的知道有嵌套；这一帧没画出来的登记不算" {
  let (_, window, _) = overlay_env()
  let outer = @kit.register_popup(window)
  assert_true(@kit.is_in_popup_context())
  assert_false(outer.has_popup_after())
  let inner = @kit.register_popup(window)
  assert_true(outer.has_popup_after())
  assert_false(inner.has_popup_after())
  inner.close()
  inner.close()
  assert_false(inner.is_open())
  assert_false(outer.has_popup_after())
  assert_true(outer.is_open())
  outer.close()
  assert_false(outer.is_open())
  // 窗口又画了一帧，登记没人刷新：弹层不在了，登记跟着没了；刷新过的留着
  let stale = @kit.register_popup(window)
  let kept = @kit.register_popup(window)
  overlay_frame(window, @ui.div())
  kept.touch()
  assert_false(stale.is_open())
  assert_true(kept.is_open())
  assert_false(kept.has_popup_after())
  kept.close()
}

///|
test "弹出框：打开着的弹出框从树里移走，登记跟着没了，不会一直以为有弹层开着" {
  let (_, window, _) = overlay_env()
  let marker = @scene.rgb(0x445570U)
  // 先于弹出框登记的凭证，用来看它之后有没有弹层
  let before = @kit.register_popup(window)
  let present = Ref(true)
  let root = () => {
    let row = overlay_row()
    if present.val {
      row.child(overlay_popover("p", marker).default_open(true)) |> ignore
    }
    row
  }
  overlay_frame(window, root())
  before.touch()
  assert_true(overlay_shown(window, marker))
  assert_true(before.has_popup_after())
  // 弹出框开着的时候整个从树里拿掉，没有机会关闭
  present.val = false
  overlay_frame(window, root())
  before.touch()
  assert_false(overlay_shown(window, marker))
  assert_false(before.has_popup_after())
  before.close()
}

///|
test "弹出框：盖住的面板不再悬停，内容自己照样收得到鼠标" {
  let (_, window, _) = overlay_env()
  let background = Ref(false)
  let content = Ref(false)
  let root = () => {
    @ui.div()
    .size(200.0)
    .child(
      @ui.div()
      .id("background")
      .absolute()
      .size_full()
      .on_mouse_move((_, _, _) => background.val = true),
    )
    .child(
      @kit.Popup::new("popup", @ui.div().size(100.0)).content(
        @ui.div()
        .id("content")
        .size(40.0)
        .on_mouse_move((_, _, _) => content.val = true),
      ),
    )
  }
  overlay_frame(window, root(), width=200.0, height=200.0)
  overlay_frame(window, root(), width=200.0, height=200.0)
  // 内容在触发元素下方（100 往下），再按窗口边距往里收
  overlay_move(window, 20.0, 110.0)
  assert_false(background.val)
  assert_true(content.val)
  // 同样的鼠标在内容之外还是能到面板上，上面的断言不是监听者坏了
  overlay_move(window, 150.0, 180.0)
  assert_true(background.val)
}

///|
test "弹出框：入场淡入加缩放，沿触发元素的边缘滑出；翻到上方时反方向滑" {
  let (app, window, now) = overlay_env(motion=true)
  let marker = @scene.rgb(0x765432U)
  let make = (y : Float) => {
    @ui.div()
    .size_full()
    .child(
      @ui.div()
      .absolute()
      .left(100.0)
      .top(y)
      .child(
        @kit.Popover::new("p")
        .appearance(false)
        .default_open(true)
        .trigger(@ui.div().w(40.0).h(40.0))
        .content((_, _) => @ui.div().w(60.0).h(60.0).bg(marker).into_any()),
      ),
    )
  }
  // 下方放得下：从上往下滑到静止位置 144，开始时更靠上
  overlay_frame(window, make(100.0), width=400.0, height=600.0)
  overlay_tick(app, now, window, 50.0)
  overlay_frame(window, make(100.0), width=400.0, height=600.0)
  let mut mid = None
  let mut alpha : Float = 0.0
  for q in window.scene().quads() {
    if q.background is Solid(c) && c.r == marker.r && c.g == marker.g {
      mid = Some(q.transform.map_bounds(q.bounds))
      alpha = c.a
    }
  }
  assert_true(alpha > 0.0 && alpha < 1.0)
  assert_true(mid.unwrap().y < 144.0)
  overlay_tick(app, now, window, 200.0)
  overlay_frame(window, make(100.0), width=400.0, height=600.0)
  assert_eq(overlay_quad(window, marker).map(b => b.y), Some(144.0))
  // 下方放不下，翻到上方（间距 4，内容 60）：从下往上滑到静止位置
  let (app, window, now) = overlay_env(motion=true)
  overlay_frame(window, make(540.0), width=400.0, height=600.0)
  overlay_tick(app, now, window, 50.0)
  overlay_frame(window, make(540.0), width=400.0, height=600.0)
  overlay_tick(app, now, window, 50.0)
  overlay_frame(window, make(540.0), width=400.0, height=600.0)
  let mut mid = None
  for q in window.scene().quads() {
    if q.background is Solid(c) && c.r == marker.r && c.g == marker.g {
      mid = Some(q.transform.map_bounds(q.bounds))
    }
  }
  assert_true(mid.unwrap().y > 476.0)
  overlay_tick(app, now, window, 200.0)
  overlay_frame(window, make(540.0), width=400.0, height=600.0)
  assert_eq(overlay_quad(window, marker).map(b => b.y), Some(476.0))
}

///|
test "弹出框：关闭时淡出再卸载；淡出期间里面的控件不再响应鼠标；减少动态效果时直接消失" {
  let (app, window, now) = overlay_env(motion=true)
  let marker = @scene.rgb(0x765433U)
  let clicks = Ref(0)
  let root = () => {
    overlay_row().child(
      @kit.Popover::new("p")
      .appearance(false)
      .trigger(@kit.Button::new("t").label("开"))
      .content((_, _) => {
        @ui.div()
        .w(80.0)
        .h(40.0)
        .bg(marker)
        .child(
          @kit.Button::new("in")
          .label("里面")
          .on_click((_, _) => clicks.val += 1),
        )
        .into_any()
      }),
    )
  }
  let settle = () => {
    overlay_tick(app, now, window, 200.0)
    overlay_frame(window, root())
  }
  overlay_frame(window, root())
  overlay_click(window, 10.0, 10.0)
  overlay_frame(window, root())
  settle()
  assert_true(overlay_shown(window, marker))
  let content = overlay_quad(window, marker).unwrap()
  // 关闭：一开始还在，半途变淡，到时候卸载
  overlay_click(window, 350.0, 250.0)
  overlay_frame(window, root())
  overlay_tick(app, now, window, 50.0)
  overlay_frame(window, root())
  let mut alpha : Float = 0.0
  for q in window.scene().quads() {
    if q.background is Solid(c) && c.r == marker.r && c.g == marker.g {
      alpha = c.a
    }
  }
  assert_true(alpha > 0.0 && alpha < 1.0)
  overlay_click(window, content.x + 10.0, content.y + 10.0)
  assert_eq(clicks.val, 0)
  settle()
  assert_false(overlay_shown(window, marker))
}

///|
/// 挂着提示的触发元素：在 `left` 处、宽 `width`、高 30，窗口里的位置固定。
priv struct OverlayTrigger {
  id : String
  left : Float
  top : Float
  width : Float
  tooltip : @kit.Tooltip
  show_delay : Double?
  placement : @ui.Placement?
}

///|
fn OverlayTrigger::new(
  id : String,
  left : Float,
  tooltip : @kit.Tooltip,
  top~ : Float = 10.0,
  width~ : Float = 100.0,
  show_delay? : Double,
  placement? : @ui.Placement,
) -> OverlayTrigger {
  { id, left, top, width, tooltip, show_delay, placement, }
}

///|
impl @ui.IntoElement for OverlayTrigger with fn into_any(self) {
  @ui.component(self)
}

///|
impl @ui.RenderOnce for OverlayTrigger with fn render(self, window, _app) {
  let element = @ui.div()
    .id(self.id)
    .absolute()
    .left(self.left)
    .top(self.top)
    .w(self.width)
    .h(30.0)
  @kit.with_tooltip_content(
    element,
    self.id,
    self.tooltip,
    window,
    placement?=self.placement,
    show_delay?=self.show_delay,
  ).into_any()
}

///|
fn overlay_tip(text : String, color : @scene.Rgba) -> @kit.Tooltip {
  @kit.Tooltip::new(text).refine(d => d.bg(color))
}

///|
/// 两个并排的触发元素 A（10..110）和 B（110..210），提示的底色分别是 `a`、`b`。
fn overlay_pair(a : @scene.Rgba, b : @scene.Rgba) -> @ui.Div {
  @ui.div()
  .size_full()
  .child(OverlayTrigger::new("a", 10.0, overlay_tip("甲", a)))
  .child(OverlayTrigger::new("b", 110.0, overlay_tip("乙", b)))
}

///|
test "提示：鼠标停留 500 毫秒后才显示，到点请求重画；移开后宽限期 300 毫秒才收起" {
  let (app, window, now) = overlay_env()
  let a = @scene.rgb(0x7a135eU)
  let root = () => {
    @ui.div()
    .size_full()
    .child(OverlayTrigger::new("a", 10.0, overlay_tip("甲", a), top=100.0))
  }
  overlay_frame(window, root())
  overlay_move(window, 50.0, 115.0)
  overlay_frame(window, root())
  assert_false(overlay_shown(window, a))
  // 到 500 毫秒时重画：框架按这个时间唤醒窗口
  assert_eq(window.next_frame_at(), Some(500.0))
  overlay_tick(app, now, window, 499.0)
  overlay_frame(window, root())
  assert_false(overlay_shown(window, a))
  overlay_tick(app, now, window, 1.0)
  overlay_frame(window, root())
  assert_true(overlay_shown(window, a))
  // 移开：宽限期里还在，过了就收起
  overlay_move(window, 350.0, 250.0)
  overlay_frame(window, root())
  assert_true(overlay_shown(window, a))
  assert_eq(window.next_frame_at(), Some(800.0))
  overlay_tick(app, now, window, 299.0)
  overlay_frame(window, root())
  assert_true(overlay_shown(window, a))
  overlay_tick(app, now, window, 1.0)
  overlay_frame(window, root())
  assert_false(overlay_shown(window, a))
}

///|
test "提示：鼠标移开再回来、停留不够久，都不会显示；离开会取消还没到点的显示" {
  let (app, window, now) = overlay_env()
  let a = @scene.rgb(0x7a135fU)
  let root = () => {
    @ui.div()
    .size_full()
    .child(OverlayTrigger::new("a", 10.0, overlay_tip("甲", a), top=100.0))
  }
  overlay_frame(window, root())
  overlay_move(window, 50.0, 115.0)
  overlay_frame(window, root())
  overlay_tick(app, now, window, 400.0)
  overlay_move(window, 350.0, 250.0)
  overlay_frame(window, root())
  // 离开时还没显示：什么也不留，回来要重新等满
  overlay_move(window, 50.0, 115.0)
  overlay_frame(window, root())
  overlay_tick(app, now, window, 400.0)
  overlay_frame(window, root())
  assert_false(overlay_shown(window, a))
  overlay_tick(app, now, window, 100.0)
  overlay_frame(window, root())
  assert_true(overlay_shown(window, a))
}

///|
test "提示：TooltipDefaults 的延迟对已经打开的窗口生效，单个元素的 show_delay 优先，0 表示立刻显示" {
  let (app, window, now) = overlay_env()
  let a = @scene.rgb(0x7a1360U)
  let b = @scene.rgb(0x7a1361U)
  @kit.TooltipDefaults::new().with_show_delay(100.0).install(app)
  let root = () => {
    @ui.div()
    .size_full()
    .child(OverlayTrigger::new("a", 10.0, overlay_tip("甲", a), top=100.0))
    .child(
      OverlayTrigger::new(
        "b",
        10.0,
        overlay_tip("乙", b),
        top=200.0,
        show_delay=0.0,
      ),
    )
  }
  overlay_frame(window, root())
  overlay_move(window, 50.0, 115.0)
  overlay_frame(window, root())
  overlay_tick(app, now, window, 99.0)
  overlay_frame(window, root())
  assert_false(overlay_shown(window, a))
  overlay_tick(app, now, window, 1.0)
  overlay_frame(window, root())
  assert_true(overlay_shown(window, a))
  // 离开后宽限期过了，换一个 show_delay 为 0 的元素：一进来就显示
  overlay_move(window, 350.0, 280.0)
  overlay_tick(app, now, window, 500.0)
  overlay_frame(window, root())
  overlay_move(window, 50.0, 215.0)
  overlay_frame(window, root())
  assert_true(overlay_shown(window, b))
  let defaults = @kit.TooltipDefaults::global()
  assert_eq(defaults.show_delay(), 100.0)
  assert_eq(defaults.grace_period(), 300.0)
  assert_true(defaults.move_transition())
}

///|
test "提示：宽限期里进入另一个元素，它的提示不等延迟直接接替；两个方向都行" {
  let (app, window, now) = overlay_env()
  let a = @scene.rgb(0x7a1362U)
  let b = @scene.rgb(0x7a1363U)
  overlay_frame(window, overlay_pair(a, b))
  overlay_move(window, 50.0, 25.0)
  overlay_frame(window, overlay_pair(a, b))
  overlay_tick(app, now, window, 500.0)
  overlay_frame(window, overlay_pair(a, b))
  assert_true(overlay_shown(window, a))
  assert_false(overlay_shown(window, b))
  // A 到 B：B 马上显示，A 同时收起
  overlay_move(window, 150.0, 25.0)
  overlay_frame(window, overlay_pair(a, b))
  assert_true(overlay_shown(window, b))
  assert_false(overlay_shown(window, a))
  // B 到 A
  overlay_tick(app, now, window, 100.0)
  overlay_move(window, 50.0, 25.0)
  overlay_frame(window, overlay_pair(a, b))
  assert_true(overlay_shown(window, a))
  assert_false(overlay_shown(window, b))
  // 重画（构造新的触发元素）不影响谁拥有提示
  overlay_frame(window, overlay_pair(a, b))
  assert_true(overlay_shown(window, a))
  // 全部移开：宽限期过后都收起，再进入要重新等
  overlay_move(window, 350.0, 250.0)
  overlay_tick(app, now, window, 300.0)
  overlay_frame(window, overlay_pair(a, b))
  assert_false(overlay_shown(window, a))
  assert_false(overlay_shown(window, b))
  overlay_move(window, 150.0, 25.0)
  overlay_frame(window, overlay_pair(a, b))
  assert_false(overlay_shown(window, b))
}

///|
test "提示：离开前一个元素不会取消下一个元素的显示延迟（两个方向）" {
  let a = @scene.rgb(0x7a1364U)
  let b = @scene.rgb(0x7a1365U)
  let cases : Array[(Float, Float, Int32)] = [
    (50.0, 150.0, 1),
    (150.0, 50.0, 0),
  ]
  for case in cases {
    let (from, to, which) = case
    let (app, window, now) = overlay_env()
    overlay_frame(window, overlay_pair(a, b))
    overlay_move(window, from, 25.0)
    overlay_frame(window, overlay_pair(a, b))
    overlay_tick(app, now, window, 100.0)
    overlay_move(window, to, 25.0)
    overlay_frame(window, overlay_pair(a, b))
    overlay_tick(app, now, window, 499.0)
    overlay_frame(window, overlay_pair(a, b))
    let target = if which == 1 { b } else { a }
    assert_false(overlay_shown(window, target))
    overlay_tick(app, now, window, 1.0)
    overlay_frame(window, overlay_pair(a, b))
    assert_true(overlay_shown(window, target))
  }
}

///|
test "提示：按下鼠标收起提示，鼠标留在元素上不再显示，离开再回来才重新显示" {
  let (app, window, now) = overlay_env()
  let a = @scene.rgb(0x7a1366U)
  let root = () => {
    @ui.div()
    .size_full()
    .child(OverlayTrigger::new("a", 10.0, overlay_tip("甲", a), top=100.0))
  }
  overlay_frame(window, root())
  overlay_move(window, 50.0, 115.0)
  overlay_frame(window, root())
  overlay_tick(app, now, window, 500.0)
  overlay_frame(window, root())
  assert_true(overlay_shown(window, a))
  // 按下、松开（带一点位移）
  overlay_press(window, 50.0, 115.0)
  overlay_frame(window, root())
  assert_false(overlay_shown(window, a))
  overlay_move(window, 51.0, 115.0)
  overlay_release(window, 51.0, 115.0)
  overlay_move(window, 52.0, 115.0)
  overlay_frame(window, root())
  overlay_tick(app, now, window, 1000.0)
  overlay_frame(window, root())
  assert_false(overlay_shown(window, a))
  overlay_move(window, 350.0, 250.0)
  overlay_frame(window, root())
  overlay_move(window, 50.0, 115.0)
  overlay_frame(window, root())
  overlay_tick(app, now, window, 500.0)
  overlay_frame(window, root())
  assert_true(overlay_shown(window, a))
}

///|
test "提示：触发元素被移除时提示跟着消失，还没到点的显示不会冒出来；元素回来后重新可用" {
  let (app, window, now) = overlay_env()
  let a = @scene.rgb(0x7a1367U)
  let root = (present : Bool) => {
    let row = @ui.div().size_full()
    if present {
      row.child(
        OverlayTrigger::new("a", 10.0, overlay_tip("甲", a), top=100.0),
      )
      |> ignore
    }
    row
  }
  overlay_frame(window, root(true))
  overlay_move(window, 50.0, 115.0)
  overlay_frame(window, root(true))
  overlay_tick(app, now, window, 100.0)
  overlay_frame(window, root(false))
  overlay_tick(app, now, window, 1000.0)
  overlay_frame(window, root(false))
  assert_false(overlay_shown(window, a))
  // 回来之后鼠标离开再进入，提示照常工作
  overlay_frame(window, root(true))
  overlay_move(window, 350.0, 250.0)
  overlay_frame(window, root(true))
  overlay_move(window, 51.0, 115.0)
  overlay_frame(window, root(true))
  overlay_tick(app, now, window, 500.0)
  overlay_frame(window, root(true))
  assert_true(overlay_shown(window, a))
}

///|
test "提示：每个窗口各有各的状态，一个窗口里的提示不会让另一个窗口跳过延迟" {
  let (app, window, now) = overlay_env()
  let other = @ui.Window::new(app)
  let a = @scene.rgb(0x7a1368U)
  let b = @scene.rgb(0x7a1369U)
  let root_a = () => {
    @ui.div()
    .size_full()
    .child(OverlayTrigger::new("a", 10.0, overlay_tip("甲", a), top=100.0))
  }
  let root_b = () => {
    @ui.div()
    .size_full()
    .child(OverlayTrigger::new("b", 10.0, overlay_tip("乙", b), top=100.0))
  }
  overlay_frame(window, root_a())
  overlay_frame(other, root_b())
  overlay_move(window, 50.0, 115.0)
  overlay_frame(window, root_a())
  overlay_tick(app, now, window, 500.0)
  overlay_frame(window, root_a())
  assert_true(overlay_shown(window, a))
  overlay_move(other, 50.0, 115.0)
  overlay_frame(other, root_b())
  assert_false(overlay_shown(other, b))
}

///|
test "提示：默认偏好放在元素上方，放不下翻到下方；placement 指定偏好的一侧，也会翻" {
  let (app, window, now) = overlay_env()
  let a = @scene.rgb(0x7a136aU)
  let show = (top : Float, placement : @ui.Placement?) => {
    let root = () => {
      @ui.div()
      .size_full()
      .child(
        OverlayTrigger::new("a", 100.0, overlay_tip("甲", a), top~, placement?),
      )
    }
    overlay_frame(window, root(), width=400.0, height=300.0)
    overlay_move(window, 150.0, top + 15.0)
    overlay_frame(window, root(), width=400.0, height=300.0)
    overlay_tick(app, now, window, 600.0)
    overlay_frame(window, root(), width=400.0, height=300.0)
    let bubble = overlay_quad(window, a).unwrap()
    // 离开并等宽限期过去，下一次从头开始
    overlay_move(window, 390.0, 290.0)
    overlay_tick(app, now, window, 600.0)
    overlay_frame(window, root(), width=400.0, height=300.0)
    bubble
  }
  // 触发元素在窗口中间：偏好的上方放得下
  let bubble = show(150.0, None)
  assert_true(bubble.bottom() <= 150.0)
  // 贴着窗口上边：翻到下方
  let bubble = show(5.0, None)
  assert_true(bubble.y >= 35.0)
  // 偏好下方：放得下就在下方
  let bubble = show(100.0, Some(Bottom))
  assert_true(bubble.y >= 130.0)
  // 偏好下方，下面放不下：翻到上方
  let bubble = show(270.0, Some(Bottom))
  assert_true(bubble.bottom() <= 270.0)
}

///|
test "提示：入场淡入，沿触发元素的边缘滑出来；气泡在下方时从上往下，在上方时从下往上" {
  let a = @scene.rgb(0x7a136bU)
  let run = (top : Float) => {
    let (app, window, now) = overlay_env(motion=true)
    let root = () => {
      @ui.div()
      .size_full()
      .child(
        OverlayTrigger::new(
          "a",
          100.0,
          overlay_tip("甲", a),
          top~,
          show_delay=0.0,
        ),
      )
    }
    overlay_frame(window, root(), width=400.0, height=300.0)
    overlay_move(window, 150.0, top + 15.0)
    overlay_frame(window, root(), width=400.0, height=300.0)
    overlay_tick(app, now, window, 30.0)
    overlay_frame(window, root(), width=400.0, height=300.0)
    overlay_tick(app, now, window, 30.0)
    overlay_frame(window, root(), width=400.0, height=300.0)
    let mut mid = None
    let mut alpha : Float = 0.0
    for q in window.scene().quads() {
      if q.background is Solid(c) && c.r == a.r && c.g == a.g {
        mid = Some(q.transform.map_bounds(q.bounds))
        alpha = c.a
      }
    }
    overlay_tick(app, now, window, 400.0)
    overlay_frame(window, root(), width=400.0, height=300.0)
    (mid.unwrap(), alpha, overlay_quad(window, a).unwrap())
  }
  // 触发元素在窗口中间：气泡在上方，起点比静止位置更靠下（靠近触发元素）
  let (mid, alpha, rest) = run(150.0)
  assert_true(alpha > 0.0 && alpha < 1.0)
  assert_true(mid.y > rest.y)
  // 贴着窗口上边：气泡在下方，起点比静止位置更靠上
  let (mid, alpha, rest) = run(5.0)
  assert_true(alpha > 0.0 && alpha < 1.0)
  assert_true(mid.y < rest.y)
}

///|
test "提示：动作绑定的快捷键显示在文字右边，没有绑定时不显示；也可以直接给快捷键" {
  let (app, window, now) = overlay_env(fonts=true)
  let save = @ui.action("overlay-test::Save")
  app.bind_keys([@ui.KeyBinding::new("cmd-s", save)])
  let plain = @scene.rgb(0x7a1370U)
  let bound = @scene.rgb(0x7a1371U)
  let unbound = @scene.rgb(0x7a1372U)
  let direct = @scene.rgb(0x7a1373U)
  let root = () => {
    @ui.div()
    .size_full()
    .child(
      OverlayTrigger::new("plain", 10.0, overlay_tip("保存", plain), top=20.0),
    )
    .child(
      OverlayTrigger::new(
        "bound",
        10.0,
        @kit.Tooltip::new("保存").action(save).refine(d => d.bg(bound)),
        top=70.0,
      ),
    )
    .child(
      OverlayTrigger::new(
        "unbound",
        10.0,
        @kit.Tooltip::new("保存")
        .action(@ui.action("overlay-test::Nothing"))
        .refine(d => d.bg(unbound)),
        top=120.0,
      ),
    )
    .child(
      OverlayTrigger::new(
        "direct",
        10.0,
        @kit.Tooltip::new("保存")
        .key_binding(Some(@kit.Kbd::parse("cmd-s")))
        .refine(d => d.bg(direct)),
        top=170.0,
      ),
    )
  }
  let width_of = (color : @scene.Rgba, y : Float) => {
    overlay_frame(window, root(), width=400.0, height=300.0)
    overlay_move(window, 50.0, y + 15.0)
    overlay_frame(window, root(), width=400.0, height=300.0)
    overlay_tick(app, now, window, 500.0)
    overlay_frame(window, root(), width=400.0, height=300.0)
    let width = overlay_quad(window, color).unwrap().width
    overlay_move(window, 390.0, 290.0)
    overlay_tick(app, now, window, 400.0)
    overlay_frame(window, root(), width=400.0, height=300.0)
    width
  }
  let plain_width = width_of(plain, 20.0)
  let bound_width = width_of(bound, 70.0)
  let unbound_width = width_of(unbound, 120.0)
  let direct_width = width_of(direct, 170.0)
  assert_true(bound_width > plain_width)
  assert_eq(unbound_width, plain_width)
  assert_eq(direct_width, bound_width)
}

///|
test "提示：文字可以是 Markdown，渲染成多行；长文字在最大宽度内换行，没有给最大宽度时不超出窗口" {
  let (app, window, now) = overlay_env(fonts=true)
  let line = @scene.rgb(0x7a1380U)
  let rich = @scene.rgb(0x7a1381U)
  let long = @scene.rgb(0x7a1382U)
  let unlimited = @scene.rgb(0x7a1383U)
  let words = "Band AD_WBGT_20240621T00-20240621T23 - WBGT [time=477499] with a few more words and then some more"
  let root = () => {
    @ui.div()
    .size_full()
    .child(
      OverlayTrigger::new("line", 10.0, overlay_tip("提示", line), top=20.0),
    )
    .child(
      OverlayTrigger::new(
        "rich",
        10.0,
        @kit.Tooltip::rich(Markdown("第一段\n\n- 条目一\n- 条目二")).refine(d => {
            d.bg(rich)
          },
        ),
        top=70.0,
      ),
    )
    .child(
      OverlayTrigger::new(
        "long",
        10.0,
        @kit.Tooltip::new(words).refine(d => d.bg(long).max_w(200.0)),
        top=120.0,
      ),
    )
    .child(
      OverlayTrigger::new(
        "unlimited",
        10.0,
        @kit.Tooltip::new(words).refine(d => d.bg(unlimited)),
        top=170.0,
      ),
    )
  }
  let size_of = (color : @scene.Rgba, y : Float) => {
    overlay_frame(window, root(), width=400.0, height=300.0)
    overlay_move(window, 50.0, y + 15.0)
    overlay_frame(window, root(), width=400.0, height=300.0)
    overlay_tick(app, now, window, 500.0)
    overlay_frame(window, root(), width=400.0, height=300.0)
    let b = overlay_quad(window, color).unwrap()
    overlay_move(window, 390.0, 290.0)
    overlay_tick(app, now, window, 400.0)
    overlay_frame(window, root(), width=400.0, height=300.0)
    b
  }
  let line_box = size_of(line, 20.0)
  let rich_box = size_of(rich, 70.0)
  let long_box = size_of(long, 120.0)
  let unlimited_box = size_of(unlimited, 170.0)
  assert_true(rich_box.height > line_box.height * 2.0)
  // 文字按宽度换行，气泡贴着最宽的一行，不会超过最大宽度
  assert_true(long_box.width > 180.0 && long_box.width <= 200.0)
  assert_true(long_box.height > line_box.height * 2.0)
  assert_true(unlimited_box.width <= 400.0 - 8.0)
}

///|
test "提示：带快捷键的长文字在最大宽度内换行，快捷键留在行尾、垂直居中，不被压缩也不盖住文字" {
  let (app, window, now) = overlay_env(fonts=true)
  let bubble = @scene.rgb(0x7a1384U)
  let muted = @kit.Theme::global().colors.muted_foreground
  let words = "在编辑器里打开最近使用过的文件和文件夹，再从这里直接跳到上次编辑的位置继续工作"
  let tip = (with_key : Bool) => {
    let tooltip = @kit.Tooltip::new(words).refine(d => d.bg(bubble).max_w(200.0))
    if with_key {
      tooltip.key_binding(Some(@kit.Kbd::parse("cmd-s")))
    } else {
      tooltip
    }
  }
  // 快捷键用弱化的文字颜色画：取这个颜色的字形的范围
  let key_glyphs = () => {
    let mut found = false
    let mut left = 0.0F
    let mut top = 0.0F
    let mut right = 0.0F
    let mut bottom = 0.0F
    for sprite in window.scene().sprites() {
      if sprite.color == muted {
        let b = sprite.bounds
        if found {
          left = left.min(b.x)
          top = top.min(b.y)
          right = right.max(b.right())
          bottom = bottom.max(b.bottom())
        } else {
          found = true
          left = b.x
          top = b.y
          right = b.right()
          bottom = b.bottom()
        }
      }
    }
    if found {
      let bounds : @scene.Bounds = {
        x: left,
        y: top,
        width: right - left,
        height: bottom - top,
      }
      Some(bounds)
    } else {
      None
    }
  }
  let measure = (with_key : Bool) => {
    let root = () => {
      @ui.div()
      .size_full()
      .child(OverlayTrigger::new("t", 10.0, tip(with_key), top=120.0))
    }
    overlay_frame(window, root(), width=400.0, height=300.0)
    overlay_move(window, 50.0, 135.0)
    overlay_frame(window, root(), width=400.0, height=300.0)
    overlay_tick(app, now, window, 500.0)
    overlay_frame(window, root(), width=400.0, height=300.0)
    let box = overlay_quad(window, bubble).unwrap()
    let shortcut = key_glyphs()
    overlay_move(window, 390.0, 290.0)
    overlay_tick(app, now, window, 400.0)
    overlay_frame(window, root(), width=400.0, height=300.0)
    (box, shortcut)
  }
  let (plain, none) = measure(false)
  assert_true(none is None)
  let (with_key, shortcut) = measure(true)
  let shortcut = shortcut.unwrap()
  // 气泡没有超过最大宽度，文字换成了几行；快捷键占了宽度，行数不会比没有快捷键时少
  assert_true(with_key.width <= 200.0)
  assert_true(with_key.height > 40.0)
  assert_true(with_key.height >= plain.height)
  // 快捷键在气泡右端（右内边距 0.5rem），完整地在气泡里，垂直居中
  assert_true(shortcut.right() <= with_key.right())
  assert_true(with_key.right() - shortcut.right() < 16.0)
  assert_true(
    shortcut.y >= with_key.y && shortcut.bottom() <= with_key.bottom(),
  )
  let gap = shortcut.y - with_key.y - (with_key.bottom() - shortcut.bottom())
  assert_true(gap.abs() < 4.0)
}

///|
test "提示：接替时气泡从前一个的位置滑过来并变成新的大小；关掉移动过渡就直接是新的大小" {
  let short_text = "取消"
  let long_text = "一段比较长的提示文字用来量宽度"
  let a = @scene.rgb(0x7a1390U)
  let b = @scene.rgb(0x7a1391U)
  let make = () => {
    @ui.div()
    .size_full()
    .child(
      OverlayTrigger::new("a", 150.0, overlay_tip(short_text, a), top=150.0),
    )
    .child(
      OverlayTrigger::new("b", 250.0, overlay_tip(long_text, b), top=150.0),
    )
  }
  let widths = (move_transition : Bool) => {
    let (app, window, now) = overlay_env(motion=true, fonts=true)
    @kit.TooltipDefaults::new()
    .with_move_transition(move_transition)
    .install(app)
    overlay_frame(window, make(), width=500.0, height=300.0)
    overlay_move(window, 200.0, 165.0)
    overlay_frame(window, make(), width=500.0, height=300.0)
    overlay_tick(app, now, window, 500.0)
    overlay_frame(window, make(), width=500.0, height=300.0)
    overlay_tick(app, now, window, 400.0)
    overlay_frame(window, make(), width=500.0, height=300.0)
    let short = overlay_visible(window, a).unwrap().width
    overlay_move(window, 300.0, 165.0)
    overlay_frame(window, make(), width=500.0, height=300.0)
    let start = overlay_visible(window, b).unwrap().width
    overlay_tick(app, now, window, 16.0)
    overlay_frame(window, make(), width=500.0, height=300.0)
    overlay_tick(app, now, window, 84.0)
    overlay_frame(window, make(), width=500.0, height=300.0)
    let middle = overlay_visible(window, b).unwrap().width
    overlay_tick(app, now, window, 400.0)
    overlay_frame(window, make(), width=500.0, height=300.0)
    overlay_tick(app, now, window, 16.0)
    overlay_frame(window, make(), width=500.0, height=300.0)
    let long = overlay_visible(window, b).unwrap().width
    (short, start, middle, long)
  }
  let (short, start, middle, long) = widths(true)
  assert_true(short < long)
  // 从前一个气泡的大小出发（它连外边距的大小，看得见的比它的气泡多出左边距），
  // 途中在两者之间，最后是自己的宽度
  assert_true(start <= short + 24.0)
  assert_true(start < middle && middle < long)
  let (short, start, _, long) = widths(false)
  assert_true(short < long)
  assert_eq(start, long)
}

///|
test "提示：按钮的 tooltip 文字、复选框和开关沿用 with_tooltip，停留 500 毫秒后显示" {
  let (app, window, now) = overlay_env()
  let marker = @scene.rgb(0x7a13a0U)
  let root = () => {
    @ui.div()
    .size_full()
    .child(
      @ui.div()
      .absolute()
      .left(20.0)
      .top(100.0)
      .child(
        @kit.Button::new("b")
        .label("按钮")
        .tooltip("说明")
        .refine(d => d.bg(marker)),
      ),
    )
  }
  overlay_frame(window, root())
  overlay_move(window, 30.0, 110.0)
  overlay_frame(window, root())
  let before = window.scene().quads().length()
  overlay_tick(app, now, window, 500.0)
  overlay_frame(window, root())
  // 多出了气泡的方块
  assert_true(window.scene().quads().length() > before)
}

///|
test "提示：叠放优先级在弹出框之上，弹出框在对话框之上" {
  assert_true(@kit.tooltip_priority > @kit.popup_priority)
  assert_true(@kit.popup_priority > 100)
}

///|
test "快捷键提示：macOS 的写法，修饰键按 ⌃⌥⇧⌘ 的顺序紧挨着按键，特殊键用符号" {
  let format = (source : String) => {
    @kit.Kbd::format(@ui.Keystroke::parse(source), platform=MacOS)
  }
  assert_eq(format("cmd-a"), "⌘A")
  assert_eq(format("cmd--"), "⌘-")
  assert_eq(format("cmd-+"), "⌘+")
  assert_eq(format("cmd-enter"), "⌘⏎")
  assert_eq(format("cmd-f12"), "⌘F12")
  assert_eq(format("shift-pagedown"), "⇧Page Down")
  assert_eq(format("shift-pageup"), "⇧Page Up")
  assert_eq(format("shift-space"), "⇧Space")
  assert_eq(format("cmd-ctrl-a"), "⌃⌘A")
  assert_eq(format("cmd-alt-backspace"), "⌥⌘⌫")
  assert_eq(format("shift-delete"), "⇧⌫")
  assert_eq(format("cmd-ctrl-shift-a"), "⌃⇧⌘A")
  assert_eq(format("cmd-ctrl-shift-alt-a"), "⌃⌥⇧⌘A")
  assert_eq(format("escape"), "⎋")
  assert_eq(format("left"), "←")
  assert_eq(format("right"), "→")
  assert_eq(format("up"), "↑")
  assert_eq(format("down"), "↓")
  // 没有符号的键首字母大写
  assert_eq(format("tab"), "Tab")
  assert_eq(format("home"), "Home")
}

///|
test "快捷键提示：Windows、Linux 的写法，Ctrl+Alt+Shift+Win 的顺序用加号连接，特殊键写全名" {
  for platform in [@kit.KbdPlatform::Windows, Linux] {
    let format = (source : String) => {
      @kit.Kbd::format(@ui.Keystroke::parse(source), platform~)
    }
    assert_eq(format("a"), "A")
    assert_eq(format("ctrl-a"), "Ctrl+A")
    assert_eq(format("shift-space"), "Shift+Space")
    assert_eq(format("ctrl-alt-a"), "Ctrl+Alt+A")
    assert_eq(format("ctrl-alt-shift-a"), "Ctrl+Alt+Shift+A")
    assert_eq(format("ctrl-shift-backspace"), "Ctrl+Shift+Backspace")
    assert_eq(format("alt-delete"), "Alt+Delete")
    assert_eq(format("alt-tab"), "Alt+Tab")
    assert_eq(format("escape"), "Esc")
    assert_eq(format("enter"), "Enter")
    assert_eq(format("pagedown"), "Page Down")
    assert_eq(format("pageup"), "Page Up")
    assert_eq(format("left"), "Left")
    assert_eq(format("down"), "Down")
    assert_eq(format("f12"), "F12")
    // 平台键叫 Win，排在 Shift 后面
    let all : @ui.Keystroke = {
      modifiers: { control: true, alt: true, shift: true, platform: true, },
      key: "a",
      key_char: None,
    }
    assert_eq(@kit.Kbd::format(all, platform~), "Ctrl+Alt+Shift+Win+A")
    // 按键本身是修饰键
    let key_named = (name : String) => {
      @kit.Kbd::format(
        { modifiers: @ui.Modifiers::none(), key: name, key_char: None, },
        platform~,
      )
    }
    assert_eq(key_named("ctrl"), "Ctrl")
    assert_eq(key_named("alt"), "Alt")
    assert_eq(key_named("shift"), "Shift")
    assert_eq(key_named("cmd"), "Win")
  }
  let key_named = (name : String) => {
    @kit.Kbd::format(
      { modifiers: @ui.Modifiers::none(), key: name, key_char: None, },
      platform=MacOS,
    )
  }
  assert_eq(key_named("ctrl"), "⌃")
  assert_eq(key_named("alt"), "⌥")
  assert_eq(key_named("shift"), "⇧")
  assert_eq(key_named("cmd"), "⌘")
}

///|
test "快捷键提示：label 原样显示；默认平台可以改，单个提示可以自己指定平台" {
  for label in ["Esc", "⌘1–9", "↑↓", "Enter / Tab", "cmd-a"] {
    assert_eq(@kit.Kbd::label(label).text(), label)
  }
  assert_eq(
    @kit.Kbd::parse("cmd-a").text(),
    @kit.Kbd::format(@ui.Keystroke::parse("cmd-a")),
  )
  let saved = @kit.Kbd::default_platform()
  defer @kit.Kbd::set_default_platform(saved)
  @kit.Kbd::set_default_platform(MacOS)
  assert_eq(
    @kit.Kbd::parse("ctrl-shift-s").platform(Windows).text(),
    "Ctrl+Shift+S",
  )
  assert_eq(@kit.Kbd::parse("ctrl-shift-s").text(), "⌃⇧S")
  @kit.Kbd::set_default_platform(Linux)
  assert_eq(@kit.Kbd::parse("ctrl-shift-s").text(), "Ctrl+Shift+S")
  // 单个提示指定的平台优先于默认
  assert_eq(@kit.Kbd::parse("ctrl-shift-s").platform(MacOS).text(), "⌃⇧S")
  @kit.Kbd::set_default_platform(MacOS)
  assert_eq(@kit.Kbd::default_platform(), MacOS)
}

///|
test "快捷键提示：自己的外观是淡底的小方块，描边样式换成背景色加边框，appearance(false) 只是文字" {
  let (_, window, _) = overlay_env(fonts=true)
  let theme = @kit.Theme::global()
  overlay_frame(window, overlay_row().child(@kit.Kbd::parse("cmd-k")))
  let quads = window.scene().quads()
  assert_eq(quads.length(), 1)
  assert_true(quads[0].background == theme.tokens.muted.background)
  assert_true(quads[0].border_widths.top == 0.0)
  // 单个字符也不会窄过 1.25rem
  overlay_frame(window, overlay_row().child(@kit.Kbd::parse("a")))
  assert_eq(window.scene().quads()[0].bounds.width, 20.0)
  overlay_frame(window, overlay_row().child(@kit.Kbd::parse("cmd-k").outline()))
  let outline = window.scene().quads()[0]
  assert_true(outline.background == theme.tokens.background.background)
  assert_eq(outline.border_widths.top, 1.0)
  assert_true(near(outline.border_color, theme.colors.border))
  overlay_frame(
    window,
    overlay_row().child(@kit.Kbd::parse("cmd-k").appearance(false)),
  )
  assert_eq(window.scene().quads().length(), 0)
  // 追加的样式在自己的样式之后
  let marker = @scene.rgb(0x7b0001U)
  overlay_frame(
    window,
    overlay_row().child(@kit.Kbd::parse("cmd-k").refine(d => d.bg(marker))),
  )
  assert_true(overlay_shown(window, marker))
}

///|
test "快捷键提示：按动作查当前绑定的按键，按焦点位置、按上下文、按假设的焦点句柄、只看全局的" {
  let saved = @kit.Kbd::default_platform()
  defer @kit.Kbd::set_default_platform(saved)
  @kit.Kbd::set_default_platform(MacOS)
  let (app, window, _) = overlay_env()
  let save = @ui.action("kbd-test::Save")
  let scoped = @ui.action("kbd-test::Scoped")
  let other = @ui.action("kbd-test::Other")
  app.bind_keys([
    @ui.KeyBinding::new("cmd-s", save),
    @ui.KeyBinding::new("cmd-shift-s", save, context="Editor"),
    @ui.KeyBinding::new("cmd-o", scoped, context="Editor"),
  ])
  let handle = app.focus_handle()
  let root = () => {
    @ui.div()
    .size_full()
    .child(
      @ui.div()
      .id("editor")
      .key_context("Editor")
      .track_focus(handle)
      .size(100.0),
    )
  }
  let text = (kbd : @kit.Kbd?) => kbd.map(k => k.text())
  overlay_frame(window, root())
  handle.focus(window)
  overlay_frame(window, root())
  // 焦点在 Editor 里：离焦点近的绑定优先
  assert_eq(text(@kit.Kbd::binding_for_action(save, window)), Some("⇧⌘S"))
  assert_eq(text(@kit.Kbd::binding_for_action(scoped, window)), Some("⌘O"))
  assert_eq(text(@kit.Kbd::binding_for_action(other, window)), None)
  // 按上下文找，不看焦点：全局的绑定在任何上下文里都有效
  assert_eq(
    text(@kit.Kbd::binding_for_action(save, window, context="Editor")),
    Some("⇧⌘S"),
  )
  assert_eq(
    text(@kit.Kbd::binding_for_action(save, window, context="Terminal")),
    Some("⌘S"),
  )
  assert_eq(
    text(@kit.Kbd::binding_for_action(scoped, window, context="Terminal")),
    None,
  )
  // 只要没有上下文的绑定
  assert_eq(
    text(@kit.Kbd::global_binding_for_action(save, window)),
    Some("⌘S"),
  )
  assert_eq(text(@kit.Kbd::global_binding_for_action(scoped, window)), None)
  // 焦点不在 Editor 里：只剩全局的
  window.blur()
  overlay_frame(window, root())
  assert_eq(text(@kit.Kbd::binding_for_action(save, window)), Some("⌘S"))
  assert_eq(text(@kit.Kbd::binding_for_action(scoped, window)), None)
  // 假设焦点在 handle 上
  assert_eq(
    text(@kit.Kbd::binding_for_action_in(save, handle, window)),
    Some("⇧⌘S"),
  )
  assert_eq(
    text(@kit.Kbd::binding_for_action_in(scoped, handle, window)),
    Some("⌘O"),
  )
  assert_eq(text(@kit.Kbd::binding_for_action_in(other, handle, window)), None)
}

///|
/// 一个宽 400 的容器里放一条提示条，返回提示条的方块。
fn overlay_alert_box(
  window : @ui.Window,
  alert : @kit.Alert,
  color : @scene.Rgba,
) -> @scene.Bounds? {
  overlay_frame(
    window,
    @ui.div().w(400.0).child(alert),
    width=400.0,
    height=300.0,
  )
  overlay_quad(window, color)
}

///|
test "提示条：四种语气和默认样式各有自己的底色、边框色，文字用对应的颜色" {
  let (_, window, _) = overlay_env()
  let c = @kit.Theme::global().colors
  let clear : @scene.Rgba = { r: 1.0, g: 1.0, b: 1.0, a: 0.0, }
  let cases : Array[(@kit.Alert, @scene.Rgba, @scene.Rgba)] = [
    (@kit.Alert::new("d", "默认"), c.background, c.border),
    (
      @kit.Alert::info("i", "信息"),
      @kit.mix_oklab(c.info, clear, 0.04),
      @kit.mix_oklab(c.info, clear, 0.3),
    ),
    (
      @kit.Alert::success("s", "成功"),
      @kit.mix_oklab(c.success, clear, 0.04),
      @kit.mix_oklab(c.success, clear, 0.3),
    ),
    (
      @kit.Alert::warning("w", "警告"),
      @kit.mix_oklab(c.warning, clear, 0.04),
      @kit.mix_oklab(c.warning, clear, 0.3),
    ),
    (
      @kit.Alert::error("e", "错误"),
      @kit.mix_oklab(c.danger, clear, 0.04),
      @kit.mix_oklab(c.danger, clear, 0.3),
    ),
  ]
  for case in cases {
    let (alert, bg, border) = case
    overlay_frame(
      window,
      @ui.div().w(400.0).child(alert),
      width=400.0,
      height=300.0,
    )
    let root = window
      .scene()
      .quads()
      .iter()
      .find_first(q => q.background == Solid(bg))
    guard root is Some(q) else { fail("没有画出这种语气的底色") }
    assert_true(near(q.border_color, border))
    assert_eq(q.border_widths.top, 1.0)
    assert_eq(q.bounds.width, 400.0)
  }
  // with_variant 只换颜色
  let (_, window, _) = overlay_env()
  let info_bg = @kit.mix_oklab(c.info, clear, 0.04)
  assert_true(
    overlay_alert_box(
      window,
      @kit.Alert::new("x", "文字").with_variant(Info),
      info_bg,
    )
    is Some(_),
  )
}

///|
test "提示条：尺寸决定内边距，大号用大圆角，横幅没有圆角、不显示标题" {
  let (_, window, _) = overlay_env(fonts=true)
  let theme = @kit.Theme::global()
  let c = theme.colors
  let clear : @scene.Rgba = { r: 1.0, g: 1.0, b: 1.0, a: 0.0, }
  let bg = @kit.mix_oklab(c.info, clear, 0.04)
  let make = () => @kit.Alert::info("a", "正文")
  let height_of = (alert : @kit.Alert) => {
    overlay_alert_box(window, alert, bg).unwrap().height
  }
  let medium = height_of(make())
  let xsmall = height_of(make().xsmall())
  let small = height_of(make().small())
  let large = height_of(make().large())
  // 上下内边距 6、8、10、14
  assert_eq(small - xsmall, 4.0)
  assert_eq(medium - small, 4.0)
  assert_eq(large - medium, 8.0)
  overlay_frame(
    window,
    @ui.div().w(400.0).child(make().large()),
    width=400.0,
    height=300.0,
  )
  let large_box = window
    .scene()
    .quads()
    .iter()
    .find_first(q => q.background == Solid(bg))
    .unwrap()
  assert_eq(large_box.corner_radii.top_left, theme.radius_lg)
  overlay_frame(
    window,
    @ui.div().w(400.0).child(make()),
    width=400.0,
    height=300.0,
  )
  let medium_box = window
    .scene()
    .quads()
    .iter()
    .find_first(q => q.background == Solid(bg))
    .unwrap()
  assert_eq(medium_box.corner_radii.top_left, theme.radius)
  // 横幅：没有圆角；有标题也不显示，和没有标题一样高
  let plain_banner = height_of(make().banner())
  overlay_frame(
    window,
    @ui.div().w(400.0).child(make().banner().title("标题")),
    width=400.0,
    height=300.0,
  )
  let banner_box = window
    .scene()
    .quads()
    .iter()
    .find_first(q => q.background == Solid(bg))
    .unwrap()
  assert_eq(banner_box.corner_radii.top_left, 0.0)
  assert_eq(banner_box.bounds.height, plain_banner)
  // 不是横幅时标题多占一行
  let titled = height_of(make().title("标题"))
  assert_true(titled > medium)
}

///|
test "提示条：visible(false) 不占位置，也不画；关闭按钮调用 on_close" {
  let (_, window, _) = overlay_env()
  let c = @kit.Theme::global().colors
  let clear : @scene.Rgba = { r: 1.0, g: 1.0, b: 1.0, a: 0.0, }
  let bg = @kit.mix_oklab(c.info, clear, 0.04)
  let marker = @scene.rgb(0x7b0002U)
  // 隐藏的提示条在竖排容器里不留间距
  overlay_frame(
    window,
    @kit.v_flex()
    .w(400.0)
    .gap(10.0)
    .child(@kit.Alert::info("a", "正文").visible(false))
    .child(@ui.div().w(50.0).h(20.0).bg(marker)),
    width=400.0,
    height=300.0,
  )
  assert_false(overlay_shown(window, bg))
  assert_eq(overlay_quad(window, marker).map(b => b.y), Some(0.0))
  // 关闭按钮：没有 on_close 时没有按钮，有时点它调用一次
  let closed = Ref(0)
  let alert = () => {
    @kit.Alert::info("a", "正文").on_close((_, _, _) => closed.val += 1)
  }
  let box = overlay_alert_box(window, alert(), bg).unwrap()
  // 按钮靠右：右边框 1、内边距 16，按钮 20 见方（2 像素内边距加 16 的图标）
  let x = box.right() - 1.0 - 16.0 - 10.0
  let y = box.y + 1.0 + 10.0 + 10.0
  overlay_click(window, x, y)
  assert_eq(closed.val, 1)
  overlay_click(window, box.x + 20.0, y)
  assert_eq(closed.val, 1)
}

///|
test "提示条：正文可以是 Markdown，按段落排版；纯文字按原样" {
  let (_, window, _) = overlay_env(fonts=true)
  let c = @kit.Theme::global().colors
  let clear : @scene.Rgba = { r: 1.0, g: 1.0, b: 1.0, a: 0.0, }
  let bg = @kit.mix_oklab(c.info, clear, 0.04)
  let source = "# 标题\n\n第一段\n\n- 条目一\n- 条目二"
  let plain = overlay_alert_box(window, @kit.Alert::info("a", source), bg).unwrap()
  let rich = overlay_alert_box(
    window,
    @kit.Alert::info("a", source).markdown(),
    bg,
  ).unwrap()
  assert_true(rich.height != plain.height)
  // Markdown：标题、段落、两个列表项，至少四行
  assert_true(rich.height > 4.0 * 20.0)
  // 同一份原文用 message 换成 Markdown 效果相同
  let by_message = overlay_alert_box(
    window,
    @kit.Alert::info("a", "").message(Markdown(source)),
    bg,
  ).unwrap()
  assert_eq(by_message.height, rich.height)
  assert_eq(@kit.RichText::Markdown(source).source(), source)
  assert_eq(@kit.RichText::Plain(source).source(), source)
  // 原文变了要重新解析
  let short = overlay_alert_box(
    window,
    @kit.Alert::info("a", "只有一句").markdown(),
    bg,
  ).unwrap()
  assert_true(short.height < rich.height)
}

///|
test "弹出框：内容里按空格、回车不被弹出框截走（输入框要能打空格），也不会把它关掉" {
  let (_, window, _) = overlay_env()
  let marker = @scene.rgb(0x445569U)
  let seen : Array[String] = []
  let root = () => {
    overlay_row().child(
      overlay_popover("p", marker).refine(d => {
        d.on_key_down((event, _, _) => seen.push(event.keystroke.key))
      }),
    )
  }
  overlay_frame(window, root())
  overlay_click(window, 10.0, 10.0)
  overlay_frame(window, root())
  assert_true(overlay_shown(window, marker))
  for source in ["space", "enter"] {
    window.dispatch_key_down({
      keystroke: @ui.Keystroke::parse(source),
      is_held: false,
    })
    |> ignore
    overlay_frame(window, root())
  }
  // 按键原样落到焦点所在的内容上，弹出框仍然开着
  assert_eq(seen, ["space", "enter"])
  assert_true(overlay_shown(window, marker))
}

///|
test "提示：hide_tooltip 收起所有提示、取消排队等着的，不留宽限期；只有左键按在触发元素上才算按下" {
  let (app, window, now) = overlay_env()
  let a = @scene.rgb(0x7a13b0U)
  let b = @scene.rgb(0x7a13b1U)
  overlay_frame(window, overlay_pair(a, b))
  overlay_move(window, 50.0, 25.0)
  overlay_frame(window, overlay_pair(a, b))
  overlay_tick(app, now, window, 500.0)
  overlay_frame(window, overlay_pair(a, b))
  assert_true(overlay_shown(window, a))
  // 右键按下：和 gpui-kit 一样，触发元素不理会，提示还在
  overlay_click(window, 50.0, 25.0, button=Right)
  overlay_frame(window, overlay_pair(a, b))
  assert_true(overlay_shown(window, a))
  // 菜单之类打开时调用 hide_tooltip：立刻收起，没有宽限期
  @kit.hide_tooltip(window)
  overlay_frame(window, overlay_pair(a, b))
  assert_false(overlay_shown(window, a))
  // 没有宽限期：马上进入另一个元素也要等满延迟
  overlay_move(window, 150.0, 25.0)
  overlay_frame(window, overlay_pair(a, b))
  assert_false(overlay_shown(window, b))
  overlay_tick(app, now, window, 499.0)
  overlay_frame(window, overlay_pair(a, b))
  assert_false(overlay_shown(window, b))
  overlay_tick(app, now, window, 1.0)
  overlay_frame(window, overlay_pair(a, b))
  assert_true(overlay_shown(window, b))
  // 排队等着显示的也被取消，要等鼠标离开再进入
  overlay_move(window, 350.0, 250.0)
  overlay_tick(app, now, window, 400.0)
  overlay_frame(window, overlay_pair(a, b))
  overlay_move(window, 50.0, 25.0)
  overlay_frame(window, overlay_pair(a, b))
  overlay_tick(app, now, window, 300.0)
  @kit.hide_tooltip(window)
  overlay_tick(app, now, window, 300.0)
  overlay_frame(window, overlay_pair(a, b))
  assert_false(overlay_shown(window, a))
}

///|
/// 新出现的、带边框的圆角方块里最宽的：提示气泡。`baseline` 是提示出现前场景里
/// 方块的位置，悬停会改按钮的颜色，位置不变，所以按位置排除。
fn overlay_bubble(
  window : @ui.Window,
  baseline : Array[@scene.Bounds],
) -> @scene.Bounds? {
  let mut found : @scene.Bounds? = None
  for q in window.scene().quads() {
    if q.border_widths.top == 1.0 &&
      q.corner_radii.top_left == @kit.Theme::global().radius &&
      !baseline.contains(q.bounds) {
      match found {
        Some(b) if b.width >= q.bounds.width => ()
        _ => found = Some(q.bounds)
      }
    }
  }
  found
}

///|
test "按钮：tooltip_with_action 在文字右边显示快捷键；tooltip_placement 指定偏好的一侧；tooltip_show_delay 指定延迟" {
  let save = @ui.action("overlay-test::ButtonSave")
  let build = (configure : (@kit.Button) -> @kit.Button) => {
    let (app, window, now) = overlay_env(fonts=true)
    app.bind_keys([@ui.KeyBinding::new("cmd-s", save)])
    let root = () => {
      @ui.div()
      .size_full()
      .child(
        @ui.div()
        .absolute()
        .left(100.0)
        .top(150.0)
        .child(configure(@kit.Button::new("b").label("保存"))),
      )
    }
    overlay_frame(window, root(), width=400.0, height=300.0)
    let baseline = window.scene().quads().map(q => q.bounds)
    overlay_move(window, 120.0, 165.0)
    overlay_frame(window, root(), width=400.0, height=300.0)
    (app, window, now, root, baseline)
  }
  let shown = (
    t : (@ui.App, @ui.Window, Ref[Double], () -> @ui.Div, Array[@scene.Bounds]),
  ) => {
    let (app, window, now, root, baseline) = t
    overlay_tick(app, now, window, 500.0)
    overlay_frame(window, root(), width=400.0, height=300.0)
    overlay_bubble(window, baseline)
  }
  // 快捷键：带动作的提示比纯文字的宽，没有绑定的动作和纯文字一样宽
  let plain = shown(build(b => b.tooltip("保存文件"))).unwrap()
  let with_key = shown(build(b => b.tooltip_with_action("保存文件", save))).unwrap()
  let unbound = shown(
    build(b => {
      b.tooltip_with_action("保存文件", @ui.action("overlay-test::Unbound"))
    }),
  ).unwrap()
  assert_true(with_key.width > plain.width)
  assert_eq(unbound.width, plain.width)
  // 给了按键上下文：没有上下文的全局绑定在任何上下文里都有效，照样显示
  let in_context = shown(
    build(b => b.tooltip_with_action("保存文件", save, context="Nowhere")),
  ).unwrap()
  assert_eq(in_context.width, with_key.width)
  // 偏好下方：气泡在按钮下面；默认偏好上方：在按钮上面（按钮 150..180）
  let below = shown(
    build(b => b.tooltip("保存文件").tooltip_placement(Bottom)),
  ).unwrap()
  assert_true(below.y >= 180.0)
  assert_true(plain.bottom() <= 150.0)
  // 延迟：默认 500 毫秒才有，show_delay 为 0 进来就有
  let (_, window, _, _, baseline) = build(b => {
    b.tooltip("保存文件").tooltip_show_delay(0.0)
  })
  assert_true(overlay_bubble(window, baseline) is Some(_))
  let (_, window, _, _, baseline) = build(b => b.tooltip("保存文件"))
  assert_true(overlay_bubble(window, baseline) is None)
}

///|
test "按钮：tooltip_builder 给的内容代替文字" {
  let (app, window, now) = overlay_env()
  let marker = @scene.rgb(0x7a13c0U)
  let root = () => {
    @ui.div()
    .size_full()
    .child(
      @ui.div()
      .absolute()
      .left(100.0)
      .top(150.0)
      .child(
        @kit.Button::new("b")
        .label("按钮")
        .tooltip("不会用到")
        .tooltip_builder((_, _) => {
          @ui.component(
            @kit.Tooltip::new("自定义").refine(d => d.bg(marker)),
          )
        }),
      ),
    )
  }
  overlay_frame(window, root(), width=400.0, height=300.0)
  overlay_move(window, 120.0, 165.0)
  overlay_frame(window, root(), width=400.0, height=300.0)
  assert_false(overlay_shown(window, marker))
  overlay_tick(app, now, window, 500.0)
  overlay_frame(window, root(), width=400.0, height=300.0)
  assert_true(overlay_shown(window, marker))
}

///|
test "弹出框：内容里的回车被 NoAction 盖住，外层对话框的回车绑定不会被触发；焦点在弹出框外时照常触发" {
  let (app, window, _) = overlay_env()
  let marker = @scene.rgb(0x445571U)
  let dialog_confirm = @ui.action("overlay-test::DialogConfirm")
  app.bind_keys([
    @ui.KeyBinding::new("enter", dialog_confirm, context="OverlayDialog"),
  ])
  let confirmed = Ref(0)
  let outside = app.focus_handle()
  let root = () => {
    @ui.div()
    .size_full()
    .key_context("OverlayDialog")
    .on_action(dialog_confirm, (_, _) => confirmed.val += 1)
    .child(
      overlay_row()
      .child(@ui.div().id("outside").track_focus(outside).w(20.0).h(20.0))
      .child(overlay_popover("p", marker)),
    )
  }
  let key = (source : String) => {
    window.dispatch_key_down({
      keystroke: @ui.Keystroke::parse(source),
      is_held: false,
    })
    |> ignore
    overlay_frame(window, root())
  }
  overlay_frame(window, root())
  // 焦点在弹出框外、对话框里：回车确认对话框
  outside.focus(window)
  overlay_frame(window, root())
  key("enter")
  assert_eq(confirmed.val, 1)
  // 点开弹出框，焦点移进内容：回车不再到对话框
  let trigger_x : Float = 30.0
  overlay_click(window, trigger_x, 10.0)
  overlay_frame(window, root())
  assert_true(overlay_shown(window, marker))
  key("enter")
  assert_eq(confirmed.val, 1)
  assert_true(overlay_shown(window, marker))
}

///|
/// 提示条里所有图标（单色精灵和路径精灵）的左右范围，按左边从小到大。
fn overlay_icon_spans(window : @ui.Window) -> Array[(Float, Float)] {
  let spans = []
  for sprite in window.scene().sprites() {
    spans.push((sprite.bounds.x, sprite.bounds.right()))
  }
  for sprite in window.scene().path_sprites() {
    spans.push((sprite.bounds.x, sprite.bounds.right()))
  }
  spans.sort_by_key(span => span.0)
  spans
}

///|
test "提示条：从右到左的布局里图标和关闭按钮左右对调，关闭按钮点在镜像的位置" {
  let c = @kit.Theme::global().colors
  let clear : @scene.Rgba = { r: 1.0, g: 1.0, b: 1.0, a: 0.0, }
  let bg = @kit.mix_oklab(c.info, clear, 0.04)
  let build = (direction : @ui.LayoutDirection) => {
    let (app, window, _) = overlay_env()
    direction.set_global(app)
    let closed = Ref(0)
    let alert = @kit.Alert::info("a", "").on_close((_, _, _) => closed.val += 1)
    let box = overlay_alert_box(window, alert, bg).unwrap()
    (window, box, closed, overlay_icon_spans(window))
  }
  let (ltr_window, ltr_box, ltr_closed, ltr_icons) = build(Ltr)
  let (rtl_window, rtl_box, rtl_closed, rtl_icons) = build(Rtl)
  // 状态图标和关闭按钮的图标各一个
  assert_eq(ltr_icons.length(), 2)
  assert_eq(rtl_icons.length(), 2)
  // 状态图标贴着起点边（内边距 16 加边框 1），关闭按钮在终点边（还有 2 的按钮内边距）：
  // 从右到左时两个图标离各自边框的距离正好对调
  let ltr_left = ltr_icons[0].0 - ltr_box.x
  let ltr_right = ltr_box.right() - ltr_icons[1].1
  let rtl_left = rtl_icons[0].0 - rtl_box.x
  let rtl_right = rtl_box.right() - rtl_icons[1].1
  assert_true((rtl_left - ltr_right).abs() < 1.0)
  assert_true((rtl_right - ltr_left).abs() < 1.0)
  assert_true((rtl_left - ltr_left).abs() > 1.0)
  // 关闭按钮：从左到右在右边，从右到左在左边（按钮 20 见方，离边框 1 + 16）
  let y = ltr_box.y + 1.0 + 10.0 + 10.0
  overlay_click(ltr_window, ltr_box.x + 1.0 + 16.0 + 10.0, y)
  assert_eq(ltr_closed.val, 0)
  overlay_click(ltr_window, ltr_box.right() - 1.0 - 16.0 - 10.0, y)
  assert_eq(ltr_closed.val, 1)
  overlay_click(rtl_window, rtl_box.right() - 1.0 - 16.0 - 10.0, y)
  assert_eq(rtl_closed.val, 0)
  overlay_click(rtl_window, rtl_box.x + 1.0 + 16.0 + 10.0, y)
  assert_eq(rtl_closed.val, 1)
}

///|
test "按钮：从右到左的布局里图标、标签、子元素从起点边（右边）排起" {
  let first = @scene.rgb(0x7a1400U)
  let second = @scene.rgb(0x7a1401U)
  let x_of = (direction : @ui.LayoutDirection, color : @scene.Rgba) => {
    let (app, window, _) = overlay_env()
    direction.set_global(app)
    overlay_frame(
      window,
      @ui.div()
      .w(200.0)
      .child(
        @kit.Button::new("b")
        .child(@ui.div().w(20.0).h(10.0).bg(first))
        .child(@ui.div().w(20.0).h(10.0).bg(second))
        .refine(d => d.w_full()),
      ),
      width=200.0,
      height=100.0,
    )
    overlay_quad(window, color).unwrap().x
  }
  assert_true(x_of(Ltr, first) < x_of(Ltr, second))
  assert_true(x_of(Rtl, first) > x_of(Rtl, second))
}

///|
/// 在窗口里画一组三个图标按钮（32 见方），返回它们的方块，按左边从小到大。
fn overlay_group_quads(
  window : @ui.Window,
  vertical~ : Bool = false,
  on_click~ : (Array[Int32], @ui.Window, @ui.App) -> Unit = (_, _, _) => (),
) -> Array[@scene.Quad] {
  let group = @kit.ButtonGroup::new("g")
    .children([0, 1, 2].map(i => @kit.Button::new("b\{i}").icon(Plus)))
    .on_click(on_click)
  if vertical {
    group.vertical() |> ignore
  }
  overlay_frame(window, @ui.div().child(group), width=300.0, height=200.0)
  let quads = []
  for q in window.scene().quads() {
    if q.bounds.width == 32.0 && q.bounds.height == 32.0 {
      quads.push(q)
    }
  }
  quads.sort_by_key(q => q.bounds.x * 1000.0 + q.bounds.y)
  quads
}

///|
test "按钮组：从右到左的布局里第一个按钮在最右边，圆角和边框跟着对调；点击的下标还是排的顺序" {
  let (ltr_app, ltr_window, _) = overlay_env()
  @ui.LayoutDirection::Ltr.set_global(ltr_app)
  let ltr = overlay_group_quads(ltr_window)
  assert_eq(ltr.length(), 3)
  // 第一个：左边两个角是圆的，四边都画；中间：没有圆角，不画左边；最后一个：右边两个角是圆的，不画左边
  assert_true(
    ltr[0].corner_radii.top_left > 0.0 && ltr[0].corner_radii.bottom_left > 0.0,
  )
  assert_true(
    ltr[0].corner_radii.top_right == 0.0 &&
    ltr[0].corner_radii.bottom_right == 0.0,
  )
  assert_true(
    ltr[0].border_widths.left > 0.0 && ltr[0].border_widths.right > 0.0,
  )
  assert_true(
    ltr[1].corner_radii.top_left == 0.0 && ltr[1].corner_radii.top_right == 0.0,
  )
  assert_true(
    ltr[1].border_widths.left == 0.0 && ltr[1].border_widths.right > 0.0,
  )
  assert_true(
    ltr[2].corner_radii.top_right > 0.0 &&
    ltr[2].corner_radii.bottom_right > 0.0,
  )
  assert_true(
    ltr[2].corner_radii.top_left == 0.0 &&
    ltr[2].corner_radii.bottom_left == 0.0,
  )
  assert_true(
    ltr[2].border_widths.left == 0.0 && ltr[2].border_widths.right > 0.0,
  )
  // 从右到左：排的顺序倒过来，第一个在最右边，圆角和边都镜像
  let clicked = []
  let (rtl_app, rtl_window, _) = overlay_env()
  @ui.LayoutDirection::Rtl.set_global(rtl_app)
  let rtl = overlay_group_quads(rtl_window, on_click=(next, _, _) => {
    clicked.push(next)
  })
  assert_eq(rtl.length(), 3)
  assert_true(
    rtl[2].corner_radii.top_right > 0.0 &&
    rtl[2].corner_radii.bottom_right > 0.0,
  )
  assert_true(
    rtl[2].corner_radii.top_left == 0.0 &&
    rtl[2].corner_radii.bottom_left == 0.0,
  )
  assert_true(
    rtl[2].border_widths.left > 0.0 && rtl[2].border_widths.right > 0.0,
  )
  assert_true(
    rtl[1].corner_radii.top_left == 0.0 && rtl[1].corner_radii.top_right == 0.0,
  )
  assert_true(
    rtl[1].border_widths.left > 0.0 && rtl[1].border_widths.right == 0.0,
  )
  assert_true(
    rtl[0].corner_radii.top_left > 0.0 && rtl[0].corner_radii.bottom_left > 0.0,
  )
  assert_true(
    rtl[0].corner_radii.top_right == 0.0 &&
    rtl[0].corner_radii.bottom_right == 0.0,
  )
  assert_true(
    rtl[0].border_widths.left > 0.0 && rtl[0].border_widths.right == 0.0,
  )
  // 竖排的组不受方向影响：第一个在最上面
  let (vertical_app, vertical_window, _) = overlay_env()
  @ui.LayoutDirection::Rtl.set_global(vertical_app)
  let vertical = overlay_group_quads(vertical_window, vertical=true)
  assert_eq(vertical.length(), 3)
  assert_true(vertical[0].bounds.y < vertical[1].bounds.y)
  // 点最右边那个：下标 0（第一个）；点最左边那个：下标 2
  overlay_click(rtl_window, rtl[2].bounds.x + 16.0, 16.0)
  overlay_click(rtl_window, rtl[0].bounds.x + 16.0, 16.0)
  assert_eq(clicked, [[0], [2]])
}
