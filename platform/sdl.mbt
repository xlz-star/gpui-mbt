///|
#borrow(title)
extern "C" fn sdl_open(title : Bytes, width : Float, height : Float) -> Bytes = "gpui_sdl_open"

///|
extern "C" fn sdl_close() = "gpui_sdl_close"

///|
#borrow(handles)
extern "C" fn sdl_handles(handles : FixedArray[UInt64]) = "gpui_sdl_handles"

///|
#borrow(size)
extern "C" fn sdl_size(size : FixedArray[Int32]) -> Float = "gpui_sdl_size"

///|
extern "C" fn sdl_now() -> Double = "gpui_sdl_now"

///|
extern "C" fn sdl_dark() -> Bool = "gpui_sdl_dark"

///|
extern "C" fn sdl_focused() -> Bool = "gpui_sdl_focused"

///|
extern "C" fn sdl_reduce_motion() -> Bool = "gpui_sdl_reduce_motion"

///|
extern "C" fn sdl_cursor(icon : Int32) = "gpui_sdl_cursor"

///|
extern "C" fn sdl_ime(enabled : Bool) = "gpui_sdl_ime"

///|
extern "C" fn sdl_ime_area(x : Float, y : Float, w : Float, h : Float) = "gpui_sdl_ime_area"

///|
#borrow(fields, coords)
extern "C" fn sdl_event(
  timeout : Int32,
  fields : FixedArray[Int32],
  coords : FixedArray[Float],
) -> Int32 = "gpui_sdl_event"

///|
extern "C" fn sdl_text() -> Bytes = "gpui_sdl_text"

///|
extern "C" fn sdl_clipboard() -> Bytes = "gpui_sdl_clipboard"

///|
#borrow(text)
extern "C" fn sdl_copy(text : Bytes) = "gpui_sdl_copy"

///|
priv struct DesktopSurface {
  window : @windowing.RawWindowHandle
  display : @windowing.RawDisplayHandle
}

///|
impl @windowing.WindowHandleProvider for DesktopSurface with fn raw_window_handle(
  self,
) {
  self.window
}

///|
impl @windowing.DisplayHandleProvider for DesktopSurface with fn raw_display_handle(
  self,
) {
  self.display
}

///|
impl @windowing.HasWindowHandle for DesktopSurface with fn window_handle(self) {
  @windowing.WindowHandle::from_provider(self)
}

///|
impl @windowing.HasDisplayHandle for DesktopSurface with fn display_handle(self) {
  @windowing.DisplayHandle::from_provider(self)
}

///|
fn desktop_surface() -> DesktopSurface raise {
  let h = FixedArray::make(4, 0UL)
  sdl_handles(h)
  guard h[1] != 0UL && h[2] != 0UL else {
    fail("SDL 没有提供 Win32、Wayland 或 X11 窗口句柄")
  }
  match h[0] {
    1UL =>
      {
        window: Win32(@windowing.Win32WindowHandle::new(h[1], hinstance=h[2])),
        display: Windows(@windowing.WindowsDisplayHandle::new()),
      }
    2UL =>
      {
        window: Wayland(@windowing.WaylandWindowHandle::new(h[1])),
        display: Wayland(@windowing.WaylandDisplayHandle::new(h[2])),
      }
    _ =>
      {
        window: Xlib(@windowing.XlibWindowHandle::new(h[1])),
        display: Xlib(
          @windowing.XlibDisplayHandle::new(Some(h[2]), h[3].to_int()),
        ),
      }
  }
}

///|
// SDL 的编辑选区按 Unicode 码点计数，输入框用 UTF-16 偏移。
fn editing_range(
  text : String,
  start : Int32,
  length : Int32,
) -> (Int32, Int32)? {
  if start < 0 {
    return None
  }
  let mut units = 0
  let mut begin = 0
  let mut index = 0
  for ch in text {
    if index >= start + length.max(0) {
      break
    }
    units += if ch.to_int() > 0xffff { 2 } else { 1 }
    if index < start {
      begin = units
    }
    index += 1
  }
  Some((begin, units))
}

///|
priv struct DesktopInput {
  fields : FixedArray[Int32]
  coords : FixedArray[Float]
  mut cursor : @ui.CursorStyle
  mut editing : Bool
  mut composing : Bool
  mut area : @scene.Bounds?
  mut files : Array[String]
}

///|
fn DesktopInput::sync(self : DesktopInput, window : @ui.Window) -> Unit {
  let cursor = window.cursor_style()
  if cursor != self.cursor {
    self.cursor = cursor
    sdl_cursor(
      match cursor {
        Arrow => 0
        Pointer => 1
        Text => 2
        ResizeColumn => 3
        ResizeRow => 4
      },
    )
  }
  let editing = window.accepts_text_input() && window.is_active()
  if window.take_ime_reset() && self.editing {
    sdl_ime(false)
    self.editing = false
    self.composing = false
  }
  if self.editing != editing {
    self.editing = editing
    self.composing = false
    self.area = None
    sdl_ime(editing)
  }
  if editing &&
    window.ime_cursor_bounds() is Some(area) &&
    self.area != Some(area) {
    self.area = Some(area)
    sdl_ime_area(area.x, area.y, area.width, area.height)
  }
}

///|
fn DesktopInput::dispatch(
  self : DesktopInput,
  kind : Int32,
  window : @ui.Window,
) -> Unit {
  let i = self.fields
  let p = self.coords
  let position : @ui.Point = { x: p[0], y: p[1], }
  let modifiers = window.modifiers()
  match kind {
    4 | 5 => {
      if kind == 4 {
        window.app().set_system_reduce_motion(sdl_reduce_motion())
      }
      if kind == 5 {
        window.set_modifiers(@ui.Modifiers::none())
      }
      window.set_active(kind == 4)
    }
    6 => window.set_appearance(if sdl_dark() { Dark } else { Light })
    7 => window.mouse_exited()
    8 => window.dispatch_mouse_event(Move({ position, modifiers, }))
    9 | 10 => {
      let button : @ui.MouseButton = match i[1] {
        1 => Left
        2 => Middle
        3 => Right
        _ => Other
      }
      window.dispatch_mouse_event(
        if kind == 9 {
          Down({ position, button, modifiers, })
        } else {
          Up({ position, button, modifiers, })
        },
      )
    }
    11 =>
      window.dispatch_mouse_event(
        ScrollWheel({
          position,
          delta_x: p[2],
          delta_y: p[3],
          modifiers,
          precise: false,
          touch_phase: Moved,
        }),
      )
    12 | 13 => {
      let mods : @ui.Modifiers = {
        control: (i[0] & 1) != 0,
        alt: (i[0] & 2) != 0,
        shift: (i[0] & 4) != 0,
        platform: (i[0] & 8) != 0,
      }
      window.set_modifiers(mods)
      // 组字键由输入法处理。普通按键只分发动作，实际字符只从 TEXT_INPUT 提交一次。
      if kind == 12 && !self.composing {
        let key = @utf8.decode_lossy(sdl_text()).to_lower()
        window.dispatch_key_down({
          keystroke: { modifiers: mods, key, key_char: None, },
          is_held: i[1] != 0,
        })
        |> ignore
      }
    }
    14 => {
      self.composing = false
      window.dispatch_ime_commit(@utf8.decode_lossy(sdl_text()))
    }
    15 => {
      let text = @utf8.decode_lossy(sdl_text())
      self.composing = !text.is_empty()
      window.dispatch_ime_preedit(text, editing_range(text, i[1], i[2]))
    }
    16 => {
      self.files = []
      window.dispatch_file_drop(Entered(paths=[], position~))
    }
    17 => window.dispatch_file_drop(Pending(position~))
    18 => self.files.push(@utf8.decode_lossy(sdl_text()))
    19 =>
      if self.files.is_empty() {
        window.dispatch_file_drop(Exited)
      } else {
        window.dispatch_file_drop(Submit(paths=self.files, position~))
      }
    _ => ()
  }
}

///|
fn wait_ms(app : @ui.App, window : @ui.Window, visible : Bool) -> Int32 {
  if visible && window.is_dirty() {
    return 0
  }
  let frame = if visible { window.next_frame_at() } else { None }
  let at = match (frame, app.next_timer_at()) {
    (Some(a), Some(b)) => Some(a.min(b))
    (Some(a), None) => Some(a)
    (None, b) => b
  }
  match at {
    None => -1
    Some(at) => (at - sdl_now()).ceil().max(0.0).min(2147483647.0).to_int()
  }
}

///|
fn run_sdl(
  app : @ui.App,
  options : WindowOptions,
  init : (@ui.Window, @ui.App) -> Unit,
) -> Unit raise {
  let error = sdl_open(c_string(options.title), options.width, options.height)
  if error.length() != 0 {
    fail(@utf8.decode_lossy(error))
  }
  defer sdl_close()
  let size = FixedArray::make(2, 0)
  let mut scale = sdl_size(size)
  let renderer = @gpu.Renderer::new(
    desktop_surface(),
    physical_u32(size[0]),
    physical_u32(size[1]),
  )
  defer renderer.release()
  app.set_clock(sdl_now)
  app.set_clipboard(
    () => {
      let bytes = sdl_clipboard()
      if bytes.is_empty() {
        None
      } else {
        Some(@utf8.decode_lossy(bytes))
      }
    },
    text => sdl_copy(c_string(text)),
  )
  app.set_clipboard_media(image=clipboard_image, files=clipboard_files)
  app.set_desktop(notify~, badge=set_dock_badge, attention=critical => {
    request_user_attention(critical~)
  })
  app.set_system_reduce_motion(sdl_reduce_motion())
  app.set_system_layout_direction(
    @ui.LayoutDirection::from_locale(preferred_language()),
  )
  let window = @ui.Window::new(app)
  window.set_active(sdl_focused())
  window.set_appearance(if sdl_dark() { Dark } else { Light })
  app.update(() => init(window, app))
  let input : DesktopInput = {
    fields: FixedArray::make(3, 0),
    coords: FixedArray::make(4, 0.0),
    cursor: Arrow,
    editing: false,
    composing: false,
    area: None,
    files: [],
  }
  let mut expose = true
  let mut timeout = 0
  let trace : LatencyTrace? = if @env.get_env_var("GPUI_MBT_TRACE_LATENCY")
    is Some(_) {
    Some({ pending: None, samples: [], })
  } else {
    None
  }
  while true {
    // 合并一批连续事件，限制每批数量以免持续移动鼠标饿死绘制和定时器。
    for _ in 0..<128 {
      let kind = sdl_event(timeout, input.fields, input.coords)
      timeout = 0
      match kind {
        0 => break
        2 => return
        3 => expose = true
        _ => {
          let dirty = window.is_dirty()
          input.dispatch(kind, window)
          if trace is Some(t) &&
            kind >= 8 &&
            !dirty &&
            window.is_dirty() &&
            t.pending is None {
            t.pending = Some(sdl_now())
          }
        }
      }
    }
    app.poll_background() |> ignore
    if expose {
      scale = sdl_size(size)
      renderer.resize(physical_u32(size[0]), physical_u32(size[1]))
      input.area = None
    }
    let visible = size[0] > 0 && size[1] > 0
    if visible {
      window.advance_time() |> ignore
      if expose || window.is_dirty() {
        window.render_root(
          Float::from_int(size[0]) / scale,
          Float::from_int(size[1]) / scale,
          scale,
        )
        |> ignore
        let rendered = sdl_now()
        renderer.draw(window.scene(), window.atlas(), options.background)
        if trace is Some(t) && t.pending is Some(start) {
          t.pending = None
          t.samples.push((rendered - start, sdl_now() - start))
          if t.samples.length() % latency_report_every == 0 {
            t.report()
          }
        }
      }
    }
    input.sync(window)
    expose = false
    timeout = wait_ms(app, window, visible)
  }
}
