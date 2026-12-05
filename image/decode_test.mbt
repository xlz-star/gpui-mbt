///|
/// 把非预乘 RGBA8 像素编码成 PNG。
fn png(width : Int32, height : Int32, pixels : Array[Int32]) -> Bytes {
  let image = @moonimage.Image::of(
    width,
    height,
    Rgba8,
    Bytes::from_array(pixels.map(v => v.to_byte())),
  ) catch {
    _ => abort("构造图片失败")
  }
  @moonimage.encode(image, Png) catch {
    _ => abort("编码失败")
  }
}

///|
fn rgba_at(
  level : Bytes,
  width : Int32,
  x : Int32,
  y : Int32,
) -> (Int32, Int32, Int32, Int32) {
  let i = (y * width + x) * 4
  (
    level[i].to_int(),
    level[i + 1].to_int(),
    level[i + 2].to_int(),
    level[i + 3].to_int(),
  )
}

///|
test "解码 PNG：第 0 层是预乘像素，mip 链逐层减半到 1x1" {
  // 4x2：左上半透明红（alpha 128），其余不透明蓝
  let pixels = []
  for i in 0..<8 {
    if i == 0 {
      pixels.push_iter([255, 0, 0, 128].iter())
    } else {
      pixels.push_iter([0, 0, 255, 255].iter())
    }
  }
  let image = @image.decode(png(4, 2, pixels)[:])
  assert_eq((image.width, image.height), (4, 2))
  assert_eq(image.levels.length(), 3)
  assert_eq(image.levels[0].length(), 4 * 2 * 4)
  assert_eq(image.levels[1].length(), 2 * 1 * 4)
  assert_eq(image.levels[2].length(), 4)
  assert_eq(rgba_at(image.levels[0], 4, 0, 0), (128, 0, 0, 128))
  assert_eq(rgba_at(image.levels[0], 4, 3, 1), (0, 0, 255, 255))
}

///|
test "缩小时在预乘空间平均：不透明红与全透明像素混成半透明红，而不是暗红" {
  let image = @image.from_rgba(
    2,
    1,
    Bytes::from_array([255, 0, 0, 255, 0, 0, 0, 0].map(v => v.to_byte())),
  )
  let (r, g, b, a) = rgba_at(image.levels[1], 1, 0, 0)
  assert_eq((g, b), (0, 0))
  assert_true((a - 128).abs() <= 1)
  // 还原成非预乘后仍是纯红
  assert_true((r * 255 / a - 255).abs() <= 2)
}

///|
test "超过尺寸上限的图片从第一个不超限的层开始，保持宽高比" {
  let image = @image.from_rgba(
    10,
    6,
    Bytes::make(10 * 6 * 4, b'\xFF'),
    max_size=4,
  )
  // 10x6 → 5x3 → 2x1
  assert_eq((image.width, image.height), (2, 1))
  assert_eq(image.levels.length(), 2)
  let (_, _, _, a) = rgba_at(image.levels[0], 2, 1, 0)
  assert_eq(a, 255)
}

///|
test "不是图片的数据、尺寸与像素数不符时报错" {
  let bad = try {
    @image.decode(b"definitely not an image"[:]) |> ignore
    false
  } catch {
    @image.ImageError(_) => true
  }
  assert_true(bad)
  let mismatch = try {
    @image.from_rgba(2, 2, Bytes::make(4, b'\x00')) |> ignore
    false
  } catch {
    _ => true
  }
  assert_true(mismatch)
}
