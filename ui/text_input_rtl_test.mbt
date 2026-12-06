// 输入框的左右方向键在从右往左的布局里按视觉方向走（gpui-kit 的
// `test_rtl_arrow_keys_move_visually`，`arrows_mirrored`）：从右往左的段落从右边读起，
// 右键朝开头走；代码输入框里的源码仍然从左往右。

///|
/// 阿拉伯文两个词（每个字母一个 UTF-16 单元）：前一个词在 0 到 5，空格在 5，
/// 后一个词在 6 到 10。
let rtl_text : String = "مرحبا عالم"

///|
/// 摆好一个获得焦点的输入框，内容是 `rtl_text`，光标放在 `offset`（在从左往右下
/// 用按键摆，之后再换成 `direction`）。
fn rtl_input(
  direction : @ui.LayoutDirection,
  offset : Int32,
  code_editor~ : Bool = false,
) -> (@ui.App, @ui.Window, @ui.Entity[@ui.TextInput]) {
  let app = fonts()
  let window = @ui.Window::new(app)
  let input = app.new_entity(cx => @ui.TextInput::new(cx, code_editor~))
  window.set_root(app.new_entity(_ => Form::{ input, }))
  redraw_form(window)
  input.read(app).focus_handle().focus(window)
  redraw_form(window)
  input.update(app, (state, cx) => state.set_text(rtl_text, cx))
  rtl_place(app, window, offset)
  @ui.LayoutDirection::set_global(direction, app)
  (app, window, input)
}

///|
/// 在从左往右下把光标放到 `offset`：回到开头再往右走。
fn rtl_place(app : @ui.App, window : @ui.Window, offset : Int32) -> Unit {
  let direction = @ui.LayoutDirection::global(app)
  @ui.LayoutDirection::set_global(Ltr, app)
  press_keys(window, "home")
  for _ in 0..<offset {
    press_keys(window, "right")
  }
  @ui.LayoutDirection::set_global(direction, app)
}

///|
fn rtl_selection(
  app : @ui.App,
  input : @ui.Entity[@ui.TextInput],
) -> (Int32, Int32) {
  input.read(app).selected_range()
}

///|
test "从右往左：左右方向键按视觉方向走，右键朝开头，左键朝末尾；从左往右不变" {
  let (app, window, input) = rtl_input(Rtl, 2)
  assert_eq(rtl_selection(app, input), (2, 2))
  // 右键朝开头走
  press_keys(window, "right")
  assert_eq(rtl_selection(app, input), (1, 1))
  press_keys(window, "left")
  assert_eq(rtl_selection(app, input), (2, 2))
  press_keys(window, "left")
  assert_eq(rtl_selection(app, input), (3, 3))
  // 从左往右保持逻辑方向
  @ui.LayoutDirection::set_global(Ltr, app)
  press_keys(window, "right")
  assert_eq(rtl_selection(app, input), (4, 4))
  press_keys(window, "left")
  assert_eq(rtl_selection(app, input), (3, 3))
}

///|
test "从右往左：有选区时左键收到选区末尾、右键收到选区开头" {
  let (app, window, input) = rtl_input(Ltr, 1)
  press_keys(window, "shift-right")
  press_keys(window, "shift-right")
  assert_eq(rtl_selection(app, input), (1, 3))
  @ui.LayoutDirection::set_global(Rtl, app)
  press_keys(window, "left")
  assert_eq(rtl_selection(app, input), (3, 3))
  @ui.LayoutDirection::set_global(Ltr, app)
  rtl_place(app, window, 1)
  press_keys(window, "shift-right")
  press_keys(window, "shift-right")
  @ui.LayoutDirection::set_global(Rtl, app)
  press_keys(window, "right")
  assert_eq(rtl_selection(app, input), (1, 1))
}

///|
test "从右往左：Shift 加方向键同样按视觉方向扩选" {
  // 光标在 2：Shift-右朝开头扩，Shift-左朝末尾扩
  let (app, window, input) = rtl_input(Rtl, 2)
  press_keys(window, "shift-right")
  assert_eq(rtl_selection(app, input), (1, 2))
  press_keys(window, "shift-right")
  assert_eq(rtl_selection(app, input), (0, 2))
  rtl_place(app, window, 2)
  press_keys(window, "shift-left")
  assert_eq(rtl_selection(app, input), (2, 3))
  press_keys(window, "shift-left")
  assert_eq(rtl_selection(app, input), (2, 4))
}

///|
test "从右往左：按词移动和扩选也镜像，右朝前一个词的起点、左朝后一个词的终点" {
  // 光标在末尾，Option-右到后一个词的起点
  let (app, window, input) = rtl_input(Rtl, 10)
  press_keys(window, "alt-right")
  assert_eq(rtl_selection(app, input), (6, 6))
  // 光标在开头，Option-左到前一个词的终点（空格处）
  rtl_place(app, window, 0)
  press_keys(window, "alt-left")
  assert_eq(rtl_selection(app, input), (5, 5))
  // 按词扩选
  rtl_place(app, window, 10)
  press_keys(window, "alt-shift-right")
  assert_eq(rtl_selection(app, input), (6, 10))
  rtl_place(app, window, 0)
  press_keys(window, "alt-shift-left")
  assert_eq(rtl_selection(app, input), (0, 5))
  // 从左往右保持逻辑方向
  @ui.LayoutDirection::set_global(Ltr, app)
  rtl_place(app, window, 0)
  press_keys(window, "alt-right")
  assert_eq(rtl_selection(app, input), (5, 5))
}

///|
test "从右往左：代码输入框的方向键不镜像，源码仍然从左往右" {
  let (app, window, input) = rtl_input(Rtl, 2, code_editor=true)
  press_keys(window, "right")
  assert_eq(rtl_selection(app, input), (3, 3))
  press_keys(window, "left")
  assert_eq(rtl_selection(app, input), (2, 2))
  press_keys(window, "shift-right")
  assert_eq(rtl_selection(app, input), (2, 3))
  rtl_place(app, window, 10)
  press_keys(window, "alt-left")
  assert_eq(rtl_selection(app, input), (6, 6))
}
