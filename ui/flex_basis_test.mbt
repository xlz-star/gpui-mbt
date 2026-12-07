// `flex_1`（`flex: 1 1 0%`）和折行文字在宽度由内容决定的 flex 容器里的布局：
// 百分比的 flex-basis 在容器主轴尺寸不确定时解析不了，基准尺寸由内容决定
// （taffy 的 `determine_flex_base_size`、CSS Flexbox §9.2）。原先 chicle 拿
// 可用空间当基准，基准尺寸成了 0，菜单、提示气泡这类由内容定宽的弹出层缩成
// 一条线，或者带最大宽度时文字不按可用宽度重新折行。
//
// 要折行的文字容器都带 `min_w(0.0)`：文字的最小内容宽度是它的完整宽度（与
// GPUI 相同），不带的话 flex 子项不会缩到这个宽度以下，文字不折行。

///|
/// 文字排成一行的宽度（默认文字样式）。
fn flex_text_width(app : @ui.App, text : String) -> Float {
  app.text_system().layout(text, @ui.default_text.style).width()
}

///|
/// 一行菜单项：图标、`flex_1` + `min_w(0.0)` 的标签、快捷键。
fn menu_row(label : String, shortcut : String, tags : Array[UInt32]) -> @ui.Div {
  @ui.div()
  .flex()
  .flex_row()
  .items_center()
  .gap(8.0)
  .px(8.0)
  .child(@ui.div().w(16.0).h(16.0).flex_none().bg(color(tags[0])))
  .child(@ui.div().flex_1().min_w(0.0).bg(color(tags[1])).child(label))
  .child(@ui.div().flex_none().bg(color(tags[2])).child(shortcut))
}

///|
/// 菜单：纵向、宽度由最宽的一行决定。
fn menu_of(rows : Array[@ui.Div]) -> @ui.Div {
  @ui.div().flex().flex_col().p(4.0).bg(color(1)).children(rows)
}

///|
fn check_menu(window : @ui.Window, app : @ui.App) -> Unit raise {
  let labels = ["复制", "粘贴并匹配样式"]
  let shortcuts = ["⌘C", "⌥⇧⌘V"]
  let width_of = (i : Int32) => {
    let icon : Float = 16.0
    icon +
    8.0 +
    flex_text_width(app, labels[i]) +
    8.0 +
    flex_text_width(app, shortcuts[i])
  }
  let widest = width_of(0).max(width_of(1))
  let menu = bounds_of(window, color(1))
  // 菜单宽度 = 最宽的一行 + 行内边距 16 + 菜单内边距 8
  assert_true((menu.width - (widest + 16.0 + 8.0)).abs() < 1.5)
  // 第一行的标签伸到剩下的宽度，没有塌缩成 0
  let label = bounds_of(window, color(5))
  let shortcut = bounds_of(window, color(6))
  assert_true(label.width >= flex_text_width(app, labels[0]) - 1.5)
  assert_true((label.right() + 8.0 - shortcut.x).abs() < 1.5)
  assert_true((shortcut.right() + 8.0 + 4.0 - menu.right()).abs() < 1.5)
  // 第二行的标签就是它自己的文字宽度
  let label2 = bounds_of(window, color(8))
  assert_true((label2.width - flex_text_width(app, labels[1])).abs() < 1.5)
}

///|
test "菜单行：flex_1 的标签在宽度由内容决定的菜单里不塌缩，菜单按最宽的一行定宽" {
  let app = fonts()
  let window = draw(
    @ui.div().child(
      @ui.div()
      .absolute()
      .top(10.0)
      .left(10.0)
      .child(
        menu_of([
          menu_row("复制", "⌘C", [4, 5, 6]),
          menu_row("粘贴并匹配样式", "⌥⇧⌘V", [7, 8, 9]),
        ]),
      ),
    ),
    app~,
  )
  check_menu(window, app)
}

///|
test "菜单行：放进 Positioner 的菜单同样按内容定宽，标签不塌缩" {
  let app = fonts()
  let window = draw(
    @ui.div().child(
      @ui.Positioner::corner(TopLeft, { x: 10.0, y: 10.0, }).child(
        menu_of([
          menu_row("复制", "⌘C", [4, 5, 6]),
          menu_row("粘贴并匹配样式", "⌥⇧⌘V", [7, 8, 9]),
        ]),
      ),
    ),
    app~,
  )
  check_menu(window, app)
}

///|
test "菜单行：菜单带 max_w 时标签让出宽度，被压窄的标签折行并撑高那一行" {
  let app = fonts()
  let label = "把选中的内容粘贴到这里并匹配目标位置的样式"
  let window = draw(
    @ui.div().child(
      @ui.Positioner::corner(TopLeft, { x: 10.0, y: 10.0, }).child(
        @ui.div()
        .flex()
        .flex_col()
        .p(4.0)
        .max_w(200.0)
        .bg(color(1))
        .child(menu_row(label, "⌘V", [4, 5, 6])),
      ),
    ),
    app~,
  )
  let menu = bounds_of(window, color(1))
  assert_eq(menu.width, 200.0)
  let text = bounds_of(window, color(5))
  let shortcut = bounds_of(window, color(6))
  // 标签 = 菜单宽度 - 内边距 - 行内边距 - 图标 - 快捷键 - 两个间距
  let cap : Float = 200.0
  let expected = cap - 8.0 - 16.0 - 16.0 - shortcut.width - 16.0
  assert_true((text.width - expected).abs() < 1.5)
  // 文字折成了几行，行高随之增长
  assert_true(text.height > flex_text_width(app, "x") * 0.0 + 30.0)
  assert_true((shortcut.right() + 8.0 + 4.0 - menu.right()).abs() < 1.5)
}

///|
/// 提示气泡：横向，文字 + 快捷键，带 max_w。文字不用 `flex_1`，也不绝对定位
/// 快捷键；文字容器 `min_w(0.0)`，被压窄时在里面折行。
fn tooltip_bubble(text : String) -> @ui.Div {
  @ui.div()
  .flex()
  .flex_row()
  .items_center()
  .gap(8.0)
  .px(8.0)
  .py(4.0)
  .max_w(160.0)
  .bg(color(1))
  .child(@ui.div().min_w(0.0).bg(color(2)).child(text))
  .child(@ui.div().flex_none().w(28.0).h(16.0).bg(color(3)))
}

///|
test "提示气泡：横向的文字 + 快捷键放在带 max_w 的 Positioner 里，文字按可用宽度重新折行" {
  let app = fonts()
  let text = "在编辑器里打开最近使用过的文件和文件夹"
  let window = draw(
    @ui.div().child(
      @ui.Positioner::corner(TopLeft, { x: 10.0, y: 10.0, }).child(
        tooltip_bubble(text),
      ),
    ),
    app~,
  )
  let bubble = bounds_of(window, color(1))
  let label = bounds_of(window, color(2))
  let shortcut = bounds_of(window, color(3))
  assert_eq(bubble.width, 160.0)
  // 快捷键在气泡右端，文字占剩下的宽度、折成几行
  assert_eq(shortcut.width, 28.0)
  assert_true((shortcut.right() + 8.0 - bubble.right()).abs() < 1.5)
  assert_true((label.width - (160.0 - 16.0 - 8.0 - 28.0)).abs() < 1.5)
  let wrapped = app
    .text_system()
    .layout(text, @ui.default_text.style, wrap_width=label.width)
  assert_true(wrapped.line_count() > 1)
  assert_true((label.height - wrapped.height()).abs() < 1.5)
  // 气泡高度包住折出来的行
  assert_true((bubble.height - (wrapped.height() + 8.0)).abs() < 1.5)
}

///|
test "提示气泡：文字一行放得下时气泡按内容定宽，不撑到 max_w" {
  let app = fonts()
  let window = draw(
    @ui.div().child(
      @ui.Positioner::corner(TopLeft, { x: 10.0, y: 10.0, }).child(
        tooltip_bubble("保存"),
      ),
    ),
    app~,
  )
  let bubble = bounds_of(window, color(1))
  let label = bounds_of(window, color(2))
  assert_true((label.width - flex_text_width(app, "保存")).abs() < 1.5)
  assert_true((bubble.width - (label.width + 8.0 + 28.0 + 16.0)).abs() < 1.5)
}
