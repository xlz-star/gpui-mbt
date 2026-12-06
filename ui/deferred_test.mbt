// 推迟元素的优先级：`Deferred::with_priority`。优先级小的画在下面，同优先级
// 按登记顺序；里面的推迟元素总在外层上面；命中、冒泡、Tab 顺序都和画出来的
// 上下层一致。

///|
/// 第 `c` 种颜色的矩形在场景里是第几个画的。
fn dfr_order(window : @ui.Window, c : @scene.Rgba) -> Int32 {
  for i, quad in window.scene().quads() {
    if quad.background == Solid(c) {
      return i
    }
  }
  abort("场景里没有这个颜色的矩形")
}

///|
/// 位置都在 (0, 0)、50 x 50，互相盖住。
fn dfr_box(shade : UInt32) -> @ui.Div {
  @ui.div().absolute().left(0.0).top(0.0).size(50.0).bg(color(shade))
}

///|
test "优先级：小的画在下面，同优先级按登记顺序" {
  let window = draw(
    @ui.div()
    .size_full()
    .child(@ui.deferred(dfr_box(1)).with_priority(5))
    .child(@ui.deferred(dfr_box(2)))
    .child(@ui.deferred(dfr_box(3)).with_priority(5))
    .child(@ui.deferred(dfr_box(4)).with_priority(-3)),
  )
  // 优先级 -3、0、5、5（后两个按登记顺序）
  assert_true(dfr_order(window, color(4)) < dfr_order(window, color(2)))
  assert_true(dfr_order(window, color(2)) < dfr_order(window, color(1)))
  assert_true(dfr_order(window, color(1)) < dfr_order(window, color(3)))
}

///|
test "没设优先级：仍按登记顺序" {
  let window = draw(
    @ui.div()
    .size_full()
    .child(@ui.deferred(dfr_box(1)))
    .child(@ui.deferred(dfr_box(2)))
    .child(@ui.deferred(dfr_box(3))),
  )
  assert_true(dfr_order(window, color(1)) < dfr_order(window, color(2)))
  assert_true(dfr_order(window, color(2)) < dfr_order(window, color(3)))
}

///|
test "命中：重叠处先命中优先级高的，即使它登记得早" {
  let log = []
  let tree = (high : Int32, low : Int32) => {
    @ui.div()
    .size_full()
    .child(
      @ui.deferred(
        dfr_box(1)
        .id("first")
        .occlude()
        .on_click((_, _, _) => log.push("first")),
      ).with_priority(high),
    )
    .child(
      @ui.deferred(
        dfr_box(2)
        .id("second")
        .occlude()
        .on_click((_, _, _) => log.push("second")),
      ).with_priority(low),
    )
  }
  let window = draw(tree(10, 0))
  press_at(window, 10.0, 10.0)
  release_at(window, 10.0, 10.0)
  assert_eq(log, ["first"])
  // 同优先级：后登记的在上面
  log.clear()
  window.draw(tree(0, 0).into_any(), 400.0, 300.0, 1.0)
  press_at(window, 10.0, 10.0)
  release_at(window, 10.0, 10.0)
  assert_eq(log, ["second"])
  // 反过来
  log.clear()
  window.draw(tree(0, 10).into_any(), 400.0, 300.0, 1.0)
  press_at(window, 10.0, 10.0)
  release_at(window, 10.0, 10.0)
  assert_eq(log, ["second"])
}

///|
test "冒泡：不挡鼠标的重叠元素，先收到的是画在上面的（优先级高的）" {
  let log = []
  let window = draw(
    @ui.div()
    .size_full()
    .child(
      @ui.deferred(
        dfr_box(1).on_mouse_down(Left, (_, _, _) => log.push("high")),
      ).with_priority(10),
    )
    .child(
      @ui.deferred(dfr_box(2).on_mouse_down(Left, (_, _, _) => log.push("low"))).with_priority(
        0,
      ),
    ),
  )
  press_at(window, 10.0, 10.0)
  assert_eq(log, ["high", "low"])
}

///|
test "Tab 顺序跟着画出来的顺序：优先级低的先、高的后" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let high = app.focus_handle().tab_stop(true)
  let low = app.focus_handle().tab_stop(true)
  frame(
    window,
    @ui.div()
    .size_full()
    .child(@ui.deferred(dfr_box(1).track_focus(high)).with_priority(10))
    .child(@ui.deferred(dfr_box(2).track_focus(low))),
  )
  key(window, "tab") |> ignore
  assert_true(low.is_focused(window))
  key(window, "tab") |> ignore
  assert_true(high.is_focused(window))
}

///|
test "嵌套：里面的推迟元素总在外层上面，外层的优先级低时整个子树仍在高优先级的兄弟下面" {
  // 登记顺序 A, C, B；A 优先级 100，C 50，B 0；A、B 里各有一个默认优先级的
  // 推迟元素。顺序：B、B 里的、C、A、A 里的
  let window = draw(
    @ui.div()
    .size_full()
    .child(
      @ui.deferred(dfr_box(1).child(@ui.deferred(dfr_box(2)))).with_priority(
        100,
      ),
    )
    .child(@ui.deferred(dfr_box(3)).with_priority(50))
    .child(@ui.deferred(dfr_box(4).child(@ui.deferred(dfr_box(5))))),
  )
  let shades : Array[UInt32] = [4, 5, 3, 1, 2]
  let order = shades.map(shade => dfr_order(window, color(shade)))
  let sorted = order.copy()
  sorted.sort()
  assert_eq(order, sorted)
  assert_eq(order.length(), 5)
}

///|
test "嵌套：里面的优先级比外层高时，按它自己的" {
  // B（0）里的推迟元素优先级 200：排在 A（100）和它里面的后面
  let window = draw(
    @ui.div()
    .size_full()
    .child(
      @ui.deferred(dfr_box(1).child(@ui.deferred(dfr_box(2)))).with_priority(
        100,
      ),
    )
    .child(
      @ui.deferred(
        dfr_box(4).child(@ui.deferred(dfr_box(5)).with_priority(200)),
      ),
    ),
  )
  let shades : Array[UInt32] = [4, 1, 2, 5]
  let order = shades.map(shade => dfr_order(window, color(shade)))
  let sorted = order.copy()
  sorted.sort()
  assert_eq(order, sorted)
}

///|
test "嵌套的命中：里层先于外层，外层先于优先级更低的兄弟" {
  let log = []
  let click = (name : String) => {
    (_ : @ui.ClickEvent, _ : @ui.Window, _ : @ui.App) => log.push(name)
  }
  let window = draw(
    @ui.div()
    .size_full()
    .child(
      @ui.deferred(
        dfr_box(1)
        .id("outer")
        .occlude()
        .on_click(click("outer"))
        .child(
          @ui.deferred(
            @ui.div()
            .id("inner")
            .absolute()
            .left(0.0)
            .top(0.0)
            .size(20.0)
            .occlude()
            .on_click(click("inner")),
          ),
        ),
      ).with_priority(10),
    )
    .child(
      @ui.deferred(
        dfr_box(2).id("sibling").occlude().on_click(click("sibling")),
      ),
    ),
  )
  // (5, 5) 在里层、外层、兄弟三者的重叠处
  press_at(window, 5.0, 5.0)
  release_at(window, 5.0, 5.0)
  assert_eq(log, ["inner"])
  // (30, 30) 只在外层和兄弟的重叠处：外层优先级高
  log.clear()
  press_at(window, 30.0, 30.0)
  release_at(window, 30.0, 30.0)
  assert_eq(log, ["outer"])
}

///|
test "缓存视图里的推迟元素也按优先级排：位置、命中和下一帧都一致" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let (cached, _) = panel(app, (_, _) => {
    @ui.div()
    .size_full()
    .child(
      @ui.deferred(
        dfr_box(2).id("low").occlude().on_click((_, _, _) => log.push("low")),
      ),
    )
  })
  let (root, _) = host(app, window, () => {
    // 缓存视图里的推迟元素比它前面登记的优先级低
    @ui.div()
    .child(
      @ui.deferred(
        dfr_box(1).id("high").occlude().on_click((_, _, _) => log.push("high")),
      ).with_priority(10),
    )
    .child(@ui.cached_view(cached, box100()))
  })
  for _ in 0..<3 {
    root.notify(app)
    render(window)
    assert_true(dfr_order(window, color(2)) < dfr_order(window, color(1)))
  }
  press_at(window, 10.0, 10.0)
  release_at(window, 10.0, 10.0)
  assert_eq(log, ["high"])
}

///|
test "优先级和 Positioner：高优先级的弹出层压住低优先级的整个子树" {
  // 低优先级的对话框里有一个弹出层，高优先级的提示在对话框外面登记得更早
  let dialog = @ui.deferred(
    dfr_box(1).child(
      @ui.deferred(
        @ui.Positioner::side().placement(Bottom).child(anc_content(2)),
      ),
    ),
  )
  let tip = @ui.deferred(
    @ui.Positioner::side()
    .placement(Bottom)
    .anchor_bounds(@scene.Bounds::new(0.0, 0.0, 50.0, 50.0))
    .child(anc_content(3)),
  ).with_priority(100)
  let window = draw(@ui.div().size_full().child(tip).child(dialog))
  // 对话框、对话框里的弹出层、再是提示
  assert_true(dfr_order(window, color(1)) < dfr_order(window, color(2)))
  assert_true(dfr_order(window, color(2)) < dfr_order(window, color(3)))
}
