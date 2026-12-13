///|
/// 不需要窗口：把 `scene` 画到 `width` x `height` 设备像素的 RGBA8 纹理上并读回。
/// 精灵引用的纹素来自 `atlas`。
///
/// 返回逐行紧密排列的 RGBA 字节（sRGB 编码、非预乘），行从上到下。
/// 用于截图测试和导出图片。
pub fn render_offscreen(
  scene : @scene.Scene,
  atlas : @scene.Atlas,
  background : @scene.Rgba,
  width : UInt32,
  height : UInt32,
) -> Bytes raise {
  let instance = @wgpu.Instance::create()
  defer instance.release()
  let adapter = instance.request_adapter_sync()
  defer adapter.release()
  let device = adapter.request_device_sync(instance)
  defer device.release()
  let format = @wgpu.TextureFormat::from_u32(@wgpu.TEXTURE_FORMAT_RGBA8_UNORM)
  let renderer = SceneRenderer::new(device, format)
  defer renderer.release()
  renderer.set_viewport(width, height)
  let texture = device.create_texture_u32(
    width,
    height,
    1U,
    @wgpu.TextureUsage::from_u64(
      @wgpu.TEXTURE_USAGE_RENDER_ATTACHMENT | @wgpu.TEXTURE_USAGE_COPY_SRC,
    ),
    @wgpu.TextureDimension::from_u32(@wgpu.TEXTURE_DIMENSION_2D),
    format,
  )
  defer texture.release()
  let view = texture.create_view()
  defer view.release()
  // 纹理复制到缓冲区时，每行字节数必须按 256 对齐
  let row_bytes = width.reinterpret_as_int() * 4
  let padded_row_bytes = (row_bytes + 255) / 256 * 256
  let rows = height.reinterpret_as_int()
  let readback_size = (padded_row_bytes * rows).to_uint64()
  let readback = device.create_buffer(
    size=readback_size,
    usage=@wgpu.BufferUsage::from_u64(
      @wgpu.BUFFER_USAGE_MAP_READ | @wgpu.BUFFER_USAGE_COPY_DST,
    ),
  )
  defer readback.release()
  renderer.upload(scene, atlas)
  let encoder = device.create_command_encoder()
  defer encoder.release()
  renderer.encode(encoder, view, scene, background)
  encoder.copy_texture_to_buffer_rgba8(texture, readback, width, height)
  let commands = encoder.finish()
  defer commands.release()
  renderer.queue.submit_one(commands)
  let padded = readback.readback_or_raise(instance, 0UL, readback_size)
  if padded_row_bytes == row_bytes {
    return padded
  }
  let out = Buffer(capacity=row_bytes * rows)
  for row in 0..<rows {
    let start = row * padded_row_bytes
    out.write_bytesview(padded[start:start + row_bytes])
  }
  out.to_bytes()
}
