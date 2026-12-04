///|
/// 渲染器自身的错误；`wgpu_mbt` 已有类型的错误直接透传。
#derive(Debug)
pub suberror RendererError {
  /// `wgpu-native` 没能为 surface 选出纹理格式。
  SurfaceConfigureFailed
  /// 获取下一帧交换链纹理失败，附带 wgpu 状态码。
  SurfaceAcquireFailed(UInt32)
  /// 呈现帧失败，附带 wgpu 状态码。
  SurfacePresentFailed(UInt32)
}

///|
/// 持有 wgpu 设备，以及它要呈现到的窗口 surface。
struct Renderer {
  instance : @wgpu.Instance
  surface : @wgpu.Surface
  adapter : @wgpu.Adapter
  device : @wgpu.Device
  queue : @wgpu.Queue
  window_handle : @windowing.WindowHandle
  mut format : @wgpu.TextureFormat
  mut width : UInt32
  mut height : UInt32
}

///|
fn surface_usage() -> @wgpu.TextureUsage {
  @wgpu.TextureUsage::from_u64(@wgpu.TEXTURE_USAGE_RENDER_ATTACHMENT)
}

///|
/// 创建呈现到 `window` 的渲染器，绘制区为 `width` x `height` 物理像素。
pub fn[W : @windowing.HasWindowHandle + @windowing.HasDisplayHandle] Renderer::new(
  window : W,
  width : UInt32,
  height : UInt32,
) -> Renderer raise {
  let window_handle = @windowing.HasWindowHandle::window_handle(window)
  let instance = @wgpu.Instance::create()
  let surface = instance.create_surface_from_window(window)
  let adapter = instance.request_adapter_sync_options_surface_u32(
    surface,
    feature_level_u32=@wgpu.FEATURE_LEVEL_CORE,
  )
  let device = adapter.request_device_sync(instance)
  let renderer = {
    instance,
    surface,
    adapter,
    device,
    queue: device.queue(),
    window_handle,
    format: @wgpu.TextureFormat::from_u32(0U),
    width,
    height,
  }
  renderer.configure()
  renderer
}

///|
/// 按当前尺寸重新配置交换链。尺寸为 0（窗口最小化）时保持未配置，
/// 直到窗口重新可见。
fn Renderer::configure(self : Renderer) -> Unit raise {
  if self.width == 0U || self.height == 0U {
    return
  }
  // AppKit 下 surface 由 CAMetalLayer 承载，wgpu 不会自动调整它的尺寸；
  // 这里让它的 frame、缩放和 drawable 尺寸与视图保持一致。
  if self.window_handle.as_raw() is AppKit(_) {
    self.surface.sync_macos_window_handle(self.window_handle)
  }
  let format = self.surface.configure_default(
    self.adapter,
    self.device,
    self.width,
    self.height,
    surface_usage(),
  )
  guard format.raw != 0U else { raise SurfaceConfigureFailed }
  self.format = format
}

///|
/// 把绘制区调整为 `width` x `height` 物理像素。
pub fn Renderer::resize(
  self : Renderer,
  width : UInt32,
  height : UInt32,
) -> Unit raise {
  if width == self.width && height == self.height {
    return
  }
  self.width = width
  self.height = height
  self.configure()
}

///|
/// 为窗口 surface 协商出的纹理格式。
pub fn Renderer::format(self : Renderer) -> @wgpu.TextureFormat {
  self.format
}

///|
/// 用给定的线性 RGBA 颜色清空整个 surface 并呈现。
pub fn Renderer::clear(
  self : Renderer,
  r : Float,
  g : Float,
  b : Float,
  a : Float,
) -> Unit raise {
  if self.width == 0U || self.height == 0U {
    return
  }
  let texture = self.acquire()
  let view = texture.create_view()
  let encoder = self.device.create_command_encoder()
  let pass = encoder.begin_render_pass_color_clear(view, r, g, b, a)
  pass.end()
  pass.release()
  let commands = encoder.finish()
  self.queue.submit_one(commands)
  let status = self.surface.present()
  commands.release()
  encoder.release()
  view.release()
  texture.release()
  guard status == @wgpu.STATUS_SUCCESS else {
    raise SurfacePresentFailed(status)
  }
}

///|
/// 获取下一帧交换链纹理；surface 过期（改尺寸竞争、显示器变化）时
/// 重新配置并重试一次。
fn Renderer::acquire(self : Renderer) -> @wgpu.Texture raise {
  let first = self.surface.get_current_texture()
  let status = first.status()
  if status == @wgpu.SURFACE_GET_CURRENT_TEXTURE_STATUS_SUCCESS_OPTIMAL ||
    status == @wgpu.SURFACE_GET_CURRENT_TEXTURE_STATUS_SUCCESS_SUBOPTIMAL {
    let texture = first.take_texture()
    first.release()
    return texture
  }
  first.release()
  guard status == @wgpu.SURFACE_GET_CURRENT_TEXTURE_STATUS_OUTDATED ||
    status == @wgpu.SURFACE_GET_CURRENT_TEXTURE_STATUS_LOST else {
    raise SurfaceAcquireFailed(status)
  }
  self.configure()
  let retry = self.surface.get_current_texture()
  let retry_status = retry.status()
  guard retry_status == @wgpu.SURFACE_GET_CURRENT_TEXTURE_STATUS_SUCCESS_OPTIMAL ||
    retry_status == @wgpu.SURFACE_GET_CURRENT_TEXTURE_STATUS_SUCCESS_SUBOPTIMAL else {
    retry.release()
    raise SurfaceAcquireFailed(retry_status)
  }
  let texture = retry.take_texture()
  retry.release()
  texture
}

///|
/// 释放全部 GPU 资源，之后不能再使用该渲染器。
pub fn Renderer::release(self : Renderer) -> Unit {
  self.surface.unconfigure()
  self.queue.release()
  self.device.release()
  self.adapter.release()
  self.surface.release()
  self.instance.release()
}
