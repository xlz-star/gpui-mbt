///|
/// 纵向滚动位置。由调用方持有并跨帧保留，交给 `Div::overflow_y_scroll`。
struct ScrollHandle {
  /// 内容向上滚过的距离（逻辑像素），范围 [0, max_offset]。
  mut offset : Float
  /// 上一帧布局得到的最大滚动距离：内容高度减去可视高度。
  mut max_offset : Float
  /// 拖动滚动条时，按下点在滑块里的纵向位置；没在拖动时为 `None`。
  mut drag : Float?
  /// 虚拟列表用（见 `uniform_list`）：上一帧可视区域顶边在行内容里的位置减去
  /// 滚动偏移。还没画过时为 `None`，按负的上边框加上内边距算
  mut rows_view_top : Float?
}

///|
pub fn ScrollHandle::new() -> ScrollHandle {
  { offset: 0.0, max_offset: 0.0, drag: None, rows_view_top: None, }
}

///|
/// 正在拖动滚动条。
pub fn ScrollHandle::is_dragging(self : ScrollHandle) -> Bool {
  self.drag is Some(_)
}

///|
pub fn ScrollHandle::offset(self : ScrollHandle) -> Float {
  self.offset
}

///|
pub fn ScrollHandle::max_offset(self : ScrollHandle) -> Float {
  self.max_offset
}

///|
/// 滚动到 `offset`；超出范围的部分在下一帧布局后收回到 [0, max_offset]。
pub fn ScrollHandle::scroll_to(self : ScrollHandle, offset : Float) -> Unit {
  self.offset = offset.max(0.0)
}

///|
pub fn ScrollHandle::scroll_by(self : ScrollHandle, delta : Float) -> Unit {
  self.scroll_to(self.offset + delta)
}

///|
/// 悬停、按下或获得焦点时覆盖的外观。`text_color` 改的是本元素里继承下来的
/// 文字和图标颜色，里面自己设了颜色的元素不受影响。
#derive(Eq, Debug)
pub(all) struct StyleRefinement {
  mut background : @scene.Background?
  mut border_color : @scene.Rgba?
  mut text_color : @scene.Rgba?
}

///|
pub fn StyleRefinement::new() -> StyleRefinement {
  { background: None, border_color: None, text_color: None, }
}

///|
pub fn[B : @scene.IntoBackground] StyleRefinement::bg(
  self : StyleRefinement,
  color : B,
) -> StyleRefinement {
  self.background = Some(color.into_background())
  self
}

///|
pub fn StyleRefinement::border_color(
  self : StyleRefinement,
  color : @scene.Rgba,
) -> StyleRefinement {
  self.border_color = Some(color)
  self
}

///|
pub fn StyleRefinement::text_color(
  self : StyleRefinement,
  color : @scene.Rgba,
) -> StyleRefinement {
  self.text_color = Some(color)
  self
}

///|
/// 元素的交互设置：事件处理、状态样式、焦点和按键上下文。
priv struct Interactivity {
  mut id : String?
  /// 本帧预绘制时算出的全局元素编号
  mut global_id : String
  mut hitbox : HitboxId?
  mut cursor : CursorStyle?
  mut occlude : Bool
  mouse_down : Array[(MouseButton, (MouseDownEvent, Window, App) -> Unit)]
  mouse_up : Array[(MouseButton, (MouseUpEvent, Window, App) -> Unit)]
  mouse_move : Array[(MouseMoveEvent, Window, App) -> Unit]
  /// 鼠标进入、离开命中区域时调用，见 `Div::on_hover`
  hover_listeners : Array[(Bool, Window, App) -> Unit]
  scroll_wheel : Array[(ScrollWheelEvent, Window, App) -> Unit]
  click : Array[(ClickEvent, Window, App) -> Unit]
  mouse_down_out : Array[(MouseDownEvent, Window, App) -> Unit]
  drag : Array[(DragEvent, Window, App) -> Unit]
  drop : Array[(DropEvent, Window, App) -> Unit]
  key_down : Array[(KeyDownEvent, Window, App) -> Unit]
  actions : Array[(Action, (Window, App) -> Unit)]
  capture_actions : Array[(Action, (Window, App) -> Unit)]
  mut key_context : String?
  mut focus : FocusHandle?
  mut hover : StyleRefinement?
  mut drag_over : StyleRefinement?
  mut active : StyleRefinement?
  mut focus_style : StyleRefinement?
  /// 组名：组里的元素可以按这个元素的悬停、按下状态改外观，见 `Div::group`
  mut group : String?
  mut group_hover : (String, StyleRefinement)?
  mut group_active : (String, StyleRefinement)?
  /// 焦点陷阱的设置，见 `Div::focus_trap`
  mut focus_trap : FocusTrap?
}

///|
fn Interactivity::new() -> Interactivity {
  {
    id: None,
    global_id: "",
    hitbox: None,
    cursor: None,
    occlude: false,
    mouse_down: [],
    mouse_up: [],
    mouse_move: [],
    hover_listeners: [],
    scroll_wheel: [],
    click: [],
    mouse_down_out: [],
    drag: [],
    drop: [],
    key_down: [],
    actions: [],
    capture_actions: [],
    key_context: None,
    focus: None,
    hover: None,
    active: None,
    drag_over: None,
    focus_style: None,
    group: None,
    group_hover: None,
    group_active: None,
    focus_trap: None,
  }
}

///|
/// 通用容器：flex / 块级布局、背景、边框、圆角、阴影、裁剪、纵向滚动，
/// 以及鼠标、键盘交互。样式用链式方法设置，每个方法都修改自身并返回自身。
struct Div {
  style : Style
  children : Array[AnyElement]
  mut scroll : ScrollHandle?
  interactivity : Interactivity
  /// 本帧的布局节点
  mut layout_id : LayoutId
}

///|
pub fn div() -> Div {
  {
    style: Style::new(),
    children: [],
    scroll: None,
    interactivity: Interactivity::new(),
    layout_id: LayoutId(-1),
  }
}

///|
pub fn Div::style(self : Div) -> Style {
  self.style
}

///|
pub impl IntoElement for Div with fn into_any(self) {
  AnyElement::new(self)
}

///|
pub extend Div with IntoElement::{into_any}

///|
pub impl ParentElement for Div with fn add_children(self, children) {
  self.children.append(children)
}

///|
pub fn[E : IntoElement] Div::child(self : Div, child : E) -> Div {
  self.children.push(child.into_any())
  self
}

///|
pub fn[E : IntoElement] Div::children(self : Div, children : Array[E]) -> Div {
  for child in children {
    self.children.push(child.into_any())
  }
  self
}

///|
/// 需要登记命中区域：有鼠标处理、状态样式、光标、焦点或滚动。
fn Div::needs_hitbox(self : Div) -> Bool {
  let ia = self.interactivity
  self.scroll is Some(_) ||
  ia.focus is Some(_) ||
  ia.cursor is Some(_) ||
  ia.occlude ||
  ia.hover is Some(_) ||
  ia.active is Some(_) ||
  !ia.mouse_down.is_empty() ||
  !ia.mouse_up.is_empty() ||
  !ia.mouse_move.is_empty() ||
  !ia.hover_listeners.is_empty() ||
  !ia.scroll_wheel.is_empty() ||
  !ia.click.is_empty() ||
  !ia.mouse_down_out.is_empty() ||
  !ia.drag.is_empty() ||
  !ia.drop.is_empty() ||
  ia.drag_over is Some(_) ||
  ia.group is Some(_)
}

///|
/// 需要键盘分发树节点：有焦点、按键上下文或键盘处理。
fn Div::needs_dispatch_node(self : Div) -> Bool {
  let ia = self.interactivity
  ia.focus is Some(_) ||
  ia.key_context is Some(_) ||
  !ia.key_down.is_empty() ||
  !ia.actions.is_empty() ||
  !ia.capture_actions.is_empty()
}

///|
/// 裁剪子元素的区域：边框以内，圆角按边框宽度收缩（与边框内沿一致）。
/// 不裁剪时为 `None`。
fn Div::clip_mask(self : Div, bounds : @scene.Bounds) -> @scene.ContentMask? {
  let style = self.style
  if style.overflow_x is Visible && style.overflow_y is Visible {
    return None
  }
  let b = style.border_widths
  let r = style.corner_radii
  Some(
    @scene.ContentMask::new(
      @scene.Bounds::new(
        bounds.x + b.left,
        bounds.y + b.top,
        bounds.width - b.left - b.right,
        bounds.height - b.top - b.bottom,
      ),
      corner_radii={
        top_left: (r.top_left - b.top.max(b.left)).max(0.0),
        top_right: (r.top_right - b.top.max(b.right)).max(0.0),
        bottom_right: (r.bottom_right - b.bottom.max(b.right)).max(0.0),
        bottom_left: (r.bottom_left - b.bottom.max(b.left)).max(0.0),
      },
    ),
  )
}

///|
fn with_optional_mask(
  window : Window,
  mask : @scene.ContentMask?,
  f : () -> Unit,
) -> Unit {
  match mask {
    Some(mask) =>
      window.with_content_mask(mask.bounds, f, corner_radii=mask.corner_radii)
    None => f()
  }
}

///|
pub impl Element for Div with fn request_layout(self, window) {
  let ia = self.interactivity
  if (!ia.click.is_empty() || !ia.drag.is_empty()) && ia.id is None {
    // 按下和松开可能分属两帧，需要跨帧稳定的编号把它们对上
    abort("on_click、on_drag 需要先用 id() 给元素一个编号")
  }
  let ids = []
  // 子元素在布局阶段也要拿到完整的编号路径（动画按它记住状态）
  window.with_element_id(self.interactivity.id, () => {
    window.with_text_style(self.style.text, () => {
      // 子元素在布局阶段看得到父元素的边框宽度，见 `Window::parent_borders`
      window.parent_borders.push(self.style.border_widths)
      for child in self.children {
        ids.push(child.request_layout(window))
      }
      window.parent_borders.pop() |> ignore
    })
  })
  self.layout_id = window.request_layout(self.style, ids)
  self.layout_id
}

///|
/// 滚动内容高度 = 最低的子元素底边 + 底部内边距和边框（布局位置相对本元素顶边）。
/// 顺带更新滚动范围，返回本帧的滚动偏移。
fn Div::update_scroll(
  self : Div,
  bounds : @scene.Bounds,
  window : Window,
) -> Float {
  guard self.scroll is Some(scroll) else { return 0.0 }
  let mut content_bottom : Float = 0.0
  for child in self.children {
    let layout = window.layout(child.layout_id)
    content_bottom = content_bottom.max(layout.y + layout.height)
  }
  let content_height = content_bottom +
    self.style.padding.bottom +
    self.style.border_widths.bottom
  scroll.max_offset = (content_height - bounds.height).max(0.0)
  scroll.offset = scroll.offset.min(scroll.max_offset)
  scroll.offset
}

///|
pub impl Element for Div with fn prepaint(self, bounds, window) {
  let ia = self.interactivity
  window.with_element_id(ia.id, () => {
    ia.global_id = window.global_element_id()
    with_element_transform(window, self.style.transform, bounds, () => {
      // 先于子元素登记：子元素的命中区域在上层
      ia.hitbox = if self.needs_hitbox() {
        Some(
          window.insert_hitbox(bounds, occlude=ia.occlude, cursor?=ia.cursor),
        )
      } else {
        None
      }
      let offset = self.update_scroll(bounds, window)
      // 预绘制阶段也乘上不透明度：缓存视图在这时就要知道绘制时的不透明度
      with_opacity_if(window, self.style.opacity, () => {
        with_optional_mask(window, self.clip_mask(bounds), () => {
          // 子元素预绘制时看得到本元素的边框盒，见 `Window::parent_bounds`
          window.parent_bounds.push(bounds)
          for child in self.children {
            child.prepaint_at(bounds.x, bounds.y - offset, window)
          }
          window.parent_bounds.pop() |> ignore
        })
      })
    })
  })
}

///|
fn with_opacity_if(window : Window, opacity : Float, f : () -> Unit) -> Unit {
  if opacity < 1.0 {
    window.with_opacity(opacity, f)
  } else {
    f()
  }
}

///|
/// 以 `bounds` 的中心为原点套上元素的变换。
fn with_element_transform(
  window : Window,
  transform : @scene.Transform,
  bounds : @scene.Bounds,
  f : () -> Unit,
) -> Unit {
  if transform.is_identity() {
    return f()
  }
  let cx = bounds.x + bounds.width / 2.0
  let cy = bounds.y + bounds.height / 2.0
  window.with_transform(
    @scene.Transform::translate(-cx, -cy)
    .then(transform)
    .then(@scene.Transform::translate(cx, cy)),
    f,
  )
}

///|
/// 这一帧外观的覆盖值：背景、边框色、继承的文字颜色。
priv struct Refined {
  mut background : @scene.Background?
  mut border_color : @scene.Rgba
  mut text_color : @scene.Rgba?
}

///|
fn Refined::apply(
  self : Refined,
  refinement : StyleRefinement?,
  apply : Bool,
) -> Unit {
  if refinement is Some(r) && apply {
    if r.background is Some(bg) {
      self.background = Some(bg)
    }
    if r.border_color is Some(color) {
      self.border_color = color
    }
    if r.text_color is Some(color) {
      self.text_color = Some(color)
    }
  }
}

///|
pub impl Element for Div with fn paint(self, bounds, window) {
  let style = self.style
  if style.display is None {
    return
  }
  with_element_transform(window, style.transform, bounds, () => {
    with_opacity_if(window, style.opacity, () => {
      self.paint_contents(bounds, window)
    })
  })
}

///|
/// `paint` 的主体：阴影、背景、边框、子元素和滚动条。
fn Div::paint_contents(
  self : Div,
  bounds : @scene.Bounds,
  window : Window,
) -> Unit {
  let style = self.style
  let ia = self.interactivity
  let file_drag = window.is_file_dragging()
  let hovered = match ia.hitbox {
    Some(hitbox) => window.is_hovered(hitbox)
    None => false
  }
  let focused = match ia.focus {
    Some(handle) => handle.is_focused(window)
    None => false
  }
  let pressed = hovered && window.is_pressed(ia.global_id)
  // 状态样式按 焦点 < 组悬停 < 悬停 < 文件拖过 < 组按下 < 按下 的顺序叠加；拖文件
  // 时鼠标不算在悬停，悬停样式让给 `drag_over`
  let refined : Refined = {
    background: style.background,
    border_color: style.border_color,
    text_color: None,
  }
  refined.apply(ia.focus_style, focused)
  if ia.group_hover is Some((group, refinement)) {
    refined.apply(
      Some(refinement),
      window.is_group_hovered(group) && !file_drag,
    )
  }
  refined.apply(ia.hover, hovered && !file_drag)
  refined.apply(ia.drag_over, hovered && file_drag)
  if ia.group_active is Some((group, refinement)) {
    refined.apply(Some(refinement), window.is_group_active(group))
  }
  refined.apply(ia.active, pressed)
  let background = refined.background
  let border_color = refined.border_color
  for shadow in style.box_shadows {
    window.paint_shadow(bounds, style.corner_radii, shadow)
  }
  let has_border = style.border_widths.top > 0.0 ||
    style.border_widths.right > 0.0 ||
    style.border_widths.bottom > 0.0 ||
    style.border_widths.left > 0.0
  if background is Some(_) || has_border {
    window.paint_quad(
      bounds,
      background=background.unwrap_or(Solid(@scene.transparent)),
      border_color~,
      border_widths=style.border_widths,
      corner_radii=style.corner_radii,
    )
  }
  if ia.hitbox is Some(hitbox) {
    self.register_mouse_listeners(hitbox, window)
  }
  let has_node = self.needs_dispatch_node()
  if has_node {
    window.push_dispatch_node(
      ia.focus.map(handle => handle.id),
      ia.key_context,
      ia.key_down,
      ia.actions,
      ia.capture_actions,
      trap?=ia.focus_trap,
    )
  }
  if ia.focus is Some(handle) && handle.tab_stop {
    window.register_tab_stop(handle.id)
  }
  let clip = self.clip_mask(bounds)
  // 状态样式改了文字颜色时，或者本元素自己设了颜色时，压进绘制阶段的颜色栈：
  // 里面继承颜色的文字和图标按栈顶画
  let text_color = match refined.text_color {
    Some(color) => Some(color)
    None => style.text.color
  }
  if text_color is Some(color) {
    window.paint_text_colors.push(color)
  }
  if ia.group is Some(name) && ia.hitbox is Some(hitbox) {
    window.push_group(name, hitbox, ia.global_id)
  }
  with_optional_mask(window, clip, () => {
    for child in self.children {
      child.paint(window)
    }
  })
  if ia.group is Some(name) && ia.hitbox is Some(_) {
    window.pop_group(name)
  }
  if text_color is Some(_) {
    window.paint_text_colors.pop() |> ignore
  }
  if self.scroll is Some(scroll) &&
    clip is Some(clip) &&
    ia.hitbox is Some(hitbox) &&
    scrollbar_track(clip.bounds) is Some(track) &&
    scrollbar_thumb(track, bounds.height, scroll) is Some(thumb) {
    window.paint_quad(
      thumb,
      background=@scene.rgba(
        if scroll.is_dragging() {
          0x0000007AU
        } else {
          0x00000047U
        },
      ),
      corner_radii=@scene.Corners::all(scrollbar_width / 2.0),
    )
    register_scrollbar_drag(scroll, track, thumb, hitbox, window)
  }
  if has_node {
    window.pop_dispatch_node()
  }
}

///|
/// 鼠标处理都在冒泡阶段、鼠标位于本元素命中区域时触发。
fn Div::register_mouse_listeners(
  self : Div,
  hitbox : HitboxId,
  window : Window,
) -> Unit {
  let ia = self.interactivity
  // 按下和滚动的状态变了时，只让本元素所在的视图重画
  let view = window.current_view
  for entry in ia.mouse_down {
    let (button, handler) = entry
    window.on_mouse_event((event, phase, window, app) => {
      if phase is Bubble &&
        event is Down(e) &&
        e.button == button &&
        window.is_hovered(hitbox) {
        handler(e, window, app)
      }
    })
  }
  for entry in ia.mouse_up {
    let (button, handler) = entry
    window.on_mouse_event((event, phase, window, app) => {
      if phase is Bubble &&
        event is Up(e) &&
        e.button == button &&
        window.is_hovered(hitbox) {
        handler(e, window, app)
      }
    })
  }
  for handler in ia.mouse_move {
    window.on_mouse_event((event, phase, window, app) => {
      if phase is Bubble && event is Move(e) && window.is_hovered(hitbox) {
        handler(e, window, app)
      }
    })
  }
  for handler in ia.hover_listeners {
    // 以本帧绘制时的悬停状态为起点，之后每次移动比较一次，变了才调用
    let was_hovered = Ref(window.is_hovered(hitbox))
    window.on_mouse_event((event, phase, window, app) => {
      if phase is Bubble && event is Move(_) {
        let hovered = window.is_hovered(hitbox)
        if hovered != was_hovered.val {
          was_hovered.val = hovered
          handler(hovered, window, app)
        }
      }
    })
  }
  for handler in ia.scroll_wheel {
    window.on_mouse_event((event, phase, window, app) => {
      if phase is Bubble && event is ScrollWheel(e) && window.is_hovered(hitbox) {
        handler(e, window, app)
      }
    })
  }
  // 点到外面：捕获阶段，鼠标不在本元素上
  for handler in ia.mouse_down_out {
    window.on_mouse_event((event, phase, window, app) => {
      if phase is Capture && event is Down(e) && !window.is_hovered(hitbox) {
        handler(e, window, app)
      }
    })
  }
  if !ia.drag.is_empty() {
    register_drag(ia, hitbox, window)
  }
  if !ia.drop.is_empty() {
    let handlers = ia.drop
    window.on_file_drop(hitbox, (event, window, app) => {
      for handler in handlers {
        handler(event, window, app)
      }
    })
  }
  // 点击：按下时记住本元素，松开时还在本元素上才算一次点击
  if !ia.click.is_empty() {
    let global_id = ia.global_id
    let handlers = ia.click
    window.on_mouse_event((event, phase, window, app) => {
      guard phase is Bubble && window.is_hovered(hitbox) else { return }
      match event {
        Down(e) if e.button is Left => window.press(global_id, view)
        Up(e) if e.button is Left && window.is_pressed(global_id) =>
          for handler in handlers {
            handler(
              { position: e.position, modifiers: e.modifiers, },
              window,
              app,
            )
          }
        _ => ()
      }
    })
  } else if ia.active is Some(_) || ia.group is Some(_) {
    let global_id = ia.global_id
    window.on_mouse_event((event, phase, window, _) => {
      if phase is Bubble &&
        event is Down(e) &&
        e.button is Left &&
        window.is_hovered(hitbox) {
        window.press(global_id, view)
      }
    })
  }
  // 可获得焦点的元素在按下时获得焦点；嵌套时只给最内层
  if ia.focus is Some(handle) {
    window.on_mouse_event((event, phase, window, _) => {
      if phase is Bubble &&
        event is Down(_) &&
        !window.focus_taken &&
        window.is_hovered(hitbox) {
        window.focus_taken = true
        handle.focus(window)
      }
    })
  }
  // 滚轮：最内层还能滚动的容器消费事件
  if self.scroll is Some(scroll) {
    window.on_mouse_event((event, phase, window, _) => {
      if phase is Bubble && event is ScrollWheel(e) && window.is_hovered(hitbox) {
        let before = scroll.offset
        scroll.offset = (before - e.delta_y).max(0.0).min(scroll.max_offset)
        if scroll.offset != before {
          window.redraw_view(view)
          window.stop_propagation()
        }
      }
    })
  }
}

///|
/// 拖动：在元素上按下左键开始（冒泡阶段，内层优先，按下的事件不再往外传），
/// 之后的移动和松开在捕获阶段交给本元素，不再传给其它元素。
fn register_drag(
  ia : Interactivity,
  hitbox : HitboxId,
  window : Window,
) -> Unit {
  let global_id = ia.global_id
  let handlers = ia.drag
  let cursor = ia.cursor
  let emit = (event : DragEvent, window : Window, app : App) => {
    window.stop_propagation()
    for handler in handlers {
      handler(event, window, app)
    }
  }
  window.on_mouse_event((event, phase, window, app) => {
    match (phase, event, window.dragging) {
      (Bubble, Down(e), None) if e.button is Left && window.is_hovered(hitbox) => {
        window.dragging = Some({ id: global_id, start: e.position, cursor, })
        emit(Start(e.position), window, app)
      }
      (Capture, Move(e), Some(drag)) if drag.id == global_id =>
        emit(Move(start=drag.start, position=e.position), window, app)
      (Capture, Up(e), Some(drag)) if e.button is Left && drag.id == global_id => {
        window.dragging = None
        emit(End, window, app)
      }
      _ => ()
    }
  })
}

///|
/// 滚动条滑块的宽度和到容器边缘的距离（逻辑像素）。滚动条叠在内容上方，
/// 不占布局空间（与 macOS 的覆盖式滚动条一致）。
let scrollbar_width : Float = 6.0

///|
let scrollbar_inset : Float = 3.0

///|
let scrollbar_min_thumb : Float = 24.0

///|
/// 滑块可以移动的竖条：裁剪区域右侧，上下各留出 `scrollbar_inset`。
fn scrollbar_track(clip : @scene.Bounds) -> @scene.Bounds? {
  let track = @scene.Bounds::new(
    clip.right() - scrollbar_inset - scrollbar_width,
    clip.y + scrollbar_inset,
    scrollbar_width,
    clip.height - scrollbar_inset * 2.0,
  )
  if track.height < scrollbar_min_thumb {
    None
  } else {
    Some(track)
  }
}

///|
/// 滑块位置：长度按可视高度占内容高度的比例，位置按滚动偏移；内容没有超出
/// 可视区域时为 `None`。
fn scrollbar_thumb(
  track : @scene.Bounds,
  visible_height : Float,
  scroll : ScrollHandle,
) -> @scene.Bounds? {
  guard scroll.max_offset > 0.0 else { return None }
  let ratio = visible_height / (visible_height + scroll.max_offset)
  let height = (track.height * ratio).max(scrollbar_min_thumb).min(track.height)
  let travel = track.height - height
  let y = track.y + travel * scroll.offset / scroll.max_offset
  Some(@scene.Bounds::new(track.x, y, track.width, height))
}

///|
/// 在滑块上按下开始拖动，移动时按滑块位移换算滚动偏移（鼠标移出容器也跟随），
/// 松开结束。按下滑块的事件在捕获阶段被消费，不会传给下面的内容。
fn register_scrollbar_drag(
  scroll : ScrollHandle,
  track : @scene.Bounds,
  thumb : @scene.Bounds,
  hitbox : HitboxId,
  window : Window,
) -> Unit {
  let view = window.current_view
  window.on_mouse_event((event, phase, window, _) => {
    guard phase is Capture else { return }
    match event {
      Down(e) if e.button is Left &&
        window.is_hovered(hitbox) &&
        thumb.contains(e.position.x, e.position.y) => {
        scroll.drag = Some(e.position.y - thumb.y)
        window.redraw_view(view)
        window.stop_propagation()
      }
      Move(e) =>
        if scroll.drag is Some(grab) {
          let travel = track.height - thumb.height
          if travel > 0.0 {
            let top = (e.position.y - grab - track.y).max(0.0).min(travel)
            let offset = top / travel * scroll.max_offset
            if offset != scroll.offset {
              scroll.offset = offset
              window.redraw_view(view)
            }
          }
          window.stop_propagation()
        }
      Up(e) if e.button is Left && scroll.drag is Some(_) => {
        scroll.drag = None
        window.redraw_view(view)
        window.stop_propagation()
      }
      _ => ()
    }
  })
}
