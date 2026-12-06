// 矢量图形的光栅化：路径用 moon_zeno 画成覆盖率遮罩，SVG 用 Milky2018/svg
// 渲染后取 alpha 通道。遮罩放进单色字形图集，按单色精灵绘制（颜色在绘制时
// 着色），和文字共用一条 GPU 管线。

///|
/// 光栅化结果：图集位置，以及遮罩左上角相对绘制原点的偏移（设备像素）。
priv struct Raster {
  tile : @scene.AtlasTile
  left : Int32
  top : Int32
}

///|
/// 路径光栅化缓存的键。原点的小数部分按 1/4 像素分档，档位不同光栅化结果不同。
#derive(Eq, Hash)
priv struct PathKey {
  data : String
  style : PathStyle
  scale : UInt32
  x_bin : Int32
  y_bin : Int32
}

///|
#derive(Eq, Hash)
priv struct SvgKey {
  source : String
  width : Int32
  height : Int32
}

///|
/// 矢量图形的光栅化缓存。缓存的图块属于某一个图集，一个图集配一个缓存。
///
/// 和字形一样，图块放进图集后不回收：适合图标、装饰线这类反复出现的图形，
/// 每帧形状都不同的路径（动画中的图表等）会持续占用图集空间。
struct VectorCache {
  paths : @hashmap.HashMap[PathKey, Raster?]
  svgs : @hashmap.HashMap[SvgKey, Raster?]
}

///|
pub fn VectorCache::new() -> VectorCache {
  { paths: @hashmap.HashMap([]), svgs: @hashmap.HashMap([]), }
}

///|
/// 子像素分档数。
const SUBPIXEL_BINS : Int32 = 4

///|
/// 把坐标拆成整数部分和小数部分的档位。
fn split_position(v : Float) -> (Int32, Int32) {
  let floor = v.floor()
  let bin = ((v - floor) * Float::from_int(SUBPIXEL_BINS)).round().to_int()
  if bin >= SUBPIXEL_BINS {
    (floor.to_int() + 1, 0)
  } else {
    (floor.to_int(), bin)
  }
}

///|
/// 把 `path` 按 `style` 画进 `scene`：路径原点位于设备像素 (`x`, `y`)，
/// `scale` 为缩放系数（设备像素 / 逻辑像素），`color` 为颜色。
pub fn VectorCache::paint_path(
  self : VectorCache,
  path : Path,
  style : PathStyle,
  scene : @scene.Scene,
  atlas : @scene.Atlas,
  x : Float,
  y : Float,
  scale : Float,
  color : @scene.Rgba,
  content_mask~ : @scene.ContentMask = @scene.unmasked,
) -> Unit {
  guard !path.is_empty() else { return }
  let (ix, x_bin) = split_position(x)
  let (iy, y_bin) = split_position(y)
  let key = {
    data: path.to_svg(),
    style,
    scale: scale.reinterpret_as_uint(),
    x_bin,
    y_bin,
  }
  let raster = match self.paths.get(key) {
    Some(cached) => cached
    None => {
      let raster = rasterize_path(atlas, key.data, style, scale, x_bin, y_bin)
      self.paths.set(key, raster)
      raster
    }
  }
  if raster is Some(r) {
    insert_raster(scene, r, ix, iy, color, content_mask)
  }
}

///|
/// 把 SVG 文档 `source` 缩放到 `bounds`（设备像素）画进 `scene`，按 alpha
/// 通道用 `color` 着色（与 GPUI 的 `svg()` 一样，图标颜色跟随文字颜色）。
pub fn VectorCache::paint_svg(
  self : VectorCache,
  source : String,
  scene : @scene.Scene,
  atlas : @scene.Atlas,
  bounds : @scene.Bounds,
  color : @scene.Rgba,
  content_mask~ : @scene.ContentMask = @scene.unmasked,
) -> Unit {
  let width = bounds.width.round().to_int()
  let height = bounds.height.round().to_int()
  guard width > 0 && height > 0 else { return }
  let key = { source, width, height, }
  let raster = match self.svgs.get(key) {
    Some(cached) => cached
    None => {
      let raster = rasterize_svg(atlas, source, width, height)
      self.svgs.set(key, raster)
      raster
    }
  }
  if raster is Some(r) {
    insert_raster(
      scene,
      r,
      bounds.x.round().to_int(),
      bounds.y.round().to_int(),
      color,
      content_mask,
    )
  }
}

///|
fn insert_raster(
  scene : @scene.Scene,
  raster : Raster,
  x : Int32,
  y : Int32,
  color : @scene.Rgba,
  content_mask : @scene.ContentMask,
) -> Unit {
  scene.insert_sprite(
    @scene.MonochromeSprite::new(
      @scene.Bounds::new(
        Float::from_int(x + raster.left),
        Float::from_int(y + raster.top),
        Float::from_int(raster.tile.width),
        Float::from_int(raster.tile.height),
      ),
      color,
      raster.tile,
      content_mask~,
    ),
  )
}

///|
fn zeno_style(style : PathStyle) -> @zeno.Style {
  match style {
    Fill(NonZero) => Fill(NonZero)
    Fill(EvenOdd) => Fill(EvenOdd)
    Stroke(width~, cap~, join~) =>
      Stroke(
        @zeno.Stroke::Stroke(width.to_double())
        .cap(
          match cap {
            Butt => Butt
            Round => Round
            Square => Square
          },
        )
        .join(
          match join {
            Miter => Miter
            Round => Round
            Bevel => Bevel
          },
        ),
      )
  }
}

///|
/// 按设备像素光栅化路径；描边宽度随缩放一起放大。没有可见像素时返回 `None`。
fn rasterize_path(
  atlas : @scene.Atlas,
  data : String,
  style : PathStyle,
  scale : Float,
  x_bin : Int32,
  y_bin : Int32,
) -> Raster? {
  let s = scale.to_double()
  let bins = SUBPIXEL_BINS.to_double()
  let transform = @zeno.Transform::scale(s, s).then_translate(
    x_bin.to_double() / bins,
    y_bin.to_double() / bins,
  )
  let (mask, placement) = @zeno.Mask(data)
    .style(zeno_style(style))
    .transform(Some(transform))
    .render()
  let width = placement.width.reinterpret_as_int()
  let height = placement.height.reinterpret_as_int()
  guard width > 0 && height > 0 else { return None }
  atlas
  .insert(width, height, Bytes::from_array(mask[:])[:])
  .map(tile => { tile, left: placement.left, top: placement.top, })
}

///|
/// 渲染 SVG 并取 alpha 通道作为遮罩。解析失败或完全透明时返回 `None`。
fn rasterize_svg(
  atlas : @scene.Atlas,
  source : String,
  width : Int32,
  height : Int32,
) -> Raster? {
  guard @svg.render_svg_to_image(source, width, height) is Some(image) else {
    return None
  }
  let mask = Bytes::makei(width * height, i => {
    image.get_pixel(i % width, i / width).a.to_byte()
  })
  guard mask.iter().any(a => a != 0) else { return None }
  atlas.insert(width, height, mask[:]).map(tile => { tile, left: 0, top: 0, })
}
