// 弹出层定位的几何部分：放在锚点的哪一侧、沿这一侧怎么对齐、放不下时翻到
// 对侧、最后收进窗口（带边距）。都是只依赖数值的纯函数，元素 `Positioner`
// （见 `anchored.mbt`）在预绘制阶段量出弹出层的尺寸后调用它们。
//
// 移植自 gpui-kit 的 `Positioner`，以及 GPUI 的 `anchored()` 的锚角、吸附窗口
// 和换锚角三种适配方式。

///|
/// 弹出层放在锚点的哪一侧。
#derive(Eq, Debug)
pub(all) enum Placement {
  Top
  Bottom
  Left
  Right
}

///|
/// 左右两侧是水平方向。
pub fn Placement::is_horizontal(self : Placement) -> Bool {
  match self {
    Left | Right => true
    Top | Bottom => false
  }
}

///|
/// 上下两侧是竖直方向。
pub fn Placement::is_vertical(self : Placement) -> Bool {
  !self.is_horizontal()
}

///|
/// 对侧。
pub fn Placement::opposite(self : Placement) -> Placement {
  match self {
    Top => Bottom
    Bottom => Top
    Left => Right
    Right => Left
  }
}

///|
/// 弹出层沿所在侧的对齐方式：上下两侧时看水平方向，左右两侧时看竖直方向。
#derive(Eq, Debug)
pub(all) enum PopupAlign {
  /// 与锚点的起始边对齐（水平方向在从右到左的布局里是右边）
  Start
  /// 与锚点居中
  Center
  /// 与锚点的结束边对齐
  End
}

///|
/// 弹出层上用来贴住定位点的位置：八个方向与 GPUI 的 `Anchor` 相同。
/// `TopLeft` 表示弹出层的左上角放在定位点上，即弹出层挂在定位点的下方。
#derive(Eq, Debug)
pub(all) enum Anchor {
  TopLeft
  TopCenter
  TopRight
  BottomLeft
  BottomCenter
  BottomRight
  LeftCenter
  RightCenter
}

///|
/// 布局方向。从右到左时，水平方向的 `PopupAlign::Start` / `End` 对调；
/// `Placement` 的四侧始终是物理方向。
#derive(Eq, Debug)
pub(all) enum LayoutDirection {
  Ltr
  Rtl
}

///|
pub fn LayoutDirection::is_rtl(self : LayoutDirection) -> Bool {
  self == Rtl
}

///|
/// 弹出层放不进窗口时怎么适配（GPUI 的 `AnchoredFitMode`；边距另用
/// `Positioner::margin` 设置，边距为 0 就是 `SnapToWindow`）。
#derive(Eq, Debug)
pub(all) enum FitMode {
  /// 平移弹出层，让它收进窗口（和边距）
  Snap
  /// 某个方向放不下时，先换到对侧的锚角（对侧放得下才换），再平移收进窗口
  SwitchAnchor
}

///|
/// 定位点所在的坐标轴，`Anchor::other_side_along` 用。
#derive(Eq, Debug)
pub(all) enum Axis {
  Horizontal
  Vertical
}

///|
/// 沿 `axis` 换到对侧的锚角：居中的方向保持不变。
pub fn Anchor::other_side_along(self : Anchor, axis : Axis) -> Anchor {
  match axis {
    Horizontal =>
      match self {
        TopLeft => TopRight
        TopRight => TopLeft
        BottomLeft => BottomRight
        BottomRight => BottomLeft
        LeftCenter => RightCenter
        RightCenter => LeftCenter
        TopCenter | BottomCenter => self
      }
    Vertical =>
      match self {
        TopLeft => BottomLeft
        BottomLeft => TopLeft
        TopRight => BottomRight
        BottomRight => TopRight
        TopCenter => BottomCenter
        BottomCenter => TopCenter
        LeftCenter | RightCenter => self
      }
  }
}

///|
/// 从右到左的布局里，水平方向的锚角左右对调（锚角按从左到右书写，比如
/// `TopLeft` 的弹出层挂在触发元素的起始边，从右到左时就挂在右边）。
pub fn logical_anchor(anchor : Anchor, direction : LayoutDirection) -> Anchor {
  if direction.is_rtl() {
    anchor.other_side_along(Horizontal)
  } else {
    anchor
  }
}

///|
/// 以 `(x, y)` 为定位点，把弹出层的 `anchor` 位置放在这个点上时，弹出层
/// （`width` x `height`）的位置。
pub fn bounds_from_anchor(
  anchor : Anchor,
  x : Float,
  y : Float,
  width : Float,
  height : Float,
) -> @scene.Bounds {
  let (left, top) = match anchor {
    TopLeft => (x, y)
    TopCenter => (x - width / 2.0, y)
    TopRight => (x - width, y)
    BottomLeft => (x, y - height)
    BottomCenter => (x - width / 2.0, y - height)
    BottomRight => (x - width, y - height)
    LeftCenter => (x, y - height / 2.0)
    RightCenter => (x - width, y - height / 2.0)
  }
  @scene.Bounds::new(left, top, width, height)
}

///|
/// 弹出层的 `anchor` 角贴在触发元素 `trigger` 的哪个点上：弹出层的上边贴
/// 触发元素的下边，下边贴触发元素的上边，左边、右边同理；`offset` 是沿向外的
/// 方向再拉开的间距。
pub fn anchor_position(
  anchor : Anchor,
  trigger : @scene.Bounds,
  offset : Float,
) -> Point {
  let center_x = trigger.x + trigger.width / 2.0
  let center_y = trigger.y + trigger.height / 2.0
  match anchor {
    TopLeft => { x: trigger.x, y: trigger.bottom() + offset, }
    TopCenter => { x: center_x, y: trigger.bottom() + offset, }
    TopRight => { x: trigger.right(), y: trigger.bottom() + offset, }
    BottomLeft => { x: trigger.x, y: trigger.y - offset, }
    BottomCenter => { x: center_x, y: trigger.y - offset, }
    BottomRight => { x: trigger.right(), y: trigger.y - offset, }
    LeftCenter => { x: trigger.right() + offset, y: center_y, }
    RightCenter => { x: trigger.x - offset, y: center_y, }
  }
}

///|
/// 弹出层允许占用的范围：窗口按边距收进去、再与边界求交后的矩形。
/// `right >= left`、`bottom >= top` 恒成立（窗口太小时退化成一条线，弹出层贴在
/// 左上边）。
priv struct Limits {
  left : Float
  top : Float
  right : Float
  bottom : Float
}

///|
/// `viewport` 按 `margin` 收进去；有 `boundary`（同一坐标系）时再与它求交，
/// 边界贴着窗口边的那一侧仍保留窗口的边距。
fn Limits::new(
  viewport : @scene.Bounds,
  margin : @scene.Edges,
  boundary : @scene.Bounds?,
) -> Limits {
  let mut left = viewport.x + margin.left
  let mut top = viewport.y + margin.top
  let mut right = viewport.right() - margin.right
  let mut bottom = viewport.bottom() - margin.bottom
  if boundary is Some(b) {
    left = left.max(b.x)
    top = top.max(b.y)
    right = right.min(b.right())
    bottom = bottom.min(b.bottom())
  }
  { left, top, right: right.max(left), bottom: bottom.max(top), }
}

///|
/// 把弹出层 `bounds` 平移进 `limits`：先让右、下边不越界，再让左、上边不越界
/// （放不下时左上优先）。
fn Limits::clamp(self : Limits, bounds : @scene.Bounds) -> @scene.Bounds {
  let mut x = bounds.x
  let mut y = bounds.y
  if x + bounds.width > self.right {
    x = self.right - bounds.width
  }
  if x < self.left {
    x = self.left
  }
  if y + bounds.height > self.bottom {
    y = self.bottom - bounds.height
  }
  if y < self.top {
    y = self.top
  }
  @scene.Bounds::new(x, y, bounds.width, bounds.height)
}

///|
/// 弹出层（`width` x `height`，与锚点相距 `offset`）放在 `preferred` 侧
/// 放不放得下：放得下就用它，否则对侧放得下用对侧，两侧都放不下就用空间
/// 更大的一侧。没有偏好时先试上方，再试下方。
fn resolve_placement(
  anchor : @scene.Bounds,
  width : Float,
  height : Float,
  offset : Float,
  limits : Limits,
  preferred : Placement?,
) -> Placement {
  let left = (anchor.x - limits.left).max(0.0)
  let right = (limits.right - anchor.right()).max(0.0)
  let above = (anchor.y - limits.top).max(0.0)
  let below = (limits.bottom - anchor.bottom()).max(0.0)
  let wide = width + offset
  let tall = height + offset
  match preferred {
    Some(Right) =>
      if wide <= right {
        Right
      } else if wide <= left {
        Left
      } else if right >= left {
        Right
      } else {
        Left
      }
    Some(Left) =>
      if wide <= left {
        Left
      } else if wide <= right {
        Right
      } else if left >= right {
        Left
      } else {
        Right
      }
    Some(Bottom) =>
      if tall <= below {
        Bottom
      } else if tall <= above {
        Top
      } else if below >= above {
        Bottom
      } else {
        Top
      }
    Some(Top) | None =>
      if tall <= above {
        Top
      } else if tall <= below {
        Bottom
      } else if below >= above {
        Bottom
      } else {
        Top
      }
  }
}

///|
/// 沿水平方向：`Start` 是左边，从右到左的布局里是右边。
fn PopupAlign::horizontal(
  self : PopupAlign,
  direction : LayoutDirection,
) -> PopupAlign {
  match (self, direction) {
    (Start, Rtl) => End
    (End, Rtl) => Start
    (align, _) => align
  }
}

///|
/// 弹出层放在 `anchor` 的 `placement` 侧、按 `align` 对齐、相距 `offset` 时的
/// 左上角。
fn side_origin(
  anchor : @scene.Bounds,
  width : Float,
  height : Float,
  placement : Placement,
  align : PopupAlign,
  offset : Float,
  direction : LayoutDirection,
) -> Point {
  let aligned_x = match align.horizontal(direction) {
    Start => anchor.x
    Center => anchor.x + anchor.width / 2.0 - width / 2.0
    End => anchor.right() - width
  }
  let aligned_y = match align {
    Start => anchor.y
    Center => anchor.y + anchor.height / 2.0 - height / 2.0
    End => anchor.bottom() - height
  }
  match placement {
    Top => { x: aligned_x, y: anchor.y - height - offset, }
    Bottom => { x: aligned_x, y: anchor.bottom() + offset, }
    Left => { x: anchor.x - width - offset, y: aligned_y, }
    Right => { x: anchor.right() + offset, y: aligned_y, }
  }
}

///|
/// 弹出层的最终位置，以及它放在了哪一侧。
pub(all) struct ResolvedPosition {
  /// 最终位置（`Positioner` 所在坐标系，逻辑像素）
  bounds : @scene.Bounds
  /// 放在锚点的哪一侧；角落定位没有“侧”的概念，为 `None`，要用侧时调用
  /// `ResolvedPosition::side`
  placement : Placement?
  /// 角落定位用的锚角（`FitMode::SwitchAnchor` 可能换到了对侧）；侧边定位为 `None`
  anchor_corner : Anchor?
  /// 定位时用的锚点矩形；指定了定位点（而不是锚点矩形）时是落在这个点上、大小为 0 的矩形
  anchor : @scene.Bounds
}

///|
/// 弹出层相对锚点的实际一侧：侧边定位直接是 `placement`；角落定位由锚角推出
/// （`TopLeft` 这类在上方的锚角，弹出层挂在锚点下方，所以是 `Bottom`）。
/// 组件用它决定滑入方向和箭头朝向。
pub fn ResolvedPosition::side(self : ResolvedPosition) -> Placement {
  match self.placement {
    Some(placement) => placement
    None =>
      match self.anchor_corner {
        Some(TopLeft | TopCenter | TopRight) => Bottom
        Some(BottomLeft | BottomCenter | BottomRight) => Top
        Some(LeftCenter) => Right
        Some(RightCenter) => Left
        None => Bottom
      }
  }
}

///|
/// 一个朝向锚点的箭头：底边贴着弹出层的一条边，尖端伸向锚点。
#derive(Eq, Debug)
pub(all) struct Arrow {
  /// 箭头长在弹出层的哪一条边上（弹出层在锚点下方时是 `Top`，即上边）
  edge : Placement
  /// 箭头底边中心沿这条边的位置：离这条边起点（上下边是左端，左右边是上端）的距离
  offset : Float
  /// 底边的一端、尖端、底边的另一端（窗口坐标）
  points : (Point, Point, Point)
}

///|
/// 箭头瞄准的点：侧边定位瞄准锚点中心；角落定位按锚角瞄准触发元素上对应的
/// 点（与弹出层贴着的点一致）。
fn ResolvedPosition::arrow_target(self : ResolvedPosition) -> Point {
  let a = self.anchor
  match self.anchor_corner {
    Some(corner) => {
      let p = anchor_position(corner, a, 0.0)
      p
    }
    None => { x: a.x + a.width / 2.0, y: a.y + a.height / 2.0, }
  }
}

///|
/// 指向锚点的箭头：`depth` 是箭头伸出的长度，`radius` 是弹出层的圆角半径——
/// 箭头底边中心沿边尽量对准锚点，但离两端至少 `radius + depth / 2`（弹出层
/// 太小时取一半），避开圆角。
pub fn ResolvedPosition::arrow(
  self : ResolvedPosition,
  depth : Float,
  radius~ : Float = 0.0,
) -> Arrow {
  let surface = self.bounds
  let side = self.side()
  let target = self.arrow_target()
  let horizontal = side.is_horizontal()
  let (start, end, aim) = if horizontal {
    (surface.y, surface.bottom(), target.y)
  } else {
    (surface.x, surface.right(), target.x)
  }
  let half = depth.min((end - start) * 0.5)
  let inset = (radius + half).min((end - start) * 0.5)
  let center = aim.max(start + inset).min(end - inset)
  let (edge, points) = match side {
    Bottom =>
      (
        Placement::Top,
        (
          { x: center - half, y: surface.y, },
          { x: center, y: surface.y - depth, },
          { x: center + half, y: surface.y, },
        ),
      )
    Top =>
      (
        Placement::Bottom,
        (
          { x: center - half, y: surface.bottom(), },
          { x: center, y: surface.bottom() + depth, },
          { x: center + half, y: surface.bottom(), },
        ),
      )
    Right =>
      (
        Placement::Left,
        (
          { x: surface.x, y: center - half, },
          { x: surface.x - depth, y: center, },
          { x: surface.x, y: center + half, },
        ),
      )
    Left =>
      (
        Placement::Right,
        (
          { x: surface.right(), y: center - half, },
          { x: surface.right() + depth, y: center, },
          { x: surface.right(), y: center + half, },
        ),
      )
  }
  { edge, offset: center - start, points, }
}

///|
/// 箭头底边与弹出层边缘的接缝：描边的弹出层在这里要补一块和背景同色的矩形，
/// 盖住底边两侧的描边和抗锯齿。向内缩 `stroke`，小弹出层上也不超出三角形的斜边。
pub fn Arrow::join_bounds(self : Arrow, stroke : Float) -> @scene.Bounds {
  let (a, _, b) = self.points
  if self.edge.is_horizontal() {
    let inset = stroke.min((b.y - a.y) * 0.5)
    @scene.Bounds::new(
      a.x - stroke,
      a.y + inset,
      b.x + stroke - (a.x - stroke),
      b.y - inset - (a.y + inset),
    )
  } else {
    let inset = stroke.min((b.x - a.x) * 0.5)
    @scene.Bounds::new(
      a.x + inset,
      a.y - stroke,
      b.x - inset - (a.x + inset),
      b.y + stroke - (a.y - stroke),
    )
  }
}

///|
/// 定位的方式。
priv enum Strategy {
  /// 弹出层的 `anchor` 角贴在定位点上，放不下时按 `FitMode` 适配，不翻到对侧
  Corner(Anchor, CornerAt)
  /// 放在锚点矩形的一侧（`None` 是默认的上方），放不下时翻到对侧
  Side(Placement?, PopupAlign)
}

///|
/// 角落定位的定位点从哪来。
priv enum CornerAt {
  /// 固定的点
  Pinned(Point)
  /// 每帧在预绘制时取：触发元素移动时弹出层跟着走
  Tracking(() -> Point)
  /// 由锚点矩形和锚角推出，见 `anchor_position`
  OfAnchor
}

///|
/// 角落定位的定位点：`OfAnchor` 时是 `anchor` 的、`corner` 角对应的点。
fn CornerAt::point(
  self : CornerAt,
  corner : Anchor,
  anchor : @scene.Bounds,
  offset : Float,
) -> Point {
  match self {
    Pinned(p) => p
    Tracking(f) => f()
    OfAnchor => anchor_position(corner, anchor, offset)
  }
}

///|
/// 角落定位：在 `limits` 里放下 `width` x `height` 的弹出层。
fn resolve_corner(
  corner : Anchor,
  at : CornerAt,
  anchor : @scene.Bounds,
  width : Float,
  height : Float,
  offset : Float,
  limits : Limits,
  fit : FitMode,
) -> ResolvedPosition {
  let place = (c : Anchor) => {
    let p = at.point(c, anchor, offset)
    bounds_from_anchor(c, p.x, p.y, width, height)
  }
  let overflows_x = (b : @scene.Bounds) => {
    b.x < limits.left || b.right() > limits.right
  }
  let overflows_y = (b : @scene.Bounds) => {
    b.y < limits.top || b.bottom() > limits.bottom
  }
  let mut used = corner
  let mut desired = place(corner)
  if fit is SwitchAnchor {
    if overflows_x(desired) {
      let switched = place(used.other_side_along(Horizontal))
      if !overflows_x(switched) {
        used = used.other_side_along(Horizontal)
        desired = switched
      }
    }
    if overflows_y(desired) {
      let switched = place(used.other_side_along(Vertical))
      if !overflows_y(switched) {
        used = used.other_side_along(Vertical)
        desired = switched
      }
    }
  }
  let origin = at.point(used, anchor, offset)
  {
    bounds: limits.clamp(desired),
    placement: None,
    anchor_corner: Some(used),
    anchor: match at {
      OfAnchor => anchor
      _ => @scene.Bounds::new(origin.x, origin.y, 0.0, 0.0)
    },
  }
}

///|
/// 侧边定位：选侧、对齐、再收进 `limits`。
fn resolve_side(
  anchor : @scene.Bounds,
  placement : Placement?,
  align : PopupAlign,
  width : Float,
  height : Float,
  offset : Float,
  limits : Limits,
  direction : LayoutDirection,
) -> ResolvedPosition {
  let placement = resolve_placement(
    anchor, width, height, offset, limits, placement,
  )
  let origin = side_origin(
    anchor, width, height, placement, align, offset, direction,
  )
  {
    bounds: limits.clamp(@scene.Bounds::new(origin.x, origin.y, width, height)),
    placement: Some(placement),
    anchor_corner: None,
    anchor,
  }
}
