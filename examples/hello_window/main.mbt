///|
struct App {
  mut window : @macos.Window?
  mut renderer : @gpu.Renderer?
  ui : @ui.Window
  showcase : @showcase.Showcase
}

///|
fn physical_u32(value : Int32) -> UInt32 {
  if value <= 0 {
    0U
  } else {
    value.reinterpret_as_uint()
  }
}

///|
fn App::fail(
  self : App,
  event_loop : @macos.ActiveEventLoop,
  err : Error,
) -> Unit {
  println("gpui-mbt: \{err}")
  self.shutdown(event_loop)
}

///|
fn App::shutdown(self : App, event_loop : @macos.ActiveEventLoop) -> Unit {
  if self.renderer is Some(renderer) {
    renderer.release()
    self.renderer = None
  }
  self.window = None
  event_loop.exit()
}

///|
fn App::sync_size(self : App, window : @macos.Window) -> Unit raise {
  guard self.renderer is Some(renderer) else { return }
  let size = window.surface_size()
  renderer.resize(physical_u32(size.width()), physical_u32(size.height()))
  window.request_redraw()
}

///|
impl @macos.ApplicationHandler for App with fn can_create_surfaces(
  self,
  event_loop,
) {
  let attrs = @core.WindowAttributes::default()
    .with_title("gpui-mbt")
    .with_surface_size(
      @dpi.LogicalSize::LogicalSize(
        @showcase.width.to_double(),
        @showcase.height.to_double(),
      ).into_size(),
    )
  let window = event_loop.try_create_window(attrs) catch {
    err => return self.fail(event_loop, err)
  }
  let size = window.surface_size()
  let renderer = @gpu.Renderer::new(
    window,
    physical_u32(size.width()),
    physical_u32(size.height()),
  ) catch {
    err => return self.fail(event_loop, err)
  }
  self.window = Some(window)
  self.renderer = Some(renderer)
  window.request_redraw()
}

///|
impl @macos.ApplicationHandler for App with fn window_event(
  self,
  event_loop,
  _window_id,
  event,
) {
  guard self.window is Some(window) else { return }
  match event {
    CloseRequested => self.shutdown(event_loop)
    SurfaceResized(_) | ScaleFactorChanged(_, _) =>
      self.sync_size(window) catch {
        err => self.fail(event_loop, err)
      }
    RedrawRequested => {
      guard self.renderer is Some(renderer) else { return }
      let scale = Float::from_double(window.scale_factor())
      let size = window.surface_size()
      self.ui.draw(
        @ui.view(self.showcase),
        Float::from_int(size.width()) / scale,
        Float::from_int(size.height()) / scale,
        scale,
      )
      window.pre_present_notify()
      renderer.draw(self.ui.scene(), self.ui.atlas(), @showcase.background) catch {
        err => self.fail(event_loop, err)
      }
    }
    _ => ()
  }
}

///|
fn main {
  let text = @text.TextSystem::new()
  if text.load_system_fonts() == 0 {
    println("gpui-mbt: 没有找到系统字体，文字不会显示")
  }
  let event_loop = @macos.EventLoop::EventLoop()
  event_loop.run_app({
    window: None,
    renderer: None,
    ui: @ui.Window::new(text),
    showcase: @showcase.Showcase::new(),
  })
}
