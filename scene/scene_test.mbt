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

///|
fn red_quad(x : Float) -> @scene.Quad {
  @scene.Quad::new(
    @scene.Bounds::new(x, 0.0, 4.0, 4.0),
    background=@scene.rgb(0xFF0000U),
  )
}

///|
test "录制和重放：按原顺序插回，并进同类批次，不再乘当前的不透明度" {
  let scene = @scene.Scene::new()
  scene.insert_quad(red_quad(0.0))
  let mark = scene.mark()
  // 第一个录下的矩形并进了录制前的那一批
  scene.set_opacity(0.5)
  scene.insert_quad(red_quad(10.0))
  scene.insert_shadow(
    @scene.Shadow::new(@scene.Bounds::new(0.0, 0.0, 4.0, 4.0), @scene.rgb(0)),
  )
  scene.insert_quad(red_quad(20.0))
  let recording = scene.record_since(mark)
  let replayed = @scene.Scene::new()
  replayed.set_opacity(0.5)
  replayed.insert_quad(red_quad(30.0))
  replayed.replay(recording)
  assert_eq(replayed.quads().length(), 3)
  assert_eq(replayed.quads()[1], scene.quads()[1])
  assert_eq(replayed.quads()[2], scene.quads()[2])
  assert_eq(replayed.quads()[1].background.a, 0.5)
  assert_eq(replayed.shadows()[0], scene.shadows()[0])
  let kinds = replayed
    .batches()
    .iter()
    .map(b => (b.kind, b.start, b.len))
    .to_array()
  assert_eq(kinds, [
    (@scene.PrimitiveKind::Quad, 0, 2),
    (@scene.PrimitiveKind::Shadow, 0, 1),
    (@scene.PrimitiveKind::Quad, 2, 1),
  ])
}

///|
test "录制和重放：录制前没有图元、录制期间什么也没插入" {
  let scene = @scene.Scene::new()
  let empty = scene.record_since(scene.mark())
  scene.insert_quad(red_quad(0.0))
  let recording = scene.record_since(@scene.Scene::new().mark())
  let replayed = @scene.Scene::new()
  replayed.replay(empty)
  assert_eq(replayed.batches().length(), 0)
  replayed.replay(recording)
  assert_eq(replayed.quads().length(), 1)
  assert_eq(replayed.batches()[0].len, 1)
}

///|
test "圆角大于短边一半时按短边一半算：给 9999 得到胶囊或正圆，阴影和遮罩同样处理" {
  let scene = @scene.Scene::new()
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(0.0, 0.0, 40.0, 10.0),
      corner_radii=@scene.Corners::all(9999.0),
    ),
  )
  assert_eq(scene.quads()[0].corner_radii, @scene.Corners::all(5.0))
  scene.insert_shadow(
    @scene.Shadow::new(
      @scene.Bounds::new(0.0, 0.0, 10.0, 30.0),
      @scene.rgb(0),
      corner_radii={
        top_left: 2.0,
        top_right: 100.0,
        bottom_right: 5.0,
        bottom_left: 0.0,
      },
    ),
  )
  assert_eq(scene.shadows()[0].corner_radii, {
    top_left: 2.0,
    top_right: 5.0,
    bottom_right: 5.0,
    bottom_left: 0.0,
  })
  let mask = @scene.ContentMask::new(
    @scene.Bounds::new(0.0, 0.0, 20.0, 20.0),
    corner_radii=@scene.Corners::all(50.0),
  )
  assert_eq(mask.corner_radii, @scene.Corners::all(10.0))
}
