///|
/// 轴对齐矩形，单位是设备像素（已乘缩放系数），原点在左上角。
#derive(Eq, Debug)
pub(all) struct Bounds {
  x : Float
  y : Float
  width : Float
  height : Float
}

///|
/// 不做裁剪时使用的内容遮罩，足以覆盖任何窗口。
pub let unbounded : Bounds = {
  x: -1.0e9,
  y: -1.0e9,
  width: 2.0e9,
  height: 2.0e9,
}

///|
pub fn Bounds::new(
  x : Float,
  y : Float,
  width : Float,
  height : Float,
) -> Bounds {
  { x, y, width, height, }
}

///|
pub fn Bounds::right(self : Bounds) -> Float {
  self.x + self.width
}

///|
pub fn Bounds::bottom(self : Bounds) -> Float {
  self.y + self.height
}

///|
/// 宽或高不大于 0 时视为空。
pub fn Bounds::is_empty(self : Bounds) -> Bool {
  self.width <= 0.0 || self.height <= 0.0
}

///|
/// 点是否在矩形内（含左上边，不含右下边）。
pub fn Bounds::contains(self : Bounds, x : Float, y : Float) -> Bool {
  x >= self.x && x < self.right() && y >= self.y && y < self.bottom()
}

///|
/// 两个矩形的交集；不相交时宽或高为 0。
pub fn Bounds::intersect(self : Bounds, other : Bounds) -> Bounds {
  let x = self.x.max(other.x)
  let y = self.y.max(other.y)
  let right = self.right().min(other.right())
  let bottom = self.bottom().min(other.bottom())
  { x, y, width: (right - x).max(0.0), height: (bottom - y).max(0.0), }
}

///|
/// 四边各向外扩 `amount`。
pub fn Bounds::dilate(self : Bounds, amount : Float) -> Bounds {
  {
    x: self.x - amount,
    y: self.y - amount,
    width: self.width + amount * 2.0,
    height: self.height + amount * 2.0,
  }
}

///|
/// 四个角的圆角半径。
#derive(Eq, Debug)
pub(all) struct Corners {
  top_left : Float
  top_right : Float
  bottom_right : Float
  bottom_left : Float
}

///|
pub fn Corners::all(radius : Float) -> Corners {
  {
    top_left: radius,
    top_right: radius,
    bottom_right: radius,
    bottom_left: radius,
  }
}

///|
/// 四条边的宽度（边框等）。
#derive(Eq, Debug)
pub(all) struct Edges {
  top : Float
  right : Float
  bottom : Float
  left : Float
}

///|
pub fn Edges::all(width : Float) -> Edges {
  { top: width, right: width, bottom: width, left: width, }
}
