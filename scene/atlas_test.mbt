///|
fn solid(width : Int32, height : Int32, value : Byte) -> Bytes {
  Bytes::make(width * height, value)
}

///|
test "图块互不重叠且留出间隙，高度相近的图块共用一行货架" {
  let atlas = @scene.Atlas::new(page_size=64)
  let a = atlas.insert(10, 8, solid(10, 8, b'\x01')).unwrap()
  let b = atlas.insert(12, 7, solid(12, 7, b'\x02')).unwrap()
  // 高度差太多，开新货架
  let c = atlas.insert(6, 20, solid(6, 20, b'\x03')).unwrap()
  assert_eq(a, { page: 0, x: 0, y: 0, width: 10, height: 8, })
  assert_eq(b, { page: 0, x: 11, y: 0, width: 12, height: 7, })
  assert_eq(c, { page: 0, x: 0, y: 9, width: 6, height: 20, })
}

///|
test "像素写到图块位置，页版本随写入递增" {
  let atlas = @scene.Atlas::new(page_size=16)
  let data = Bytes::makei(6, i => (i + 1).to_byte())
  let tile = atlas.insert(3, 2, data).unwrap()
  assert_eq(atlas.page_version(0), 1)
  let pixels = atlas.page_pixels(0)
  // 第 0 行 1 2 3，第 1 行 4 5 6，页宽 16
  assert_eq(pixels[tile.y * 16 + tile.x], b'\x01')
  assert_eq(pixels[tile.y * 16 + tile.x + 2], b'\x03')
  assert_eq(pixels[(tile.y + 1) * 16 + tile.x], b'\x04')
  assert_eq(pixels[(tile.y + 1) * 16 + tile.x + 3], b'\x00')
}

///|
test "页满后开新页；超过一页的图块和空图块被拒绝" {
  let atlas = @scene.Atlas::new(page_size=16)
  assert_true(
    atlas.insert(15, 15, solid(15, 15, b'\x01')) is Some({ page: 0, .. }),
  )
  assert_true(atlas.insert(4, 4, solid(4, 4, b'\x01')) is Some({ page: 1, .. }))
  assert_eq(atlas.page_count(), 2)
  assert_true(atlas.insert(16, 1, solid(16, 1, b'\x01')) is None)
  assert_true(atlas.insert(0, 4, b"") is None)
}

///|
test "不同图集页的精灵不合批" {
  let scene = @scene.Scene::new()
  let sprite = (page : Int32) => {
    @scene.MonochromeSprite::new(
      @scene.Bounds::new(0.0, 0.0, 4.0, 4.0),
      @scene.rgb(0),
      { page, x: 0, y: 0, width: 4, height: 4, },
    )
  }
  scene.insert_sprite(sprite(0))
  scene.insert_sprite(sprite(0))
  scene.insert_sprite(sprite(1))
  assert_eq(scene.batches().to_owned(), [
    { kind: MonochromeSprite(0), start: 0, len: 2, },
    { kind: MonochromeSprite(1), start: 2, len: 1, },
  ])
}

///|
test "图集彩色页：RGBA 图块按 4 字节像素写入，和单通道页各自编号" {
  let atlas = @scene.Atlas::new(page_size=8)
  let mono = atlas.insert(1, 1, b"\x7F"[:]).unwrap()
  let color = atlas
    .insert_color(2, 1, b"\x01\x02\x03\x04\x05\x06\x07\x08"[:])
    .unwrap()
  assert_eq(mono.page, 0)
  assert_eq(color.page, 0)
  assert_eq(atlas.page_count(), 1)
  assert_eq(atlas.color_page_count(), 1)
  let pixels = atlas.color_page_pixels(0)
  assert_eq(pixels.length(), 8 * 8 * 4)
  let at = (color.y * 8 + color.x) * 4
  assert_eq(pixels[at:at + 8].to_owned(), b"\x01\x02\x03\x04\x05\x06\x07\x08")
  assert_eq(atlas.color_page_version(0), 1)
}

///|
test "图集高度扩容后保留已有纹素、透明间隔和整页导出尺寸" {
  let atlas = @scene.Atlas::new(page_size=150)
  let first = atlas.insert(120, 63, solid(120, 63, b'\x12')).unwrap()
  let (initial, rows) = atlas.upload_pixels(first.page, color=false)
  assert_true(rows < 150)
  assert_eq(initial[63 * 150], b'\x00')
  assert_eq(atlas.page_pixels(0).length(), 150 * 150)
  let second = atlas.insert(120, 72, solid(120, 72, b'\x34')).unwrap()
  let (pixels, height) = atlas.upload_pixels(0, color=false)
  assert_eq(second.page, first.page)
  assert_true(height > second.y + second.height && height <= 150)
  assert_eq(pixels[:initial.length()].to_owned(), initial)
  assert_eq(pixels[second.y * 150], b'\x34')
  assert_eq(pixels[(second.y + second.height) * 150], b'\x00')
  let tile = atlas.insert_color(1, 149, solid(4, 149, b'\x7f')).unwrap()
  let (rgba, height) = atlas.upload_pixels(tile.page, color=true)
  assert_eq(height, 150)
  assert_eq(rgba[148 * 150 * 4 + 3], b'\x7f')
  assert_eq(rgba[149 * 150 * 4], b'\x00')
}
