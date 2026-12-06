// 表格用的滚动条，移植自 gpui-kit 的 `scrollbar.rs`（Apache-2.0）：16 像素宽的
// 轨道，靠边画一个 6 像素宽的滑块，指到滑块上展开到 8 像素；三种显示方式
// （滚动时显示、指到时显示、一直显示）；点轨道跳到点击处，按住滑块拖动。
// 框架自带的纵向滚动条颜色固定、不能关，表格的两个方向都用这一个。

///|
/// 滚动条的显示方式。
#derive(Eq, Debug)
pub(all) enum ScrollbarMode {
  /// 滚动时显示，停下两秒后淡出（默认）
  Scrolling
  /// 鼠标指到滚动条上时显示
  Hover
  /// 一直显示
  Always
}

///|
/// 滚动条轨道的宽度。
let table_scrollbar_track : Float = 16.0

///|
/// 滑块的最小长度。
let table_scrollbar_min_thumb : Float = 48.0

///|
/// 滑块平时的宽度、指到或拖动时的宽度、离轨道边缘的距离。
let table_scrollbar_thumb : Float = 6.0

///|
let table_scrollbar_thumb_active : Float = 8.0

///|
let table_scrollbar_inset : Float = 4.0

///|
/// 最后一次滚动之后保持显示的时间（毫秒）。
let table_scrollbar_idle : Double = 2000.0

///|
/// 淡入、淡出、滑块变宽的时长（毫秒）。
let table_scrollbar_enter : Double = 300.0

///|
let table_scrollbar_exit : Double = 500.0

///|
let table_scrollbar_expand : Double = 300.0

///|
/// 一个方向上滚动条的状态，跨帧保存。
priv struct TableScrollbarState {
  /// 鼠标在轨道上
  mut hovered : Bool
  /// 鼠标在滑块上
  mut thumb_hovered : Bool
  /// 正在拖动滑块
  mut dragging : Bool
  /// 拖动时按下点在滑块里的位置（沿滚动方向）
  mut grab : Float
  /// 上一帧的滚动偏移，变了就记下滚动时间
  mut last_offset : Float
  mut last_scroll_time : Double?
  /// 上一帧的不透明度：滚动条还看得见时，指到轨道上能让它继续显示
  mut opacity : Float
}

///|
fn TableScrollbarState::new() -> TableScrollbarState {
  {
    hovered: false,
    thumb_hovered: false,
    dragging: false,
    grab: 0.0,
    last_offset: 0.0,
    last_scroll_time: None,
    opacity: 0.0,
  }
}

///|
/// 滚动条这一帧要不要显示：一直显示、正在拖动、指到时显示的方式下鼠标在上面，
/// 或者刚滚动过。
fn table_scrollbar_wants_visible(
  mode : ScrollbarMode,
  hovered : Bool,
  dragging : Bool,
  last_scroll_time : Double?,
  now : Double,
) -> Bool {
  if mode == ScrollbarMode::Always || dragging {
    return true
  }
  if mode == ScrollbarMode::Hover && hovered {
    return true
  }
  match last_scroll_time {
    Some(t) => now - t < table_scrollbar_idle
    None => false
  }
}

///|
/// 已经显示着的滚动条，鼠标在轨道上时不让它淡出。
fn table_scrollbar_hover_keeps_visible(
  mode : ScrollbarMode,
  hovered : Bool,
  currently_visible : Bool,
) -> Bool {
  hovered &&
  (
    mode == ScrollbarMode::Hover ||
    (mode == ScrollbarMode::Scrolling && currently_visible)
  )
}

///|
/// 滑块的几何：绘制、点轨道、拖动用同一套。`length` 不含两端的边距，`travel`
/// 是滑块能移动的距离。偏移都是正数（内容向前滚过的距离）。
priv struct ThumbGeometry {
  origin : Float
  inset : Float
  length : Float
  travel : Float
  extent : Float
}

///|
fn ThumbGeometry::new(
  origin : Float,
  track_size : Float,
  viewport : Float,
  content : Float,
  inset : Float,
  min_length : Float,
) -> ThumbGeometry {
  let track = track_size.max(0.0)
  let logical = (viewport / content * track).max(min_length).min(track)
  let inset = inset.clamp(min=0.0, max=logical / 2.0)
  {
    origin,
    inset,
    length: logical - inset * 2.0,
    travel: track - logical,
    extent: content - viewport,
  }
}

///|
/// 滑块起点的位置。
fn ThumbGeometry::start(self : ThumbGeometry, offset : Float) -> Float {
  self.origin +
  self.inset +
  (offset / self.extent).clamp(min=0.0, max=1.0) * self.travel
}

///|
/// 鼠标在 `position`、抓着滑块里 `grab` 处时的滚动偏移。
fn ThumbGeometry::offset(
  self : ThumbGeometry,
  position : Float,
  grab : Float,
) -> Float {
  if self.travel <= 0.0 {
    return 0.0
  }
  self.extent *
  ((position - self.origin - self.inset - grab) / self.travel).clamp(
    min=0.0,
    max=1.0,
  )
}

///|
/// 表格的滚动条元素：绝对定位在父元素里，`inset` 是到四边的距离（没给的边是
/// `Auto`），`width`、`height` 是轨道大小，`Auto` 时由两侧的距离撑开。
priv struct TableScrollbar {
  vertical : Bool
  inset : @ui.Sides
  width : @ui.Length
  height : @ui.Length
  mode : ScrollbarMode
  state : TableScrollbarState
  /// 可视长度和内容长度（沿滚动方向）
  viewport : Float
  content : Float
  /// 当前的滚动偏移
  offset : Float
  /// 淡入淡出后的不透明度，滑块这一帧的宽度
  opacity : Float
  thumb_width : Float
  /// 这一帧是否在显示（点击、拖动只在显示时生效）
  visible : Bool
  set_offset : (Float, @ui.Window, @ui.App) -> Unit
  /// 状态变了需要重画
  notify : (@ui.App) -> Unit
  mut hitbox : @ui.HitboxId?
}

///|
fn TableScrollbar::scrollable(self : TableScrollbar) -> Bool {
  self.content > self.viewport + 0.001
}

///|
impl @ui.Element for TableScrollbar with fn request_layout(self, window) {
  let style = @ui.Style::new()
  style.position = Absolute
  style.inset = self.inset
  style.width = self.width
  style.height = self.height
  window.request_layout(style, [])
}

///|
/// 滑块的几何：沿滚动方向，轨道从 `bounds` 的起点开始。
fn TableScrollbar::geometry(
  self : TableScrollbar,
  bounds : @scene.Bounds,
) -> ThumbGeometry {
  let (origin, size) = if self.vertical {
    (bounds.y, bounds.height)
  } else {
    (bounds.x, bounds.width)
  }
  ThumbGeometry::new(
    origin,
    size,
    self.viewport,
    self.content,
    table_scrollbar_inset,
    table_scrollbar_min_thumb,
  )
}

///|
/// 滑块的绘制范围和可点击范围（点击范围按轨道宽度）。
fn TableScrollbar::thumb_bounds(
  self : TableScrollbar,
  bounds : @scene.Bounds,
  geometry : ThumbGeometry,
  width : Float,
) -> @scene.Bounds {
  let start = geometry.start(self.offset)
  let inset = geometry.inset
  if self.vertical {
    @scene.Bounds::new(
      bounds.right() - inset - width,
      start,
      width,
      geometry.length,
    )
  } else {
    @scene.Bounds::new(
      start,
      bounds.bottom() - inset - width,
      geometry.length,
      width,
    )
  }
}

///|
impl @ui.Element for TableScrollbar with fn prepaint(self, bounds, window) {
  if self.scrollable() {
    self.hitbox = Some(window.insert_hitbox(bounds))
  }
}

///|
impl @ui.Element for TableScrollbar with fn paint(self, bounds, window) {
  guard self.scrollable() && self.hitbox is Some(hitbox) else { return }
  let theme = Theme::global()
  let geometry = self.geometry(bounds)
  let fill = self.thumb_bounds(bounds, geometry, self.thumb_width)
  let grab_area = self.thumb_bounds(bounds, geometry, table_scrollbar_track)
  let hot = self.state.dragging || self.state.thumb_hovered
  let thumb_color = if hot {
    theme.tokens.scrollbar_thumb_hover.background
  } else {
    theme.tokens.scrollbar_thumb.background
  }
  if self.opacity > 0.0 {
    window.paint_quad(
      bounds,
      background=theme.colors.scrollbar.opacity(self.opacity),
    )
    let radius = theme.radius.min(fill.width / 2.0).min(fill.height / 2.0)
    window.paint_quad(
      fill,
      background=thumb_color.opacity(self.opacity),
      corner_radii=@scene.Corners::all(radius),
    )
  }
  let state = self.state
  let vertical = self.vertical
  let along = (p : @ui.Point) => if vertical { p.y } else { p.x }
  let thumb_start = if vertical { grab_area.y } else { grab_area.x }
  let visible = self.visible
  let mode = self.mode
  let set_offset = self.set_offset
  let notify = self.notify
  window.on_mouse_event((event, phase, window, app) => {
    match event {
      Down(e) =>
        if phase is Bubble &&
          e.button is Left &&
          visible &&
          window.is_hovered(hitbox) {
          window.stop_propagation()
          if grab_area.contains(e.position.x, e.position.y) {
            // 按在滑块上：记住抓的位置，之后随鼠标移动
            state.dragging = true
            state.grab = along(e.position) - thumb_start
            set_offset(
              geometry.offset(along(e.position), state.grab),
              window,
              app,
            )
          } else {
            // 按在轨道上：滑块中心跳到点击处
            set_offset(
              geometry.offset(along(e.position), geometry.length / 2.0),
              window,
              app,
            )
          }
          notify(app)
        }
      Move(e) => {
        let on_bar = window.is_hovered(hitbox)
        let mut changed = false
        let want_hover = on_bar && (mode == ScrollbarMode::Hover || visible)
        if state.hovered != want_hover {
          state.hovered = want_hover
          changed = true
        }
        let want_thumb = on_bar &&
          (mode == ScrollbarMode::Hover || visible) &&
          grab_area.contains(e.position.x, e.position.y)
        if state.thumb_hovered != want_thumb {
          state.thumb_hovered = want_thumb
          changed = true
        }
        if state.dragging {
          window.stop_propagation()
          set_offset(
            geometry.offset(along(e.position), state.grab),
            window,
            app,
          )
          changed = true
        }
        if changed {
          notify(app)
        }
      }
      Up(e) =>
        if phase is Bubble && e.button is Left && state.dragging {
          set_offset(
            geometry.offset(along(e.position), state.grab),
            window,
            app,
          )
          state.dragging = false
          notify(app)
        }
      _ => ()
    }
  })
}
