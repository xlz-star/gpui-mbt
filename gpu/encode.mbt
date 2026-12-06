// 每个图元实例末尾都跟着变换（2 个 vec4）和变换后的裁剪（2 个 vec4），见
// `write_placement`。

///|
/// 单个 Quad 实例在 storage buffer 中的字节数：11 个 vec4<f32>。
const QUAD_STRIDE : Int32 = 176

///|
/// 单个 Shadow 实例在 storage buffer 中的字节数：10 个 vec4<f32>。
const SHADOW_STRIDE : Int32 = 160

///|
/// 单个精灵实例在 storage buffer 中的字节数：9 个 vec4<f32>。
const SPRITE_STRIDE : Int32 = 144

///|
/// 单个彩色精灵实例在 storage buffer 中的字节数：9 个 vec4<f32>。
const POLY_SPRITE_STRIDE : Int32 = 144

///|
/// 单个图片实例在 storage buffer 中的字节数：8 个 vec4<f32>。
const IMAGE_STRIDE : Int32 = 128

///|
fn write_vec4(
  out : @buffer.Buffer,
  x : Float,
  y : Float,
  z : Float,
  w : Float,
) -> Unit {
  out.write_float_le(x)
  out.write_float_le(y)
  out.write_float_le(z)
  out.write_float_le(w)
}

///|
fn write_bounds(out : @buffer.Buffer, b : @scene.Bounds) -> Unit {
  write_vec4(out, b.x, b.y, b.width, b.height)
}

///|
fn write_color(out : @buffer.Buffer, c : @scene.Rgba) -> Unit {
  write_vec4(out, c.r, c.g, c.b, c.a)
}

///|
fn write_mask(out : @buffer.Buffer, m : @scene.ContentMask) -> Unit {
  write_bounds(out, m.bounds)
  write_corners(out, m.corner_radii)
}

///|
fn write_corners(out : @buffer.Buffer, c : @scene.Corners) -> Unit {
  write_vec4(out, c.top_left, c.top_right, c.bottom_right, c.bottom_left)
}

///|
/// 着色器里每个实例末尾的 `transform`、`translation`、`clip`、`clip_radii`。
fn write_placement(
  out : @buffer.Buffer,
  transform : @scene.Transform,
  clip : @scene.ContentMask,
) -> Unit {
  write_vec4(out, transform.a, transform.b, transform.c, transform.d)
  write_vec4(out, transform.tx, transform.ty, 0.0, 0.0)
  write_mask(out, clip)
}

///|
fn write_tile(out : @buffer.Buffer, t : @scene.AtlasTile) -> Unit {
  write_vec4(
    out,
    Float::from_int(t.x),
    Float::from_int(t.y),
    Float::from_int(t.width),
    Float::from_int(t.height),
  )
}

///|
/// 按 `shaders.mbt` 中 `struct Quad` 的布局写入。
fn encode_quads(out : @buffer.Buffer, quads : ArrayView[@scene.Quad]) -> Unit {
  for quad in quads {
    write_bounds(out, quad.bounds)
    write_mask(out, quad.content_mask)
    write_color(out, quad.background)
    write_color(out, quad.border_color)
    write_corners(out, quad.corner_radii)
    let w = quad.border_widths
    write_vec4(out, w.top, w.right, w.bottom, w.left)
    write_placement(out, quad.transform, quad.clip)
  }
}

///|
/// 按 `shaders.mbt` 中 `struct Shadow` 的布局写入。
fn encode_shadows(
  out : @buffer.Buffer,
  shadows : ArrayView[@scene.Shadow],
) -> Unit {
  for shadow in shadows {
    write_bounds(out, shadow.bounds)
    write_corners(out, shadow.corner_radii)
    write_mask(out, shadow.content_mask)
    write_color(out, shadow.color)
    write_vec4(out, shadow.blur_radius, 0.0, 0.0, 0.0)
    write_placement(out, shadow.transform, shadow.clip)
  }
}

///|
/// 按 `shaders.mbt` 中 `struct Sprite` 的布局写入。
fn encode_sprites(
  out : @buffer.Buffer,
  sprites : ArrayView[@scene.MonochromeSprite],
) -> Unit {
  for sprite in sprites {
    write_bounds(out, sprite.bounds)
    write_mask(out, sprite.content_mask)
    write_color(out, sprite.color)
    write_tile(out, sprite.tile)
    write_placement(out, sprite.transform, sprite.clip)
  }
}

///|
/// 按 `shaders.mbt` 中 `struct PolySprite` 的布局写入。
fn encode_poly_sprites(
  out : @buffer.Buffer,
  sprites : ArrayView[@scene.PolychromeSprite],
) -> Unit {
  for sprite in sprites {
    write_bounds(out, sprite.bounds)
    write_mask(out, sprite.content_mask)
    write_tile(out, sprite.tile)
    write_vec4(out, sprite.opacity, 0.0, 0.0, 0.0)
    write_placement(out, sprite.transform, sprite.clip)
  }
}

///|
/// 按 `shaders.mbt` 中 `struct ImageSprite` 的布局写入。
fn encode_images(
  out : @buffer.Buffer,
  images : ArrayView[@scene.ImageSprite],
) -> Unit {
  for image in images {
    write_bounds(out, image.bounds)
    write_mask(out, image.content_mask)
    write_vec4(out, image.opacity, 0.0, 0.0, 0.0)
    write_placement(out, image.transform, image.clip)
  }
}
