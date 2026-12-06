// 元素的拖放（`on_drag`、`on_drag_move`、`drag_over`、`group_drag_over`、`on_drop`、
// `can_drop`）和系统文件拖进窗口，行为对照 GPUI 的 `elements/div.rs`、`window.rs`、
// `app.rs`：真实地派发鼠标事件、画帧，再看回调、场景里的图元和窗口状态。

///|
let dnd_item : @ui.DragType[String] = @ui.DragType::new()

///|
let dnd_other : @ui.DragType[Int32] = @ui.DragType::new()

///|
/// 拖动预览：30x20 的色块，色号 9。
priv struct DndPreview {}

///|
impl @ui.Render for DndPreview with fn render(_self, _window, _cx) {
  @ui.div().w(30.0).h(20.0).bg(color(9)).into_any()
}

///|
priv struct DndWeak {
  mut entity : @ui.WeakEntity[DndPreview]?
}

///|
fn dnd_weak() -> DndWeak {
  { entity: None, }
}

///|
/// 预览视图还活着吗：拖动结束时它要被释放。
fn dnd_preview_alive(weak : DndWeak) -> Bool {
  match weak.entity {
    Some(entity) => entity.upgrade() is Some(_)
    None => false
  }
}

///|
/// 可拖动的元素 (0,0) 起 100x50，色号 1，载荷 "payload"；开始拖动时记下按下点的偏移。
fn dnd_source(log : Array[String], weak : DndWeak) -> @ui.Div {
  @ui.div()
  .id("source")
  .absolute()
  .left(0.0)
  .top(0.0)
  .w(100.0)
  .h(50.0)
  .bg(color(1))
  .on_drag(dnd_item, "payload", (value, offset, _, app) => {
    log.push("start \{value} \{offset.x},\{offset.y}")
    let entity = app.new_entity(_ => DndPreview::{ })
    weak.entity = Some(entity.downgrade())
    entity
  })
}

///|
/// 绝对定位的色块，位置、大小都是窗口里的。
fn dnd_box(
  x : Float,
  y : Float,
  w : Float,
  h : Float,
  shade : UInt32,
) -> @ui.Div {
  @ui.div().absolute().left(x).top(y).w(w).h(h).bg(color(shade))
}

///|
/// 在源元素上按下再移动，开始一次拖动（开始时指针在 (30, 10)）。
fn dnd_start(window : @ui.Window) -> Unit {
  press_at(window, 10.0, 10.0)
  move_to(window, 30.0, 10.0)
}

///|
/// 场景里第一个这个范围的矩形的背景。
fn dnd_bg_at(window : @ui.Window, bounds : @scene.Bounds) -> @scene.Background? {
  for quad in window.scene().quads() {
    if quad.bounds == bounds {
      return Some(quad.background)
    }
  }
  None
}

///|
fn dnd_solid(shade : UInt32) -> @scene.Background? {
  Some(Solid(color(shade)))
}

///|
/// 场景里这个色号的矩形是第几个画的；没有时是 -1。
fn dnd_quad_index(window : @ui.Window, shade : UInt32) -> Int32 {
  let quads = window.scene().quads()
  for i in 0..<quads.length() {
    if quads[i].background == Solid(color(shade)) {
      return i
    }
  }
  -1
}

///|
fn dnd_bounds(x : Float, y : Float, w : Float, h : Float) -> @scene.Bounds {
  @scene.Bounds::new(x, y, w, h)
}

// ---- 开始拖动 ----

///|
test "拖动开始：指针离按下点不超过 2 像素不开始，超过才开始；偏移是开始时指针相对元素左上角的位置" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  frame(window, @ui.div().child(dnd_source(log, dnd_weak())))
  press_at(window, 10.0, 10.0)
  // 刚好 2 像素：向右、向下、向左都不开始
  move_to(window, 12.0, 10.0)
  assert_false(app.has_active_drag())
  move_to(window, 10.0, 12.0)
  assert_false(app.has_active_drag())
  move_to(window, 8.0, 10.0)
  assert_false(app.has_active_drag())
  assert_eq(log, [])
  // 离按下点的直线距离：(1.5, 1.5) 约 2.12，超过阈值
  move_to(window, 11.5, 11.5)
  assert_true(app.has_active_drag())
  assert_eq(log, ["start payload 11.5,11.5"])
  assert_eq(@ui.drag_threshold, 2.0)
}

///|
test "拖动开始：不在元素上按下、右键按下、按下后松开再移动，都不开始" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  frame(window, @ui.div().child(dnd_source(log, dnd_weak())))
  // 在元素外按下，移动到元素上
  press_at(window, 300.0, 200.0)
  move_to(window, 200.0, 200.0)
  move_to(window, 50.0, 25.0)
  assert_false(app.has_active_drag())
  release_at(window, 50.0, 25.0)
  // 右键按下
  window.dispatch_mouse_event(
    Down({
      button: Right,
      position: pt(10.0, 10.0),
      modifiers: @ui.Modifiers::none(),
    }),
  )
  move_to(window, 60.0, 10.0)
  assert_false(app.has_active_drag())
  window.dispatch_mouse_event(
    Up({
      button: Right,
      position: pt(60.0, 10.0),
      modifiers: @ui.Modifiers::none(),
    }),
  )
  // 按下后在原地松开，之后移动再远也不会开始
  press_at(window, 10.0, 10.0)
  release_at(window, 10.0, 10.0)
  move_to(window, 60.0, 10.0)
  assert_false(app.has_active_drag())
  assert_eq(log, [])
}

///|
test "拖动开始：内层的拖动元素先开始，外层的不再开始" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let outer = @ui.div()
    .id("outer")
    .size(200.0)
    .on_drag(dnd_other, 1, (_, _, _, app) => {
      log.push("outer start")
      @ui.Empty::view(app)
    })
  let inner = @ui.div()
    .id("inner")
    .size(100.0)
    .on_drag(dnd_item, "inner", (_, _, _, app) => {
      log.push("inner start")
      @ui.Empty::view(app)
    })
  frame(window, @ui.div().child(outer.child(inner)))
  press_at(window, 10.0, 10.0)
  move_to(window, 40.0, 10.0)
  assert_eq(log, ["inner start"])
  assert_true(dnd_item.value() is Some("inner"))
  assert_true(dnd_other.value() is None)
}

///|
test "拖动开始：开始后按下的元素不再算按住，松开时不触发点击；没拖起来时照常点击" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let tree = () => {
    @ui.div().child(
      dnd_source(log, dnd_weak()).on_click((_, _, _) => log.push("click")),
    )
  }
  frame(window, tree())
  // 阈值以内的抖动：点击
  press_at(window, 10.0, 10.0)
  move_to(window, 11.0, 10.0)
  release_at(window, 11.0, 10.0)
  assert_eq(log, ["click"])
  log.clear()
  // 拖起来之后在元素上松开：没有点击
  press_at(window, 10.0, 10.0)
  move_to(window, 40.0, 10.0)
  release_at(window, 40.0, 10.0)
  assert_eq(log, ["start payload 40,10"])
  assert_false(app.has_active_drag())
  // 拖动结束后再点一次，一切照常
  log.clear()
  press_at(window, 10.0, 10.0)
  release_at(window, 10.0, 10.0)
  assert_eq(log, ["click"])
}

///|
test "拖动开始：载荷类型钥匙在拖动期间有值，结束后清空；on_drag 要求先有 id" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  frame(window, @ui.div().child(dnd_source([], dnd_weak())))
  assert_true(dnd_item.value() is None)
  dnd_start(window)
  assert_true(dnd_item.value() is Some("payload"))
  assert_true(dnd_other.value() is None)
  release_at(window, 30.0, 10.0)
  assert_true(dnd_item.value() is None)
}

// ---- 预览 ----

///|
test "预览：画在指针位置减去开始时的偏移处，跟着指针走，盖住推迟绘制的元素；结束时释放" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let weak = dnd_weak()
  let tree = () => {
    @ui.div()
    .child(dnd_source(log, weak))
    .child(@ui.deferred(dnd_box(150.0, 100.0, 100.0, 80.0, 2)))
  }
  frame(window, tree())
  assert_eq(dnd_quad_index(window, 9), -1)
  // 在 (30, 20) 按下，移到 (40, 20) 开始拖动：偏移 (40, 20)，预览的左上角正好在原点
  press_at(window, 30.0, 20.0)
  move_to(window, 40.0, 20.0)
  assert_eq(log, ["start payload 40,20"])
  assert_true(dnd_preview_alive(weak))
  assert_true(window.is_dirty())
  frame(window, tree())
  let quads = window.scene().quads()
  assert_eq(
    quads[dnd_quad_index(window, 9)].bounds,
    dnd_bounds(0.0, 0.0, 30.0, 20.0),
  )
  // 移进推迟绘制的元素里：预览在 (160, 130)，画在它后面画的最上面
  move_to(window, 200.0, 150.0)
  assert_true(window.is_dirty())
  frame(window, tree())
  let quads = window.scene().quads()
  assert_eq(
    quads[dnd_quad_index(window, 9)].bounds,
    dnd_bounds(160.0, 130.0, 30.0, 20.0),
  )
  assert_true(dnd_quad_index(window, 9) > dnd_quad_index(window, 2))
  move_to(window, 210.0, 160.0)
  frame(window, tree())
  assert_eq(
    window.scene().quads()[dnd_quad_index(window, 9)].bounds,
    dnd_bounds(170.0, 140.0, 30.0, 20.0),
  )
  // 松开：拖动结束，预览不再画，视图释放
  release_at(window, 210.0, 160.0)
  assert_false(app.has_active_drag())
  assert_false(dnd_preview_alive(weak))
  assert_true(window.is_dirty())
  frame(window, tree())
  assert_eq(dnd_quad_index(window, 9), -1)
}

///|
test "预览：指针离开窗口（没有位置）时不画；用 stop_active_drag 取消同样释放，不再触发放下" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let weak = dnd_weak()
  let tree = () => {
    @ui.div()
    .child(dnd_source(log, weak))
    .child(
      dnd_box(200.0, 100.0, 100.0, 80.0, 2).on_drop(dnd_item, (value, _, _) => {
        log.push("drop \{value}")
      }),
    )
  }
  frame(window, tree())
  dnd_start(window)
  frame(window, tree())
  assert_true(dnd_quad_index(window, 9) >= 0)
  window.mouse_exited()
  frame(window, tree())
  assert_eq(dnd_quad_index(window, 9), -1)
  assert_true(app.has_active_drag())
  // 取消：返回真，拖动、预览、钥匙里的值都清掉，窗口要重绘
  move_to(window, 220.0, 120.0)
  frame(window, tree())
  assert_false(window.is_dirty())
  assert_true(app.stop_active_drag(window))
  assert_false(app.has_active_drag())
  assert_false(dnd_preview_alive(weak))
  assert_true(dnd_item.value() is None)
  assert_true(window.is_dirty())
  // 没有在拖动时什么也不做
  assert_false(app.stop_active_drag(window))
  // 之后松开不会放下
  release_at(window, 220.0, 120.0)
  assert_eq(log, ["start payload 30,10"])
}

// ---- on_drag_move ----

///|
test "on_drag_move：只收同类型的拖动，不管指针在不在元素上、拖动从哪里开始；事件带元素的范围" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let tree = () => {
    @ui.div()
    .child(dnd_source(log, dnd_weak()))
    .child(
      dnd_box(200.0, 100.0, 40.0, 40.0, 3).on_drag_move(dnd_item, (e, _, _) => {
        log.push(
          "watch \{e.event.position.x},\{e.event.position.y} bounds \{e.bounds.x},\{e.bounds.y},\{e.bounds.width},\{e.bounds.height} drag \{e.drag}",
        )
      }),
    )
    .child(
      dnd_box(300.0, 100.0, 40.0, 40.0, 4).on_drag_move(dnd_other, (_, _, _) => {
        log.push("other")
      }),
    )
  }
  frame(window, tree())
  // 拖动还没开始：阈值以内的移动、开始拖动的这一次移动都不算
  press_at(window, 10.0, 10.0)
  move_to(window, 11.0, 10.0)
  move_to(window, 30.0, 10.0)
  assert_eq(log, ["start payload 30,10"])
  log.clear()
  // 指针在元素上
  move_to(window, 220.0, 120.0)
  // 指针在元素外（离开窗口里的任何元素）
  move_to(window, 350.0, 250.0)
  assert_eq(log, [
    "watch 220,120 bounds 200,100,40,40 drag payload", "watch 350,250 bounds 200,100,40,40 drag payload",
  ])
  log.clear()
  // 松开之后拖动结束，不再收到
  release_at(window, 350.0, 250.0)
  move_to(window, 220.0, 120.0)
  assert_eq(log, [])
}

///|
test "on_drag_move：监听者所在的元素放在变换里时，位置和范围都是它自己的局部坐标" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let tree = () => {
    @ui.div()
    .child(dnd_source(log, dnd_weak()))
    .child(
      @ui.div()
      .absolute()
      .left(100.0)
      .top(100.0)
      .size(100.0)
      .translate(50.0, 20.0)
      .child(
        @ui.div()
        .size(40.0)
        .on_drag_move(dnd_item, (e, _, _) => {
          log.push(
            "rel \{e.event.position.x - e.bounds.x},\{e.event.position.y - e.bounds.y} bounds \{e.bounds.x},\{e.bounds.y}",
          )
        }),
      ),
    )
  }
  frame(window, tree())
  dnd_start(window)
  log.clear()
  // 元素排在 (100, 100)，变换把它画到 (150, 120)：全局 (160, 130) 在元素自己的
  // 坐标里离它的左上角 (10, 10)，位置和范围在同一个坐标系
  move_to(window, 160.0, 130.0)
  assert_eq(log, ["rel 10,10 bounds 100,100"])
}

// ---- drag_over / group_drag_over ----

///|
test "drag_over：只对同类型的拖动、鼠标在元素上时生效，别的类型没有影响；离开、放下后恢复" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let tree = () => {
    @ui.div()
    .child(dnd_source(log, dnd_weak()))
    .child(
      dnd_box(200.0, 0.0, 100.0, 50.0, 3)
      .drag_over(dnd_item, (s, payload, _, _) => {
        log.push("over \{payload}")
        s.bg(color(4))
      })
      .drag_over(dnd_other, (s, _, _, _) => s.bg(color(5))),
    )
    .child(
      dnd_box(200.0, 100.0, 100.0, 50.0, 3).drag_over(dnd_other, (s, _, _, _) => {
        s.bg(color(5))
      }),
    )
  }
  let first = dnd_bounds(200.0, 0.0, 100.0, 50.0)
  let second = dnd_bounds(200.0, 100.0, 100.0, 50.0)
  frame(window, tree())
  dnd_start(window)
  // 拖着 item 经过第一个：换成 item 的样式（other 的不生效），载荷传给回调
  move_to(window, 220.0, 20.0)
  frame(window, tree())
  assert_eq(dnd_bg_at(window, first), dnd_solid(4))
  assert_eq(dnd_bg_at(window, second), dnd_solid(3))
  assert_true(log.contains("over payload"))
  // 经过只认 other 的第二个：item 拖动对它没有影响
  move_to(window, 220.0, 120.0)
  frame(window, tree())
  assert_eq(dnd_bg_at(window, first), dnd_solid(3))
  assert_eq(dnd_bg_at(window, second), dnd_solid(3))
  // 回到第一个，松开：拖动结束，样式恢复
  move_to(window, 220.0, 20.0)
  frame(window, tree())
  assert_eq(dnd_bg_at(window, first), dnd_solid(4))
  release_at(window, 220.0, 20.0)
  frame(window, tree())
  assert_eq(dnd_bg_at(window, first), dnd_solid(3))
}

///|
test "group_drag_over：同类型的拖动经过外层组时，组里的元素换样式；别的类型、不在组上时不生效" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let tree = () => {
    @ui.div()
    .child(dnd_source(log, dnd_weak()))
    .child(
      dnd_box(0.0, 100.0, 150.0, 100.0, 3)
      .group("zone")
      .child(
        @ui.div()
        .absolute()
        .left(10.0)
        .top(10.0)
        .size(40.0)
        .bg(color(5))
        .group_drag_over(dnd_item, "zone", s => s.bg(color(6)))
        .group_drag_over(dnd_other, "zone", s => s.bg(color(7))),
      ),
    )
  }
  let child = dnd_bounds(10.0, 110.0, 40.0, 40.0)
  frame(window, tree())
  assert_eq(dnd_bg_at(window, child), dnd_solid(5))
  dnd_start(window)
  // 鼠标在组上、不在元素自己上：组的拖过样式生效，只取 item 那一条
  move_to(window, 130.0, 190.0)
  frame(window, tree())
  assert_eq(dnd_bg_at(window, child), dnd_solid(6))
  // 鼠标在组外：恢复
  move_to(window, 300.0, 250.0)
  frame(window, tree())
  assert_eq(dnd_bg_at(window, child), dnd_solid(5))
  release_at(window, 300.0, 250.0)
  frame(window, tree())
  assert_eq(dnd_bg_at(window, child), dnd_solid(5))
}

// ---- 悬停 ----

///|
test "拖动期间：hover、group_hover、on_hover 都不生效，拖动结束后恢复" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let hover_log = []
  let tree = () => {
    @ui.div()
    .child(dnd_source(log, dnd_weak()))
    .child(
      dnd_box(200.0, 0.0, 100.0, 50.0, 3)
      .group("hz")
      .hover(s => s.bg(color(4)))
      .on_hover((hovered, _, _) => hover_log.push("hover \{hovered}"))
      .child(
        @ui.div()
        .absolute()
        .left(10.0)
        .top(10.0)
        .size(20.0)
        .bg(color(5))
        .group_hover("hz", s => s.bg(color(6))),
      ),
    )
  }
  let target = dnd_bounds(200.0, 0.0, 100.0, 50.0)
  let child = dnd_bounds(210.0, 10.0, 20.0, 20.0)
  frame(window, tree())
  // 没有拖动：悬停样式和回调都生效
  move_to(window, 280.0, 40.0)
  frame(window, tree())
  assert_eq(dnd_bg_at(window, target), dnd_solid(4))
  assert_eq(dnd_bg_at(window, child), dnd_solid(6))
  assert_eq(hover_log, ["hover true"])
  move_to(window, 300.0, 200.0)
  frame(window, tree())
  assert_eq(hover_log, ["hover true", "hover false"])
  hover_log.clear()
  // 开始拖动（指针还在源元素上），再把指针移到目标上：悬停不生效
  dnd_start(window)
  frame(window, tree())
  move_to(window, 280.0, 40.0)
  frame(window, tree())
  assert_eq(dnd_bg_at(window, target), dnd_solid(3))
  assert_eq(dnd_bg_at(window, child), dnd_solid(5))
  assert_eq(hover_log, [])
  // 在目标上松开（它不接收这种载荷）：拖动结束，鼠标还在上面，悬停样式重新生效
  release_at(window, 280.0, 40.0)
  frame(window, tree())
  assert_eq(dnd_bg_at(window, target), dnd_solid(4))
  assert_eq(dnd_bg_at(window, child), dnd_solid(6))
}

// ---- on_drop / can_drop ----

///|
/// 外层 (0,100) 起 300x150 登记 `outer`；里面 (20,120) 起 100x60 的 `inner` 也收 item；
/// (150,120) 起 100x60 的元素只收 other 类型。
fn dnd_drop_tree(
  log : Array[String],
  weak : DndWeak,
  inner_can_drop? : Ref[Bool],
) -> @ui.Div {
  let inner = dnd_box(20.0, 20.0, 100.0, 60.0, 5)
    .drag_over(dnd_item, (s, _, _, _) => s.bg(color(6)))
    .on_drop(dnd_item, (value, _, _) => log.push("inner \{value}"))
  if inner_can_drop is Some(allowed) {
    inner.can_drop(dnd_item, (value, _, _) => allowed.val && value == "payload")
    |> ignore
  }
  @ui.div()
  .child(dnd_source(log, weak))
  .child(
    dnd_box(0.0, 100.0, 300.0, 150.0, 3)
    .on_drop(dnd_item, (value, _, _) => log.push("outer \{value}"))
    .child(inner)
    .child(
      dnd_box(150.0, 20.0, 100.0, 60.0, 4).on_drop(dnd_other, (_, _, _) => {
        log.push("other")
      }),
    ),
  )
}

///|
test "on_drop：交给鼠标下最上层、登记了同类型回调的元素，外层收不到；类型不符的元素让给下面" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let weak = dnd_weak()
  frame(window, dnd_drop_tree(log, weak))
  // 落在内层：只有内层收到，载荷是拖动的值
  dnd_start(window)
  move_to(window, 40.0, 140.0)
  release_at(window, 40.0, 140.0)
  assert_eq(log, ["start payload 30,10", "inner payload"])
  assert_false(app.has_active_drag())
  assert_true(dnd_item.value() is None)
  assert_false(dnd_preview_alive(weak))
  log.clear()
  // 落在只收 other 类型的元素上：它不接收，外层接收
  dnd_start(window)
  move_to(window, 170.0, 140.0)
  release_at(window, 170.0, 140.0)
  assert_eq(log, ["start payload 30,10", "outer payload"])
  log.clear()
  // 落在外层上、没有子元素的地方
  dnd_start(window)
  move_to(window, 280.0, 240.0)
  release_at(window, 280.0, 240.0)
  assert_eq(log, ["start payload 30,10", "outer payload"])
  log.clear()
  // 落在谁也不收的地方：什么也不发生，拖动照样结束
  dnd_start(window)
  move_to(window, 350.0, 20.0)
  release_at(window, 350.0, 20.0)
  assert_eq(log, ["start payload 30,10"])
  assert_false(app.has_active_drag())
}

///|
test "on_drop：同一个元素上登记的几个回调都收到同一个载荷，放下后窗口要重绘" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let tree = () => {
    @ui.div()
    .child(dnd_source(log, dnd_weak()))
    .child(
      dnd_box(200.0, 100.0, 100.0, 80.0, 3)
      .on_drop(dnd_item, (value, _, _) => log.push("a \{value}"))
      .on_drop(dnd_item, (value, _, _) => log.push("b \{value}")),
    )
  }
  frame(window, tree())
  dnd_start(window)
  move_to(window, 220.0, 120.0)
  log.clear()
  frame(window, tree())
  assert_false(window.is_dirty())
  release_at(window, 220.0, 120.0)
  assert_eq(log, ["a payload", "b payload"])
  assert_true(window.is_dirty())
}

///|
test "can_drop：不通过时不调用 on_drop，drag_over 样式也不生效，载荷作废，外层也收不到" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let weak = dnd_weak()
  let allowed = Ref(false)
  let tree = () => dnd_drop_tree(log, weak, inner_can_drop=allowed)
  let inner = dnd_bounds(20.0, 120.0, 100.0, 60.0)
  frame(window, tree())
  // 不能放：样式没变，放下后谁也收不到，拖动结束
  dnd_start(window)
  move_to(window, 40.0, 140.0)
  frame(window, tree())
  assert_eq(dnd_bg_at(window, inner), dnd_solid(5))
  release_at(window, 40.0, 140.0)
  assert_eq(log, ["start payload 30,10"])
  assert_false(app.has_active_drag())
  assert_true(dnd_item.value() is None)
  assert_false(dnd_preview_alive(weak))
  log.clear()
  // 判断改成通过：样式生效，放下时内层收到，外层仍收不到
  allowed.val = true
  frame(window, tree())
  dnd_start(window)
  move_to(window, 40.0, 140.0)
  frame(window, tree())
  assert_eq(dnd_bg_at(window, inner), dnd_solid(6))
  release_at(window, 40.0, 140.0)
  assert_eq(log, ["start payload 30,10", "inner payload"])
}

// ---- 没人接收的拖动 ----

///|
test "松开鼠标：没有元素接收的拖动随之结束，预览释放、钥匙清空；任何键松开都结束" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let weak = dnd_weak()
  let tree = () => {
    @ui.div()
    .child(dnd_source(log, weak))
    .child(
      // 只收 other 类型：item 的拖动放在它上面也没人接收
      dnd_box(200.0, 100.0, 100.0, 80.0, 3).on_drop(dnd_other, (_, _, _) => {
        log.push("other")
      }),
    )
  }
  frame(window, tree())
  // 松在没有任何元素的地方
  dnd_start(window)
  frame(window, tree())
  assert_true(dnd_preview_alive(weak))
  release_at(window, 350.0, 250.0)
  assert_false(app.has_active_drag())
  assert_false(dnd_preview_alive(weak))
  assert_true(dnd_item.value() is None)
  assert_true(window.is_dirty())
  // 松在只收别的类型的元素上
  dnd_start(window)
  move_to(window, 220.0, 120.0)
  release_at(window, 220.0, 120.0)
  assert_false(app.has_active_drag())
  // 别的键松开也结束
  dnd_start(window)
  window.dispatch_mouse_event(
    Up({
      button: Right,
      position: pt(30.0, 10.0),
      modifiers: @ui.Modifiers::none(),
    }),
  )
  assert_false(app.has_active_drag())
  assert_false(dnd_preview_alive(weak))
  assert_eq(log, [
    "start payload 30,10", "start payload 30,10", "start payload 30,10",
  ])
}

// ---- 光标 ----

///|
test "光标：拖动期间取被拖元素的光标，不管指针下的元素要什么；没设置就是箭头；可以改，拖完恢复" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let tree = () => {
    @ui.div()
    .child(dnd_source(log, dnd_weak()).cursor(ResizeColumn))
    .child(
      @ui.div()
      .id("plain")
      .absolute()
      .left(0.0)
      .top(100.0)
      .w(100.0)
      .h(50.0)
      .on_drag(dnd_other, 7, (_, _, _, app) => @ui.Empty::view(app)),
    )
    .child(dnd_box(200.0, 0.0, 100.0, 50.0, 3).cursor_pointer())
  }
  frame(window, tree())
  move_to(window, 250.0, 20.0)
  assert_true(window.cursor_style() is Pointer)
  assert_true(app.active_drag_cursor_style() is None)
  // 拖着有光标的元素：指针移到要指针光标的元素上，仍是被拖元素的光标
  dnd_start(window)
  move_to(window, 250.0, 20.0)
  assert_true(app.active_drag_cursor_style() is Some(ResizeColumn))
  assert_true(window.cursor_style() is ResizeColumn)
  // 改光标：返回真，窗口重绘
  frame(window, tree())
  assert_true(app.set_active_drag_cursor_style(Text, window))
  assert_true(window.is_dirty())
  assert_true(window.cursor_style() is Text)
  release_at(window, 250.0, 20.0)
  assert_true(window.cursor_style() is Pointer)
  assert_false(app.set_active_drag_cursor_style(Text, window))
  // 没设置光标的元素：拖动期间是箭头，不是指针下元素的光标
  press_at(window, 10.0, 110.0)
  move_to(window, 40.0, 110.0)
  assert_true(app.has_active_drag())
  assert_true(app.active_drag_cursor_style() is None)
  move_to(window, 250.0, 20.0)
  assert_true(window.cursor_style() is Arrow)
  release_at(window, 250.0, 20.0)
  assert_true(window.cursor_style() is Pointer)
}

// ---- 系统文件拖进窗口 ----

///|
/// 外层 (0,0) 起 200x100 接收文件：记下拖动中的移动和放下。
fn dnd_file_tree(log : Array[String]) -> @ui.Div {
  @ui.div().child(
    dnd_box(0.0, 0.0, 200.0, 100.0, 3)
    .drag_over(@ui.external_paths, (s, _, _, _) => s.bg(color(4)))
    .on_drag_move(@ui.external_paths, (e, _, _) => {
      log.push("move \{e.event.position.x} \{e.drag.paths.join(",")}")
    })
    .on_drop(@ui.external_paths, (e, _, _) => {
      log.push("drop \{e.paths.join(",")}")
    }),
  )
}

///|
test "系统文件：进入、移动、放下、离开各自的效果，放下时的路径以平台这时送来的为准" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let area = dnd_bounds(0.0, 0.0, 200.0, 100.0)
  frame(window, dnd_file_tree(log))
  // 进入：成为一次拖动，位置按一次鼠标移动分发（拖动监听者收到）
  window.dispatch_file_drop(Entered(paths=["/a.png"], position=pt(10.0, 10.0)))
  assert_true(app.has_active_drag())
  assert_eq(@ui.external_paths.value().map(p => p.paths), Some(["/a.png"]))
  assert_eq(log, ["move 10 /a.png"])
  assert_eq(window.mouse_position().map(p => (p.x, p.y)), Some((10.0, 10.0)))
  assert_true(window.is_dirty())
  frame(window, dnd_file_tree(log))
  assert_eq(dnd_bg_at(window, area), dnd_solid(4))
  // 移动：外观跟着指针
  window.dispatch_file_drop(Pending(position=pt(150.0, 50.0)))
  assert_eq(log, ["move 10 /a.png", "move 150 /a.png"])
  window.dispatch_file_drop(Pending(position=pt(300.0, 250.0)))
  frame(window, dnd_file_tree(log))
  assert_eq(dnd_bg_at(window, area), dnd_solid(3))
  // 放下：载荷换成平台这时送来的路径，放下回调收到它，拖动随之结束
  log.clear()
  window.dispatch_file_drop(
    Submit(paths=["/b.png", "/c.txt"], position=pt(50.0, 50.0)),
  )
  assert_eq(log, ["drop /b.png,/c.txt"])
  assert_false(app.has_active_drag())
  assert_true(@ui.external_paths.value() is None)
  assert_true(window.is_dirty())
}

///|
test "系统文件：放在没人接收的地方载荷也作废；离开窗口取消拖动并清掉悬停" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  frame(window, dnd_file_tree(log))
  window.dispatch_file_drop(
    Entered(paths=["/a.png"], position=pt(300.0, 200.0)),
  )
  window.dispatch_file_drop(Submit(paths=["/a.png"], position=pt(300.0, 200.0)))
  assert_false(app.has_active_drag())
  assert_true(@ui.external_paths.value() is None)
  assert_false(log.any(entry => entry.has_prefix("drop")))
  // 离开：拖动取消，不触发放下，指针不再算在窗口里
  window.dispatch_file_drop(Entered(paths=["/a.png"], position=pt(50.0, 50.0)))
  assert_true(app.has_active_drag())
  window.dispatch_file_drop(Exited)
  assert_false(app.has_active_drag())
  assert_true(@ui.external_paths.value() is None)
  assert_eq(window.mouse_position(), None)
  assert_true(window.is_dirty())
  // 之后什么也没有在拖动时，离开不做什么
  window.dispatch_file_drop(Exited)
  assert_false(app.has_active_drag())
  assert_false(log.any(entry => entry.has_prefix("drop")))
}

///|
test "系统文件：没有进入就来的移动只是一次普通的鼠标移动；没有进入就放下什么也不会发生" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  frame(window, dnd_file_tree(log))
  window.dispatch_file_drop(Pending(position=pt(10.0, 10.0)))
  assert_false(app.has_active_drag())
  assert_eq(window.mouse_position().map(p => (p.x, p.y)), Some((10.0, 10.0)))
  window.dispatch_file_drop(Submit(paths=["/a.png"], position=pt(10.0, 10.0)))
  assert_false(app.has_active_drag())
  assert_true(@ui.external_paths.value() is None)
  assert_eq(log, [])
}

///|
test "系统文件：已经有拖动时进入不会换掉它；放下按这次拖动的类型交给接收的元素" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let tree = () => {
    @ui.div()
    .child(dnd_source(log, dnd_weak()))
    .child(
      dnd_box(200.0, 100.0, 100.0, 80.0, 3)
      .on_drop(dnd_item, (value, _, _) => log.push("item \{value}"))
      .on_drop(@ui.external_paths, (e, _, _) => {
        log.push("files \{e.paths.join(",")}")
      }),
    )
  }
  frame(window, tree())
  dnd_start(window)
  log.clear()
  // 元素的拖动还在进行：系统文件进入只当一次鼠标移动，拖动不被换掉
  window.dispatch_file_drop(
    Entered(paths=["/a.png"], position=pt(220.0, 120.0)),
  )
  assert_true(app.has_active_drag())
  assert_true(@ui.external_paths.value() is None)
  assert_true(dnd_item.value() is Some("payload"))
  // 放下：松开的分发照常，收到的是元素拖动的载荷，不是文件
  window.dispatch_file_drop(Submit(paths=["/a.png"], position=pt(220.0, 120.0)))
  assert_eq(log, ["item payload"])
  assert_false(app.has_active_drag())
  assert_true(@ui.external_paths.value() is None)
}

///|
test "系统文件：连着两次进入，第二次不换掉第一次的路径" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  frame(window, @ui.div().child(dnd_box(0.0, 0.0, 100.0, 100.0, 3)))
  window.dispatch_file_drop(Entered(paths=["/first"], position=pt(10.0, 10.0)))
  window.dispatch_file_drop(Entered(paths=["/second"], position=pt(20.0, 20.0)))
  assert_eq(@ui.external_paths.value().map(p => p.paths), Some(["/first"]))
  assert_true(app.stop_active_drag(window))
  assert_true(@ui.external_paths.value() is None)
}

// ---- 缓存视图 ----

///|
test "缓存视图：沿用上一帧时，里面的拖动、拖动监听、放下都还有效" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let (cached, renders) = panel(app, (_, _) => {
    @ui.div()
    .size_full()
    .child(
      @ui.div()
      .id("cached-source")
      .absolute()
      .left(0.0)
      .top(0.0)
      .w(40.0)
      .h(100.0)
      .on_drag(dnd_item, "cached", (value, offset, _, app) => {
        log.push("start \{value} \{offset.x},\{offset.y}")
        @ui.Empty::view(app)
      }),
    )
    .child(
      @ui.div()
      .absolute()
      .left(60.0)
      .top(0.0)
      .w(40.0)
      .h(100.0)
      .on_drag_move(dnd_item, (e, _, _) => log.push("move \{e.drag}"))
      .on_drop(dnd_item, (value, _, _) => log.push("drop \{value}")),
    )
  })
  let (root, _) = host(app, window, () => {
    @ui.div().child(@ui.cached_view(cached, box100()))
  })
  render(window)
  root.notify(app)
  render(window)
  assert_eq(renders.val, 1)
  press_at(window, 10.0, 10.0)
  move_to(window, 20.0, 10.0)
  move_to(window, 80.0, 50.0)
  release_at(window, 80.0, 50.0)
  assert_eq(log, ["start cached 20,10", "move cached", "drop cached"])
  assert_false(app.has_active_drag())
}
