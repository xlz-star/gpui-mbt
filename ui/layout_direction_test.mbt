// 布局方向的测试：移植自 gpui-kit 的 `layout_direction.rs`（语言区域的方向、
// 逻辑边跟着全局方向、flex 的对齐跟着横排方向、文字对齐跟着方向），加上
// 反向 flex、应用设置覆盖系统语言、设置时重画窗口。

///|
test "语言区域的方向：阿拉伯语、希伯来语、波斯语、乌尔都语等从右往左，其余从左往右（移植自 gpui-kit）" {
  for rtl in ["ar", "ar-EG", "he_IL", "fa", "ur-PK", "HE", "yi.UTF-8", "ckb"] {
    assert_eq(@ui.LayoutDirection::from_locale(rtl), Rtl)
  }
  for ltr in ["en", "en-US", "zh-CN", "", "C", "arn"] {
    assert_eq(@ui.LayoutDirection::from_locale(ltr), Ltr)
  }
}

///|
test "布局方向：默认从左往右；设置后整个应用都读到；和现在一样时不重画窗口，不一样时重画" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  assert_eq(@ui.LayoutDirection::global(app), Ltr)
  window.draw(@ui.div().into_any(), 100.0, 100.0, 1.0)
  assert_false(window.is_dirty())
  @ui.LayoutDirection::Ltr.set_global(app)
  assert_false(window.is_dirty())
  @ui.LayoutDirection::Rtl.set_global(app)
  assert_eq(@ui.LayoutDirection::global(app), Rtl)
  assert_true(@ui.LayoutDirection::global(app).is_rtl())
  assert_true(window.is_dirty())
  window.draw(@ui.div().into_any(), 100.0, 100.0, 1.0)
  @ui.LayoutDirection::Rtl.set_global(app)
  assert_false(window.is_dirty())
}

///|
test "布局方向：平台层按系统语言设置，应用自己设置过之后不再覆盖" {
  let app = @ui.App::new()
  app.set_system_layout_direction(Rtl)
  assert_eq(@ui.LayoutDirection::global(app), Rtl)
  app.set_system_layout_direction(Ltr)
  assert_eq(@ui.LayoutDirection::global(app), Ltr)
  @ui.LayoutDirection::Rtl.set_global(app)
  app.set_system_layout_direction(Ltr)
  assert_eq(@ui.LayoutDirection::global(app), Rtl)
  // 应用选了从左往右（和默认一样）也算自己选过
  let other = @ui.App::new()
  @ui.LayoutDirection::Ltr.set_global(other)
  other.set_system_layout_direction(Rtl)
  assert_eq(@ui.LayoutDirection::global(other), Ltr)
}

///|
test "逻辑边：起点边从左往右时是左边，从右往左时是右边（移植自 gpui-kit）" {
  let app = @ui.App::new()
  let ltr = @ui.div().ps(4.0, app).me(8.0, app).border_s(1.0, app)
  let style = ltr.style()
  assert_eq(style.padding.left, 4.0)
  assert_eq(style.padding.right, 0.0)
  assert_eq(style.margin.right, Px(8.0))
  assert_eq(style.border_widths.left, 1.0)
  @ui.LayoutDirection::Rtl.set_global(app)
  let rtl = @ui.div().ps(4.0, app).me(8.0, app).border_s(1.0, app)
  let style = rtl.style()
  assert_eq(style.padding.right, 4.0)
  assert_eq(style.padding.left, 0.0)
  assert_eq(style.margin.left, Px(8.0))
  assert_eq(style.border_widths.right, 1.0)
}

///|
test "逻辑边：内边距、外边距、定位偏移、边框、圆角的起点和终点各取对应的物理边" {
  let app = @ui.App::new()
  let check = (rtl : Bool) => {
    let div = @ui.div()
      .ps(1.0, app)
      .pe(2.0, app)
      .ms(3.0, app)
      .me(4.0, app)
      .inset_s(5.0, app)
      .inset_e(6.0, app)
      .border_s(7.0, app)
      .border_e(8.0, app)
      .rounded_s(9.0, app)
    let style = div.style()
    let physical_left : Float = if rtl { 2.0 } else { 1.0 }
    let physical_right : Float = if rtl { 1.0 } else { 2.0 }
    assert_eq(style.padding.left, physical_left)
    assert_eq(style.padding.right, physical_right)
    assert_eq(style.margin.left, Px(if rtl { 4.0 } else { 3.0 }))
    assert_eq(style.margin.right, Px(if rtl { 3.0 } else { 4.0 }))
    assert_eq(style.inset.left, Px(if rtl { 6.0 } else { 5.0 }))
    assert_eq(style.inset.right, Px(if rtl { 5.0 } else { 6.0 }))
    assert_eq(style.border_widths.left, if rtl { 8.0 } else { 7.0 })
    assert_eq(style.border_widths.right, if rtl { 7.0 } else { 8.0 })
    let radii = style.corner_radii
    assert_eq(radii.top_left, if rtl { 0.0 } else { 9.0 })
    assert_eq(radii.bottom_left, if rtl { 0.0 } else { 9.0 })
    assert_eq(radii.top_right, if rtl { 9.0 } else { 0.0 })
    assert_eq(radii.bottom_right, if rtl { 9.0 } else { 0.0 })
    let ends = @ui.div().rounded_e(5.0, app).style().corner_radii
    assert_eq(ends.top_left, if rtl { 5.0 } else { 0.0 })
    assert_eq(ends.top_right, if rtl { 0.0 } else { 5.0 })
  }
  check(false)
  @ui.LayoutDirection::Rtl.set_global(app)
  check(true)
}

///|
test "逻辑边的比例版：起点边、终点边的比例偏移在从右往左时换到物理的右边、左边" {
  let app = @ui.App::new()
  let check = (rtl : Bool) => {
    let style = @ui.div()
      .inset_s_relative(0.25, app)
      .inset_e_relative(0.75, app)
      .style()
    assert_eq(
      style.inset.left,
      @ui.Length::Fraction(if rtl { 0.75 } else { 0.25 }),
    )
    assert_eq(
      style.inset.right,
      @ui.Length::Fraction(if rtl { 0.25 } else { 0.75 }),
    )
  }
  check(false)
  @ui.LayoutDirection::Rtl.set_global(app)
  check(true)
}

///|
/// 在 100 宽的横排里放一个 10 宽的子元素，返回它画出来的左边位置。
fn ld_item_left(app : @ui.App, row : (@ui.Div) -> @ui.Div) -> Float {
  let window = @ui.Window::new(app)
  let left : Ref[Float] = Ref(-1.0)
  window.draw(
    row(@ui.div().w(100.0))
    .child(
      @ui.div()
      .size(10.0)
      .child(@ui.canvas((bounds, _) => left.val = bounds.x).size(10.0)),
    )
    .into_any(),
    200.0,
    100.0,
    1.0,
  )
  left.val
}

///|
test "横排的对齐跟着横排方向：`flex_row_dir` 加 `justify_flex_end`，从左往右时靠右，从右往左时靠左（移植自 gpui-kit）" {
  let app = @ui.App::new()
  let row = (div : @ui.Div) => div.flex_row_dir(app).justify_flex_end()
  assert_eq(ld_item_left(app, row), 90.0)
  @ui.LayoutDirection::Rtl.set_global(app)
  assert_eq(ld_item_left(app, row), 0.0)
}

///|
test "反向的 flex：第一个子元素在右边；`justify_start` 是物理的左边，`justify_flex_start` 是主轴的起点" {
  let app = @ui.App::new()
  // 反向横排里只有一个子元素：物理的起点（左）和主轴的起点（右）不同
  assert_eq(
    ld_item_left(app, div => div.flex_row_reverse().justify_start()),
    0.0,
  )
  assert_eq(
    ld_item_left(app, div => div.flex_row_reverse().justify_flex_start()),
    90.0,
  )
  assert_eq(
    ld_item_left(app, div => div.flex_row_reverse().justify_end()),
    90.0,
  )
  assert_eq(
    ld_item_left(app, div => div.flex_row_reverse().justify_flex_end()),
    0.0,
  )
  // 不反向时物理和主轴一致
  assert_eq(ld_item_left(app, div => div.flex_row().justify_start()), 0.0)
  assert_eq(ld_item_left(app, div => div.flex_row().justify_flex_start()), 0.0)
  assert_eq(ld_item_left(app, div => div.flex_row().justify_end()), 90.0)
  assert_eq(ld_item_left(app, div => div.flex_row().justify_flex_end()), 90.0)
}

///|
test "反向的 flex：横排反向时子元素从右往左排，纵排反向时从下往上排" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let xs : Array[Float] = []
  let ys : Array[Float] = []
  let cell = (record : (@scene.Bounds) -> Unit) => {
    @ui.div()
    .size(10.0)
    .child(@ui.canvas((bounds, _) => record(bounds)).size(10.0))
  }
  window.draw(
    @ui.div()
    .w(100.0)
    .flex_row_reverse()
    .child(cell(b => xs.push(b.x)))
    .child(cell(b => xs.push(b.x)))
    .into_any(),
    200.0,
    100.0,
    1.0,
  )
  assert_eq(xs, [90.0, 80.0])
  window.draw(
    @ui.div()
    .h(100.0)
    .flex_col_reverse()
    .child(cell(b => ys.push(b.y)))
    .child(cell(b => ys.push(b.y)))
    .into_any(),
    200.0,
    100.0,
    1.0,
  )
  assert_eq(ys, [90.0, 80.0])
}

///|
test "反向的 flex：主轴上的间距照样起作用，交叉轴上的没有" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let xs : Array[Float] = []
  let cell = () => {
    @ui.div()
    .size(10.0)
    .child(@ui.canvas((bounds, _) => xs.push(bounds.x)).size(10.0))
  }
  window.draw(
    @ui.div()
    .w(100.0)
    .flex_row_reverse()
    .gap(6.0)
    .child(cell())
    .child(cell())
    .into_any(),
    200.0,
    100.0,
    1.0,
  )
  assert_eq(xs, [90.0, 74.0])
}

///|
test "文字对齐跟着方向：起点边从左往右时靠左，从右往左时靠右（移植自 gpui-kit）" {
  let app = @ui.App::new()
  assert_eq(@ui.div().text_start(app).style().text.align, Some(Left))
  assert_eq(@ui.div().text_end(app).style().text.align, Some(Right))
  @ui.LayoutDirection::Rtl.set_global(app)
  assert_eq(@ui.div().text_start(app).style().text.align, Some(Right))
  assert_eq(@ui.div().text_end(app).style().text.align, Some(Left))
}
