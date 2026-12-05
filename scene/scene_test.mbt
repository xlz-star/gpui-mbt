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
  let mask = @scene.ContentMask::new(
    @scene.Bounds::new(100.0, 100.0, 50.0, 50.0),
  )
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

///|
test "内容遮罩相交：只有和交集的角重合的圆角才保留" {
  let card = @scene.ContentMask::new(
    @scene.Bounds::new(0.0, 0.0, 100.0, 100.0),
    corner_radii=@scene.Corners::all(12.0),
  )
  // 卡片里靠左上的直角区域：左上角与卡片重合，沿用卡片圆角；其余三个角在卡片内部
  let inner = @scene.ContentMask::new(@scene.Bounds::new(0.0, 0.0, 60.0, 40.0))
  assert_eq(card.intersect(inner).corner_radii, {
    top_left: 12.0,
    top_right: 0.0,
    bottom_right: 0.0,
    bottom_left: 0.0,
  })
  // 交换顺序结果相同；两个都重合时取较大的半径
  assert_eq(inner.intersect(card), card.intersect(inner))
  let smaller = @scene.ContentMask::new(
    @scene.Bounds::new(0.0, 0.0, 100.0, 100.0),
    corner_radii=@scene.Corners::all(4.0),
  )
  assert_eq(card.intersect(smaller).corner_radii, @scene.Corners::all(12.0))
  assert_eq(@scene.unmasked.intersect(card), card)
}
