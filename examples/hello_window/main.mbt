///|
/// 左键点击时循环切换的背景色（线性 RGB）。
let palette : Array[(Float, Float, Float)] = [
  (0.05, 0.07, 0.12),
  (0.10, 0.30, 0.55),
  (0.45, 0.12, 0.25),
  (0.10, 0.40, 0.20),
]

///|
struct App {
  mut window : @macos.Window?
  mut renderer : @gpu.Renderer?
  mut color : Int32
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
    .with_surface_size(@dpi.LogicalSize::LogicalSize(800.0, 600.0).into_size())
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
  println(
    "gpui-mbt: surface \{size.width()}x\{size.height()} format=\{renderer.format().raw}",
  )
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
    PointerButton(_, Pressed, _, _, Mouse(Left)) => {
      self.color = (self.color + 1) % palette.length()
      window.request_redraw()
    }
    RedrawRequested => {
      guard self.renderer is Some(renderer) else { return }
      let (r, g, b) = palette[self.color]
      window.pre_present_notify()
      renderer.clear(r, g, b, 1.0) catch {
        err => self.fail(event_loop, err)
      }
    }
    _ => ()
  }
}

///|
fn main {
  let event_loop = @macos.EventLoop::EventLoop()
  event_loop.run_app({ window: None, renderer: None, color: 0, })
}
