///|
/// 矩形图元：背景、边框、圆角。
#derive(Eq, Debug)
pub(all) struct Quad {
  bounds : Bounds
  /// 只有落在遮罩内的像素会被绘制。
  content_mask : ContentMask
  background : Rgba
  border_color : Rgba
  corner_radii : Corners
  border_widths : Edges
}

///|
pub fn Quad::new(
  bounds : Bounds,
  background~ : Rgba = transparent,
  border_color~ : Rgba = transparent,
  corner_radii~ : Corners = Corners::all(0.0),
  border_widths~ : Edges = Edges::all(0.0),
  content_mask~ : ContentMask = unmasked,
) -> Quad {
  {
    bounds,
    content_mask,
    background,
    border_color,
    corner_radii,
    border_widths,
  }
}

///|
/// 阴影图元：对圆角矩形做高斯模糊，`blur_radius` 是高斯分布的 sigma。
#derive(Eq, Debug)
pub(all) struct Shadow {
  bounds : Bounds
  corner_radii : Corners
  content_mask : ContentMask
  color : Rgba
  blur_radius : Float
}

///|
pub fn Shadow::new(
  bounds : Bounds,
  color : Rgba,
  blur_radius~ : Float = 0.0,
  corner_radii~ : Corners = Corners::all(0.0),
  content_mask~ : ContentMask = unmasked,
) -> Shadow {
  { bounds, corner_radii, content_mask, color, blur_radius, }
}

///|
/// 阴影实际会画到的范围：模糊在 3 sigma 外可以忽略。
pub fn Shadow::visible_bounds(self : Shadow) -> Bounds {
  self.bounds.dilate(self.blur_radius * 3.0)
}

///|
/// 单色精灵：从图集取覆盖率，乘以 `color` 绘制（字形）。
/// `bounds` 与 `tile` 尺寸一致，按 1:1 纹素对齐采样。
#derive(Eq, Debug)
pub(all) struct MonochromeSprite {
  bounds : Bounds
  content_mask : ContentMask
  color : Rgba
  tile : AtlasTile
}

///|
/// 彩色精灵：直接画出图集彩色页里的 RGBA 图像（emoji 等），不着色。
/// `bounds` 与 `tile` 尺寸一致，按 1:1 纹素对齐采样。
#derive(Eq, Debug)
pub(all) struct PolychromeSprite {
  bounds : Bounds
  content_mask : ContentMask
  tile : AtlasTile
  /// 不透明度（0 到 1），乘在图像的 alpha 上
  opacity : Float
}

///|
#derive(Eq, Debug)
pub(all) enum PrimitiveKind {
  Shadow
  Quad
  /// 参数是精灵所用的图集页；不同页的精灵不能合批。
  MonochromeSprite(Int32)
  /// 参数是所用的图集彩色页。
  PolychromeSprite(Int32)
  /// 参数是图片编号；每张图片一张纹理，不同图片不能合批。
  Image(Int32)
}

///|
/// 一段连续的同类图元，对应一次 draw call。
/// `start` 和 `len` 是在该类图元数组里的下标范围。
#derive(Eq, Debug)
pub(all) struct PrimitiveBatch {
  kind : PrimitiveKind
  start : Int32
  len : Int32
}

///|
/// 一帧要绘制的全部图元，按插入顺序（即绘制顺序）排列。
///
/// 同类图元各自存在连续数组里便于整块上传 GPU；绘制顺序由批次记录，
/// 连续插入的同类图元合并为一批。
struct Scene {
  quads : Array[Quad]
  shadows : Array[Shadow]
  sprites : Array[MonochromeSprite]
  polychrome_sprites : Array[PolychromeSprite]
  images : Array[ImageSprite]
  batches : Array[PrimitiveBatch]
  /// 之后插入的图元整体乘上的不透明度，见 `Scene::set_opacity`
  mut opacity : Float
}

///|
pub fn Scene::new() -> Scene {
  {
    quads: [],
    shadows: [],
    sprites: [],
    polychrome_sprites: [],
    images: [],
    batches: [],
    opacity: 1.0,
  }
}

///|
/// 清空图元，保留已分配的容量供下一帧复用；不透明度恢复为 1。
pub fn Scene::clear(self : Scene) -> Unit {
  self.quads.clear()
  self.shadows.clear()
  self.sprites.clear()
  self.polychrome_sprites.clear()
  self.images.clear()
  self.batches.clear()
  self.opacity = 1.0
}

///|
/// 之后插入的图元整体乘上的不透明度（0 到 1，超出的按边界算）。元素的
/// `opacity` 样式通过它生效；为 0 时图元直接丢弃。
pub fn Scene::set_opacity(self : Scene, opacity : Float) -> Unit {
  self.opacity = opacity.max(0.0).min(1.0)
}

///|
pub fn Scene::opacity(self : Scene) -> Float {
  self.opacity
}

///|
fn Scene::push_batch(self : Scene, kind : PrimitiveKind, index : Int32) -> Unit {
  match self.batches.last() {
    Some(last) if last.kind == kind =>
      self.batches[self.batches.length() - 1] = { ..last, len: last.len + 1, }
    _ => self.batches.push({ kind, start: index, len: 1, })
  }
}

///|
/// 追加一个矩形，颜色乘上当前不透明度；完全被遮罩裁掉的直接丢弃。
pub fn Scene::insert_quad(self : Scene, quad : Quad) -> Unit {
  if self.opacity <= 0.0 ||
    quad.bounds.intersect(quad.content_mask.bounds).is_empty() {
    return
  }
  self.push_batch(Quad, self.quads.length())
  self.quads.push(
    if self.opacity < 1.0 {
      {
        ..quad,
        background: quad.background.opacity(self.opacity),
        border_color: quad.border_color.opacity(self.opacity),
      }
    } else {
      quad
    },
  )
}

///|
/// 追加一个阴影，颜色乘上当前不透明度；完全被遮罩裁掉的直接丢弃。
pub fn Scene::insert_shadow(self : Scene, shadow : Shadow) -> Unit {
  if self.opacity <= 0.0 ||
    shadow.visible_bounds().intersect(shadow.content_mask.bounds).is_empty() {
    return
  }
  self.push_batch(Shadow, self.shadows.length())
  self.shadows.push(
    if self.opacity < 1.0 {
      { ..shadow, color: shadow.color.opacity(self.opacity), }
    } else {
      shadow
    },
  )
}

///|
/// 追加一个单色精灵，颜色乘上当前不透明度；完全被遮罩裁掉的直接丢弃。
pub fn Scene::insert_sprite(self : Scene, sprite : MonochromeSprite) -> Unit {
  if self.opacity <= 0.0 ||
    sprite.bounds.intersect(sprite.content_mask.bounds).is_empty() {
    return
  }
  self.push_batch(MonochromeSprite(sprite.tile.page), self.sprites.length())
  self.sprites.push(
    if self.opacity < 1.0 {
      { ..sprite, color: sprite.color.opacity(self.opacity), }
    } else {
      sprite
    },
  )
}

///|
/// 追加一个彩色精灵，不透明度乘上当前不透明度；完全被遮罩裁掉的直接丢弃。
pub fn Scene::insert_polychrome_sprite(
  self : Scene,
  sprite : PolychromeSprite,
) -> Unit {
  if self.opacity <= 0.0 ||
    sprite.bounds.intersect(sprite.content_mask.bounds).is_empty() {
    return
  }
  self.push_batch(
    PolychromeSprite(sprite.tile.page),
    self.polychrome_sprites.length(),
  )
  self.polychrome_sprites.push(
    if self.opacity < 1.0 {
      { ..sprite, opacity: sprite.opacity * self.opacity, }
    } else {
      sprite
    },
  )
}

///|
pub fn Scene::quads(self : Scene) -> ArrayView[Quad] {
  self.quads[:]
}

///|
pub fn Scene::shadows(self : Scene) -> ArrayView[Shadow] {
  self.shadows[:]
}

///|
pub fn Scene::sprites(self : Scene) -> ArrayView[MonochromeSprite] {
  self.sprites[:]
}

///|
pub fn Scene::polychrome_sprites(self : Scene) -> ArrayView[PolychromeSprite] {
  self.polychrome_sprites[:]
}

///|
/// 追加一张图片，不透明度乘上当前不透明度；完全被遮罩裁掉的直接丢弃。
pub fn Scene::insert_image(self : Scene, image : ImageSprite) -> Unit {
  if self.opacity <= 0.0 ||
    image.bounds.intersect(image.content_mask.bounds).is_empty() {
    return
  }
  self.push_batch(Image(image.image), self.images.length())
  self.images.push(
    if self.opacity < 1.0 {
      { ..image, opacity: image.opacity * self.opacity, }
    } else {
      image
    },
  )
}

///|
pub fn Scene::images(self : Scene) -> ArrayView[ImageSprite] {
  self.images[:]
}

///|
/// 按绘制顺序排列的批次。
pub fn Scene::batches(self : Scene) -> ArrayView[PrimitiveBatch] {
  self.batches[:]
}
