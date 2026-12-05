///|
/// 填充规则。
#derive(Eq, Hash, Debug)
pub(all) enum FillRule {
  NonZero
  EvenOdd
}

///|
/// 描边端点样式。
#derive(Eq, Hash, Debug)
pub(all) enum LineCap {
  Butt
  Round
  Square
}

///|
/// 描边拐角样式。
#derive(Eq, Hash, Debug)
pub(all) enum LineJoin {
  Miter
  Round
  Bevel
}

///|
/// 路径的画法：填充，或按给定宽度（逻辑像素）描边。
#derive(Eq, Hash, Debug)
pub(all) enum PathStyle {
  Fill(FillRule)
  Stroke(width~ : Float, cap~ : LineCap, join~ : LineJoin)
}

///|
/// 非零规则填充。
pub fn PathStyle::fill() -> PathStyle {
  Fill(NonZero)
}

///|
/// 描边，端点和拐角默认都是圆的。
pub fn PathStyle::stroke(
  width : Float,
  cap~ : LineCap = Round,
  join~ : LineJoin = Round,
) -> PathStyle {
  Stroke(width~, cap~, join~)
}

///|
/// 矢量路径。坐标是逻辑像素，相对绘制时给出的原点；y 轴向下。
///
/// 内部按 SVG 路径语法记录，光栅化结果按路径内容缓存（见 `VectorCache`），
/// 每帧重新构建内容相同的路径也能命中缓存。
struct Path {
  data : StringBuilder
  /// `data` 的快照；路径改动后失效
  mut snapshot : String?
}

///|
pub fn Path::new() -> Path {
  { data: StringBuilder(), snapshot: None, }
}

///|
/// 由 SVG 路径语法（`<path d="...">` 的内容）构造。
pub fn Path::from_svg(d : String) -> Path {
  let data = StringBuilder()
  data.write_string(d)
  { data, snapshot: Some(d), }
}

///|
fn Path::command(self : Path, verb : Char, coords : Array[Float]) -> Path {
  self.snapshot = None
  if !self.data.is_empty() {
    self.data.write_char(' ')
  }
  self.data.write_char(verb)
  for v in coords {
    self.data.write_char(' ')
    self.data.write_string(v.to_double().to_string())
  }
  self
}

///|
/// 开始一段新的子路径。
pub fn Path::move_to(self : Path, x : Float, y : Float) -> Path {
  self.command('M', [x, y])
}

///|
pub fn Path::line_to(self : Path, x : Float, y : Float) -> Path {
  self.command('L', [x, y])
}

///|
/// 二次贝塞尔曲线，控制点 (`cx`, `cy`)。
pub fn Path::quad_to(
  self : Path,
  cx : Float,
  cy : Float,
  x : Float,
  y : Float,
) -> Path {
  self.command('Q', [cx, cy, x, y])
}

///|
/// 三次贝塞尔曲线，控制点 (`c1x`, `c1y`)、(`c2x`, `c2y`)。
pub fn Path::cubic_to(
  self : Path,
  c1x : Float,
  c1y : Float,
  c2x : Float,
  c2y : Float,
  x : Float,
  y : Float,
) -> Path {
  self.command('C', [c1x, c1y, c2x, c2y, x, y])
}

///|
/// 椭圆弧，参数与 SVG 的 `A` 命令相同。
pub fn Path::arc_to(
  self : Path,
  rx : Float,
  ry : Float,
  rotation : Float,
  large_arc : Bool,
  sweep : Bool,
  x : Float,
  y : Float,
) -> Path {
  let flag = (b : Bool) => if b { 1.0F } else { 0.0F }
  self.command('A', [rx, ry, rotation, flag(large_arc), flag(sweep), x, y])
}

///|
/// 闭合当前子路径。
pub fn Path::close(self : Path) -> Path {
  self.command('Z', [])
}

///|
/// 以 (`cx`, `cy`) 为圆心、半径 `r` 的整圆。
pub fn Path::circle(self : Path, cx : Float, cy : Float, r : Float) -> Path {
  self
  .move_to(cx + r, cy)
  .arc_to(r, r, 0.0, false, true, cx - r, cy)
  .arc_to(r, r, 0.0, false, true, cx + r, cy)
  .close()
}

///|
/// 路径是否还没有任何命令。
pub fn Path::is_empty(self : Path) -> Bool {
  self.data.is_empty()
}

///|
/// SVG 路径语法表示。
pub fn Path::to_svg(self : Path) -> String {
  match self.snapshot {
    Some(s) => s
    None => {
      let s = self.data.to_string()
      self.snapshot = Some(s)
      s
    }
  }
}
