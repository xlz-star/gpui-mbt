///|
fn card(x : Float) -> @scene.Bounds {
  @scene.Bounds::new(x, 0.0, 10.0, 10.0)
}

///|
test "同类图元连续插入合并为一批，交替插入按绘制顺序拆批" {
  let scene = @scene.Scene::new()
  scene.insert_shadow(@scene.Shadow::new(card(0.0), @scene.rgb(0)))
  scene.insert_quad(@scene.Quad::new(card(0.0)))
  scene.insert_quad(@scene.Quad::new(card(20.0)))
  scene.insert_shadow(@scene.Shadow::new(card(40.0), @scene.rgb(0)))
  scene.insert_shadow(@scene.Shadow::new(card(60.0), @scene.rgb(0)))
  scene.insert_quad(@scene.Quad::new(card(40.0)))
  assert_eq(scene.batches().to_owned(), [
    { kind: Shadow, start: 0, len: 1, },
    { kind: Quad, start: 0, len: 2, },
    { kind: Shadow, start: 1, len: 2, },
    { kind: Quad, start: 2, len: 1, },
  ])
  assert_eq(scene.quads().length(), 3)
  assert_eq(scene.shadows().length(), 3)
}

///|
test "空场景没有批次，clear 后重新从下标 0 开始" {
  let scene = @scene.Scene::new()
  assert_eq(scene.batches().length(), 0)
  scene.insert_quad(@scene.Quad::new(card(0.0)))
  scene.clear()
  assert_eq(scene.batches().length(), 0)
  scene.insert_quad(@scene.Quad::new(card(0.0)))
  assert_eq(scene.batches().to_owned(), [{ kind: Quad, start: 0, len: 1, }])
}

///|
test "被内容遮罩完全裁掉或尺寸为 0 的图元不进入场景" {
  let scene = @scene.Scene::new()
  let mask = @scene.Bounds::new(100.0, 100.0, 50.0, 50.0)
  scene.insert_quad(@scene.Quad::new(card(0.0), content_mask=mask))
  scene.insert_quad(@scene.Quad::new(@scene.Bounds::new(0.0, 0.0, 0.0, 10.0)))
  // 阴影本体在遮罩外，但模糊范围（3 sigma = 120，右下角到 130）伸进了遮罩，需要保留
  scene.insert_shadow(
    @scene.Shadow::new(
      card(0.0),
      @scene.rgb(0),
      blur_radius=40.0,
      content_mask=mask,
    ),
  )
  // 模糊范围也够不到遮罩，丢弃
  scene.insert_shadow(
    @scene.Shadow::new(
      card(0.0),
      @scene.rgb(0),
      blur_radius=1.0,
      content_mask=mask,
    ),
  )
  assert_eq(scene.batches().to_owned(), [{ kind: Shadow, start: 0, len: 1, }])
}

///|
test "十六进制颜色解析" {
  assert_eq(@scene.rgb(0xFF8000U), { r: 1.0, g: 128.0 / 255.0, b: 0.0, a: 1.0, })
  assert_eq(@scene.rgba(0x00000080U).a, 128.0 / 255.0)
}

///|
test "矩形相交：部分重叠和不相交" {
  let a = @scene.Bounds::new(0.0, 0.0, 10.0, 10.0)
  assert_eq(a.intersect(@scene.Bounds::new(5.0, 5.0, 10.0, 10.0)), {
    x: 5.0,
    y: 5.0,
    width: 5.0,
    height: 5.0,
  })
  assert_true(a.intersect(@scene.Bounds::new(20.0, 0.0, 5.0, 5.0)).is_empty())
}
