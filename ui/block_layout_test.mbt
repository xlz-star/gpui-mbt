///|
/// 块级布局（`div()` 的默认布局，和 GPUI 交给 Taffy 的结果相同，数字取自 Taffy
/// 0.15.0）：相邻元素之间的外边距折叠成一个，正的取最大、负的取最小。
test "块级布局：相邻元素的外边距折叠" {
  let window = draw(
    @ui.div()
    .child(@ui.div().h(10.0).mb(20.0).bg(color(1)))
    .child(@ui.div().h(10.0).mt(30.0).bg(color(2))),
  )
  let first = bounds_of(window, color(1))
  let second = bounds_of(window, color(2))
  assert_eq((first.y, first.height), (0.0, 10.0))
  // 10 + max(20, 30)
  assert_eq(second.y, 40.0)
}

///|
/// 没有内边距和边框、高度自适应的块级容器，它的顶部外边距和第一个子元素的折叠成
/// 一个：子元素的顶部外边距挪到容器外面，容器自己往下移，子元素在容器顶上。
test "块级布局：父元素的顶部外边距和第一个子元素的折叠" {
  let window = draw(
    @ui.div().child(
      @ui.div().bg(color(1)).child(@ui.div().mt(30.0).h(10.0).bg(color(2))),
    ),
  )
  let outer = bounds_of(window, color(1))
  let inner = bounds_of(window, color(2))
  assert_eq((outer.y, outer.height), (30.0, 10.0))
  assert_eq((inner.y, inner.height), (30.0, 10.0))

  // 父元素在 flex 容器里时，子元素的外边距不折叠到外面
  let in_flex = draw(
    @ui.div()
    .flex_col()
    .child(
      @ui.div().bg(color(1)).child(@ui.div().mt(30.0).h(10.0).bg(color(2))),
    ),
  )
  assert_eq(
    (bounds_of(in_flex, color(1)).y, bounds_of(in_flex, color(1)).height),
    (0.0, 40.0),
  )
  assert_eq(bounds_of(in_flex, color(2)).y, 30.0)
}

///|
/// 有内边距的容器挡住了折叠：子元素的外边距留在容器里面。
test "块级布局：内边距挡住外边距折叠" {
  let window = draw(
    @ui.div().child(
      @ui.div()
      .py(10.0)
      .bg(color(1))
      .child(@ui.div().mt(30.0).h(10.0).bg(color(2))),
    ),
  )
  let outer = bounds_of(window, color(1))
  let inner = bounds_of(window, color(2))
  assert_eq((outer.y, outer.height), (0.0, 60.0))
  assert_eq((inner.y, inner.height), (40.0, 10.0))
}

///|
/// 高度自适应的块级容器，底部外边距和最后一个子元素的也折叠：子元素的底部外边距
/// 不占容器的高度。设了高度（或者 `overflow: hidden`）就不折叠。
test "块级布局：父元素的底部外边距和最后一个子元素的折叠" {
  let collapsed = draw(
    @ui.div().child(
      @ui.div().bg(color(1)).child(@ui.div().h(10.0).mb(30.0).bg(color(2))),
    ),
  )
  assert_eq(bounds_of(collapsed, color(1)).height, 10.0)

  let hidden = draw(
    @ui.div().child(
      @ui.div()
      .overflow_hidden()
      .bg(color(1))
      .child(@ui.div().h(10.0).mb(30.0).bg(color(2))),
    ),
  )
  assert_eq(bounds_of(hidden, color(1)).height, 40.0)
}

///|
/// `gap`、`align_items`、`justify_content` 对块级容器不起作用：子元素从上往下排，
/// 左边贴齐。想用它们要先 `.flex()`。
test "块级布局：gap、align_items、justify_content 不起作用" {
  let window = draw(
    @ui.div()
    .gap(10.0)
    .items_center()
    .justify_center()
    .child(@ui.div().w(100.0).h(20.0).bg(color(1)))
    .child(@ui.div().w(50.0).h(10.0).bg(color(2))),
  )
  let first = bounds_of(window, color(1))
  let second = bounds_of(window, color(2))
  assert_eq((first.x, first.y, first.width), (0.0, 0.0, 100.0))
  assert_eq((second.x, second.y, second.width), (0.0, 20.0, 50.0))
}

///|
/// 绝对定位的子元素没有给 `inset` 时放在静态位置：前一个元素之后，连同它的底部
/// 外边距。
test "块级布局：绝对定位的子元素在静态位置" {
  let window = draw(
    @ui.div()
    .child(@ui.div().h(50.0).mb(20.0).bg(color(1)))
    .child(@ui.div().absolute().w(100.0).h(20.0).bg(color(2))),
  )
  let absolute = bounds_of(window, color(2))
  assert_eq(
    (absolute.x, absolute.y, absolute.width, absolute.height),
    (0.0, 70.0, 100.0, 20.0),
  )
}

///|
/// 绝对定位的子元素只给了一边的 `inset` 时贴那一边，尺寸按内容。
test "块级布局：绝对定位的子元素给了 inset" {
  let window = draw(
    @ui.div().child(
      @ui.div().absolute().top(10.0).left(20.0).w(100.0).h(20.0).bg(color(1)),
    ),
  )
  let absolute = bounds_of(window, color(1))
  assert_eq(
    (absolute.x, absolute.y, absolute.width, absolute.height),
    (20.0, 10.0, 100.0, 20.0),
  )
}

///|
/// 放在 flex 行里的块级元素宽度按内容：文字不折行。
test "块级布局：flex 行里的块级元素宽度按内容" {
  let app = fonts()
  let window = draw(
    @ui.div()
    .flex_row()
    .items_start()
    .child(
      @ui.div()
      .bg(color(1))
      .text_size(14.0)
      .line_height(20.0)
      .child("敏捷的棕色狐狸"),
    ),
    app~,
  )
  let block = bounds_of(window, color(1))
  assert_eq((block.y, block.height), (0.0, 20.0))
  assert_true(block.width < 400.0)
}

///|
/// `self_center` 对块级子元素不起作用（与 Taffy 相同）：带 `max_w` 的块级子元素靠
/// 左右的自动外边距居中。`list` 的每一项都单独布局在这样的块级根里。
test "块级布局：带 max_w 的子元素靠自动外边距居中" {
  let column = () => @ui.div().w_full().max_w(200.0).h(10.0)
  let centered = bounds_of(
    draw(@ui.div().child(column().mx_auto().bg(color(1)))),
    color(1),
  )
  assert_eq(
    (centered.x, centered.y, centered.width, centered.height),
    (100.0, 0.0, 200.0, 10.0),
  )
  let left = bounds_of(
    draw(@ui.div().child(column().self_center().bg(color(1)))),
    color(1),
  )
  assert_eq((left.x, left.width), (0.0, 200.0))
}
