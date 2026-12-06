///|
/// 命中区域编号：跨帧递增，不会重复。
#derive(Eq, Debug)
pub struct HitboxId(Int32)

///|
/// 命中区域：元素在预绘制阶段登记，事件分发和悬停判断都基于它。
priv struct Hitbox {
  id : Int32
  /// 局部坐标，已经和当时的裁剪区域求过交集
  bounds : @scene.Bounds
  /// 登记时有变换：窗口坐标换回局部坐标的逆变换
  inverse : @scene.Transform?
  /// 变换后按窗口坐标的裁剪
  clip : @scene.Bounds
  /// 挡住它下面的命中区域
  occlude : Bool
  cursor : CursorStyle?
  /// 登记它的元素所在的视图，悬停状态变了时重画；-1 表示不在任何视图里
  view : Int32
}

///|
/// 鼠标事件监听者：绘制阶段登记，捕获阶段按绘制顺序调用，冒泡阶段按相反顺序调用。
pub type MouseListener = (MouseEvent, DispatchPhase, Window, App) -> Unit

///|
/// 键盘分发树的节点：带焦点、按键上下文或键盘监听的元素各占一个。
priv struct DispatchNode {
  parent : Int32
  focus_id : Int32?
  context : String?
  key_down : Array[(KeyDownEvent, Window, App) -> Unit]
  actions : Array[(Action, (Window, App) -> Unit)]
  capture_actions : Array[(Action, (Window, App) -> Unit)]
  /// 焦点陷阱：容器的分发节点带着它，见 `Div::focus_trap`
  trap : FocusTrap?
}

///|
/// 正在拖动的元素，见 `Div::on_drag`。
priv struct Dragging {
  /// 全局元素编号
  id : String
  /// 按下的位置
  start : Point
  /// 拖动期间一直显示的光标（鼠标可能移出元素）
  cursor : CursorStyle?
}

///|
fn Window::begin_interaction_frame(self : Window) -> Unit {
  self.hitboxes.clear()
  self.drop_listeners.clear()
  self.mouse_listeners.clear()
  self.dispatch_nodes.clear()
  // 根节点：没有元素获得焦点时，按键从这里开始分发
  self.dispatch_nodes.push({
    parent: -1,
    focus_id: None,
    context: None,
    key_down: [],
    actions: [],
    capture_actions: [],
    trap: None,
  })
  self.dispatch_current = 0
  self.tab_stops.clear()
  self.element_ids.clear()
  self.parent_bounds.clear()
  self.parent_borders.clear()
  self.next_element_states.clear()
  self.next_rendered_views.clear()
  self.next_input_handler = None
}

///|
fn Window::end_interaction_frame(self : Window) -> Unit {
  let rendered = self.rendered_views
  self.rendered_views = self.next_rendered_views
  self.next_rendered_views = rendered
  self.input_handler = self.next_input_handler
  self.caches.end_frame()
  // 本帧没用到的元素状态随之丢弃
  let states = self.element_states
  self.element_states = self.next_element_states
  self.next_element_states = states
  // 焦点陷阱本帧的出现和消失：此时分发树是本帧的
  self.update_focus_traps()
}

// ---- 重绘调度 ----

///|
/// 窗口需要重绘时调用，平台层在这里请求重绘。
pub fn Window::on_invalidate(self : Window, f : () -> Unit) -> Unit {
  self.on_invalidate = Some(f)
}

///|
/// 标记窗口需要重绘，而且下一帧全部重画、不沿用缓存视图。焦点变化、图片加载
/// 完成等不知道影响了哪些视图的变化用它；悬停、按下和滚动只让所在的视图重画
/// （`Window::redraw_view`）。
pub fn Window::refresh(self : Window) -> Unit {
  self.caches.refresh_all = true
  self.request_redraw()
}

///|
/// 请求重绘，但不让缓存视图失效：实体通知和定时重绘只让相关的视图重画。
fn Window::request_redraw(self : Window) -> Unit {
  if !self.dirty {
    self.dirty = true
    if self.on_invalidate is Some(f) {
      f()
    }
  }
}

///|
/// 上一帧之后是否有需要重绘的变化。
pub fn Window::is_dirty(self : Window) -> Bool {
  self.dirty
}

///|
fn Window::record_view(self : Window, id : Int32) -> Unit {
  self.next_rendered_views.insert(id)
  self.caches.views.push(id)
}

///|
/// 视图通知：上一帧渲染过它时重绘，包含它的缓存视图不再沿用上一帧的结果。
fn Window::invalidate_view(self : Window, id : Int32) -> Unit {
  if self.rendered_views.contains(id) {
    self.caches.notified.insert(id)
    self.request_redraw()
  }
}

///|
/// 视图 `view`（`current_view` 记下的）里的元素外观变了：重绘，缓存视图里只有
/// 包含它的重画。不在任何视图里、或者上一帧没渲染过它时全部重画。
fn Window::redraw_view(self : Window, view : Int32) -> Unit {
  if view >= 0 && self.rendered_views.contains(view) {
    self.invalidate_view(view)
  } else {
    self.refresh()
  }
}

///|
/// 在视图 `view` 里预绘制或绘制：期间登记的命中区域、按下和滚动都算这个视图
/// 的。`view` 为 -1（组件）时沿用外层的视图。
fn Window::in_view(self : Window, view : Int32, f : () -> Unit) -> Unit {
  guard view >= 0 else { return f() }
  let outer = self.current_view
  self.current_view = view
  f()
  self.current_view = outer
}

///|
/// 本帧编号为 `id` 的命中区域所在的视图；找不到时是 -1。
fn Window::hitbox_view(self : Window, id : Int32) -> Int32 {
  for hitbox in self.hitboxes {
    if hitbox.id == id {
      return hitbox.view
    }
  }
  -1
}

// ---- 元素编号 ----

///|
/// 在元素编号 `id` 下执行 `f` 并返回其结果；`id` 为 `None` 时不压栈。
pub fn[T] Window::with_element_id(
  self : Window,
  id : String?,
  f : () -> T,
) -> T {
  match id {
    Some(id) => {
      self.element_ids.push(id)
      let result = f()
      self.element_ids.pop() |> ignore
      result
    }
    None => f()
  }
}

///|
/// 从根到当前元素的编号路径，跨帧稳定。
pub fn Window::global_element_id(self : Window) -> String {
  self.element_ids.join("/")
}

///|
/// 元素（全局元素编号）进入按下状态，所在的视图（`view`）重画按下样式。
fn Window::press(self : Window, global_id : String, view : Int32) -> Unit {
  self.pressed.set(global_id, view)
  self.redraw_view(view)
}

///|
fn Window::is_pressed(self : Window, global_id : String) -> Bool {
  self.pressed.contains(global_id)
}

// ---- 命中测试 ----

///|
/// 登记命中区域（逻辑像素），自动按当前裁剪区域裁剪。应在预绘制阶段调用，
/// 先登记的在下层。
pub fn Window::insert_hitbox(
  self : Window,
  bounds : @scene.Bounds,
  occlude~ : Bool = false,
  cursor? : CursorStyle,
) -> HitboxId {
  let id = self.next_hitbox_id
  self.next_hitbox_id += 1
  let bounds = bounds.intersect(self.content_mask().bounds)
  let (bounds, inverse, clip) : (
    @scene.Bounds,
    @scene.Transform?,
    @scene.Bounds,
  ) = if self.transform.is_identity() {
    (bounds, None, @scene.unbounded)
  } else {
    match self.transform.inverse() {
      Some(inverse) => (bounds, Some(inverse), self.clip.bounds)
      // 缩放为 0：什么也点不到
      None => (@scene.Bounds::new(0.0, 0.0, 0.0, 0.0), None, self.clip.bounds)
    }
  }
  self.hitboxes.push({
    id,
    bounds,
    inverse,
    clip,
    occlude,
    cursor,
    view: self.current_view,
  })
  HitboxId(id)
}

///|
fn Window::count_click(self : Window, e : MouseDownEvent) -> Unit {
  let now = self.app.now()
  self.click_count = match self.last_down {
    Some((t, p, button)) if button == e.button &&
      now - t <= double_click_interval &&
      (p.x - e.position.x).abs() <= double_click_distance &&
      (p.y - e.position.y).abs() <= double_click_distance =>
      self.click_count + 1
    _ => 1
  }
  self.last_down = Some((now, e.position, e.button))
}

///|
/// 鼠标是否在命中区域上（没有被上层不透明区域挡住）。
pub fn Window::is_hovered(self : Window, hitbox : HitboxId) -> Bool {
  self.hovered.contains(hitbox.0)
}

///|
fn Window::hit_test(self : Window, position : Point?) -> Array[Int32] {
  let result = []
  guard position is Some(p) else { return result }
  for i = self.hitboxes.length() - 1; i >= 0; i = i - 1 {
    let hitbox = self.hitboxes[i]
    let (x, y) = match hitbox.inverse {
      Some(inverse) => inverse.apply(p.x, p.y)
      None => (p.x, p.y)
    }
    if hitbox.bounds.contains(x, y) && hitbox.clip.contains(p.x, p.y) {
      result.push(hitbox.id)
      if hitbox.occlude {
        break
      }
    }
  }
  result
}

///|
/// 鼠标移动或移出后重新命中测试；悬停状态变了的命中区域，所在的视图重画。
fn Window::update_hover(self : Window) -> Unit {
  let hovered = self.hit_test(self.mouse_position)
  if hovered != self.hovered {
    for id in hovered {
      if !self.hovered.contains(id) {
        self.redraw_view(self.hitbox_view(id))
      }
    }
    for id in self.hovered {
      if !hovered.contains(id) {
        self.redraw_view(self.hitbox_view(id))
      }
    }
    self.hovered = hovered
  }
}

///|
/// 鼠标下应显示的光标：拖动期间是被拖动元素的光标，否则由最上层设置了
/// 光标样式的命中区域决定。
pub fn Window::cursor_style(self : Window) -> CursorStyle {
  if self.dragging is Some({ cursor: Some(cursor), .. }) {
    return cursor
  }
  for i = self.hitboxes.length() - 1; i >= 0; i = i - 1 {
    let hitbox = self.hitboxes[i]
    if hitbox.cursor is Some(cursor) && self.hovered.contains(hitbox.id) {
      return cursor
    }
  }
  Arrow
}

// ---- 鼠标事件 ----

///|
/// 登记鼠标事件监听者。应在绘制阶段调用。在 `Window::with_transform` 里登记
/// 的监听者收到的事件位置是局部坐标。
pub fn Window::on_mouse_event(self : Window, listener : MouseListener) -> Unit {
  if self.transform.is_identity() {
    self.mouse_listeners.push(listener)
  } else if self.transform.inverse() is Some(inverse) {
    self.mouse_listeners.push((event, phase, window, app) => {
      listener(event.to_local(inverse), phase, window, app)
    })
  }
}

///|
/// 停止当前事件继续向外（或向后）传递。
pub fn Window::stop_propagation(self : Window) -> Unit {
  self.propagate = false
}

///|
pub fn Window::set_modifiers(self : Window, modifiers : Modifiers) -> Unit {
  self.modifiers = modifiers
}

///|
pub fn Window::modifiers(self : Window) -> Modifiers {
  self.modifiers
}

///|
pub fn Window::mouse_position(self : Window) -> Point? {
  self.mouse_position
}

///|
/// 分发鼠标事件：先按绘制顺序走捕获阶段，再按相反顺序走冒泡阶段。
pub fn Window::dispatch_mouse_event(self : Window, event : MouseEvent) -> Unit {
  self.app.update(() => {
    self.mouse_position = Some(event.position())
    self.update_hover()
    self.propagate = true
    self.focus_taken = false
    if event is Down(e) {
      self.count_click(e)
      self.set_input_modality(false)
    }
    // 分发过程中不会重绘，监听者列表不会变；拷贝一份以防监听者自己调用 draw
    let listeners = self.mouse_listeners.copy()
    for listener in listeners {
      if !self.propagate {
        break
      }
      listener(event, Capture, self, self.app)
    }
    for i = listeners.length() - 1; i >= 0 && self.propagate; i = i - 1 {
      listeners[i](event, Bubble, self, self.app)
    }
    // 松开时按下的元素都离开按下状态，所在的视图重画（按下时在 `press` 里重画）
    if event is Up(e) {
      // 被拖动的元素这一帧没画出来时，松开后也要结束拖动
      if e.button is Left {
        self.dragging = None
      }
      for _, view in self.pressed {
        self.redraw_view(view)
      }
      self.pressed.clear()
    }
  })
}

///|
/// 鼠标离开窗口。
pub fn Window::mouse_exited(self : Window) -> Unit {
  self.mouse_position = None
  self.update_hover()
}

// ---- 文件拖放 ----

///|
/// 文件放下的监听者，见 `Window::on_file_drop`。
priv struct DropListener {
  /// 登记它的元素的命中区域
  hitbox : Int32
  handler : (DropEvent, Window, App) -> Unit
}

///|
/// 登记文件放下的监听者：文件放在 `hitbox` 上，而且 `hitbox` 是鼠标下最内层登记了
/// 监听者的命中区域时调用。应在绘制阶段调用。
pub fn Window::on_file_drop(
  self : Window,
  hitbox : HitboxId,
  handler : (DropEvent, Window, App) -> Unit,
) -> Unit {
  self.drop_listeners.push({ hitbox: hitbox.0, handler, })
}

///|
/// 正在把文件拖在窗口上方（`Entered` 之后、`Submit` 或 `Exited` 之前）。
/// 这期间 `Div::hover` 的样式不生效，改用 `Div::drag_over`。
pub fn Window::is_file_dragging(self : Window) -> Bool {
  self.file_drag is Some(_)
}

///|
/// 正在拖进窗口的文件路径；没有在拖文件时为 `None`。用来在窗口上显示“松开以
/// 添加 N 个文件”这样的提示。
pub fn Window::dragged_files(self : Window) -> Array[String]? {
  self.file_drag
}

///|
/// 分发系统拖进来的文件。拖动期间鼠标事件不再送到窗口，所以位置取自拖放事件：
/// 它同时更新 `mouse_position` 和悬停状态，`Div::drag_over` 因此跟着文件走。
/// 放下时交给鼠标下最内层登记了 `Div::on_drop` 的元素，外层的收不到；鼠标下
/// 没有这样的元素时丢弃。拖进、放下和离开会让窗口整体重绘（提示可能出现在
/// 任何地方）。
pub fn Window::dispatch_file_drop(self : Window, event : FileDropEvent) -> Unit {
  self.app.update(() => {
    match event {
      Entered(paths~, position~) => {
        self.file_drag = Some(paths)
        self.mouse_position = Some(position)
        self.update_hover()
        self.refresh()
      }
      Pending(position~) =>
        if self.file_drag is Some(_) {
          self.mouse_position = Some(position)
          self.update_hover()
        }
      Submit(paths~, position~) => {
        self.file_drag = None
        self.mouse_position = Some(position)
        self.update_hover()
        self.refresh()
        // 分发过程中不会重绘，监听者列表不会变；拷贝一份以防监听者自己调用 draw
        let listeners = self.drop_listeners.copy()
        for id in self.hovered {
          let handlers = listeners.filter(l => l.hitbox == id)
          if !handlers.is_empty() {
            for l in handlers {
              (l.handler)({ paths, position, }, self, self.app)
            }
            break
          }
        }
      }
      Exited => {
        let was_dragging = self.file_drag is Some(_)
        self.file_drag = None
        self.mouse_position = None
        self.update_hover()
        if was_dragging {
          self.refresh()
        }
      }
    }
  })
}

// ---- 前台状态 ----

///|
/// 窗口是否在前台（拥有键盘焦点）。没有平台层时恒为 `true`。例如：回复完成时
/// 只有窗口不在前台才发系统通知。
pub fn Window::is_active(self : Window) -> Bool {
  self.active
}

///|
/// 平台层在窗口得到或失去键盘焦点时调用。状态变了才会整体重绘并通知观察者。
pub fn Window::set_active(self : Window, active : Bool) -> Unit {
  guard self.active != active else { return }
  self.app.update(() => {
    self.active = active
    self.refresh()
    for entry in self.active_observers.copy() {
      (entry.1)(active, self, self.app)
    }
  })
}

///|
/// 窗口进入或离开前台时调用 `f`，参数是新的状态。
pub fn Window::observe_active(
  self : Window,
  f : (Bool, Window, App) -> Unit,
) -> Subscription {
  let key = self.app.next_id()
  self.active_observers.push((key, f))
  { cancel: Some(() => self.active_observers.retain(entry => entry.0 != key)), }
}

// ---- 焦点 ----

///|
pub fn Window::focus(self : Window, id : Int32) -> Unit {
  if self.focused != Some(id) {
    self.focused = Some(id)
    self.refresh()
  }
}

///|
pub fn Window::blur(self : Window) -> Unit {
  if self.focused is Some(_) {
    self.focused = None
    self.refresh()
  }
}

///|
fn Window::register_tab_stop(self : Window, id : Int32) -> Unit {
  self.tab_stops.push(id)
}

///|
/// 按 Tab 顺序（绘制顺序）把焦点移到下一个（`reverse` 时为上一个）停靠点。
/// 焦点在焦点陷阱（`Div::focus_trap`）里时只在这个陷阱里的停靠点之间循环，
/// 嵌套时是最内层的陷阱；陷阱里没有停靠点时焦点留在容器上。
pub fn Window::focus_next(self : Window, reverse~ : Bool = false) -> Unit {
  let trap = self.active_trap_node()
  let stops = match trap {
    Some(node) => self.trap_tab_stops(node)
    None => self.tab_stops
  }
  let n = stops.length()
  guard n > 0 else {
    if trap is Some(node) && self.dispatch_nodes[node].trap is Some(trap) {
      self.focus(trap.handle.id)
    }
    return
  }
  let current = match self.focused {
    Some(id) => stops.search(id)
    None => None
  }
  let next = match current {
    Some(i) => if reverse { (i - 1 + n) % n } else { (i + 1) % n }
    None => if reverse { n - 1 } else { 0 }
  }
  self.focus(stops[next])
}

// ---- 键盘分发树 ----

///|
fn Window::push_dispatch_node(
  self : Window,
  focus_id : Int32?,
  context : String?,
  key_down : Array[(KeyDownEvent, Window, App) -> Unit],
  actions : Array[(Action, (Window, App) -> Unit)],
  capture_actions : Array[(Action, (Window, App) -> Unit)],
  trap? : FocusTrap,
) -> Unit {
  self.dispatch_nodes.push({
    parent: self.dispatch_current,
    focus_id,
    context,
    key_down,
    actions,
    capture_actions,
    trap,
  })
  self.dispatch_current = self.dispatch_nodes.length() - 1
}

///|
fn Window::pop_dispatch_node(self : Window) -> Unit {
  self.dispatch_current = self.dispatch_nodes[self.dispatch_current].parent
}

///|
/// 从获得焦点的节点到根节点的路径；焦点元素不在上一帧的树里时只有根节点。
fn Window::focus_path(self : Window) -> Array[Int32] {
  self.dispatch_path_from(self.focused)
}

///|
/// 从焦点句柄编号为 `focus_id` 的节点到根节点的路径；没有这个节点时只有根节点。
fn Window::dispatch_path_from(self : Window, focus_id : Int32?) -> Array[Int32] {
  let mut node = 0
  if focus_id is Some(id) {
    for i, n in self.dispatch_nodes {
      if n.focus_id == Some(id) {
        node = i
        break
      }
    }
  }
  let path = []
  while node >= 0 {
    path.push(node)
    node = self.dispatch_nodes[node].parent
  }
  path
}

///|
/// 绑定沿 `path`（从内到外）生效时的优先级：上下文所在的元素离路径起点越近
/// 越高；没有上下文的为 0；上下文不在路径上的为 -1，不生效。
fn Window::binding_score(
  self : Window,
  binding : KeyBinding,
  path : Array[Int32],
) -> Int32 {
  match binding.context {
    None => 0
    Some(context) => {
      for j, node in path {
        if has_context(self.dispatch_nodes[node].context, context) {
          return path.length() - j
        }
      }
      -1
    }
  }
}

///|
/// 与按键匹配的绑定的动作，按优先级排好：上下文所在的元素越靠近焦点越优先，
/// 同等时后登记的优先；没有上下文的绑定优先级最低，上下文不在焦点路径上的
/// 绑定不算。
fn Window::matching_actions(
  self : Window,
  keystroke : Keystroke,
  path : Array[Int32],
) -> Array[Action] {
  let found : Array[(Int32, Int32, Action)] = []
  for i, binding in self.app.bindings {
    if !binding.keystroke.matches(keystroke) {
      continue
    }
    let score = self.binding_score(binding, path)
    if score >= 0 {
      found.push((score, i, binding.action))
    }
  }
  found.sort_by((a, b) => {
    if a.0 != b.0 {
      b.0.compare(a.0)
    } else {
      b.1.compare(a.1)
    }
  })
  found.map(entry => entry.2)
}

///|
/// 元素的按键上下文（可以有多个，用空格隔开）里有没有 `wanted`。
fn has_context(context : String?, wanted : String) -> Bool {
  guard context is Some(context) else { return false }
  context == wanted || context.split(" ").any(word => word == wanted)
}

///|
/// 在焦点路径（从焦点到根）上分发动作：先从外向内调用 `capture_action`，有人
/// 停止传递就算处理掉；再从内向外交给第一个用 `on_action` 注册了它的元素。
fn Window::dispatch_action_on_path(
  self : Window,
  action : Action,
  path : Array[Int32],
) -> Bool {
  self.propagate = true
  for i = path.length() - 1; i >= 0; i = i - 1 {
    for entry in self.dispatch_nodes[path[i]].capture_actions {
      if entry.0 == action {
        (entry.1)(self, self.app)
        if !self.propagate {
          return true
        }
      }
    }
  }
  for node in path {
    for entry in self.dispatch_nodes[node].actions {
      if entry.0 == action {
        (entry.1)(self, self.app)
        return true
      }
    }
  }
  false
}

///|
/// 从焦点元素开始向外分发动作，交给第一个注册了它的元素。返回是否有人处理。
pub fn Window::dispatch_action(self : Window, action : Action) -> Bool {
  self.app.update(() => self.dispatch_action_on_path(action, self.focus_path()))
}

///|
/// 分发按键：先按优先级依次分发匹配的绑定的动作，有人处理就停（与 GPUI 一致：
/// 优先的动作没人注册时轮到下一个）；都没人处理时，从焦点元素向外调用
/// `on_key_down` 监听者；仍未停止传递的 Tab 用来切换焦点。返回事件是否被处理。
pub fn Window::dispatch_key_down(self : Window, event : KeyDownEvent) -> Bool {
  self.app.update(() => {
    self.set_input_modality(true)
    let path = self.focus_path()
    for action in self.matching_actions(event.keystroke, path) {
      if self.dispatch_action_on_path(action, path) {
        return true
      }
    }
    self.propagate = true
    for node in path {
      for listener in self.dispatch_nodes[node].key_down {
        if !self.propagate {
          break
        }
        listener(event, self, self.app)
      }
      if !self.propagate {
        break
      }
    }
    let m = event.keystroke.modifiers
    if self.propagate &&
      event.keystroke.key == "tab" &&
      !m.control &&
      !m.alt &&
      !m.platform {
      self.focus_next(reverse=m.shift)
      return true
    }
    // 没被绑定和监听者处理的可打印字符交给获得焦点的输入框
    if self.propagate &&
      !m.control &&
      !m.platform &&
      event.keystroke.key_char is Some(text) &&
      is_printable(text) &&
      self.active_input_handler() is Some(handler) {
      (handler.replace_text)(None, text)
      return true
    }
    !self.propagate
  })
}

///|
/// 当前获得焦点的焦点句柄编号。
pub fn Window::focused_id(self : Window) -> Int32? {
  self.focused
}
