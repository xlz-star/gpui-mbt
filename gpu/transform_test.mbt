///|
/// 32x32 黑底上画出 `scene`。
fn render32(scene : @scene.Scene) -> Bytes raise {
  @gpu.render_offscreen(
    scene,
    @scene.Atlas::new(),
    @scene.rgb(0x000000U),
    32U,
    32U,
  )
}

///|
test "离屏渲染：平移加缩放的矩形画在变换后的位置" {
  let scene = @scene.Scene::new()
  // 局部 4x4 的方块，放大 2 倍再右移 10、下移 6：窗口里是 (10, 6) 起 8x8
  scene.set_transform(
    @scene.Transform::scale(2.0, 2.0).then(
      @scene.Transform::translate(10.0, 6.0),
    ),
    @scene.unmasked,
  )
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(0.0, 0.0, 4.0, 4.0),
      background=Solid(@scene.rgb(0xFF0000U)),
    ),
  )
  let rgba = render32(scene)
  assert_true(near(pixel(rgba, 32, 10, 6), (0xFF, 0, 0)))
  assert_true(near(pixel(rgba, 32, 17, 13), (0xFF, 0, 0)))
  assert_true(near(pixel(rgba, 32, 9, 6), (0, 0, 0)))
  assert_true(near(pixel(rgba, 32, 18, 13), (0, 0, 0)))
  assert_true(near(pixel(rgba, 32, 3, 3), (0, 0, 0)))
}

///|
test "离屏渲染：旋转 45 度的正方形变成菱形，边缘抗锯齿" {
  let scene = @scene.Scene::new()
  // 以 (16, 16) 为中心、边长 12 的正方形旋转 45 度
  scene.set_transform(
    @scene.Transform::translate(-16.0, -16.0)
    .then(@scene.Transform::rotate(3.14159265 / 4.0))
    .then(@scene.Transform::translate(16.0, 16.0)),
    @scene.unmasked,
  )
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(10.0, 10.0, 12.0, 12.0),
      background=Solid(@scene.rgb(0xFFFFFFU)),
    ),
  )
  let rgba = render32(scene)
  // 中心和菱形的上顶点附近被画到（顶点在 16 - 6√2 ≈ 7.5）
  assert_true(near(pixel(rgba, 32, 16, 16), (255, 255, 255)))
  assert_true(near(pixel(rgba, 32, 16, 9), (255, 255, 255)))
  // 原正方形的角已经转走了
  assert_true(near(pixel(rgba, 32, 10, 10), (0, 0, 0)))
  assert_true(near(pixel(rgba, 32, 21, 21), (0, 0, 0)))
  // 斜边上有半覆盖的像素
  let mut partial = 0
  for x in 0..<32 {
    let (r, _, _) = pixel(rgba, 32, x, 12)
    if r > 20 && r < 235 {
      partial += 1
    }
  }
  assert_true(partial >= 2)
}

///|
test "离屏渲染：变换后按窗口坐标的裁剪再裁一次" {
  let scene = @scene.Scene::new()
  scene.set_transform(
    @scene.Transform::scale(2.0, 2.0),
    @scene.ContentMask::new(@scene.Bounds::new(0.0, 0.0, 16.0, 32.0)),
  )
  // 局部 (0, 0) 起 12x12，放大后 24x24，但窗口坐标 x >= 16 的部分裁掉
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(0.0, 0.0, 12.0, 12.0),
      background=Solid(@scene.rgb(0x00FF00U)),
    ),
  )
  let rgba = render32(scene)
  assert_true(near(pixel(rgba, 32, 8, 8), (0, 0xFF, 0)))
  assert_true(near(pixel(rgba, 32, 15, 20), (0, 0xFF, 0)))
  assert_true(near(pixel(rgba, 32, 20, 8), (0, 0, 0)))
}

///|
test "离屏渲染：内容遮罩在局部坐标里，跟着图元一起旋转" {
  let scene = @scene.Scene::new()
  // 旋转 90 度：局部的上半边转到窗口里的右半边
  scene.set_transform(
    @scene.Transform::translate(-16.0, -16.0)
    .then(@scene.Transform::rotate(3.14159265 / 2.0))
    .then(@scene.Transform::translate(16.0, 16.0)),
    @scene.unmasked,
  )
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(0.0, 0.0, 32.0, 32.0),
      background=Solid(@scene.rgb(0xFF0000U)),
      content_mask=@scene.ContentMask::new(
        @scene.Bounds::new(0.0, 0.0, 32.0, 16.0),
      ),
    ),
  )
  let rgba = render32(scene)
  assert_true(near(pixel(rgba, 32, 24, 8), (0xFF, 0, 0)))
  assert_true(near(pixel(rgba, 32, 24, 24), (0xFF, 0, 0)))
  assert_true(near(pixel(rgba, 32, 8, 8), (0, 0, 0)))
  assert_true(near(pixel(rgba, 32, 8, 24), (0, 0, 0)))
}

///|
test "离屏渲染：放大的彩色精灵双线性采样" {
  let atlas = @scene.Atlas::new(page_size=64)
  // 1x2 图块：上红下蓝
  let tile = atlas
    .insert_color(1, 2, b"\xFF\x00\x00\xFF\x00\x00\xFF\xFF"[:])
    .unwrap()
  let scene = @scene.Scene::new()
  scene.set_transform(@scene.Transform::scale(8.0, 8.0), @scene.unmasked)
  scene.insert_polychrome_sprite(
    @scene.PolychromeSprite::new(@scene.Bounds::new(1.0, 1.0, 1.0, 2.0), tile),
  )
  let rgba = @gpu.render_offscreen(
    scene,
    atlas,
    @scene.rgb(0x000000U),
    32U,
    32U,
  )
  // 放大后在窗口 (8, 8) 起 8x16：两个纹素的中心在 y = 12 和 20，交界在 16；
  // 交界处按双线性混合，不是最近邻那样的硬边
  let (top_r, _, top_b) = pixel(rgba, 32, 12, 11)
  let (bottom_r, _, bottom_b) = pixel(rgba, 32, 12, 20)
  let (mid_r, _, mid_b) = pixel(rgba, 32, 12, 16)
  assert_true(top_r > 200 && top_b < 60)
  assert_true(bottom_b > 200 && bottom_r < 60)
  assert_true(mid_r > 60 && mid_b > 60)
}
