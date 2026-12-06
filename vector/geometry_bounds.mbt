// 路径几何的精确包围盒：渐变填充的路径相对它计算渐变，和 GPUI 里路径的
// 包围盒一致（GPUI 把路径拆成单调曲线，包围盒由曲线的极值点决定，描边则是
// 描边轮廓的包围盒）。

///|
/// 累加路径点的包围盒。曲线取真正的极值点而不是控制点；只有 `move_to`、没有
/// 线段的子路径不算。
priv struct GeometryBounds {
  mut has_points : Bool
  mut min_x : Double
  mut min_y : Double
  mut max_x : Double
  mut max_y : Double
  mut start_x : Double
  mut start_y : Double
  mut current_x : Double
  mut current_y : Double
  /// 刚 `move_to`，起点还没计入包围盒
  mut pending : Bool
}

///|
fn GeometryBounds::new() -> GeometryBounds {
  {
    has_points: false,
    min_x: 0.0,
    min_y: 0.0,
    max_x: 0.0,
    max_y: 0.0,
    start_x: 0.0,
    start_y: 0.0,
    current_x: 0.0,
    current_y: 0.0,
    pending: false,
  }
}

///|
fn GeometryBounds::add(self : GeometryBounds, x : Double, y : Double) -> Unit {
  if self.has_points {
    self.min_x = self.min_x.min(x)
    self.min_y = self.min_y.min(y)
    self.max_x = self.max_x.max(x)
    self.max_y = self.max_y.max(y)
  } else {
    self.has_points = true
    self.min_x = x
    self.min_y = y
    self.max_x = x
    self.max_y = y
  }
}

///|
/// 一条线段开始之前把子路径的起点计入。
fn GeometryBounds::begin_segment(self : GeometryBounds) -> Unit {
  if self.pending {
    self.add(self.current_x, self.current_y)
    self.pending = false
  }
}

///|
fn GeometryBounds::end_at(
  self : GeometryBounds,
  x : Double,
  y : Double,
) -> Unit {
  self.add(x, y)
  self.current_x = x
  self.current_y = y
}

///|
/// 二次贝塞尔一个坐标分量在 `t` 处的值。
fn quad_at(p0 : Double, c : Double, p1 : Double, t : Double) -> Double {
  let u = 1.0 - t
  u * u * p0 + 2.0 * u * t * c + t * t * p1
}

///|
/// 二次贝塞尔一个坐标分量的导数为 0 的参数，只留 (0, 1) 内的。
fn quad_extremum(p0 : Double, c : Double, p1 : Double) -> Double? {
  let denom = p0 - 2.0 * c + p1
  guard denom != 0.0 else { return None }
  let t = (p0 - c) / denom
  if t > 0.0 && t < 1.0 {
    Some(t)
  } else {
    None
  }
}

///|
/// 三次贝塞尔一个坐标分量在 `t` 处的值。
fn cubic_at(
  p0 : Double,
  c1 : Double,
  c2 : Double,
  p1 : Double,
  t : Double,
) -> Double {
  let u = 1.0 - t
  u * u * u * p0 + 3.0 * u * u * t * c1 + 3.0 * u * t * t * c2 + t * t * t * p1
}

///|
/// 三次贝塞尔一个坐标分量的导数为 0 的参数，只留 (0, 1) 内的。
fn cubic_extrema(
  p0 : Double,
  c1 : Double,
  c2 : Double,
  p1 : Double,
) -> Array[Double] {
  // 导数除以 3：a t^2 + b t + c
  let a = -p0 + 3.0 * c1 - 3.0 * c2 + p1
  let b = 2.0 * (p0 - 2.0 * c1 + c2)
  let c = c1 - p0
  let roots : Array[Double] = []
  let scale = a.abs().max(b.abs()).max(c.abs()).max(1.0)
  if a.abs() <= 1.0e-12 * scale {
    if b.abs() > 1.0e-12 * scale {
      roots.push(-c / b)
    }
  } else {
    let disc = b * b - 4.0 * a * c
    if disc >= 0.0 {
      let root = disc.sqrt()
      roots.push((-b + root) / (2.0 * a))
      roots.push((-b - root) / (2.0 * a))
    }
  }
  roots.filter(t => t > 0.0 && t < 1.0)
}

///|
impl @zeno.PathBuilder for GeometryBounds with fn current_point(self) {
  @zeno.Vector(self.current_x, self.current_y)
}

///|
impl @zeno.PathBuilder for GeometryBounds with fn move_to(self, p) {
  self.start_x = p.x()
  self.start_y = p.y()
  self.current_x = p.x()
  self.current_y = p.y()
  self.pending = true
}

///|
impl @zeno.PathBuilder for GeometryBounds with fn line_to(self, p) {
  self.begin_segment()
  self.end_at(p.x(), p.y())
}

///|
impl @zeno.PathBuilder for GeometryBounds with fn quad_to(self, c, p) {
  self.begin_segment()
  let x0 = self.current_x
  let y0 = self.current_y
  for t in [quad_extremum(x0, c.x(), p.x()), quad_extremum(y0, c.y(), p.y())] {
    if t is Some(t) {
      self.add(quad_at(x0, c.x(), p.x(), t), quad_at(y0, c.y(), p.y(), t))
    }
  }
  self.end_at(p.x(), p.y())
}

///|
impl @zeno.PathBuilder for GeometryBounds with fn curve_to(self, c1, c2, p) {
  self.begin_segment()
  let x0 = self.current_x
  let y0 = self.current_y
  let ts = cubic_extrema(x0, c1.x(), c2.x(), p.x())
  ts.append(cubic_extrema(y0, c1.y(), c2.y(), p.y()))
  for t in ts {
    self.add(
      cubic_at(x0, c1.x(), c2.x(), p.x(), t),
      cubic_at(y0, c1.y(), c2.y(), p.y(), t),
    )
  }
  self.end_at(p.x(), p.y())
}

///|
impl @zeno.PathBuilder for GeometryBounds with fn close(self) {
  // 闭合线段回到子路径起点，起点已经计入
  self.current_x = self.start_x
  self.current_y = self.start_y
}

///|
/// 路径几何的精确包围盒（逻辑像素，相对路径原点）：曲线取真正的极值而不是控制
/// 点；描边的是描边轮廓（含端点、拐角）的包围盒，宽度也算在内，和 GPUI 里路径的
/// 包围盒一致。空路径或没有线段时为 `None`。
pub fn Path::geometry_bounds(self : Path, style : PathStyle) -> @scene.Bounds? {
  if self.is_empty() {
    return None
  }
  let sink = GeometryBounds::new()
  @zeno.apply(self.to_svg(), zeno_style(style), None, sink) |> ignore
  if !sink.has_points {
    return None
  }
  Some(
    @scene.Bounds::new(
      Float::from_double(sink.min_x),
      Float::from_double(sink.min_y),
      Float::from_double(sink.max_x - sink.min_x),
      Float::from_double(sink.max_y - sink.min_y),
    ),
  )
}
