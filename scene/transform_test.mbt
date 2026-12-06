///|
fn close(a : Float, b : Float) -> Bool {
  (a - b).abs() < 1.0e-4
}

///|
test "变换按先后顺序组合，逆变换还原点" {
  let t = @scene.Transform::scale(2.0, 3.0)
    .then(@scene.Transform::rotate(3.14159265 / 2.0))
    .then(@scene.Transform::translate(10.0, 20.0))
  // (1, 1) 缩放到 (2, 3)，顺时针转 90 度到 (-3, 2)，再平移
  let (x, y) = t.apply(1.0, 1.0)
  assert_true(close(x, 7.0) && close(y, 22.0))
  guard t.inverse() is Some(inverse) else { fail("应当可逆") }
  let (bx, by) = inverse.apply(x, y)
  assert_true(close(bx, 1.0) && close(by, 1.0))
  assert_true(@scene.Transform::scale(0.0, 1.0).inverse() is None)
  assert_true(@scene.Transform::identity().is_identity())
}

///|
test "矩形和遮罩变换后取包围盒，只有缩放平移时保留圆角" {
  let rotate = @scene.Transform::rotate(3.14159265 / 4.0)
  let b = rotate.map_bounds(@scene.Bounds::new(0.0, 0.0, 10.0, 10.0))
  assert_true(close(b.width, 14.1421) && close(b.height, 14.1421))
  let mask = @scene.ContentMask::new(
    @scene.Bounds::new(0.0, 0.0, 10.0, 10.0),
    corner_radii=@scene.Corners::all(4.0),
  )
  let scaled = @scene.Transform::scale(2.0, 3.0).map_mask(mask)
  assert_eq(scaled.bounds, @scene.Bounds::new(0.0, 0.0, 20.0, 30.0))
  assert_eq(scaled.corner_radii, @scene.Corners::all(8.0))
  assert_eq(rotate.map_mask(mask).corner_radii, @scene.Corners::all(0.0))
}

///|
test "插入的图元记下场景当前的变换，变换后完全裁掉的丢弃" {
  let scene = @scene.Scene::new()
  let shift = @scene.Transform::translate(100.0, 0.0)
  let clip = @scene.ContentMask::new(@scene.Bounds::new(0.0, 0.0, 50.0, 50.0))
  scene.set_transform(shift, clip)
  // 平移后落在裁剪外
  scene.insert_quad(@scene.Quad::new(@scene.Bounds::new(0.0, 0.0, 10.0, 10.0)))
  assert_eq(scene.quads().length(), 0)
  // 平移后仍在裁剪内
  scene.insert_quad(
    @scene.Quad::new(@scene.Bounds::new(-80.0, 0.0, 10.0, 10.0)),
  )
  assert_eq(scene.quads().length(), 1)
  assert_eq(scene.quads()[0].transform, shift)
  assert_eq(scene.quads()[0].clip, clip)
  scene.clear()
  assert_true(scene.transform().is_identity())
}
