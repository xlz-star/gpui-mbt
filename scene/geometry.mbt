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

///|
/// 内容遮罩：只有落在这个圆角矩形内的像素会被绘制，边缘做半像素抗锯齿。
#derive(Eq, Debug)
pub(all) struct ContentMask {
  bounds : Bounds
  corner_radii : Corners
}

///|
pub fn ContentMask::new(
  bounds : Bounds,
  corner_radii~ : Corners = Corners::all(0.0),
) -> ContentMask {
  { bounds, corner_radii, }
}

///|
/// 不做裁剪时使用的内容遮罩。
pub let unmasked : ContentMask = {
  bounds: unbounded,
  corner_radii: Corners::all(0.0),
}

///|
/// 两个遮罩的交集。矩形部分精确求交；圆角只沿用与交集的角重合的那个遮罩的
/// 角（两个都重合时取较大的半径）。外层圆角卡片里放一个更小的矩形遮罩时，
/// 没碰到卡片角的部分就是直角，这在常见布局里是精确的。
pub fn ContentMask::intersect(
  self : ContentMask,
  other : ContentMask,
) -> ContentMask {
  let bounds = self.bounds.intersect(other.bounds)
  let a = self.bounds
  let b = other.bounds
  let ar = self.corner_radii
  let br = other.corner_radii
  let near = (u : Float, v : Float) => (u - v).abs() < 0.01
  let corner = (a_hit : Bool, a_radius : Float, b_hit : Bool, b_radius : Float) => {
    let from_a : Float = if a_hit { a_radius } else { 0.0 }
    let from_b : Float = if b_hit { b_radius } else { 0.0 }
    from_a.max(from_b)
  }
  let left = bounds.x
  let top = bounds.y
  let right = bounds.right()
  let bottom = bounds.bottom()
  {
    bounds,
    corner_radii: {
      top_left: corner(
        near(a.x, left) && near(a.y, top),
        ar.top_left,
        near(b.x, left) && near(b.y, top),
        br.top_left,
      ),
      top_right: corner(
        near(a.right(), right) && near(a.y, top),
        ar.top_right,
        near(b.right(), right) && near(b.y, top),
        br.top_right,
      ),
      bottom_right: corner(
        near(a.right(), right) && near(a.bottom(), bottom),
        ar.bottom_right,
        near(b.right(), right) && near(b.bottom(), bottom),
        br.bottom_right,
      ),
      bottom_left: corner(
        near(a.x, left) && near(a.bottom(), bottom),
        ar.bottom_left,
        near(b.x, left) && near(b.bottom(), bottom),
        br.bottom_left,
      ),
    },
  }
}

///|
/// 坐标和半径都乘以 `factor`（逻辑像素换成设备像素）。
pub fn ContentMask::scale(self : ContentMask, factor : Float) -> ContentMask {
  let b = self.bounds
  let c = self.corner_radii
  {
    bounds: {
      x: b.x * factor,
      y: b.y * factor,
      width: b.width * factor,
      height: b.height * factor,
    },
    corner_radii: {
      top_left: c.top_left * factor,
      top_right: c.top_right * factor,
      bottom_right: c.bottom_right * factor,
      bottom_left: c.bottom_left * factor,
    },
  }
}
