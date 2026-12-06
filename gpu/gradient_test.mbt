// 渐变背景的像素测试。期望值由测试里独立写的双精度模型算出：渐变线位置按
// GPUI 早期着色器的写法（投影、除以边长、按色标重映射），颜色空间转换用 Oklab
// 原文的矩阵；着色器里是合并后的写法和单精度，两者应该一致。
// 着色器给渐变加了不到 1 个量化级的抖动（颜色）和 1.5/255 的 alpha 抖动，所以
// 比较留 3 个量化级的容差。

///|
const TOLERANCE : Int32 = 3

///|
const SIZE : Int32 = 64

///|
fn within(
  actual : (Int32, Int32, Int32),
  expected : (Int32, Int32, Int32),
) -> Bool {
  let (r, g, b) = actual
  let (er, eg, eb) = expected
  (r - er).abs() <= TOLERANCE &&
  (g - eg).abs() <= TOLERANCE &&
  (b - eb).abs() <= TOLERANCE
}

///|
fn to_byte(v : Double) -> Int32 {
  (v.max(0.0).min(1.0) * 255.0 + 0.5).to_int()
}

///|
fn srgb_decode(c : Double) -> Double {
  if c <= 0.04045 {
    c / 12.92
  } else {
    @math.pow((c + 0.055) / 1.055, 2.4)
  }
}

///|
fn srgb_encode(c : Double) -> Double {
  let c = c.max(0.0).min(1.0)
  if c <= 0.0031308 {
    c * 12.92
  } else {
    1.055 * @math.pow(c, 1.0 / 2.4) - 0.055
  }
}

///|
fn oklab_of(c : @scene.Rgba) -> (Double, Double, Double) {
  let r = srgb_decode(c.r.to_double())
  let g = srgb_decode(c.g.to_double())
  let b = srgb_decode(c.b.to_double())
  let l = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b
  let m = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
  let s = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b
  let l_ = @math.pow(l, 1.0 / 3.0)
  let m_ = @math.pow(m, 1.0 / 3.0)
  let s_ = @math.pow(s, 1.0 / 3.0)
  (
    0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_,
    1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_,
    0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_,
  )
}

///|
fn rgb_of_oklab(l : Double, a : Double, b : Double) -> (Double, Double, Double) {
  let l_ = l + 0.3963377774 * a + 0.2158037573 * b
  let m_ = l - 0.1055613458 * a - 0.0638541728 * b
  let s_ = l - 0.0894841775 * a - 1.2914855480 * b
  let l = l_ * l_ * l_
  let m = m_ * m_ * m_
  let s = s_ * s_ * s_
  (
    srgb_encode(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
    srgb_encode(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
    srgb_encode(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s),
  )
}

///|
/// 渐变线上 (`px`, `py`)（框内坐标）处的位置 t，已按色标重映射并夹在 0 到 1。
fn gradient_t(
  angle : Double,
  w : Double,
  h : Double,
  px : Double,
  py : Double,
  p0 : Double,
  p1 : Double,
) -> Double {
  let radians = (angle - 90.0) * 3.141592653589793 / 180.0
  let mut dx = @math.cos(radians)
  let mut dy = @math.sin(radians)
  if w > h {
    dy = dy * h / w
  } else {
    dx = dx * w / h
  }
  let extent = if dx.abs() > dy.abs() { w } else { h }
  let projection = ((px - w / 2.0) * dx + (py - h / 2.0) * dy) /
    (dx * dx + dy * dy).sqrt()
  let t = (projection / extent + 0.5 - p0) / (p1 - p0)
  t.max(0.0).min(1.0)
}

///|
/// 两端色按 `t` 混合后的非预乘颜色（RGB 为 0 到 1 的 sRGB 编码值）和 alpha。
fn mix_stops(
  from : @scene.Rgba,
  to : @scene.Rgba,
  space : @scene.ColorSpace,
  t : Double,
) -> (Double, Double, Double, Double) {
  let alpha = from.a.to_double() * (1.0 - t) + to.a.to_double() * t
  match space {
    Srgb => {
      let mix = (a : Float, b : Float) => {
        a.to_double() * (1.0 - t) + b.to_double() * t
      }
      (mix(from.r, to.r), mix(from.g, to.g), mix(from.b, to.b), alpha)
    }
    Oklab => {
      let (l0, a0, b0) = oklab_of(from)
      let (l1, a1, b1) = oklab_of(to)
      let (r, g, b) = rgb_of_oklab(
        l0 * (1.0 - t) + l1 * t,
        a0 * (1.0 - t) + a1 * t,
        b0 * (1.0 - t) + b1 * t,
      )
      (r, g, b, alpha)
    }
  }
}

///|
/// 渐变叠在 `backdrop` 上，在像素 (`x`, `y`) 处期望的字节值。
fn expected_pixel(
  gradient : @scene.Background,
  w : Double,
  h : Double,
  x : Int32,
  y : Int32,
  backdrop : @scene.Rgba,
) -> (Int32, Int32, Int32) {
  expected_at(
    gradient,
    w,
    h,
    x.to_double() + 0.5,
    y.to_double() + 0.5,
    backdrop,
  )
}

///|
/// 同 `expected_pixel`，位置是框内坐标 (`px`, `py`)。
fn expected_at(
  gradient : @scene.Background,
  w : Double,
  h : Double,
  px : Double,
  py : Double,
  backdrop : @scene.Rgba,
) -> (Int32, Int32, Int32) {
  guard gradient is LinearGradient(angle~, from~, to~, color_space~) else {
    abort("需要渐变")
  }
  let t = gradient_t(
    angle.to_double(),
    w,
    h,
    px,
    py,
    from.percentage.to_double(),
    to.percentage.to_double(),
  )
  let (r, g, b, a) = mix_stops(from.color, to.color, color_space, t)
  let over = (c : Double, below : Float) => {
    c * a + below.to_double() * (1.0 - a)
  }
  (
    to_byte(over(r, backdrop.r)),
    to_byte(over(g, backdrop.g)),
    to_byte(over(b, backdrop.b)),
  )
}

///|
fn render_gradient(
  gradient : @scene.Background,
  backdrop~ : @scene.Rgba = @scene.rgb(0x000000U),
  opacity~ : Float = 1.0,
  content_mask~ : @scene.ContentMask = @scene.unmasked,
) -> Bytes raise {
  let scene = @scene.Scene::new()
  scene.set_opacity(opacity)
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(0.0, 0.0, 64.0, 64.0),
      background=gradient,
      content_mask~,
    ),
  )
  @gpu.render_offscreen(
    scene,
    @scene.Atlas::new(),
    backdrop,
    SIZE.reinterpret_as_uint(),
    SIZE.reinterpret_as_uint(),
  )
}

///|
fn red_to_blue(
  angle : Float,
  space : @scene.ColorSpace,
  p0~ : Float = 0.0,
  p1~ : Float = 1.0,
) -> @scene.Background {
  @scene.linear_gradient(
    angle,
    @scene.linear_color_stop(@scene.rgb(0xFF0000U), p0),
    @scene.linear_color_stop(@scene.rgb(0x0000FFU), p1),
  ).color_space(space)
}

///|
/// 在 `points` 上核对渲染结果与模型。
fn check_points(
  rgba : Bytes,
  gradient : @scene.Background,
  points : Array[(Int32, Int32)],
  backdrop~ : @scene.Rgba = @scene.rgb(0x000000U),
) -> Unit raise {
  for point in points {
    let (x, y) = point
    let actual = pixel(rgba, SIZE, x, y)
    let expected = expected_pixel(gradient, 64.0, 64.0, x, y, backdrop)
    if !within(actual, expected) {
      let (r, g, b) = actual
      let (er, eg, eb) = expected
      fail(
        "(\{x}, \{y}) 实际 (\{r}, \{g}, \{b})，期望 (\{er}, \{eg}, \{eb})",
      )
    }
  }
}

///|
test "渐变 90 度：自左向右，两端是起点色和终点色，中间按 sRGB 编码值插值" {
  let gradient = red_to_blue(90.0, Srgb)
  let rgba = render_gradient(gradient)
  // 起点、中点、终点
  assert_true(within(pixel(rgba, SIZE, 0, 32), (254, 0, 1)))
  assert_true(within(pixel(rgba, SIZE, 63, 32), (1, 0, 254)))
  let mid = pixel(rgba, SIZE, 32, 32)
  assert_true(within(mid, (127, 0, 128)))
  check_points(rgba, gradient, [
    (0, 0),
    (0, 63),
    (8, 20),
    (16, 40),
    (31, 32),
    (32, 32),
    (47, 3),
    (63, 63),
  ])
  // 同一列自上而下颜色不变
  assert_true(within(pixel(rgba, SIZE, 20, 2), pixel(rgba, SIZE, 20, 61)))
}

///|
test "渐变 0 度：自下向上，起点色在底边、终点色在顶边" {
  let gradient = red_to_blue(0.0, Srgb)
  let rgba = render_gradient(gradient)
  assert_true(within(pixel(rgba, SIZE, 32, 63), (254, 0, 1)))
  assert_true(within(pixel(rgba, SIZE, 32, 0), (1, 0, 254)))
  check_points(rgba, gradient, [
    (32, 31),
    (32, 32),
    (0, 0),
    (63, 63),
    (10, 8),
    (50, 24),
    (32, 31),
    (32, 40),
  ])
  assert_true(within(pixel(rgba, SIZE, 3, 20), pixel(rgba, SIZE, 60, 20)))
}

///|
test "渐变 45 度：自左下向右上，等值线是反对角线的平行线，角上夹在端点色" {
  let gradient = red_to_blue(45.0, Srgb)
  let rgba = render_gradient(gradient)
  // 左下角、右上角都超出渐变线，夹成端点色
  assert_true(within(pixel(rgba, SIZE, 0, 63), (255, 0, 0)))
  assert_true(within(pixel(rgba, SIZE, 63, 0), (0, 0, 255)))
  // 中心在渐变线正中
  assert_true(within(pixel(rgba, SIZE, 32, 32), (127, 0, 128)))
  // 反对角线（左上到右下）上 t 都是 0.5
  assert_true(within(pixel(rgba, SIZE, 8, 8), pixel(rgba, SIZE, 55, 55)))
  check_points(rgba, gradient, [
    (0, 0),
    (63, 63),
    (16, 47),
    (47, 16),
    (24, 24),
    (40, 40),
    (60, 40),
    (20, 5),
  ])
}

///|
test "渐变在 Oklab 里插值：端点不变，中间色与 sRGB 插值不同，各角度都与模型一致" {
  for angle in ([0.0, 90.0, 45.0] : Array[Float]) {
    let gradient = red_to_blue(angle, Oklab)
    let rgba = render_gradient(gradient)
    check_points(rgba, gradient, [
      (0, 63),
      (63, 0),
      (32, 32),
      (16, 32),
      (48, 32),
      (32, 16),
      (32, 48),
      (10, 10),
      (50, 50),
    ])
  }
  // 红到蓝：sRGB 中点是 (128, 0, 128)，Oklab 中点偏亮、红多蓝少
  let oklab = pixel(render_gradient(red_to_blue(90.0, Oklab)), SIZE, 32, 32)
  let srgb = pixel(render_gradient(red_to_blue(90.0, Srgb)), SIZE, 32, 32)
  let (_, g0, b0) = oklab
  let (_, g1, b1) = srgb
  // 红到蓝：sRGB 中点没有绿色，Oklab 中点是 (144, 84, 163) 一带
  assert_true(g0 - g1 > 50)
  assert_true(b0 - b1 > 25)
}

///|
test "渐变的色标位置：起点色标之前是起点色，终点色标之后是终点色，重合时是硬边" {
  let gradient = red_to_blue(90.0, Srgb, p0=0.25, p1=0.75)
  let rgba = render_gradient(gradient)
  assert_true(within(pixel(rgba, SIZE, 4, 32), (255, 0, 0)))
  assert_true(within(pixel(rgba, SIZE, 14, 32), (255, 0, 0)))
  assert_true(within(pixel(rgba, SIZE, 49, 32), (0, 0, 255)))
  assert_true(within(pixel(rgba, SIZE, 60, 32), (0, 0, 255)))
  check_points(rgba, gradient, [(18, 10), (24, 50), (32, 32), (40, 30), (44, 2)])
  let hard = render_gradient(red_to_blue(90.0, Srgb, p0=0.5, p1=0.5))
  assert_true(within(pixel(hard, SIZE, 30, 10), (255, 0, 0)))
  assert_true(within(pixel(hard, SIZE, 34, 10), (0, 0, 255)))
}

///|
test "渐变的非正方形框：方向按宽高比缩短，90 度仍是从左边缘到右边缘" {
  let scene = @scene.Scene::new()
  let gradient = red_to_blue(90.0, Srgb)
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(0.0, 16.0, 64.0, 16.0),
      background=gradient,
    ),
  )
  // 45 度：宽大于高，方向的纵向分量按 16/64 缩小，t 的跨度取宽
  let diagonal = red_to_blue(45.0, Srgb)
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(0.0, 40.0, 64.0, 16.0),
      background=diagonal,
    ),
  )
  let rgba = @gpu.render_offscreen(
    scene,
    @scene.Atlas::new(),
    @scene.rgb(0x000000U),
    64U,
    64U,
  )
  for point in [(0, 20), (13, 28), (32, 24), (50, 17), (63, 31)] {
    let (x, y) = point
    let expected = expected_pixel(
      gradient,
      64.0,
      16.0,
      x,
      y - 16,
      @scene.rgb(0),
    )
    assert_true(within(pixel(rgba, SIZE, x, y), expected))
  }
  for point in [(0, 55), (13, 48), (32, 44), (50, 41), (63, 40)] {
    let (x, y) = point
    let expected = expected_pixel(
      diagonal,
      64.0,
      16.0,
      x,
      y - 40,
      @scene.rgb(0),
    )
    assert_true(within(pixel(rgba, SIZE, x, y), expected))
  }
  // 框外不绘制
  assert_true(within(pixel(rgba, SIZE, 30, 10), (0, 0, 0)))
  assert_true(within(pixel(rgba, SIZE, 30, 36), (0, 0, 0)))
}

///|
test "渐变的不透明度：场景不透明度乘到两个色标，和背景按 sRGB 编码值混合" {
  let backdrop = @scene.rgb(0x204060U)
  let gradient = red_to_blue(90.0, Srgb)
  let rgba = render_gradient(gradient, backdrop~, opacity=0.5)
  // 红到蓝的 50%：起点端红色一半叠在底色上
  let (r, g, b) = pixel(rgba, SIZE, 0, 32)
  assert_true(
    within((r, g, b), (to_byte(0.5 * 1.0 + 0.5 * 32.0 / 255.0), 32, 48)),
  )
  let (r, g, b) = pixel(rgba, SIZE, 63, 32)
  assert_true(
    within((r, g, b), (16, 32, to_byte(0.5 * 1.0 + 0.5 * 96.0 / 255.0))),
  )
  // 中点：两个色标的 alpha 各为 0.5，颜色按 (128, 0, 128) 混合
  let half = gradient.opacity(0.5)
  let expected = expected_pixel(half, 64.0, 64.0, 32, 32, backdrop)
  assert_true(within(pixel(rgba, SIZE, 32, 32), expected))
  check_points(rgba, half, [(5, 5), (20, 40), (40, 20), (58, 60)], backdrop~)
}

///|
test "渐变的内容遮罩：遮罩外不绘制，遮罩内渐变不因遮罩改变，圆角遮罩裁掉角" {
  let gradient = red_to_blue(90.0, Srgb)
  let backdrop = @scene.rgb(0x102030U)
  // 只露出左半边：渐变仍按整个框计算，所以遮罩边缘处是中点色而不是终点色
  let half = @scene.ContentMask::new(@scene.Bounds::new(0.0, 0.0, 32.0, 64.0))
  let rgba = render_gradient(gradient, backdrop~, content_mask=half)
  check_points(rgba, gradient, [(31, 32)], backdrop~)
  assert_true(within(pixel(rgba, SIZE, 32, 32), (0x10, 0x20, 0x30)))
  assert_true(within(pixel(rgba, SIZE, 60, 32), (0x10, 0x20, 0x30)))
  check_points(rgba, gradient, [(0, 0), (10, 50), (31, 5)], backdrop~)
  // 圆角遮罩：角上的像素是底色，边中点在遮罩内
  let rounded = @scene.ContentMask::new(
    @scene.Bounds::new(0.0, 0.0, 64.0, 64.0),
    corner_radii=@scene.Corners::all(20.0),
  )
  let rgba = render_gradient(gradient, backdrop~, content_mask=rounded)
  assert_true(within(pixel(rgba, SIZE, 1, 1), (0x10, 0x20, 0x30)))
  assert_true(within(pixel(rgba, SIZE, 62, 62), (0x10, 0x20, 0x30)))
  check_points(
    rgba,
    gradient,
    [(32, 1), (1, 32), (32, 62), (62, 32)],
    backdrop~,
  )
}

///|
test "渐变与圆角、边框：背景在边框下面，圆角外是底色" {
  let gradient = red_to_blue(90.0, Srgb)
  let scene = @scene.Scene::new()
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(0.0, 0.0, 64.0, 64.0),
      background=gradient,
      border_color=@scene.rgb(0xFFFFFFU),
      border_widths=@scene.Edges::all(4.0),
      corner_radii=@scene.Corners::all(16.0),
    ),
  )
  let rgba = @gpu.render_offscreen(
    scene,
    @scene.Atlas::new(),
    @scene.rgb(0x000000U),
    64U,
    64U,
  )
  // 圆角外
  assert_true(within(pixel(rgba, SIZE, 0, 0), (0, 0, 0)))
  assert_true(within(pixel(rgba, SIZE, 63, 63), (0, 0, 0)))
  // 边框：不透明白色
  assert_true(within(pixel(rgba, SIZE, 32, 1), (255, 255, 255)))
  assert_true(within(pixel(rgba, SIZE, 1, 32), (255, 255, 255)))
  assert_true(within(pixel(rgba, SIZE, 62, 32), (255, 255, 255)))
  // 边框以内是渐变
  check_points(rgba, gradient, [
    (10, 32),
    (32, 32),
    (54, 32),
    (20, 10),
    (45, 55),
  ])
}

///|
test "渐变跟着元素的变换走：放大 2 倍后渐变拉伸到整个变换后的框" {
  let gradient = red_to_blue(90.0, Srgb)
  let scene = @scene.Scene::new()
  scene.set_transform(@scene.Transform::scale(2.0, 2.0), @scene.unmasked)
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(0.0, 0.0, 32.0, 32.0),
      background=gradient,
    ),
  )
  let rgba = @gpu.render_offscreen(
    scene,
    @scene.Atlas::new(),
    @scene.rgb(0x000000U),
    64U,
    64U,
  )
  // 窗口像素 x 的中心对应局部 (x + 0.5) / 2，局部框 32x32
  for x in [0, 8, 31, 32, 50, 63] {
    let local_x = (x.to_double() + 0.5) / 2.0
    let expected = expected_at(
      gradient,
      32.0,
      32.0,
      local_x,
      10.0,
      @scene.rgb(0),
    )
    assert_true(within(pixel(rgba, SIZE, x, 20), expected))
  }
  assert_true(within(pixel(rgba, SIZE, 0, 20), (254, 0, 1)))
  assert_true(within(pixel(rgba, SIZE, 63, 20), (1, 0, 254)))
}

///|
test "渐变抖动是确定的：同一场景每次渲染的字节完全一致" {
  let gradient = red_to_blue(90.0, Srgb)
  let first = render_gradient(gradient)
  let second = render_gradient(gradient)
  assert_eq(first, second)
}
