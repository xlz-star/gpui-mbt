// 弹出层定位的几何计算：移植自 gpui-kit 的 `positioner.rs` 的测试，再加上
// GPUI `anchored()` 的换锚角、箭头位置。窗口 500 x 400，边距 4。

///|
fn pos_viewport() -> @scene.Bounds {
  @scene.Bounds::new(0.0, 0.0, 500.0, 400.0)
}

///|
fn pos_limits(viewport : @scene.Bounds, margin : Float) -> Limits {
  Limits::new(viewport, @scene.Edges::all(margin), None)
}

///|
fn pos_bounds(x : Float, y : Float, w : Float, h : Float) -> @scene.Bounds {
  @scene.Bounds::new(x, y, w, h)
}

///|
fn pos_side(
  anchor : @scene.Bounds,
  placement : Placement?,
  align : PopupAlign,
  width : Float,
  height : Float,
  offset~ : Float = 0.0,
  viewport~ : @scene.Bounds = pos_viewport(),
  direction~ : LayoutDirection = Ltr,
) -> ResolvedPosition {
  resolve_side(
    anchor,
    placement,
    align,
    width,
    height,
    offset,
    pos_limits(viewport, 4.0),
    direction,
  )
}

///|
fn pos_corner(
  corner : Anchor,
  at : CornerAt,
  anchor : @scene.Bounds,
  width : Float,
  height : Float,
  limits : Limits,
  fit~ : FitMode = Snap,
  offset~ : Float = 0.0,
) -> ResolvedPosition {
  resolve_corner(corner, at, anchor, width, height, offset, limits, fit)
}

///|
test "优先放在要求的一侧" {
  let position = pos_side(
    pos_bounds(200.0, 200.0, 40.0, 20.0),
    Some(Top),
    Center,
    80.0,
    30.0,
  )
  assert_eq(position.placement, Some(Placement::Top))
  assert_eq(position.bounds.bottom(), 200.0)
}

///|
test "要求的一侧放不下就翻到对侧" {
  let position = pos_side(
    pos_bounds(200.0, 10.0, 40.0, 20.0),
    Some(Top),
    Center,
    80.0,
    60.0,
  )
  assert_eq(position.placement, Some(Placement::Bottom))
  assert_eq(position.bounds.y, 30.0)
}

///|
test "右侧放不下翻到左侧，反过来也一样" {
  // 右边够宽：留在右侧；右边只剩 496 - 430 = 66 < 200 时翻到左侧
  let right = pos_side(
    pos_bounds(100.0, 100.0, 30.0, 20.0),
    Some(Right),
    Center,
    200.0,
    30.0,
  )
  assert_eq(right.placement, Some(Placement::Right))
  let flipped = pos_side(
    pos_bounds(400.0, 100.0, 30.0, 20.0),
    Some(Right),
    Center,
    200.0,
    30.0,
  )
  assert_eq(flipped.placement, Some(Placement::Left))
  assert_eq(flipped.bounds.right(), 400.0)
  let back = pos_side(
    pos_bounds(20.0, 100.0, 30.0, 20.0),
    Some(Left),
    Center,
    200.0,
    30.0,
  )
  assert_eq(back.placement, Some(Placement::Right))
  assert_eq(back.bounds.x, 50.0)
}

///|
test "向下放不下翻到上方" {
  let position = pos_side(
    pos_bounds(200.0, 360.0, 40.0, 20.0),
    Some(Bottom),
    Center,
    80.0,
    60.0,
  )
  assert_eq(position.placement, Some(Placement::Top))
  assert_eq(position.bounds.bottom(), 360.0)
}

///|
test "翻到对侧后仍收进窗口：保留这一侧，只沿边平移" {
  let position = pos_side(
    pos_bounds(480.0, 200.0, 40.0, 20.0),
    Some(Bottom),
    Center,
    120.0,
    30.0,
  )
  assert_eq(position.placement, Some(Placement::Bottom))
  assert_eq(position.bounds.right(), 500.0 - 4.0)
}

///|
test "对齐：起始边、居中、结束边" {
  let anchor = pos_bounds(200.0, 200.0, 100.0, 20.0)
  let at = (align : PopupAlign) => {
    pos_side(anchor, Some(Bottom), align, 40.0, 30.0).bounds.x
  }
  assert_eq(at(Start), 200.0)
  assert_eq(at(Center), 230.0)
  assert_eq(at(End), 260.0)
  // 左右两侧时对齐的是竖直方向
  let vertical = (align : PopupAlign) => {
    pos_side(anchor, Some(Right), align, 40.0, 30.0).bounds.y
  }
  assert_eq(vertical(Start), 200.0)
  assert_eq(vertical(Center), 195.0)
  assert_eq(vertical(End), 190.0)
}

///|
test "从右到左：水平方向的起始边是锚点的右边，居中不变" {
  let anchor = pos_bounds(200.0, 200.0, 100.0, 20.0)
  let rtl = (align : PopupAlign) => {
    pos_side(anchor, Some(Bottom), align, 40.0, 30.0, direction=Rtl)
  }
  assert_eq(rtl(Start).bounds.right(), 300.0)
  assert_eq(rtl(Center).bounds.x, 230.0)
  assert_eq(rtl(End).bounds.x, 200.0)
  // 竖直方向的对齐不受布局方向影响
  let side = pos_side(anchor, Some(Right), Start, 40.0, 30.0, direction=Rtl)
  assert_eq(side.bounds.y, 200.0)
}

///|
test "间距：弹出层和锚点之间留出空隙" {
  let position = pos_side(
    pos_bounds(200.0, 200.0, 40.0, 20.0),
    Some(Bottom),
    Center,
    40.0,
    30.0,
    offset=8.0,
  )
  assert_eq(position.bounds.y, 228.0)
  let above = pos_side(
    pos_bounds(200.0, 200.0, 40.0, 20.0),
    Some(Top),
    Center,
    40.0,
    30.0,
    offset=8.0,
  )
  assert_eq(above.bounds.bottom(), 192.0)
}

///|
test "间距算在放得下的判断里：放下弹出层却留不出空隙时翻到对侧" {
  // 锚点下方只剩 396 - 370 = 26：弹出层 24 高放得下，加上间距 8 放不下
  let position = pos_side(
    pos_bounds(200.0, 350.0, 40.0, 20.0),
    Some(Bottom),
    Center,
    40.0,
    24.0,
    offset=8.0,
  )
  assert_eq(position.placement, Some(Placement::Top))
  assert_eq(position.bounds.bottom(), 342.0)
}

///|
test "角落定位：锚角落在定位点上，不报告侧" {
  let position = pos_corner(
    TopLeft,
    Pinned({ x: 100.0, y: 100.0, }),
    pos_bounds(0.0, 0.0, 0.0, 0.0),
    40.0,
    30.0,
    pos_limits(pos_viewport(), 4.0),
  )
  assert_eq(position.placement, None)
  assert_eq(position.anchor_corner, Some(Anchor::TopLeft))
  assert_eq(position.bounds, pos_bounds(100.0, 100.0, 40.0, 30.0))
  // 没有侧时，由锚角推出：TopLeft 的弹出层挂在下方
  assert_eq(position.side(), Placement::Bottom)
}

///|
test "角落定位：收进窗口但不翻到对侧" {
  let position = pos_corner(
    TopLeft,
    Pinned({ x: 480.0, y: 390.0, }),
    pos_bounds(0.0, 0.0, 0.0, 0.0),
    40.0,
    30.0,
    pos_limits(pos_viewport(), 4.0),
  )
  assert_eq(position.placement, None)
  assert_eq(position.bounds.right(), 496.0)
  assert_eq(position.bounds.bottom(), 396.0)
}

///|
test "八个锚角：弹出层的哪个位置落在定位点上" {
  let at = (anchor : Anchor) => {
    bounds_from_anchor(anchor, 100.0, 100.0, 40.0, 20.0)
  }
  assert_eq(at(TopLeft), pos_bounds(100.0, 100.0, 40.0, 20.0))
  assert_eq(at(TopCenter), pos_bounds(80.0, 100.0, 40.0, 20.0))
  assert_eq(at(TopRight), pos_bounds(60.0, 100.0, 40.0, 20.0))
  assert_eq(at(BottomLeft), pos_bounds(100.0, 80.0, 40.0, 20.0))
  assert_eq(at(BottomCenter), pos_bounds(80.0, 80.0, 40.0, 20.0))
  assert_eq(at(BottomRight), pos_bounds(60.0, 80.0, 40.0, 20.0))
  assert_eq(at(LeftCenter), pos_bounds(100.0, 90.0, 40.0, 20.0))
  assert_eq(at(RightCenter), pos_bounds(60.0, 90.0, 40.0, 20.0))
}

///|
test "锚角贴在触发元素的对边上，间距沿向外的方向" {
  let trigger = pos_bounds(100.0, 100.0, 50.0, 20.0)
  let at = (anchor : Anchor) => anchor_position(anchor, trigger, 4.0)
  assert_eq(at(TopLeft), { x: 100.0, y: 124.0, })
  assert_eq(at(TopCenter), { x: 125.0, y: 124.0, })
  assert_eq(at(TopRight), { x: 150.0, y: 124.0, })
  assert_eq(at(BottomLeft), { x: 100.0, y: 96.0, })
  assert_eq(at(BottomCenter), { x: 125.0, y: 96.0, })
  assert_eq(at(BottomRight), { x: 150.0, y: 96.0, })
  assert_eq(at(LeftCenter), { x: 154.0, y: 110.0, })
  assert_eq(at(RightCenter), { x: 96.0, y: 110.0, })
}

///|
test "换到对侧的锚角：居中的方向保持不变；从右到左镜像水平方向" {
  assert_eq(TopLeft.other_side_along(Horizontal), Anchor::TopRight)
  assert_eq(TopLeft.other_side_along(Vertical), Anchor::BottomLeft)
  assert_eq(TopCenter.other_side_along(Horizontal), Anchor::TopCenter)
  assert_eq(TopCenter.other_side_along(Vertical), Anchor::BottomCenter)
  assert_eq(LeftCenter.other_side_along(Horizontal), Anchor::RightCenter)
  assert_eq(LeftCenter.other_side_along(Vertical), Anchor::LeftCenter)
  assert_eq(logical_anchor(TopLeft, Rtl), Anchor::TopRight)
  assert_eq(logical_anchor(BottomRight, Rtl), Anchor::BottomLeft)
  assert_eq(logical_anchor(LeftCenter, Rtl), Anchor::RightCenter)
  assert_eq(logical_anchor(TopCenter, Rtl), Anchor::TopCenter)
  assert_eq(logical_anchor(TopLeft, Ltr), Anchor::TopLeft)
}

///|
test "换锚角：放不下的方向换到对侧，对侧也放不下就不换，最后平移收进窗口" {
  let viewport = pos_bounds(0.0, 0.0, 400.0, 300.0)
  let limits = pos_limits(viewport, 0.0)
  let none = pos_bounds(0.0, 0.0, 0.0, 0.0)
  let at = (x : Float, y : Float, fit : FitMode) => {
    pos_corner(TopLeft, Pinned({ x, y, }), none, 60.0, 40.0, limits, fit~)
  }
  // 只平移：右、下都越界，贴着窗口边
  let snapped = at(380.0, 280.0, Snap)
  assert_eq(snapped.bounds, pos_bounds(340.0, 260.0, 60.0, 40.0))
  assert_eq(snapped.anchor_corner, Some(Anchor::TopLeft))
  // 换锚角：先水平、再竖直，换到右下角
  let switched = at(380.0, 280.0, SwitchAnchor)
  assert_eq(switched.anchor_corner, Some(Anchor::BottomRight))
  assert_eq(switched.bounds, pos_bounds(320.0, 240.0, 60.0, 40.0))
  // 对侧也放不下：保持原来的锚角再平移
  let narrow = pos_corner(
    TopLeft,
    Pinned({ x: 50.0, y: 10.0, }),
    none,
    60.0,
    40.0,
    pos_limits(pos_bounds(0.0, 0.0, 100.0, 300.0), 0.0),
    fit=SwitchAnchor,
  )
  assert_eq(narrow.anchor_corner, Some(Anchor::TopLeft))
  assert_eq(narrow.bounds.x, 40.0)
}

///|
test "换锚角：锚点矩形给定时，对侧的定位点按对侧的锚角重新算" {
  // 触发元素在窗口底部：TopLeft 挂在下方放不下，换成 BottomLeft 挂在上方
  let limits = pos_limits(pos_bounds(0.0, 0.0, 400.0, 300.0), 0.0)
  let trigger = pos_bounds(100.0, 270.0, 50.0, 20.0)
  let position = pos_corner(
    TopLeft,
    OfAnchor,
    trigger,
    60.0,
    40.0,
    limits,
    fit=SwitchAnchor,
    offset=4.0,
  )
  assert_eq(position.anchor_corner, Some(Anchor::BottomLeft))
  assert_eq(position.bounds, pos_bounds(100.0, 226.0, 60.0, 40.0))
  assert_eq(position.side(), Placement::Top)
}

///|
test "边界：弹出层收进边界而不只是窗口，翻侧也按边界的边" {
  let boundary = pos_bounds(100.0, 0.0, 300.0, 400.0)
  let limits = Limits::new(
    pos_viewport(),
    @scene.Edges::all(4.0),
    Some(boundary),
  )
  assert_eq(limits.left, 100.0)
  assert_eq(limits.right, 400.0)
  assert_eq(limits.top, 4.0)
  assert_eq(limits.bottom, 396.0)
  let none = pos_bounds(0.0, 0.0, 0.0, 0.0)
  // 只按窗口：右上角在 250，向左伸出 200，左边是 50
  let window_only = pos_corner(
    TopRight,
    Pinned({ x: 250.0, y: 100.0, }),
    none,
    200.0,
    30.0,
    pos_limits(pos_viewport(), 4.0),
  )
  assert_eq(window_only.bounds.x, 50.0)
  let bounded = pos_corner(
    TopRight,
    Pinned({ x: 250.0, y: 100.0, }),
    none,
    200.0,
    30.0,
    limits,
  )
  assert_eq(bounded.bounds.x, 100.0)
  // 侧边：右边只剩 10，左边够，翻到左边且不超出边界
  let side = resolve_side(
    pos_bounds(360.0, 200.0, 30.0, 20.0),
    Some(Right),
    Center,
    80.0,
    30.0,
    0.0,
    limits,
    Ltr,
  )
  assert_eq(side.placement, Some(Placement::Left))
  assert_true(side.bounds.right() <= 400.0)
}

///|
test "边界伸出窗口时仍保留窗口的边距" {
  let limits = Limits::new(
    pos_viewport(),
    @scene.Edges::all(4.0),
    Some(pos_bounds(-50.0, -50.0, 600.0, 500.0)),
  )
  assert_eq(limits.left, 4.0)
  assert_eq(limits.top, 4.0)
  assert_eq(limits.right, 496.0)
  assert_eq(limits.bottom, 396.0)
}

///|
test "窗口比边距还小：范围退化成一条线，弹出层贴左上" {
  let limits = Limits::new(
    pos_bounds(0.0, 0.0, 6.0, 6.0),
    @scene.Edges::all(4.0),
    None,
  )
  assert_eq(limits.right, limits.left)
  assert_eq(limits.bottom, limits.top)
  let position = pos_corner(
    TopLeft,
    Pinned({ x: 1.0, y: 1.0, }),
    pos_bounds(0.0, 0.0, 0.0, 0.0),
    20.0,
    20.0,
    limits,
  )
  assert_eq(position.bounds.x, 4.0)
  assert_eq(position.bounds.y, 4.0)
}

///|
test "上方放得下就放上方（默认）" {
  let position = pos_side(
    pos_bounds(100.0, 80.0, 80.0, 24.0),
    None,
    Center,
    120.0,
    30.0,
    viewport=pos_bounds(0.0, 0.0, 300.0, 200.0),
  )
  assert_eq(position.placement, Some(Placement::Top))
  assert_eq(position.bounds.x, 80.0)
  assert_eq(position.bounds.y, 50.0)
}

///|
test "两个方向各自翻侧并收进窗口" {
  // 触发元素贴着窗口上沿：翻到下方
  let top = pos_side(
    pos_bounds(24.0, 4.0, 120.0, 32.0),
    None,
    Center,
    240.0,
    32.0,
    viewport=pos_bounds(0.0, 0.0, 520.0, 260.0),
  )
  assert_eq(top.placement, Some(Placement::Bottom))
  // 偏好右侧但右边放不下：翻到左边
  let right = pos_side(
    pos_bounds(260.0, 60.0, 32.0, 32.0),
    Some(Right),
    Center,
    120.0,
    30.0,
    viewport=pos_bounds(0.0, 0.0, 300.0, 200.0),
  )
  assert_eq(right.placement, Some(Placement::Left))
  // 触发元素贴着左边：上方居中会伸出窗口，收回到边距上
  let left_edge = pos_side(
    pos_bounds(4.0, 80.0, 24.0, 24.0),
    None,
    Center,
    120.0,
    30.0,
    viewport=pos_bounds(0.0, 0.0, 300.0, 200.0),
  )
  assert_eq(left_edge.bounds.x, 4.0)
}

///|
test "放在右侧：紧贴触发元素右边，竖直方向居中，超出上下沿时收回" {
  let anchor = pos_bounds(20.0, 60.0, 32.0, 32.0)
  let position = pos_side(
    anchor,
    Some(Right),
    Center,
    120.0,
    30.0,
    viewport=pos_bounds(0.0, 0.0, 300.0, 200.0),
  )
  assert_eq(position.placement, Some(Placement::Right))
  assert_eq(position.bounds.x, anchor.right())
  assert_eq(position.bounds.y + 15.0, 76.0)
  let clamped = pos_side(
    pos_bounds(20.0, 2.0, 32.0, 20.0),
    Some(Right),
    Center,
    120.0,
    40.0,
    viewport=pos_bounds(0.0, 0.0, 300.0, 200.0),
  )
  assert_eq(clamped.placement, Some(Placement::Right))
  assert_eq(clamped.bounds.y, 4.0)
  assert_eq(clamped.bounds.x, 52.0)
}

///|
test "上下都放不下时选空间大的一侧，并贴着边距" {
  let position = pos_side(
    pos_bounds(120.0, 20.0, 40.0, 20.0),
    None,
    Center,
    160.0,
    120.0,
    viewport=pos_bounds(0.0, 0.0, 300.0, 100.0),
  )
  assert_eq(position.placement, Some(Placement::Bottom))
  assert_eq(position.bounds.y, 4.0)
  assert_eq(position.bounds.x, 60.0)
}

///|
test "箭头：瞄准锚点中心，尖端伸向锚点，底边贴着弹出层的边" {
  // 弹出层在锚点下方，箭头长在它的上边
  let position = pos_side(
    pos_bounds(150.0, 150.0, 40.0, 20.0),
    Some(Bottom),
    Start,
    80.0,
    30.0,
  )
  assert_eq(position.bounds, pos_bounds(150.0, 170.0, 80.0, 30.0))
  let arrow = position.arrow(6.0, radius=4.0)
  assert_eq(arrow.edge, Placement::Top)
  // 锚点中心 x = 170，离左端 20，在 [10, 70] 之内
  assert_eq(arrow.offset, 20.0)
  assert_eq(
    arrow.points,
    ({ x: 164.0, y: 170.0, }, { x: 170.0, y: 164.0, }, { x: 176.0, y: 170.0, }),
  )
}

///|
test "箭头：靠近弹出层的角时避开圆角，弹出层很小时取一半" {
  // 锚点中心落在弹出层左端之外：箭头底边中心退到离端点 radius + half 处
  let position = pos_side(
    pos_bounds(0.0, 150.0, 20.0, 20.0),
    Some(Bottom),
    Start,
    80.0,
    30.0,
  )
  let near = position.arrow(6.0, radius=4.0)
  assert_eq(near.offset, 10.0)
  // 太小的弹出层：避让距离不超过一半
  let tiny = pos_side(
    pos_bounds(100.0, 150.0, 40.0, 20.0),
    Some(Bottom),
    Start,
    12.0,
    30.0,
  )
  let small = tiny.arrow(6.0, radius=4.0)
  assert_eq(small.offset, 6.0)
}

///|
test "箭头：四个侧各自长在对边上，尖端朝向锚点" {
  let anchor = pos_bounds(200.0, 150.0, 40.0, 20.0)
  let check = (placement : Placement) => {
    let position = pos_side(anchor, Some(placement), Center, 80.0, 40.0)
    (position, position.arrow(6.0))
  }
  let (below, arrow) = check(Bottom)
  assert_eq(arrow.edge, Placement::Top)
  assert_eq(arrow.points.1, { x: 220.0, y: below.bounds.y - 6.0, })
  let (above, arrow) = check(Top)
  assert_eq(arrow.edge, Placement::Bottom)
  assert_eq(arrow.points.1, { x: 220.0, y: above.bounds.bottom() + 6.0, })
  let (right, arrow) = check(Right)
  assert_eq(arrow.edge, Placement::Left)
  assert_eq(arrow.points.1, { x: right.bounds.x - 6.0, y: 160.0, })
  let (left, arrow) = check(Left)
  assert_eq(arrow.edge, Placement::Right)
  assert_eq(arrow.points.1, { x: left.bounds.right() + 6.0, y: 160.0, })
}

///|
test "箭头：角落定位按锚角瞄准触发元素上对应的点" {
  let limits = pos_limits(pos_viewport(), 4.0)
  let trigger = pos_bounds(200.0, 100.0, 100.0, 20.0)
  // TopRight：弹出层的右上角贴触发元素的右下角，箭头瞄准那里（被收进弹出层）
  let position = pos_corner(TopRight, OfAnchor, trigger, 60.0, 30.0, limits)
  assert_eq(position.bounds.right(), 300.0)
  let arrow = position.arrow(6.0, radius=4.0)
  assert_eq(arrow.edge, Placement::Top)
  // 目标 x = 300，弹出层 [240, 300]：退到 right - (radius + half)
  assert_eq(arrow.offset, 50.0)
}

///|
test "箭头接缝：向内缩描边宽度，小弹出层上也不超出斜边" {
  let position = pos_side(
    pos_bounds(150.0, 150.0, 40.0, 20.0),
    Some(Bottom),
    Start,
    80.0,
    30.0,
  )
  let arrow = position.arrow(6.0, radius=4.0)
  assert_eq(arrow.join_bounds(1.0), pos_bounds(165.0, 169.0, 10.0, 2.0))
  let wide = position.arrow(6.0)
  assert_eq(wide.join_bounds(10.0).width, 0.0)
}
