// 从右往左的布局下基础控件的行为：指示器、开关、进度条、角标、折叠面板的箭头、标签的
// 对齐、下拉框和组合框的触发框、列表行的对勾，都按 `LayoutDirection::global` 镜像；
// 单选组的左右方向键按布局方向读。移植自 gpui-kit 的 RTL 测试，位置按场景里画出的
// 图元量。

///|
fn rtl_window(rtl : Bool) -> @ui.Window {
  let window = kit_window()
  (if rtl { @ui.LayoutDirection::Rtl } else { @ui.LayoutDirection::Ltr }).set_global(
    window.app(),
  )
  window
}

///|
/// 场景里宽高都是 `size` 的方块（指示器、滑块）。
fn rtl_squares(window : @ui.Window, size : Float) -> Array[@scene.Bounds] {
  let found : Array[@scene.Bounds] = []
  for q in window.scene().quads() {
    if q.bounds.width == size && q.bounds.height == size {
      found.push(q.bounds)
    }
  }
  found
}

///|
/// 场景里图标的范围。没装字体时文字不出图，场景里的单色图元就只有图标。
fn rtl_icons(window : @ui.Window) -> Array[@scene.Bounds] {
  let found : Array[@scene.Bounds] = []
  for sprite in window.scene().sprites() {
    found.push(sprite.bounds)
  }
  found
}

///|
test "复选框、单选框：指示器在起点边，从右往左时在右边" {
  for rtl in [false, true] {
    for kind in ["checkbox", "radio"] {
      let window = rtl_window(rtl)
      let control : @ui.AnyElement = if kind == "checkbox" {
        @ui.component(@kit.Checkbox::new("c").label("订阅").checked(true))
      } else {
        @ui.component(@kit.Radio::new("r").label("订阅").checked(true))
      }
      frame(window, @kit.v_flex().w(200.0).child(control))
      let squares = rtl_squares(window, @kit.rem(1.0))
      assert_eq(squares.length(), 1)
      if rtl {
        assert_eq(squares[0].x + squares[0].width, 200.0)
      } else {
        assert_eq(squares[0].x, 0.0)
      }
    }
  }
}

///|
test "开关：滑块停在起点边、往终点边滑；从右往左时镜像" {
  for rtl in [false, true] {
    for checked in [false, true] {
      let window = rtl_window(rtl)
      frame(
        window,
        @kit.v_flex().w(200.0).child(@kit.Switch::new("s").checked(checked)),
      )
      let tracks = window
        .scene()
        .quads()
        .iter()
        .filter(q => q.bounds.width == 36.0 && q.bounds.height == 20.0)
        .collect()
      assert_eq(tracks.length(), 1)
      let track = tracks[0].bounds
      let thumbs = rtl_squares(window, 16.0)
      assert_eq(thumbs.length(), 1)
      // 滑块在轨道里离两边各 2 像素：未选中在起点边，选中在终点边
      let at_left = !checked != rtl
      if at_left {
        assert_eq(thumbs[0].x, track.x + 2.0)
      } else {
        assert_eq(thumbs[0].x + thumbs[0].width, track.x + track.width - 2.0)
      }
    }
  }
}

///|
test "开关：标签的左右是逻辑上的，右边是开关之后，从右往左时那是开关的左边" {
  // 轨道在行的哪一头：靠左（行的左端）还是靠右
  let track_at = (rtl : Bool, side : @kit.LabelSide) => {
    let window = rtl_window(rtl)
    frame(
      window,
      @kit.v_flex()
      .w(200.0)
      .child(@kit.Switch::new("s").label("开").label_side(side)),
    )
    let tracks = window
      .scene()
      .quads()
      .iter()
      .filter(q => q.bounds.width == 36.0 && q.bounds.height == 20.0)
      .collect()
    let track = tracks[0].bounds
    if track.x == 0.0 {
      "left"
    } else if track.x + track.width == 200.0 {
      "right"
    } else {
      "elsewhere \{track.x}"
    }
  }
  // 从左往右：标签在右边，轨道靠左；标签在左边，轨道靠右
  assert_eq(track_at(false, Right), "left")
  assert_eq(track_at(false, Left), "right")
  // 从右往左：右边是开关之后，轨道靠右、标签在它左边；左边是开关之前，轨道靠左
  assert_eq(track_at(true, Right), "right")
  assert_eq(track_at(true, Left), "left")
}

///|
test "进度条：从起点边填起，从右往左时从右边填" {
  for rtl in [false, true] {
    let window = rtl_window(rtl)
    frame(
      window,
      @kit.v_flex().w(200.0).child(@kit.Progress::new("p").value(50.0)),
    )
    let bars = window
      .scene()
      .quads()
      .iter()
      .filter(q => q.bounds.height == 8.0 && q.bounds.width == 100.0)
      .collect()
    assert_eq(bars.length(), 1)
    let bar = bars[0].bounds
    if rtl {
      assert_eq(bar.x + bar.width, 200.0)
    } else {
      assert_eq(bar.x, 0.0)
    }
  }
}

///|
test "进度条：不确定进度的扫动镜像，同一时刻从右往左的色条是从左往右的镜像" {
  let bar_at = (rtl : Bool, millis : Double) => {
    let window = rtl_window(rtl)
    let now = Ref(0.0)
    window.app().set_clock(() => now.val)
    let draw = () => {
      frame(
        window,
        @kit.v_flex().w(200.0).child(@kit.Progress::new("p").loading(true)),
      )
    }
    draw()
    now.val = millis
    window.advance_time() |> ignore
    draw()
    draw()
    let bars = window
      .scene()
      .quads()
      .iter()
      .filter(q => q.bounds.height == 8.0 && q.bounds.width < 200.0)
      .collect()
    bars.map(q => q.bounds)
  }
  for millis in [250.0, 750.0, 900.0] {
    let ltr = bar_at(false, millis)
    let rtl = bar_at(true, millis)
    assert_eq(ltr.length(), 1)
    assert_eq(rtl.length(), 1)
    assert_true((ltr[0].width - rtl[0].width).abs() < 0.01)
    assert_true((ltr[0].x - (200.0 - rtl[0].x - rtl[0].width)).abs() < 0.01)
  }
  // 扫动确实在动：两个时刻的位置不同
  let early = bar_at(false, 250.0)[0]
  let late = bar_at(false, 750.0)[0]
  assert_true(
    (early.x - late.x).abs() > 1.0 || (early.width - late.width).abs() > 1.0,
  )
}

///|
test "角标：圆点、数字、图标贴着终点边的角，从右往左时在左边" {
  let find = (rtl : Bool, badge : @kit.Badge) => {
    let window = rtl_window(rtl)
    frame(
      window,
      @ui.div()
      .flex()
      .w(200.0)
      .child(badge.child(@ui.div().w(40.0).h(40.0).bg(@scene.rgb(0xCCCCCCU)))),
    )
    // 角标是红色的圆角块
    let red = @kit.Theme::global().colors.red
    let marks = window
      .scene()
      .quads()
      .iter()
      .filter(q => {
        match q.background {
          Solid(c) => near(c, red)
          _ => false
        }
      })
      .collect()
    marks
  }
  let dot_ltr = find(false, @kit.Badge::new().dot())
  let dot_rtl = find(true, @kit.Badge::new().dot())
  assert_eq(dot_ltr.length(), 1)
  assert_eq(dot_rtl.length(), 1)
  assert_eq(dot_ltr[0].bounds.x + dot_ltr[0].bounds.width, 40.0)
  assert_eq(dot_rtl[0].bounds.x, 0.0)
  // 数字角标向外探出：终点边伸出去一点
  let num_ltr = find(false, @kit.Badge::new().count(3))
  let num_rtl = find(true, @kit.Badge::new().count(3))
  assert_eq(num_ltr.length(), 1)
  assert_eq(num_rtl.length(), 1)
  assert_true(num_ltr[0].bounds.x + num_ltr[0].bounds.width > 40.0)
  assert_true(num_rtl[0].bounds.x < 0.0)
  assert_true(
    (num_ltr[0].bounds.x +
    num_ltr[0].bounds.width -
    40.0 -
    (0.0 - num_rtl[0].bounds.x)).abs() <
    0.01,
  )
}

///|
test "折叠面板：标题在起点边、箭头在终点边，从右往左时标题靠右、箭头在左" {
  for rtl in [false, true] {
    let window = rtl_window(rtl)
    frame(
      window,
      @kit.v_flex()
      .w(300.0)
      .child(
        @kit.Accordion::new("a").item(item => {
          item.title("标题").child("内容")
        }),
      ),
    )
    let icons = rtl_icons(window)
    assert_eq(icons.length(), 1)
    if rtl {
      assert_true(icons[0].x < 40.0)
    } else {
      assert_true(icons[0].x + icons[0].width > 260.0)
    }
  }
}

///|
test "列表行：对勾在终点边，从右往左时在左边" {
  for rtl in [false, true] {
    let window = rtl_window(rtl)
    frame(
      window,
      @kit.v_flex()
      .w(200.0)
      .child(
        @kit.ListItem::new("row").check_icon(Check).confirmed(true).child("项"),
      ),
    )
    let icons = rtl_icons(window)
    assert_eq(icons.length(), 1)
    if rtl {
      assert_true(icons[0].x < 60.0)
    } else {
      assert_true(icons[0].x + icons[0].width > 140.0)
    }
  }
}

///|
test "标签：从右往左时文字靠右，从左往右靠左；副文字、匹配的文字着色" {
  if @ui.App::new().text_system().load_system_fonts() == 0 {
    return
  }
  for rtl in [false, true] {
    let window = rtl_window(rtl)
    window.app().text_system().load_system_fonts() |> ignore
    frame(window, @kit.v_flex().w(200.0).child(@kit.Label::new("Hello")))
    let sprites = window.scene().sprites()
    assert_true(sprites.length() > 0)
    let mut min_x : Float = 1000.0
    let mut max_x : Float = -1000.0
    for s in sprites {
      min_x = min_x.min(s.bounds.x)
      max_x = max_x.max(s.bounds.x + s.bounds.width)
    }
    if rtl {
      assert_true(max_x > 190.0)
      assert_true(min_x > 100.0)
    } else {
      assert_true(min_x < 10.0)
      assert_true(max_x < 100.0)
    }
  }
}

///|
test "标签：副文字用 muted 色，匹配的文字用蓝色，遮盖后全是圆点、没有着色" {
  if @ui.App::new().text_system().load_system_fonts() == 0 {
    return
  }
  let colors = @kit.Theme::global().colors
  let count = (window : @ui.Window, color : @scene.Rgba) => {
    window.scene().sprites().iter().filter(s => near(s.color, color)).count()
  }
  let window = kit_window()
  window.app().text_system().load_system_fonts() |> ignore
  frame(
    window,
    @ui.div().child(
      @kit.Label::new("Hello").secondary("World").highlights("wor"),
    ),
  )
  // “World” 五个字母用 muted 色，其中 “Wor” 被匹配盖成蓝色
  assert_eq(count(window, colors.blue), 3)
  assert_eq(count(window, colors.muted_foreground), 2)
  assert_eq(count(window, colors.foreground), 5)
  let masked = kit_window()
  masked.app().text_system().load_system_fonts() |> ignore
  frame(
    masked,
    @ui.div().child(
      @kit.Label::new("é🙂")
      .secondary("世界")
      .highlights("🙂 世")
      .masked(true),
    ),
  )
  assert_eq(count(masked, colors.blue), 0)
  assert_eq(count(masked, colors.muted_foreground), 0)
  // 5 个字符（é、🙂、空格、世、界）遮成 5 个圆点
  assert_eq(count(masked, colors.foreground), 5)
}

///|
test "下拉框：箭头、清除按钮在终点边，从右往左时在触发框的左边" {
  for rtl in [false, true] {
    let rig = sel_rig(
      sel_items(["Rust", "Go"]),
      selected=Some(sel_path(0, 0)),
      cleanable=true,
    )
    (if rtl { @ui.LayoutDirection::Rtl } else { @ui.LayoutDirection::Ltr }).set_global(
      rig.app,
    )
    sel_draw(rig)
    // 触发框在 x = 20..220；已选，所以终点边是清除按钮
    let icons = rtl_icons(rig.window)
    assert_eq(icons.length(), 1)
    if rtl {
      assert_true(icons[0].x < 60.0)
    } else {
      assert_true(icons[0].x + icons[0].width > 180.0)
    }
  }
}

///|
test "组合框：箭头在终点边，从右往左时在触发框的左边" {
  for rtl in [false, true] {
    let rig = cmb_rig(cmb_delegate(["Rust", "Go"]))
    (if rtl { @ui.LayoutDirection::Rtl } else { @ui.LayoutDirection::Ltr }).set_global(
      rig.app,
    )
    cmb_draw(rig)
    let icons = rtl_icons(rig.window)
    assert_eq(icons.length(), 1)
    if rtl {
      assert_true(icons[0].x < 60.0)
    } else {
      assert_true(icons[0].x + icons[0].width > 180.0)
    }
  }
}

// ---------------------------------------------------------------------------
// 单选组的方向键
// ---------------------------------------------------------------------------

///|
/// 横排或竖排的单选组：四项，第三项禁用。
fn rtl_radio_tree(current : Ref[Int32], horizontal : Bool) -> @ui.Div {
  let group = if horizontal {
    @kit.RadioGroup::horizontal("g")
  } else {
    @kit.RadioGroup::vertical("g")
  }
  group
  .children([
    @kit.Radio::new("a").label("A"),
    @kit.Radio::new("b").label("B"),
    @kit.Radio::new("c").label("C").disabled(true),
    @kit.Radio::new("d").label("D"),
  ])
  .selected_index(Some(current.val))
  .on_change((index, _, _) => current.val = index)
  |> ignore
  @kit.v_flex().child(group)
}

///|
/// 画好、Tab 聚焦到选中的那一项的单选组窗口，和选中项的下标。
fn rtl_radio_rig(
  horizontal~ : Bool,
  selected : Int32,
) -> (@ui.Window, Ref[Int32]) {
  let window = kit_window()
  let current = Ref(selected)
  frame(window, rtl_radio_tree(current, horizontal))
  key(window, "tab")
  frame(window, rtl_radio_tree(current, horizontal))
  (window, current)
}

///|
/// 按一个键，再重画，单选框的焦点句柄和选中状态跟着更新。
fn rtl_press(
  window : @ui.Window,
  current : Ref[Int32],
  keys : String,
  horizontal~ : Bool = true,
) -> Unit {
  key(window, keys)
  frame(window, rtl_radio_tree(current, horizontal))
}

///|
test "单选组：横排时四个方向键都能换项，右是下一项、左是上一项（从左往右）" {
  let (window, current) = rtl_radio_rig(horizontal=true, 0)
  rtl_press(window, current, "right")
  assert_eq(current.val, 1)
  // 第三项禁用，跳过
  rtl_press(window, current, "right")
  assert_eq(current.val, 3)
  rtl_press(window, current, "right")
  assert_eq(current.val, 0)
  rtl_press(window, current, "left")
  assert_eq(current.val, 3)
  rtl_press(window, current, "up")
  assert_eq(current.val, 1)
  rtl_press(window, current, "down")
  assert_eq(current.val, 3)
}

///|
test "单选组：左右方向键跟着全局的布局方向，从右往左时左边是下一项（上下不变）" {
  let (window, current) = rtl_radio_rig(horizontal=true, 0)
  @ui.LayoutDirection::Rtl.set_global(window.app())
  rtl_press(window, current, "left")
  assert_eq(current.val, 1)
  rtl_press(window, current, "right")
  assert_eq(current.val, 0)
  rtl_press(window, current, "down")
  assert_eq(current.val, 1)
  rtl_press(window, current, "up")
  assert_eq(current.val, 0)
  // 改回从左往右，不用重画就按新的方向读
  @ui.LayoutDirection::Ltr.set_global(window.app())
  rtl_press(window, current, "right")
  assert_eq(current.val, 1)
}

///|
test "单选组：竖排的组左右方向键同样按布局方向换项" {
  let (window, current) = rtl_radio_rig(horizontal=false, 0)
  @ui.LayoutDirection::Rtl.set_global(window.app())
  rtl_press(window, current, "left", horizontal=false)
  assert_eq(current.val, 1)
}

///|
test "单选组：横排的第一项在起点边，从右往左时在右边" {
  for rtl in [false, true] {
    let window = rtl_window(rtl)
    frame(
      window,
      @kit.v_flex()
      .w(200.0)
      .child(
        @kit.RadioGroup::horizontal("g")
        .children([
          @kit.Radio::new("a").label("A"),
          @kit.Radio::new("b").label("B"),
        ])
        .selected_index(Some(0)),
      ),
    )
    let dots = rtl_squares(window, @kit.rem(1.0))
    assert_eq(dots.length(), 2)
    let (first, second) = (dots[0], dots[1])
    if rtl {
      assert_eq(first.x + first.width, 200.0)
      assert_true(second.x < first.x)
    } else {
      assert_eq(first.x, 0.0)
      assert_true(second.x > first.x)
    }
  }
}
