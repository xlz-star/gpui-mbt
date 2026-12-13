///|
/// 把原生渲染器的错误换成 `RendererError`，保持 `gpu` 对外的错误类型不变。
fn draw_native(
  native : @native_gpu.Renderer,
  scene : @scene.Scene,
  atlas : @scene.Atlas,
  background : @scene.Rgba,
) -> Unit raise {
  native.draw(scene, atlas, background) catch {
    @native_gpu.AcquireFailed =>
      raise SurfaceAcquireFailed(@wgpu.SURFACE_GET_CURRENT_TEXTURE_STATUS_ERROR)
    @native_gpu.PresentFailed(status) => raise SurfacePresentFailed(status)
    err => raise err
  }
}
