///|
/// 某一类图元的实例数据：一块 storage buffer 和引用它的绑定组。
/// 容量不够时按 2 倍扩容并重建绑定组。
priv struct InstanceBuffer {
  layout : @wgpu.BindGroupLayout
  binding : UInt32
  stride : Int32
  mut capacity : Int32
  mut buffer : @wgpu.Buffer
  mut bind_group : @wgpu.BindGroup
}

///|
const INITIAL_INSTANCE_CAPACITY : Int32 = 256

///|
fn create_instance_storage(
  device : @wgpu.Device,
  globals : @wgpu.Buffer,
  layout : @wgpu.BindGroupLayout,
  binding : UInt32,
  size : Int32,
) -> (@wgpu.Buffer, @wgpu.BindGroup) {
  let buffer = device.create_buffer(
    size=size.to_uint64(),
    usage=@wgpu.BufferUsage::from_u64(
      @wgpu.BUFFER_USAGE_STORAGE | @wgpu.BUFFER_USAGE_COPY_DST,
    ),
  )
  let builder = @wgpu.BindGroupBuilder::new(max_entries=2UL)
  builder.add_buffer(0U, globals) |> ignore
  builder.add_buffer(binding, buffer) |> ignore
  (buffer, builder.finish(device, layout))
}

///|
fn InstanceBuffer::new(
  device : @wgpu.Device,
  globals : @wgpu.Buffer,
  layout : @wgpu.BindGroupLayout,
  binding : UInt32,
  stride : Int32,
) -> InstanceBuffer {
  let capacity = INITIAL_INSTANCE_CAPACITY
  let (buffer, bind_group) = create_instance_storage(
    device,
    globals,
    layout,
    binding,
    capacity * stride,
  )
  { layout, binding, stride, capacity, buffer, bind_group, }
}

///|
/// 上传 `count` 个实例的数据，必要时扩容。
fn InstanceBuffer::upload(
  self : InstanceBuffer,
  device : @wgpu.Device,
  queue : @wgpu.Queue,
  globals : @wgpu.Buffer,
  data : Bytes,
  count : Int32,
) -> Unit {
  if count == 0 {
    return
  }
  if count > self.capacity {
    let mut capacity = self.capacity
    while capacity < count {
      capacity = capacity * 2
    }
    self.bind_group.release()
    self.buffer.release()
    let (buffer, bind_group) = create_instance_storage(
      device,
      globals,
      self.layout,
      self.binding,
      capacity * self.stride,
    )
    self.capacity = capacity
    self.buffer = buffer
    self.bind_group = bind_group
  }
  queue.write_buffer(self.buffer, 0UL, data)
}

///|
fn InstanceBuffer::release(self : InstanceBuffer) -> Unit {
  self.bind_group.release()
  self.buffer.release()
  self.layout.release()
}

///|
fn create_pipeline(
  device : @wgpu.Device,
  shader : @wgpu.ShaderModule,
  format : @wgpu.TextureFormat,
  vs_entry : String,
  fs_entry : String,
) -> @wgpu.RenderPipeline raise {
  let builder = @wgpu.RenderPipelineDescBuilder::new(shader)
  defer builder.free()
  builder.set_entry_points(vs_entry, fs_entry)
  builder.set_color_target_format(format)
  builder.enable_alpha_blend()
  builder.set_topology_u32(@wgpu.PRIMITIVE_TOPOLOGY_TRIANGLE_STRIP)
  builder.create_pipeline(device)
}

///|
/// 图集一页在 GPU 上的副本。`version` 落后于图集时整页重新上传。
///
/// 管线用自动布局，绑定组只能配创建它的那条管线的布局，所以单通道页另有一个
/// 给路径精灵管线用的绑定组（`path_bind_group`），指向同一张纹理。
priv struct AtlasTexture {
  texture : @wgpu.Texture
  view : @wgpu.TextureView
  bind_group : @wgpu.BindGroup
  path_bind_group : @wgpu.BindGroup?
  mut version : Int32
}

///|
fn AtlasTexture::release(self : AtlasTexture) -> Unit {
  self.bind_group.release()
  if self.path_bind_group is Some(group) {
    group.release()
  }
  self.view.release()
  self.texture.release()
}

///|
/// 一张图片在 GPU 上的纹理（带全部 mip 层）和绑定组。
priv struct ImageTexture {
  texture : @wgpu.Texture
  view : @wgpu.TextureView
  bind_group : @wgpu.BindGroup
}

///|
fn ImageTexture::release(self : ImageTexture) -> Unit {
  self.bind_group.release()
  self.view.release()
  self.texture.release()
}

///|
/// 把 Scene 画到任意颜色目标上：管线、全局参数、各类图元的实例缓冲和图集纹理。
/// 窗口渲染和离屏渲染共用。
priv struct SceneRenderer {
  device : @wgpu.Device
  queue : @wgpu.Queue
  /// 全局参数 uniform：视口尺寸（设备像素）。
  globals : @wgpu.Buffer
  quad_pipeline : @wgpu.RenderPipeline
  shadow_pipeline : @wgpu.RenderPipeline
  sprite_pipeline : @wgpu.RenderPipeline
  path_sprite_pipeline : @wgpu.RenderPipeline
  poly_sprite_pipeline : @wgpu.RenderPipeline
  image_pipeline : @wgpu.RenderPipeline
  quads : InstanceBuffer
  shadows : InstanceBuffer
  sprites : InstanceBuffer
  path_sprites : InstanceBuffer
  poly_sprites : InstanceBuffer
  images : InstanceBuffer
  atlas_layout : @wgpu.BindGroupLayout
  path_atlas_layout : @wgpu.BindGroupLayout
  atlas_textures : Array[AtlasTexture]
  color_atlas_layout : @wgpu.BindGroupLayout
  color_atlas_textures : Array[AtlasTexture]
  image_layout : @wgpu.BindGroupLayout
  /// 三线性过滤、边缘钳制的采样器，所有图片共用
  image_sampler : @wgpu.Sampler
  /// 按图集里的图片编号；图集移除图片后在下一次同步时释放
  image_textures : @hashmap.HashMap[Int32, ImageTexture]
  /// 编码实例数据的暂存区，跨帧复用。
  staging : @buffer.Buffer
}

///|
/// `format` 必须是非 sRGB 格式：颜色按 sRGB 编码值直接写入和混合。
fn SceneRenderer::new(
  device : @wgpu.Device,
  format : @wgpu.TextureFormat,
) -> SceneRenderer raise {
  let shader = device.create_shader_module_wgsl(shaders_wgsl)
  defer shader.release()
  let quad_pipeline = create_pipeline(
    device, shader, format, "vs_quad", "fs_quad",
  )
  let shadow_pipeline = create_pipeline(
    device, shader, format, "vs_shadow", "fs_shadow",
  )
  let sprite_pipeline = create_pipeline(
    device, shader, format, "vs_sprite", "fs_sprite",
  )
  let path_sprite_pipeline = create_pipeline(
    device, shader, format, "vs_path_sprite", "fs_path_sprite",
  )
  let poly_sprite_pipeline = create_pipeline(
    device, shader, format, "vs_poly_sprite", "fs_poly_sprite",
  )
  let image_pipeline = create_pipeline(
    device, shader, format, "vs_image", "fs_image",
  )
  let globals = device.create_buffer(
    size=16UL,
    usage=@wgpu.BufferUsage::from_u64(
      @wgpu.BUFFER_USAGE_UNIFORM | @wgpu.BUFFER_USAGE_COPY_DST,
    ),
  )
  {
    device,
    queue: device.queue(),
    globals,
    quad_pipeline,
    shadow_pipeline,
    sprite_pipeline,
    path_sprite_pipeline,
    poly_sprite_pipeline,
    image_pipeline,
    // 管线用自动布局，各自的第 0 组布局只包含该着色器用到的绑定
    quads: InstanceBuffer::new(
      device,
      globals,
      quad_pipeline.get_bind_group_layout(0U),
      1U,
      QUAD_STRIDE,
    ),
    shadows: InstanceBuffer::new(
      device,
      globals,
      shadow_pipeline.get_bind_group_layout(0U),
      2U,
      SHADOW_STRIDE,
    ),
    sprites: InstanceBuffer::new(
      device,
      globals,
      sprite_pipeline.get_bind_group_layout(0U),
      3U,
      SPRITE_STRIDE,
    ),
    path_sprites: InstanceBuffer::new(
      device,
      globals,
      path_sprite_pipeline.get_bind_group_layout(0U),
      6U,
      PATH_SPRITE_STRIDE,
    ),
    poly_sprites: InstanceBuffer::new(
      device,
      globals,
      poly_sprite_pipeline.get_bind_group_layout(0U),
      4U,
      POLY_SPRITE_STRIDE,
    ),
    images: InstanceBuffer::new(
      device,
      globals,
      image_pipeline.get_bind_group_layout(0U),
      5U,
      IMAGE_STRIDE,
    ),
    atlas_layout: sprite_pipeline.get_bind_group_layout(1U),
    path_atlas_layout: path_sprite_pipeline.get_bind_group_layout(1U),
    atlas_textures: [],
    color_atlas_layout: poly_sprite_pipeline.get_bind_group_layout(1U),
    color_atlas_textures: [],
    image_layout: image_pipeline.get_bind_group_layout(1U),
    image_sampler: device.create_sampler_linear_clamp(),
    image_textures: @hashmap.HashMap([]),
    staging: Buffer(capacity=INITIAL_INSTANCE_CAPACITY * QUAD_STRIDE),
  }
}

///|
/// 更新视口尺寸（设备像素）。
fn SceneRenderer::set_viewport(
  self : SceneRenderer,
  width : UInt32,
  height : UInt32,
) -> Unit {
  let staging = self.staging
  staging.reset()
  write_vec4(
    staging,
    Float::from_uint(width),
    Float::from_uint(height),
    0.0,
    0.0,
  )
  self.queue.write_buffer(self.globals, 0UL, staging.to_bytes())
}

///|
/// 为图集新增的页创建纹理，并重新上传内容变化过的页；单通道页和彩色页分开。
fn SceneRenderer::sync_atlas(
  self : SceneRenderer,
  atlas : @scene.Atlas,
) -> Unit {
  self.sync_pages(
    self.atlas_textures,
    self.atlas_layout,
    Some(self.path_atlas_layout),
    atlas.page_size(),
    atlas.page_count(),
    page => atlas.page_version(page),
    page => atlas.page_pixels(page),
    @wgpu.TEXTURE_FORMAT_R8_UNORM,
    1U,
  )
  self.sync_pages(
    self.color_atlas_textures,
    self.color_atlas_layout,
    None,
    atlas.page_size(),
    atlas.color_page_count(),
    page => atlas.color_page_version(page),
    page => atlas.color_page_pixels(page),
    @wgpu.TEXTURE_FORMAT_RGBA8_UNORM,
    4U,
  )
}

///|
fn SceneRenderer::sync_pages(
  self : SceneRenderer,
  textures : Array[AtlasTexture],
  layout : @wgpu.BindGroupLayout,
  path_layout : @wgpu.BindGroupLayout?,
  page_size : Int32,
  page_count : Int32,
  version : (Int32) -> Int32,
  pixels : (Int32) -> Bytes,
  format : UInt32,
  bytes_per_pixel : UInt32,
) -> Unit {
  let size = page_size.reinterpret_as_uint()
  for _ in textures.length()..<page_count {
    let texture = self.device.create_texture_u32(
      size,
      size,
      1U,
      @wgpu.TextureUsage::from_u64(
        @wgpu.TEXTURE_USAGE_TEXTURE_BINDING | @wgpu.TEXTURE_USAGE_COPY_DST,
      ),
      @wgpu.TextureDimension::from_u32(@wgpu.TEXTURE_DIMENSION_2D),
      @wgpu.TextureFormat::from_u32(format),
    )
    let view = texture.create_view()
    let builder = @wgpu.BindGroupBuilder::new(max_entries=1UL)
    builder.add_texture_view(0U, view) |> ignore
    let bind_group = builder.finish(self.device, layout)
    let path_bind_group = match path_layout {
      Some(path_layout) => {
        let builder = @wgpu.BindGroupBuilder::new(max_entries=1UL)
        builder.add_texture_view(0U, view) |> ignore
        Some(builder.finish(self.device, path_layout))
      }
      None => None
    }
    // 版本 -1 保证新页在下面的循环里一定会上传
    textures.push({ texture, view, bind_group, path_bind_group, version: -1, })
  }
  for page, gpu in textures {
    let current = version(page)
    if gpu.version != current {
      self.queue.write_texture_2d_bytes_per_pixel(
        gpu.texture,
        size,
        size,
        bytes_per_pixel,
        pixels(page),
      )
      gpu.version = current
    }
  }
}

///|
/// 给图集里新登记的图片建纹理并上传全部 mip 层，释放已从图集移除的图片的纹理。
fn SceneRenderer::sync_images(
  self : SceneRenderer,
  atlas : @scene.Atlas,
) -> Unit {
  let live = atlas.image_ids()
  for id in live {
    if self.image_textures.contains(id) {
      continue
    }
    guard atlas.image(id) is Some(image) else { continue }
    let texture = self.device.create_texture_u32(
      image.width.reinterpret_as_uint(),
      image.height.reinterpret_as_uint(),
      1U,
      @wgpu.TextureUsage::from_u64(
        @wgpu.TEXTURE_USAGE_TEXTURE_BINDING | @wgpu.TEXTURE_USAGE_COPY_DST,
      ),
      @wgpu.TextureDimension::from_u32(@wgpu.TEXTURE_DIMENSION_2D),
      @wgpu.TextureFormat::from_u32(@wgpu.TEXTURE_FORMAT_RGBA8_UNORM),
      mip_level_count=image.levels.length().reinterpret_as_uint(),
    )
    for level, pixels in image.levels {
      let (w, h) = @scene.mip_size(image.width, image.height, level)
      self.queue.write_texture_2d_bytes_per_pixel_mip_layer(
        texture,
        level.reinterpret_as_uint(),
        0U,
        w.reinterpret_as_uint(),
        h.reinterpret_as_uint(),
        4U,
        pixels,
      )
    }
    let view = texture.create_view()
    let builder = @wgpu.BindGroupBuilder::new(max_entries=2UL)
    builder.add_texture_view(0U, view) |> ignore
    builder.add_sampler(1U, self.image_sampler) |> ignore
    let bind_group = builder.finish(self.device, self.image_layout)
    self.image_textures.set(id, { texture, view, bind_group, })
  }
  if self.image_textures.length() > live.length() {
    let removed = self.image_textures
      .keys()
      .filter(id => atlas.image(id) is None)
      .to_array()
    for id in removed {
      if self.image_textures.get(id) is Some(texture) {
        texture.release()
      }
      self.image_textures.remove(id)
    }
  }
}

///|
/// 上传实例数据和图集，并在 `encoder` 里记录一个渲染通道：
/// 先用 `background` 清空 `target`，再按绘制顺序逐批画出图元。
fn SceneRenderer::encode(
  self : SceneRenderer,
  encoder : @wgpu.CommandEncoder,
  target : @wgpu.TextureView,
  scene : @scene.Scene,
  atlas : @scene.Atlas,
  background : @scene.Rgba,
) -> Unit {
  let quads = scene.quads()
  self.staging.reset()
  encode_quads(self.staging, quads)
  self.quads.upload(
    self.device,
    self.queue,
    self.globals,
    self.staging.to_bytes(),
    quads.length(),
  )
  let shadows = scene.shadows()
  self.staging.reset()
  encode_shadows(self.staging, shadows)
  self.shadows.upload(
    self.device,
    self.queue,
    self.globals,
    self.staging.to_bytes(),
    shadows.length(),
  )
  let sprites = scene.sprites()
  self.staging.reset()
  encode_sprites(self.staging, sprites)
  self.sprites.upload(
    self.device,
    self.queue,
    self.globals,
    self.staging.to_bytes(),
    sprites.length(),
  )
  let path_sprites = scene.path_sprites()
  self.staging.reset()
  encode_path_sprites(self.staging, path_sprites)
  self.path_sprites.upload(
    self.device,
    self.queue,
    self.globals,
    self.staging.to_bytes(),
    path_sprites.length(),
  )
  let poly_sprites = scene.polychrome_sprites()
  self.staging.reset()
  encode_poly_sprites(self.staging, poly_sprites)
  self.poly_sprites.upload(
    self.device,
    self.queue,
    self.globals,
    self.staging.to_bytes(),
    poly_sprites.length(),
  )
  let images = scene.images()
  self.staging.reset()
  encode_images(self.staging, images)
  self.images.upload(
    self.device,
    self.queue,
    self.globals,
    self.staging.to_bytes(),
    images.length(),
  )
  self.sync_atlas(atlas)
  self.sync_images(atlas)
  let pass = encoder.begin_render_pass_color_clear(
    target,
    background.r,
    background.g,
    background.b,
    background.a,
  )
  for batch in scene.batches() {
    match batch.kind {
      Quad => {
        pass.set_pipeline(self.quad_pipeline)
        pass.set_bind_group(0U, self.quads.bind_group, [])
      }
      Shadow => {
        pass.set_pipeline(self.shadow_pipeline)
        pass.set_bind_group(0U, self.shadows.bind_group, [])
      }
      MonochromeSprite(page) => {
        pass.set_pipeline(self.sprite_pipeline)
        pass.set_bind_group(0U, self.sprites.bind_group, [])
        pass.set_bind_group(1U, self.atlas_textures[page].bind_group, [])
      }
      PathSprite(page) => {
        // 路径精灵和单色精灵用同一套单通道图集页，绑定组换成它自己管线的
        pass.set_pipeline(self.path_sprite_pipeline)
        pass.set_bind_group(0U, self.path_sprites.bind_group, [])
        // 单通道页创建时都配了路径精灵管线的绑定组
        pass.set_bind_group(
          1U,
          self.atlas_textures[page].path_bind_group.unwrap(),
          [],
        )
      }
      PolychromeSprite(page) => {
        pass.set_pipeline(self.poly_sprite_pipeline)
        pass.set_bind_group(0U, self.poly_sprites.bind_group, [])
        pass.set_bind_group(1U, self.color_atlas_textures[page].bind_group, [])
      }
      Image(id) => {
        // 场景引用了图集里没有的图片（已移除）：跳过这一批
        guard self.image_textures.get(id) is Some(texture) else { continue }
        pass.set_pipeline(self.image_pipeline)
        pass.set_bind_group(0U, self.images.bind_group, [])
        pass.set_bind_group(1U, texture.bind_group, [])
      }
    }
    pass.draw(
      4U,
      batch.len.reinterpret_as_uint(),
      0U,
      batch.start.reinterpret_as_uint(),
    )
  }
  pass.end()
  pass.release()
}

///|
fn SceneRenderer::release(self : SceneRenderer) -> Unit {
  for texture in self.atlas_textures {
    texture.release()
  }
  for texture in self.color_atlas_textures {
    texture.release()
  }
  for texture in self.image_textures.values() {
    texture.release()
  }
  self.image_sampler.release()
  self.image_layout.release()
  self.atlas_layout.release()
  self.path_atlas_layout.release()
  self.color_atlas_layout.release()
  self.quads.release()
  self.shadows.release()
  self.sprites.release()
  self.path_sprites.release()
  self.poly_sprites.release()
  self.images.release()
  self.quad_pipeline.release()
  self.shadow_pipeline.release()
  self.sprite_pipeline.release()
  self.path_sprite_pipeline.release()
  self.poly_sprite_pipeline.release()
  self.image_pipeline.release()
  self.globals.release()
  self.queue.release()
}
