// 锚定弹出层 `Positioner`：布局出的尺寸、选侧和翻侧、收进边距、命中、缩放、
// 变换、缓存视图。几何细节见 `positioner_wbtest.mbt`。窗口 400 x 300。

///|
/// 80 x 30 的弹出层内容，背景色标记 `shade`。
fn anc_content(shade : UInt32) -> @ui.Div {
  @ui.div().w(80.0).h(30.0).bg(color(shade))
}

///|
/// 窗口里放一个绝对定位的父元素（锚点），弹出层推迟绘制在它里面。
fn anc_tree(
  x : Float,
  y : Float,
  w : Float,
  h : Float,
  popup : @ui.Positioner,
) -> @ui.Div {
  @ui.div()
  .size_full()
  .child(
    @ui.div().absolute().left(x).top(y).w(w).h(h).child(@ui.deferred(popup)),
  )
}

///|
/// 记下 `on_position` 报告的位置。
fn anc_watch(
  seen : Array[@ui.ResolvedPosition],
  popup : @ui.Positioner,
) -> @ui.Positioner {
  popup.on_position(position => seen.push(position))
}

///|
test "默认锚点是父元素：放在它下方并居中" {
  let seen = []
  let popup = anc_watch(
    seen,
    @ui.Positioner::side().placement(Bottom).child(anc_content(5)),
  )
  let window = draw(anc_tree(100.0, 100.0, 50.0, 20.0, popup))
  assert_eq(
    bounds_of(window, color(5)),
    @scene.Bounds::new(85.0, 120.0, 80.0, 30.0),
  )
  assert_eq(seen.length(), 1)
  assert_eq(seen[0].placement, Some(@ui.Placement::Bottom))
  assert_eq(seen[0].anchor, @scene.Bounds::new(100.0, 100.0, 50.0, 20.0))
}

///|
test "默认锚点是父元素的边框盒：连边框一起，不是边框以内" {
  let seen = []
  let popup = anc_watch(
    seen,
    @ui.Positioner::side().placement(Bottom).child(anc_content(5)),
  )
  let window = draw(
    @ui.div()
    .size_full()
    .child(
      @ui.div()
      .absolute()
      .left(100.0)
      .top(100.0)
      .w(50.0)
      .h(20.0)
      .border(2.0)
      .child(@ui.deferred(popup)),
    ),
  )
  assert_eq(seen[0].anchor, @scene.Bounds::new(100.0, 100.0, 50.0, 20.0))
  assert_eq(
    bounds_of(window, color(5)),
    @scene.Bounds::new(85.0, 120.0, 80.0, 30.0),
  )
}

///|
test "默认锚点：不在 deferred 里时同样取父元素的边框盒" {
  let seen = []
  let popup = anc_watch(
    seen,
    @ui.Positioner::side().placement(Bottom).child(anc_content(5)),
  )
  let _ = draw(
    @ui.div()
    .size_full()
    .child(
      @ui.div()
      .absolute()
      .left(100.0)
      .top(100.0)
      .w(50.0)
      .h(20.0)
      .border(3.0)
      .child(popup),
    ),
  )
  assert_eq(seen[0].anchor, @scene.Bounds::new(100.0, 100.0, 50.0, 20.0))
}

///|
test "默认锚点：放在 deferred 里时是原位置的父元素，哪怕中间隔着几层" {
  let seen = []
  let popup = anc_watch(
    seen,
    @ui.Positioner::side().placement(Bottom).child(anc_content(5)),
  )
  // 父元素 (60, 40) 起，里面再套一层 (10, 10) 起的容器：锚点是最里面这层
  let _ = draw(
    @ui.div()
    .size_full()
    .child(
      @ui.div()
      .absolute()
      .left(60.0)
      .top(40.0)
      .size(150.0)
      .child(
        @ui.div()
        .absolute()
        .left(10.0)
        .top(10.0)
        .w(30.0)
        .h(12.0)
        .border(1.0)
        .child(@ui.deferred(popup)),
      ),
    ),
  )
  assert_eq(seen[0].anchor, @scene.Bounds::new(70.0, 50.0, 30.0, 12.0))
}

///|
test "默认锚点：窗口根下的元素以整个窗口为父元素" {
  let seen = []
  let window = @ui.Window::new(@ui.App::new())
  window.draw(
    anc_watch(
      seen,
      @ui.Positioner::side().placement(Bottom).child(anc_content(5)),
    ).into_any(),
    400.0,
    300.0,
    1.0,
  )
  assert_eq(seen[0].anchor, @scene.Bounds::new(0.0, 0.0, 400.0, 300.0))
}

///|
test "默认锚点：滚动容器里内容滚走了，锚点仍是容器自己的范围" {
  let scroll = @ui.ScrollHandle::new()
  let seen = []
  let tree = () => {
    let popup = anc_watch(
      seen,
      @ui.Positioner::side().placement(Bottom).child(anc_content(5)),
    )
    @ui.div()
    .size_full()
    .child(
      @ui.div()
      .absolute()
      .left(100.0)
      .top(100.0)
      .w(100.0)
      .h(50.0)
      .overflow_y_scroll(scroll)
      .child(@ui.div().h(300.0))
      .child(@ui.deferred(popup)),
    )
  }
  let window = draw(tree())
  scroll.scroll_to(40.0)
  window.draw(tree().into_any(), 400.0, 300.0, 1.0)
  assert_eq(scroll.offset(), 40.0)
  assert_eq(seen.length(), 2)
  assert_eq(seen[1].anchor, @scene.Bounds::new(100.0, 100.0, 100.0, 50.0))
}

///|
test "默认锚点：变换里仍是局部坐标的父元素范围" {
  let seen = []
  let popup = anc_watch(
    seen,
    @ui.Positioner::side().placement(Bottom).child(anc_content(5)),
  )
  let _ = draw(
    @ui.div()
    .size_full()
    .child(
      @ui.div()
      .absolute()
      .left(20.0)
      .top(30.0)
      .size(50.0)
      .translate(0.0, 100.0)
      .child(@ui.deferred(popup)),
    ),
  )
  assert_eq(seen[0].anchor, @scene.Bounds::new(20.0, 30.0, 50.0, 50.0))
  assert_eq(seen[0].bounds.y, 80.0)
}

///|
test "不选侧时偏好上方；上方放得下就放上方" {
  let seen = []
  let popup = anc_watch(seen, @ui.Positioner::side().child(anc_content(5)))
  let window = draw(anc_tree(100.0, 100.0, 50.0, 20.0, popup))
  assert_eq(seen[0].placement, Some(@ui.Placement::Top))
  assert_eq(
    bounds_of(window, color(5)),
    @scene.Bounds::new(85.0, 70.0, 80.0, 30.0),
  )
}

///|
test "弹出层按自己的内容定尺寸，不被窄锚点挤窄" {
  // 锚点只有 10 宽，弹出层里两个 60 宽的方块并排：各自仍是 60
  let popup = @ui.Positioner::side()
    .placement(Bottom)
    .child(
      @ui.div()
      .flex_row()
      .child(@ui.div().w(60.0).h(10.0).bg(color(1)))
      .child(@ui.div().w(60.0).h(10.0).bg(color(2))),
    )
  let window = draw(anc_tree(100.0, 100.0, 10.0, 20.0, popup))
  // 总宽 120，以锚点中心 105 居中
  assert_eq(
    bounds_of(window, color(1)),
    @scene.Bounds::new(45.0, 120.0, 60.0, 10.0),
  )
  assert_eq(
    bounds_of(window, color(2)),
    @scene.Bounds::new(105.0, 120.0, 60.0, 10.0),
  )
}

///|
test "弹出层比锚点宽很多、比窗口窄：宽度照内容" {
  let popup = @ui.Positioner::side()
    .placement(Bottom)
    .child(@ui.div().w(300.0).h(20.0).bg(color(3)))
  let window = draw(anc_tree(10.0, 100.0, 5.0, 20.0, popup))
  assert_eq(bounds_of(window, color(3)).width, 300.0)
}

///|
test "上方放不下翻到下方" {
  let seen = []
  let popup = anc_watch(seen, @ui.Positioner::side().child(anc_content(5)))
  let window = draw(anc_tree(150.0, 10.0, 40.0, 20.0, popup))
  assert_eq(seen[0].placement, Some(@ui.Placement::Bottom))
  assert_eq(
    bounds_of(window, color(5)),
    @scene.Bounds::new(130.0, 30.0, 80.0, 30.0),
  )
}

///|
test "右侧放不下翻到左侧；下方放不下翻到上方" {
  let seen = []
  let popup = anc_watch(
    seen,
    @ui.Positioner::side().placement(Right).child(anc_content(5)),
  )
  let window = draw(anc_tree(350.0, 100.0, 30.0, 20.0, popup))
  assert_eq(seen[0].placement, Some(@ui.Placement::Left))
  assert_eq(
    bounds_of(window, color(5)),
    @scene.Bounds::new(270.0, 100.0 + 10.0 - 15.0, 80.0, 30.0),
  )
  let below = []
  let popup = anc_watch(
    below,
    @ui.Positioner::side().placement(Bottom).child(anc_content(6)),
  )
  let window = draw(anc_tree(100.0, 270.0, 40.0, 20.0, popup))
  assert_eq(below[0].placement, Some(@ui.Placement::Top))
  assert_eq(bounds_of(window, color(6)).bottom(), 270.0)
}

///|
test "沿边平移收进边距：保留所在的一侧" {
  let seen = []
  let popup = anc_watch(
    seen,
    @ui.Positioner::side().placement(Bottom).child(anc_content(5)),
  )
  // 居中时右边伸出窗口：右边退到 400 - 4
  let window = draw(anc_tree(360.0, 100.0, 40.0, 20.0, popup))
  assert_eq(seen[0].placement, Some(@ui.Placement::Bottom))
  assert_eq(bounds_of(window, color(5)).right(), 396.0)
  // 左边伸出窗口：左边退到 4
  let seen = []
  let popup = anc_watch(
    seen,
    @ui.Positioner::side().placement(Bottom).child(anc_content(5)),
  )
  let window = draw(anc_tree(0.0, 100.0, 10.0, 20.0, popup))
  assert_eq(bounds_of(window, color(5)).x, 4.0)
}

///|
test "边距可调：为 0 时贴着窗口边" {
  let popup = @ui.Positioner::side()
    .placement(Bottom)
    .margin(0.0)
    .child(anc_content(5))
  let window = draw(anc_tree(360.0, 100.0, 40.0, 20.0, popup))
  assert_eq(bounds_of(window, color(5)).right(), 400.0)
  let edges = @ui.Positioner::side()
    .placement(Bottom)
    .margin_edges({ top: 0.0, right: 30.0, bottom: 0.0, left: 0.0, })
    .child(anc_content(6))
  let window = draw(anc_tree(360.0, 100.0, 40.0, 20.0, edges))
  assert_eq(bounds_of(window, color(6)).right(), 370.0)
}

///|
test "对齐：起始边、居中、结束边" {
  let at = (align : @ui.PopupAlign, shade : UInt32) => {
    let popup = @ui.Positioner::side()
      .placement(Bottom)
      .align(align)
      .child(anc_content(shade))
    bounds_of(draw(anc_tree(100.0, 100.0, 100.0, 20.0, popup)), color(shade)).x
  }
  assert_eq(at(Start, 5), 100.0)
  assert_eq(at(Center, 6), 110.0)
  assert_eq(at(End, 7), 120.0)
}

///|
test "从右到左：起始边对齐锚点的右边" {
  let popup = @ui.Positioner::side()
    .placement(Bottom)
    .align(Start)
    .direction(Rtl)
    .child(anc_content(5))
  let window = draw(anc_tree(100.0, 100.0, 100.0, 20.0, popup))
  assert_eq(bounds_of(window, color(5)).right(), 200.0)
}

///|
test "从右到左：没有指定方向时跟随应用的布局方向，指定的优先" {
  let app = @ui.App::new()
  @ui.LayoutDirection::set_global(Rtl, app)
  let follows = @ui.Positioner::side()
    .placement(Bottom)
    .align(Start)
    .child(anc_content(5))
  let window = draw(anc_tree(100.0, 100.0, 100.0, 20.0, follows), app~)
  assert_eq(bounds_of(window, color(5)).right(), 200.0)
  let explicit = @ui.Positioner::side()
    .placement(Bottom)
    .align(Start)
    .direction(Ltr)
    .child(anc_content(6))
  let window = draw(anc_tree(100.0, 100.0, 100.0, 20.0, explicit), app~)
  assert_eq(bounds_of(window, color(6)).x, 100.0)
}

///|
test "间距：弹出层离锚点留出空隙" {
  let popup = @ui.Positioner::side()
    .placement(Bottom)
    .offset(8.0)
    .child(anc_content(5))
  let window = draw(anc_tree(100.0, 100.0, 50.0, 20.0, popup))
  assert_eq(bounds_of(window, color(5)).y, 128.0)
}

///|
test "指定锚点矩形：不必是父元素" {
  let seen = []
  let popup = anc_watch(
    seen,
    @ui.Positioner::side()
    .placement(Bottom)
    .anchor_bounds(@scene.Bounds::new(200.0, 50.0, 100.0, 20.0))
    .child(anc_content(5)),
  )
  let window = draw(anc_tree(0.0, 0.0, 10.0, 10.0, popup))
  assert_eq(
    bounds_of(window, color(5)),
    @scene.Bounds::new(210.0, 70.0, 80.0, 30.0),
  )
  assert_eq(seen[0].anchor, @scene.Bounds::new(200.0, 50.0, 100.0, 20.0))
}

///|
test "锚点矩形由函数给出：预绘制时取，触发元素同一帧里量出的位置第一帧就用上" {
  let measured = Ref(@scene.Bounds::new(0.0, 0.0, 0.0, 0.0))
  let popup = @ui.Positioner::side()
    .placement(Bottom)
    .anchor_bounds_with(() => measured.val)
    .child(anc_content(5))
  // 触发元素在 (200, 100)，预绘制时量出位置；弹出层是它的兄弟，推迟到整棵树之后
  let window = draw(
    @ui.div()
    .size_full()
    .child(
      @ui.div().absolute().left(200.0).top(100.0).child(AncProbe::new(measured)),
    )
    .child(@ui.deferred(popup)),
  )
  assert_eq(measured.val, @scene.Bounds::new(200.0, 100.0, 40.0, 20.0))
  assert_eq(
    bounds_of(window, color(5)),
    @scene.Bounds::new(180.0, 120.0, 80.0, 30.0),
  )
}

///|
/// 预绘制时记下自己的位置，尺寸 40 x 20。
priv struct AncProbe {
  out : Ref[@scene.Bounds]
}

///|
fn AncProbe::new(out : Ref[@scene.Bounds]) -> AncProbe {
  { out, }
}

///|
impl @ui.IntoElement for AncProbe with fn into_any(self) {
  @ui.AnyElement::new(self)
}

///|
impl @ui.Element for AncProbe with fn request_layout(_self, window) {
  window.request_layout(
    { ..@ui.Style::new(), width: Px(40.0), height: Px(20.0), },
    [],
  )
}

///|
impl @ui.Element for AncProbe with fn prepaint(self, bounds, _window) {
  self.out.val = bounds
}

///|
impl @ui.Element for AncProbe with fn paint(_self, _bounds, _window) {

}

///|
test "宽度跟锚点一致：子元素拉伸到锚点宽度" {
  let popup = @ui.Positioner::side()
    .placement(Bottom)
    .match_anchor_width()
    .anchor_bounds(@scene.Bounds::new(100.0, 100.0, 90.0, 20.0))
    .child(@ui.div().h(20.0).bg(color(5)))
  let window = draw(anc_tree(0.0, 0.0, 10.0, 10.0, popup))
  assert_eq(
    bounds_of(window, color(5)),
    @scene.Bounds::new(100.0, 120.0, 90.0, 20.0),
  )
  // 锚点是父元素时按父元素的宽度
  let popup = @ui.Positioner::side()
    .placement(Bottom)
    .match_anchor_width()
    .child(@ui.div().h(20.0).bg(color(6)))
  let window = draw(anc_tree(50.0, 100.0, 120.0, 20.0, popup))
  assert_eq(
    bounds_of(window, color(6)),
    @scene.Bounds::new(50.0, 120.0, 120.0, 20.0),
  )
}

///|
test "宽度跟锚点一致：父元素有边框时是边框盒的宽度（下拉菜单对齐触发元素的外沿）" {
  let popup = () => {
    @ui.Positioner::side()
    .placement(Bottom)
    .align(Start)
    .match_anchor_width()
    .child(@ui.div().h(20.0).bg(color(5)))
  }
  let tree = (border : Float) => {
    @ui.div()
    .size_full()
    .child(
      @ui.div()
      .absolute()
      .left(50.0)
      .top(100.0)
      .w(120.0)
      .h(24.0)
      .border(border)
      .child(@ui.deferred(popup())),
    )
  }
  let borders : Array[Float] = [0.0, 1.0, 3.0]
  for border in borders {
    let window = draw(tree(border))
    assert_eq(
      bounds_of(window, color(5)),
      @scene.Bounds::new(50.0, 124.0, 120.0, 20.0),
    )
  }
}

///|
test "角落定位：锚角落在定位点上，可以更新定位点，只收进窗口不翻侧" {
  let seen = []
  let popup = anc_watch(
    seen,
    @ui.Positioner::corner(TopLeft, { x: 50.0, y: 50.0, })
    .position({ x: 60.0, y: 70.0, })
    .child(anc_content(5)),
  )
  let window = draw(anc_tree(0.0, 0.0, 10.0, 10.0, popup))
  assert_eq(
    bounds_of(window, color(5)),
    @scene.Bounds::new(60.0, 70.0, 80.0, 30.0),
  )
  assert_eq(seen[0].placement, None)
  assert_eq(seen[0].anchor_corner, Some(@ui.Anchor::TopLeft))
  // 靠近右下角：收进窗口
  let popup = @ui.Positioner::corner(TopLeft, { x: 390.0, y: 290.0, }).child(
    anc_content(6),
  )
  let window = draw(anc_tree(0.0, 0.0, 10.0, 10.0, popup))
  assert_eq(
    bounds_of(window, color(6)),
    @scene.Bounds::new(316.0, 266.0, 80.0, 30.0),
  )
}

///|
test "角落定位：定位点由函数给出，每次预绘制时取" {
  let point = Ref(@ui.Point::{ x: 10.0, y: 10.0, })
  let popup = () => {
    @ui.Positioner::corner_with(TopLeft, () => point.val).child(anc_content(5))
  }
  let window = draw(anc_tree(0.0, 0.0, 10.0, 10.0, popup()))
  assert_eq(bounds_of(window, color(5)).x, 10.0)
  point.val = { x: 120.0, y: 90.0, }
  window.draw(
    anc_tree(0.0, 0.0, 10.0, 10.0, popup()).into_any(),
    400.0,
    300.0,
    1.0,
  )
  assert_eq(
    bounds_of(window, color(5)),
    @scene.Bounds::new(120.0, 90.0, 80.0, 30.0),
  )
}

///|
test "换锚角：窗口底部的弹出层从下方换到上方" {
  let seen = []
  let popup = anc_watch(
    seen,
    @ui.Positioner::anchored(TopLeft).fit(SwitchAnchor).child(anc_content(5)),
  )
  let window = draw(anc_tree(100.0, 280.0, 50.0, 15.0, popup))
  assert_eq(seen[0].anchor_corner, Some(@ui.Anchor::BottomLeft))
  assert_eq(seen[0].side(), @ui.Placement::Top)
  assert_eq(
    bounds_of(window, color(5)),
    @scene.Bounds::new(100.0, 250.0, 80.0, 30.0),
  )
  // 不换锚角时只是平移：盖住锚点
  let popup = @ui.Positioner::anchored(TopLeft).child(anc_content(6))
  let window = draw(anc_tree(100.0, 280.0, 50.0, 15.0, popup))
  assert_eq(bounds_of(window, color(6)).bottom(), 296.0)
}

///|
test "边界：弹出层收进边界，翻侧也按边界" {
  // 边界 (0, 0) - (200, 300)：锚点在 x = 150，右边放不下（只剩 46 - 30），翻到左边
  let seen = []
  let popup = anc_watch(
    seen,
    @ui.Positioner::side()
    .placement(Right)
    .boundary(@scene.Bounds::new(0.0, 0.0, 200.0, 300.0))
    .child(anc_content(5)),
  )
  let window = draw(anc_tree(150.0, 100.0, 30.0, 20.0, popup))
  assert_eq(seen[0].placement, Some(@ui.Placement::Left))
  assert_true(bounds_of(window, color(5)).right() <= 200.0)
}

///|
test "箭头：位置跟着最终的一侧，偏移瞄准锚点中心并避开圆角" {
  let seen = []
  let popup = anc_watch(
    seen,
    @ui.Positioner::side().placement(Bottom).align(Start).child(anc_content(5)),
  )
  let _ = draw(anc_tree(100.0, 100.0, 50.0, 20.0, popup))
  let arrow = seen[0].arrow(6.0, radius=4.0)
  // 锚点中心 x = 125，弹出层左端 100
  assert_eq(arrow.edge, @ui.Placement::Top)
  assert_eq(arrow.offset, 25.0)
  assert_eq(arrow.points.1, { x: 125.0, y: 114.0, })
  // 翻到上方后箭头长在下边
  let flipped = []
  let popup = anc_watch(
    flipped,
    @ui.Positioner::side().placement(Bottom).align(Start).child(anc_content(6)),
  )
  let _ = draw(anc_tree(100.0, 270.0, 50.0, 20.0, popup))
  let arrow = flipped[0].arrow(6.0, radius=4.0)
  assert_eq(flipped[0].placement, Some(@ui.Placement::Top))
  assert_eq(arrow.edge, @ui.Placement::Bottom)
  assert_eq(arrow.points.1.y, 270.0 + 6.0)
}

///|
test "命中：点击在最终位置生效，没翻侧时的原位置点不到弹出层" {
  let log = []
  let content = @ui.div()
    .id("pop")
    .w(80.0)
    .h(30.0)
    .bg(color(5))
    .on_click((_, _, _) => log.push("pop"))
  let popup = @ui.Positioner::side().occlude().child(content)
  let window = draw(
    @ui.div()
    .size_full()
    .child(button("bg", log).size_full())
    .child(
      @ui.div()
      .absolute()
      .left(150.0)
      .top(10.0)
      .w(40.0)
      .h(20.0)
      .child(@ui.deferred(popup)),
    ),
  )
  // 翻到下方：(130, 30) - (210, 60)
  assert_eq(
    bounds_of(window, color(5)),
    @scene.Bounds::new(130.0, 30.0, 80.0, 30.0),
  )
  press_at(window, 150.0, 40.0)
  release_at(window, 150.0, 40.0)
  // 弹出层挡住下面的背景，背景收不到这次点击
  assert_eq(log, ["pop"])
  // 弹出层没翻侧时本来会在 (0, 0)：那里是背景
  press_at(window, 10.0, 10.0)
  release_at(window, 10.0, 10.0)
  assert_eq(log, ["pop", "click bg"])
}

///|
test "不挡鼠标时弹出层下面的元素照常悬停（提示用）" {
  let log = []
  let content = @ui.div()
    .id("tip")
    .w(80.0)
    .h(30.0)
    .on_click((_, _, _) => log.push("tip"))
  let window = draw(
    @ui.div()
    .size_full()
    .child(button("bg", log).size_full())
    .child(
      @ui.div()
      .absolute()
      .left(150.0)
      .top(10.0)
      .w(40.0)
      .h(20.0)
      .child(@ui.deferred(@ui.Positioner::side().child(content))),
    ),
  )
  press_at(window, 150.0, 40.0)
  release_at(window, 150.0, 40.0)
  assert_eq(log, ["tip", "click bg"])
}

///|
test "缩放 2：位置仍按逻辑像素，图元在设备像素里是两倍，命中照旧" {
  let log = []
  let content = @ui.div()
    .id("pop")
    .w(80.0)
    .h(30.0)
    .bg(color(5))
    .on_click((_, _, _) => log.push("pop"))
  let popup = @ui.Positioner::side().placement(Bottom).occlude().child(content)
  let window = draw(anc_tree(100.0, 100.0, 50.0, 20.0, popup), scale=2.0)
  assert_eq(
    bounds_of(window, color(5)),
    @scene.Bounds::new(170.0, 240.0, 160.0, 60.0),
  )
  press_at(window, 90.0, 125.0)
  release_at(window, 90.0, 125.0)
  assert_eq(log, ["pop"])
  press_at(window, 90.0, 160.0)
  release_at(window, 90.0, 160.0)
  assert_eq(log, ["pop"])
}

///|
test "缩放 2：翻侧和收进边距按逻辑尺寸，位置取整到设备像素" {
  let seen = []
  let popup = anc_watch(seen, @ui.Positioner::side().child(anc_content(5)))
  // 逻辑窗口 400 x 300：锚点贴着上沿，翻到下方
  let window = draw(anc_tree(150.0, 10.0, 40.0, 20.0, popup), scale=2.0)
  assert_eq(seen[0].placement, Some(@ui.Placement::Bottom))
  assert_eq(
    bounds_of(window, color(5)),
    @scene.Bounds::new(260.0, 60.0, 160.0, 60.0),
  )
  // 锚点中心在 125.25：居中后 85.25，逻辑像素取整成 85，设备像素取整成 85.5
  let anchor = @scene.Bounds::new(100.25, 100.0, 50.0, 20.0)
  let at = (scale : Float, shade : UInt32) => {
    let popup = @ui.Positioner::side()
      .placement(Bottom)
      .anchor_bounds(anchor)
      .child(anc_content(shade))
    bounds_of(draw(anc_tree(0.0, 0.0, 1.0, 1.0, popup), scale~), color(shade)).x
  }
  assert_eq(at(1.0, 6), 85.0)
  assert_eq(at(2.0, 7), 171.0)
}

///|
test "变换里：窗口范围按局部坐标换算，事件位置是局部坐标" {
  // 外层平移 (0, 100)：局部的 y = -100 对应窗口顶边
  let seen = []
  let log = []
  let popup = anc_watch(
    seen,
    @ui.Positioner::side()
    .placement(Top)
    .anchor_bounds(@scene.Bounds::new(10.0, -60.0, 20.0, 10.0))
    .child(
      anc_content(5).on_mouse_down(Left, (e, _, _) => log.push(e.position)),
    ),
  )
  let window = draw(
    @ui.div()
    .size_full()
    .child(
      @ui.div()
      .absolute()
      .left(0.0)
      .top(0.0)
      .size(50.0)
      .translate(0.0, 100.0)
      .child(@ui.deferred(popup)),
    ),
  )
  // 局部上沿是 -96：锚点上方还有 36，放得下 30，不翻侧
  assert_eq(seen[0].placement, Some(@ui.Placement::Top))
  assert_eq(seen[0].bounds, @scene.Bounds::new(4.0, -90.0, 80.0, 30.0))
  // 窗口里的 (20, 20) 是局部 (20, -80)，在弹出层里
  press_at(window, 20.0, 20.0)
  assert_eq(log.length(), 1)
  assert_true((log[0].x - 20.0).abs() < 0.01 && (log[0].y + 80.0).abs() < 0.01)
  // 弹出层以外
  press_at(window, 200.0, 20.0)
  assert_eq(log.length(), 1)
}

///|
test "放大的变换里：范围按逆变换后的包围盒，弹出层不会跑出窗口" {
  // 以中心 (200, 150) 放大 2 倍：窗口 (0..400, 0..300) 对应局部 (100..300, 75..225)
  let seen = []
  let popup = anc_watch(
    seen,
    @ui.Positioner::side().placement(Bottom).child(anc_content(5)),
  )
  let _ = draw(
    @ui.div()
    .size_full()
    .child(
      @ui.div()
      .absolute()
      .left(150.0)
      .top(100.0)
      .size(100.0)
      .scale(2.0)
      .child(@ui.deferred(popup)),
    ),
  )
  // 下方、上方都放不下，选空间大的下方，再收进局部下沿 225 - 4
  assert_eq(seen[0].placement, Some(@ui.Placement::Bottom))
  assert_eq(seen[0].bounds.bottom(), 221.0)
}

///|
test "缓存视图里：推迟绘制的弹出层每帧重画，位置和点击照常" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let seen = []
  let (cached, renders) = panel(app, (_, _) => {
    @ui.div()
    .size_full()
    .child(
      @ui.div()
      .absolute()
      .left(20.0)
      .top(20.0)
      .w(40.0)
      .h(20.0)
      .border(1.0)
      .child(
        @ui.deferred(
          anc_watch(
            seen,
            @ui.Positioner::side()
            .placement(Bottom)
            .occlude()
            .child(
              anc_content(5).id("pop").on_click((_, _, _) => log.push("pop")),
            ),
          ),
        ),
      ),
    )
  })
  let (root, _) = host(app, window, () => {
    @ui.div().child(@ui.cached_view(cached, box100()))
  })
  render(window)
  root.notify(app)
  render(window)
  assert_eq(renders.val, 2)
  // 缓存视图里推迟的弹出层：锚点是原位置父元素的边框盒
  assert_eq(
    seen[seen.length() - 1].anchor,
    @scene.Bounds::new(20.0, 20.0, 40.0, 20.0),
  )
  // 锚点 (20, 20, 40, 20)，下方居中：x = 40 - 40 = 0，收进边距后是 4
  assert_eq(
    bounds_of(window, color(5)),
    @scene.Bounds::new(4.0, 40.0, 80.0, 30.0),
  )
  press_at(window, 10.0, 50.0)
  release_at(window, 10.0, 50.0)
  assert_eq(log, ["pop"])
}

///|
test "窗口尺寸：绘制后可以取到，没画过时是 0" {
  let window = @ui.Window::new(@ui.App::new())
  assert_eq(window.viewport_size(), (0.0, 0.0))
  window.draw(@ui.div().into_any(), 400.0, 300.0, 2.0)
  assert_eq(window.viewport_size(), (400.0, 300.0))
}

///|
test "窗口改了尺寸：弹出层按新的窗口重新收进边距" {
  let popup = () => {
    @ui.Positioner::side().placement(Bottom).child(anc_content(5))
  }
  let window = draw(anc_tree(360.0, 100.0, 40.0, 20.0, popup()))
  assert_eq(bounds_of(window, color(5)).right(), 396.0)
  window.draw(
    anc_tree(360.0, 100.0, 40.0, 20.0, popup()).into_any(),
    300.0,
    300.0,
    1.0,
  )
  assert_eq(bounds_of(window, color(5)).right(), 296.0)
}

///|
test "文字内容按自己的宽度排成一行，不被窄锚点折行" {
  let app = fonts()
  let shape = (anchor_width : Float, shade : UInt32) => {
    let popup = @ui.Positioner::side()
      .placement(Bottom)
      .child(
        @ui.div()
        .bg(color(shade))
        .child("一段比锚点宽得多的提示文字 hello tooltip"),
      )
    bounds_of(
      draw(anc_tree(100.0, 100.0, anchor_width, 20.0, popup), app~),
      color(shade),
    )
  }
  let narrow = shape(10.0, 5)
  let wide = shape(300.0, 6)
  assert_true(narrow.width > 100.0)
  assert_eq(narrow.width, wide.width)
  assert_eq(narrow.height, wide.height)
}
