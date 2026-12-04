///|
fn pixel(
  rgba : Bytes,
  width : Int32,
  x : Int32,
  y : Int32,
) -> (Int32, Int32, Int32) {
  let i = (y * width + x) * 4
  (rgba[i].to_int(), rgba[i + 1].to_int(), rgba[i + 2].to_int())
}

///|
fn near(
  actual : (Int32, Int32, Int32),
  expected : (Int32, Int32, Int32),
) -> Bool {
  let (r, g, b) = actual
  let (er, eg, eb) = expected
  (r - er).abs() <= 1 && (g - eg).abs() <= 1 && (b - eb).abs() <= 1
}

///|
test "离屏渲染：颜色按 sRGB 原值输出，内容遮罩外不绘制，半透明在 sRGB 空间混合" {
  let scene = @scene.Scene::new()
  // 不透明橙色方块，右半边被遮罩裁掉
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(2.0, 2.0, 12.0, 12.0),
      background=@scene.rgb(0xFF8000U),
      content_mask=@scene.Bounds::new(0.0, 0.0, 8.0, 32.0),
    ),
  )
  // 50% 白色叠在黑色上
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(16.0, 16.0, 16.0, 16.0),
      background=@scene.rgb(0x000000U),
    ),
  )
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(16.0, 16.0, 16.0, 16.0),
      background=@scene.rgb(0xFFFFFFU).opacity(0.5),
    ),
  )
  let rgba = @gpu.render_offscreen(scene, @scene.rgb(0x102030U), 32U, 32U)
  assert_eq(rgba.length(), 32 * 32 * 4)
  assert_true(near(pixel(rgba, 32, 0, 0), (0x10, 0x20, 0x30)))
  assert_true(near(pixel(rgba, 32, 5, 5), (0xFF, 0x80, 0x00)))
  assert_true(near(pixel(rgba, 32, 11, 5), (0x10, 0x20, 0x30)))
  assert_true(near(pixel(rgba, 32, 24, 24), (128, 128, 128)))
}
