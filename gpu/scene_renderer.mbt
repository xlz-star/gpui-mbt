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
/// 把 Scene 画到任意颜色目标上：管线、全局参数和各类图元的实例缓冲。
/// 窗口渲染和离屏渲染共用。
priv struct SceneRenderer {
  device : @wgpu.Device
  queue : @wgpu.Queue
  /// 全局参数 uniform：视口尺寸（设备像素）。
  globals : @wgpu.Buffer
  quad_pipeline : @wgpu.RenderPipeline
  shadow_pipeline : @wgpu.RenderPipeline
  quads : InstanceBuffer
  shadows : InstanceBuffer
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
/// 上传实例数据，并在 `encoder` 里记录一个渲染通道：
/// 先用 `background` 清空 `target`，再按绘制顺序逐批画出图元。
fn SceneRenderer::encode(
  self : SceneRenderer,
  encoder : @wgpu.CommandEncoder,
  target : @wgpu.TextureView,
  scene : @scene.Scene,
  background : @scene.Rgba,
) -> Unit {
  let quads = scene.quads()
  let shadows = scene.shadows()
  self.staging.reset()
  encode_quads(self.staging, quads)
  self.quads.upload(
    self.device,
    self.queue,
    self.globals,
    self.staging.to_bytes(),
    quads.length(),
  )
  self.staging.reset()
  encode_shadows(self.staging, shadows)
  self.shadows.upload(
    self.device,
    self.queue,
    self.globals,
    self.staging.to_bytes(),
    shadows.length(),
  )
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
  self.quads.release()
  self.shadows.release()
  self.quad_pipeline.release()
  self.shadow_pipeline.release()
  self.globals.release()
  self.queue.release()
}
