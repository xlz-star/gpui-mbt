///|
/// 颜色 `c` 的字形：(最左的 x，最右的 x + 宽，个数)，单位是设备像素。
fn text_align_extent(
  window : @ui.Window,
  c : @scene.Rgba,
) -> (Float, Float, Int32) {
  let mut left : Float = 1000000.0
  let mut right : Float = -1000000.0
  let mut count = 0
  for s in window.scene().sprites() {
    if s.color == c {
      left = left.min(s.bounds.x)
      right = right.max(s.bounds.x + s.bounds.width)
      count += 1
    }
  }
  (left, right, count)
}

///|
test "line_align_offset：靠左不挪，居中挪一半空隙，靠右挪整个空隙；行比容器宽时往左溢出" {
  assert_eq(@text.line_align_offset(100.0, 200.0, Left), 0.0)
  assert_eq(@text.line_align_offset(100.0, 200.0, Center), 50.0)
  assert_eq(@text.line_align_offset(100.0, 200.0, Right), 100.0)
  assert_eq(@text.line_align_offset(100.0, 60.0, Left), 0.0)
  assert_eq(@text.line_align_offset(100.0, 60.0, Center), -20.0)
  assert_eq(@text.line_align_offset(100.0, 60.0, Right), -40.0)
}

///|
test "text_align：靠左、居中、靠右按文字元素的宽度摆放；向下继承，子孙可以改回去" {
  let app = fonts()
  let word = "Hello"
  let width = app.text_system().layout(word, @ui.default_text.style).width()
  let free : Float = 200.0 - width
  let row = (c : UInt32) => @ui.div().w(200.0).text_color(color(c))
  let window = draw(
    @ui.div()
    .flex_col()
    .child(row(1).text_left().child(word))
    .child(row(2).text_center().child(word))
    .child(row(3).text_right().child(word))
    // 继承：设在祖先上，孙子文字照样对齐
    .child(row(4).text_right().child(@ui.div().child(word)))
    // 子孙可以改回靠左
    .child(row(5).text_right().child(@ui.div().text_left().child(word)))
    // 什么都不设时靠左
    .child(row(6).child(word)),
    app~,
  )
  let base = text_align_extent(window, color(1)).0
  assert_true(base >= -1.0 && base <= 3.0)
  let at = (i : UInt32) => text_align_extent(window, color(i)).0 - base
  assert_true((at(2) - free / 2.0).abs() <= 1.5)
  assert_true((at(3) - free).abs() <= 1.5)
  assert_true((at(4) - free).abs() <= 1.5)
  assert_true(at(5).abs() <= 1.5)
  assert_true(at(6).abs() <= 1.5)
  // 每一行的字形个数不变
  for i in 1..<7 {
    assert_eq(text_align_extent(window, color(i.reinterpret_as_uint())).2, 5)
  }
}

///|
test "text_align：每一行按自己的宽度对齐，换行符分出来的行各自贴右边" {
  let app = fonts()
  let window = draw(
    @ui.div()
    .w(200.0)
    .line_height(20.0)
    .text_right()
    .child(@ui.div().text_color(color(1)).child("ab"))
    .child(@ui.div().text_color(color(2)).child("abcdefgh")),
    app~,
  )
  let (left1, right1, _) = text_align_extent(window, color(1))
  let (left2, right2, _) = text_align_extent(window, color(2))
  assert_true(left1 > left2 + 20.0)
  assert_true((right1 - 200.0).abs() <= 3.0)
  assert_true((right2 - 200.0).abs() <= 3.0)
  // 同一段文字里换行符分出来的行：第一行短，第二行长，也各贴各的右边
  let window = draw(
    @ui.div()
    .w(200.0)
    .line_height(20.0)
    .text_right()
    .text_color(color(3))
    .child("ab\nabcdefgh"),
    app~,
  )
  let mut first_left : Float = 1000000.0
  let mut first_right : Float = -1000000.0
  let mut second_left : Float = 1000000.0
  let mut second_right : Float = -1000000.0
  for s in window.scene().sprites() {
    let right = s.bounds.x + s.bounds.width
    if s.bounds.y + s.bounds.height / 2.0 < 20.0 {
      first_left = first_left.min(s.bounds.x)
      first_right = first_right.max(right)
    } else {
      second_left = second_left.min(s.bounds.x)
      second_right = second_right.max(right)
    }
  }
  assert_true(first_left > second_left + 20.0)
  assert_true((first_right - 200.0).abs() <= 3.0)
  assert_true((second_right - 200.0).abs() <= 3.0)
}

///|
test "text_align：不换行的文字比元素宽时，靠左露出开头、居中露出中间、靠右露出末尾，字形都被裁剪在元素里" {
  let app = fonts()
  // 三段字母，各 20 个：连字符（矮）、m（中）、l（高）；元素只有 60 宽，靠左
  // 只看得到连字符，居中看得到 m，靠右看得到 l；字形图集里的位置会因为
  // 1/4 像素的水平定位而变，所以用字形的高度区分
  let long = "-".repeat(20) + "m".repeat(20) + "l".repeat(20)
  let row = (c : UInt32) => {
    @ui.div().w(60.0).overflow_hidden().whitespace_nowrap().text_color(color(c))
  }
  let window = draw(
    @ui.div()
    .flex_col()
    .child(row(1).text_left().child(long))
    .child(row(2).text_center().child(long))
    .child(row(3).text_right().child(long)),
    app~,
  )
  let heights = (i : UInt32) => {
    text_align_tiles(window, color(i)).map(tile => tile.height)
  }
  for i in 1..<4 {
    let row_heights = heights(i.reinterpret_as_uint())
    assert_true(row_heights.length() > 3 && row_heights.length() < 60)
    for height in row_heights {
      assert_eq(height, row_heights[0])
    }
  }
  assert_true(heights(1)[0] != heights(2)[0])
  assert_true(heights(2)[0] != heights(3)[0])
  assert_true(heights(1)[0] != heights(3)[0])
  let (l1, _, _) = text_align_extent(window, color(1))
  assert_true(l1 >= -1.0 && l1 <= 3.0)
  let (_, r3, _) = text_align_extent(window, color(3))
  assert_true((r3 - 60.0).abs() <= 3.0)
  for s in window.scene().sprites() {
    assert_eq(s.content_mask.bounds.width, 60.0)
  }
}

///|
test "whitespace_nowrap：文字不折行，宽度是内容的宽度；测量缓存把折行和不折行分开" {
  let app = fonts()
  let long = "the quick brown fox jumps over the lazy dog"
  let natural = app.text_system().layout(long, @ui.default_text.style).width()
  let window = draw(
    @ui.div()
    .w(100.0)
    .flex_col()
    // 折行：高度是好几行
    .child(@ui.div().bg(color(1)).line_height(16.0).child(long))
    // 不折行：同样的文字，只排一行，块级宽度跟着容器
    .child(
      @ui.div().bg(color(2)).line_height(16.0).whitespace_nowrap().child(long),
    )
    // 横排里不收缩：宽度就是内容的宽度，超出容器
    .child(
      @ui.div()
      .flex_row()
      .child(
        @ui.div()
        .flex_none()
        .bg(color(3))
        .line_height(16.0)
        .whitespace_nowrap()
        .child(long),
      ),
    )
    // whitespace_normal 取消祖先的不换行
    .child(
      @ui.div()
      .whitespace_nowrap()
      .child(
        @ui.div().whitespace_normal().bg(color(4)).line_height(16.0).child(long),
      ),
    ),
    app~,
  )
  let wrapped = bounds_of(window, color(1))
  assert_eq(wrapped.width, 100.0)
  assert_true(wrapped.height >= 32.0)
  let single = bounds_of(window, color(2))
  assert_eq((single.width, single.height), (100.0, 16.0))
  let wide = bounds_of(window, color(3))
  assert_eq((wide.width, wide.height), (natural.ceil(), 16.0))
  assert_eq(bounds_of(window, color(4)).height, wrapped.height)
}

///|
test "text_ellipsis 与裁剪：不加省略号的不换行文字只被裁剪，加了的截短；text_clip 取消继承的省略号" {
  let app = fonts()
  let long = "abcdefghijklmnop"
  let window = draw(
    @ui.div()
    .flex_col()
    // 只裁剪：文字不变，裁剪区域是元素的 60 宽
    .child(
      @ui.div()
      .w(60.0)
      .overflow_hidden()
      .whitespace_nowrap()
      .text_color(color(1))
      .child(long),
    )
    // truncate = 不换行 + 省略号 + 裁剪：截短到放得下
    .child(@ui.div().w(60.0).truncate().text_color(color(2)).child(long))
    // 只有省略号、没有 whitespace_nowrap：也只排一行
    .child(
      @ui.div()
      .w(60.0)
      .text_ellipsis()
      .line_height(16.0)
      .bg(color(3))
      .text_color(color(4))
      .child(long),
    )
    // text_clip 取消祖先的省略号，不换行和裁剪还在
    .child(
      @ui.div()
      .w(60.0)
      .truncate()
      .child(@ui.div().text_clip().text_color(color(5)).child(long)),
    ),
    app~,
  )
  let clipped = text_align_tiles(window, color(1))
  let truncated = text_align_tiles(window, color(2))
  assert_true(truncated.length() > 2 && truncated.length() < clipped.length())
  // 截短的前面是原文的字，最后一个字形是省略号
  let last = truncated.length() - 1
  for i in 0..<last {
    assert_eq(truncated[i], clipped[i])
  }
  assert_true(truncated[last] != clipped[last])
  assert_true(text_align_extent(window, color(2)).1 <= 61.0)
  // 只有省略号时同样截短，并且只排一行
  assert_eq(text_align_tiles(window, color(4)), truncated)
  assert_eq(bounds_of(window, color(3)).height, 16.0)
  // text_clip：和只裁剪的一样
  assert_eq(text_align_tiles(window, color(5)), clipped)
}

///|
test "截短只在宽度确定时生效：宽度由内容决定的容器里文字排满一行，不截短" {
  let app = fonts()
  let long = "abcdefghijklmnop"
  let window = draw(
    @ui.div()
    .flex_row()
    // 宽度确定（60）：截短到放得下
    .child(@ui.div().w(60.0).truncate().text_color(color(1)).child(long))
    // 宽度由内容决定：最小内容宽度是文字的完整宽度，容器和文字一样宽，不截短
    .child(@ui.div().truncate().bg(color(3)).text_color(color(2)).child(long))
    // 横向 flex 容器同样
    .child(
      @ui.div().flex().flex_row().truncate().text_color(color(4)).child(long),
    ),
    app~,
  )
  let truncated = text_align_tiles(window, color(1))
  let whole = text_align_tiles(window, color(2))
  // 一个字母一个字形，全画了出来
  assert_eq(whole.length(), long.length())
  assert_true(truncated.length() > 2 && truncated.length() < whole.length())
  assert_eq(text_align_tiles(window, color(4)), whole)
  // 截短后的最后一个字形是省略号，和不截短的最后一个不同
  let last = truncated.length() - 1
  assert_true(truncated[last] != whole[last])
  let width = app.text_system().layout(long, @ui.default_text.style).width()
  assert_true(width > 60.0)
  assert_eq(bounds_of(window, color(3)).width, width.ceil())
  assert_true(text_align_extent(window, color(2)).1 > 60.0)
}

///|
test "StyledText：对齐后可点击区间的命中区域和底色跟着文字一起挪" {
  let app = fonts()
  let window = @ui.Window::new(app)
  let log = []
  // "docs" 在 4..8，"code" 在 13..17
  let content = "see docs and code"
  let tree = () => {
    @ui.div()
    .w(300.0)
    .text_right()
    .text_color(color(1))
    .child(
      @ui.styled_text(content)
      .highlight(13, 17, @ui.HighlightStyle::new(background=color(3)))
      .on_click("text", [(4, 8)], (i, _, _) => log.push(i)),
    )
  }
  frame(window, tree())
  let layout = app.text_system().layout(content, @ui.default_text.style)
  let shift : Float = 300.0 - layout.width()
  let docs = layout.range_bounds(4, 8)[0]
  let (x, y) = (docs.x + shift + docs.width / 2.0, docs.y + 5.0)
  // 文字靠右：原来的位置上没有链接，挪过去的位置上才有
  move_to(window, docs.x + docs.width / 2.0, y)
  assert_true(!(window.cursor_style() is Pointer))
  move_to(window, x, y)
  assert_true(window.cursor_style() is Pointer)
  press_at(window, x, y)
  release_at(window, x, y)
  assert_eq(log, [0])
  // 底色盖在挪过去的 "code" 上
  let code = layout.range_bounds(13, 17)[0]
  let background = bounds_of(window, color(3))
  assert_true((background.x - (code.x + shift - 2.0)).abs() <= 0.5)
  // 字形整体靠右：最右的字形贴着元素右边
  let (_, right, _) = text_align_extent(window, color(1))
  assert_true((right - 300.0).abs() <= 3.0)
}

///|
/// 颜色 `c` 的字形在字形图集里的位置，按绘制顺序。
fn text_align_tiles(
  window : @ui.Window,
  c : @scene.Rgba,
) -> Array[@scene.AtlasTile] {
  let tiles = []
  for s in window.scene().sprites() {
    if s.color == c {
      tiles.push(s.tile)
    }
  }
  tiles
}
