///|
extern "C" fn native_new(window : @wgpu_c.OpaquePtr) -> @wgpu_c.OpaquePtr = "gpui_native_new"

///|
extern "C" fn native_release(ctx : @wgpu_c.OpaquePtr) = "gpui_native_release"

///|
extern "C" fn native_resize(
  ctx : @wgpu_c.OpaquePtr,
  width : UInt32,
  height : UInt32,
) -> Bool = "gpui_native_resize"

///|
extern "C" fn native_prepare(ctx : @wgpu_c.OpaquePtr) -> Bool = "gpui_native_prepare"

///|
#borrow(data)
extern "C" fn native_instances(
  ctx : @wgpu_c.OpaquePtr,
  binding : Int32,
  data : FixedArray[Float],
  count : Int32,
) -> Bool = "gpui_native_instances"

///|
extern "C" fn native_texture(
  ctx : @wgpu_c.OpaquePtr,
  width : Int32,
  height : Int32,
  channels : Int32,
  levels : Int32,
) -> @wgpu_c.OpaquePtr = "gpui_native_texture"

///|
#borrow(data)
extern "C" fn native_write(
  ctx : @wgpu_c.OpaquePtr,
  texture : @wgpu_c.OpaquePtr,
  level : Int32,
  data : Bytes,
) -> Bool = "gpui_native_write"

///|
extern "C" fn native_drop_texture(texture : @wgpu_c.OpaquePtr) = "gpui_native_drop_texture"

///|
extern "C" fn native_begin(
  ctx : @wgpu_c.OpaquePtr,
  r : Float,
  g : Float,
  b : Float,
  a : Float,
) -> Bool = "gpui_native_begin"

///|
extern "C" fn native_draw(
  ctx : @wgpu_c.OpaquePtr,
  binding : Int32,
  texture : @wgpu_c.OpaquePtr,
  start : Int32,
  count : Int32,
) = "gpui_native_draw"

///|
extern "C" fn native_end(ctx : @wgpu_c.OpaquePtr) -> UInt32 = "gpui_native_end"

///|
priv struct NativePage {
  texture : @wgpu_c.OpaquePtr
  version : Int32
}

///|
/// Metal 和 D3D11 共享图元编码、图集和批次顺序。原生层管理设备及交换链，
/// 纹理由这里按图集身份和页版本管理。
priv struct NativeRenderer {
  ctx : @wgpu_c.OpaquePtr
  mut width : UInt32
  mut height : UInt32
  staging : InstanceData
  mut atlas : @scene.Atlas?
  pages : Array[NativePage]
  colors : Array[NativePage]
  images : @hashmap.HashMap[Int32, @wgpu_c.OpaquePtr]
}

///|
fn NativeRenderer::create(
  window : UInt64,
  width : UInt32,
  height : UInt32,
) -> NativeRenderer raise {
  let ctx = native_new(@wgpu_c.opaque_ptr_from_u64(window))
  guard !@wgpu_c.opaque_ptr_is_null(ctx) else {
    fail("创建原生 GPU 渲染器失败")
  }
  let renderer : NativeRenderer = {
    ctx,
    width: 0U,
    height: 0U,
    staging: { data: FixedArray::make(0, 0.0), pos: 0, },
    atlas: None,
    pages: [],
    colors: [],
    images: @hashmap.HashMap([]),
  }
  errdefer native_release(ctx)
  renderer.resize(width, height)
  renderer
}

///|
/// 零尺寸时暂停绘制。
fn NativeRenderer::resize(
  self : NativeRenderer,
  width : UInt32,
  height : UInt32,
) -> Unit raise {
  if width != 0U && height != 0U && !native_resize(self.ctx, width, height) {
    fail("调整 GPU 绘制区失败")
  }
  self.width = width
  self.height = height
}

///|
fn NativeRenderer::clear_textures(self : NativeRenderer) -> Unit {
  for pages in [self.pages, self.colors] {
    for page in pages {
      native_drop_texture(page.texture)
    }
    pages.clear()
  }
  for texture in self.images.values() {
    native_drop_texture(texture)
  }
  self.images.clear()
  self.atlas = None
}

///|
/// 释放渲染器和图层，之后不能再使用该渲染器。
fn NativeRenderer::release(self : NativeRenderer) -> Unit {
  self.clear_textures()
  native_release(self.ctx)
}

///|
fn NativeRenderer::sync_pages(
  self : NativeRenderer,
  atlas : @scene.Atlas,
  color~ : Bool,
) -> Unit raise {
  let pages = if color { self.colors } else { self.pages }
  let count = if color { atlas.color_page_count() } else { atlas.page_count() }
  for page in 0..<count {
    let version = if color {
      atlas.color_page_version(page)
    } else {
      atlas.page_version(page)
    }
    if page < pages.length() && pages[page].version == version {
      continue
    }
    let (data, rows) = atlas.upload_pixels(page, color~)
    let texture = native_texture(
      self.ctx,
      atlas.page_size(),
      rows,
      if color {
        4
      } else {
        1
      },
      1,
    )
    guard !@wgpu_c.opaque_ptr_is_null(texture) &&
      native_write(self.ctx, texture, 0, data) else {
      native_drop_texture(texture)
      fail("上传 GPU 图集页失败")
    }
    if page == pages.length() {
      pages.push({ texture, version, })
    } else {
      native_drop_texture(pages[page].texture)
      pages[page] = { texture, version, }
    }
  }
}

///|
fn NativeRenderer::sync_images(
  self : NativeRenderer,
  scene : @scene.Scene,
  atlas : @scene.Atlas,
) -> Unit raise {
  if self.images.length() > 0 {
    let removed = self.images
      .keys()
      .filter(id => atlas.image(id) is None)
      .to_array()
    for id in removed {
      native_drop_texture(self.images.get(id).unwrap())
      self.images.remove(id)
    }
  }
  for sprite in scene.images() {
    let id = sprite.image
    if self.images.contains(id) {
      continue
    }
    guard atlas.image(id) is Some(image) else { continue }
    let texture = native_texture(
      self.ctx,
      image.width,
      image.height,
      4,
      image.levels.length(),
    )
    guard !@wgpu_c.opaque_ptr_is_null(texture) else {
      fail("创建 GPU 图片纹理失败")
    }
    for level, pixels in image.levels {
      guard native_write(self.ctx, texture, level, pixels) else {
        native_drop_texture(texture)
        fail("GPU 图片纹理尺寸不匹配")
      }
    }
    self.images.set(id, texture)
  }
}

///|
fn[T] NativeRenderer::upload_instances(
  self : NativeRenderer,
  binding : Int32,
  stride : Int32,
  items : ArrayView[T],
  encode : (InstanceData, ArrayView[T]) -> Unit,
) -> Unit raise {
  if items.is_empty() {
    return
  }
  let staging = self.staging
  staging.reset(items.length(), stride)
  encode(staging, items)
  guard native_instances(self.ctx, binding, staging.data, staging.pos) else {
    fail("创建 GPU 管线或实例缓冲失败，绑定号 \{binding}")
  }
}

///|
/// 在开始绘制之前准备好全部管线、实例和纹理。
fn NativeRenderer::draw(
  self : NativeRenderer,
  scene : @scene.Scene,
  atlas : @scene.Atlas,
  background : @scene.Rgba,
) -> Unit raise {
  if self.width == 0U || self.height == 0U {
    return
  }
  let ctx = self.ctx
  if @host.MACOS && !native_prepare(ctx) {
    fail("等待 Metal 命令缓冲失败")
  }
  self.upload_instances(1, QUAD_STRIDE, scene.quads(), encode_quads)
  self.upload_instances(2, SHADOW_STRIDE, scene.shadows(), encode_shadows)
  self.upload_instances(3, SPRITE_STRIDE, scene.sprites(), encode_sprites)
  self.upload_instances(
    4,
    POLY_SPRITE_STRIDE,
    scene.polychrome_sprites(),
    encode_poly_sprites,
  )
  self.upload_instances(5, IMAGE_STRIDE, scene.images(), encode_images)
  self.upload_instances(
    6,
    PATH_SPRITE_STRIDE,
    scene.path_sprites(),
    encode_path_sprites,
  )
  if !(self.atlas is Some(prev) && physical_equal(prev, atlas)) {
    self.clear_textures()
    self.atlas = Some(atlas)
  }
  self.sync_pages(atlas, color=false)
  self.sync_pages(atlas, color=true)
  self.sync_images(scene, atlas)
  guard native_begin(
    ctx,
    background.r,
    background.g,
    background.b,
    background.a,
  ) else {
    raise SurfaceAcquireFailed(@wgpu.SURFACE_GET_CURRENT_TEXTURE_STATUS_ERROR)
  }
  let none = @wgpu_c.null_opaque_ptr()
  draw_batches(scene, (kind, start, count) => {
    match kind {
      Quad => native_draw(ctx, 1, none, start, count)
      Shadow => native_draw(ctx, 2, none, start, count)
      MonochromeSprite(page) =>
        native_draw(ctx, 3, self.pages[page].texture, start, count)
      PolychromeSprite(page) =>
        native_draw(ctx, 4, self.colors[page].texture, start, count)
      Image(id) =>
        if self.images.get(id) is Some(texture) {
          native_draw(ctx, 5, texture, start, count)
        }
      PathSprite(page) =>
        native_draw(ctx, 6, self.pages[page].texture, start, count)
    }
  })
  let status = native_end(ctx)
  guard status == 0U else { raise SurfacePresentFailed(status) }
}
