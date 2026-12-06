// Tab 顺序（GPUI 的 `tab_index`、`tab_stop`、`tab_group`）：真实按 Tab 键，看焦点按
// 什么顺序走；焦点陷阱、缓存视图、自建焦点句柄的元素也一样。

///|
/// 一个可获得焦点的小方块，用 `handle` 登记。
fn tab_item(name : String, handle : @ui.FocusHandle) -> @ui.Div {
  @ui.div().id(name).w(20.0).h(10.0).track_focus(handle)
}

///|
/// 现在获得焦点的是 `entries` 里的哪一个，没有就是 "none"。
fn tab_focused(
  window : @ui.Window,
  entries : Array[(String, @ui.FocusHandle)],
) -> String {
  for entry in entries {
    if entry.1.is_focused(window) {
      return entry.0
    }
  }
  "none"
}

///|
/// 连按 `count` 次 Tab（`reverse` 为 Shift-Tab），记下每次之后焦点在哪。
fn tab_walk(
  window : @ui.Window,
  entries : Array[(String, @ui.FocusHandle)],
  count : Int32,
  reverse~ : Bool = false,
) -> Array[String] {
  let seen = []
  for _ in 0..<count {
    key(window, if reverse { "shift-tab" } else { "tab" }) |> ignore
    seen.push(tab_focused(window, entries))
  }
  seen
}

///|
test "Tab 顺序：tab_index 小的靠前，负数在 0 之前，相同的按绘制顺序，不是停靠点的跳过；Shift-Tab 反着走" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let a = app.focus_handle().tab_stop(true).tab_index(2)
  let b = app.focus_handle().tab_stop(true).tab_index(0)
  let c = app.focus_handle().tab_stop(true).tab_index(1)
  let d = app.focus_handle().tab_stop(true).tab_index(-1)
  let e = app.focus_handle().tab_stop(false).tab_index(0)
  let entries = [("a", a), ("b", b), ("c", c), ("d", d), ("e", e)]
  frame(
    window,
    @ui.div()
    .child(tab_item("a", a))
    .child(tab_item("b", b))
    .child(tab_item("c", c))
    .child(tab_item("d", d))
    .child(tab_item("e", e)),
  )
  // 没有焦点：Tab 取顺序里的第一个；一圈之后绕回来
  assert_eq(tab_walk(window, entries, 5), ["d", "b", "c", "a", "d"])
  // 反着走：从 d 往前绕到最后一个
  assert_eq(tab_walk(window, entries, 4, reverse=true), ["a", "c", "b", "d"])
}

///|
test "Tab 顺序：没有焦点时 Shift-Tab 取最后一个；没有 tab_index 的句柄就是绘制顺序" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let a = app.focus_handle().tab_stop(true)
  let b = app.focus_handle().tab_stop(true)
  let c = app.focus_handle().tab_stop(true)
  let entries = [("a", a), ("b", b), ("c", c)]
  frame(
    window,
    @ui.div()
    .child(tab_item("a", a))
    .child(tab_item("b", b))
    .child(tab_item("c", c)),
  )
  assert_eq(tab_walk(window, entries, 1, reverse=true), ["c"])
  assert_eq(tab_walk(window, entries, 4), ["a", "b", "c", "a"])
}

///|
test "Tab 顺序：焦点在不是停靠点的元素上（比如容器）时，Tab 从它所在的位置往后找，Shift-Tab 往前找" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let first = app.focus_handle().tab_stop(true)
  let container = app.focus_handle()
  let last = app.focus_handle().tab_stop(true)
  let entries = [("first", first), ("container", container), ("last", last)]
  frame(
    window,
    @ui.div()
    .child(tab_item("first", first))
    .child(tab_item("container", container))
    .child(tab_item("last", last)),
  )
  container.focus(window)
  assert_eq(tab_walk(window, entries, 1), ["last"])
  container.focus(window)
  assert_eq(tab_walk(window, entries, 1, reverse=true), ["first"])
}

///|
test "Tab 组：组里的 tab_index 从 0 数起，组按自己的 tab_index 排进外层，组里的元素排在一起" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let o1 = app.focus_handle().tab_stop(true).tab_index(0)
  let o2 = app.focus_handle().tab_stop(true).tab_index(10)
  let o3 = app.focus_handle().tab_stop(true).tab_index(-1)
  let p = app.focus_handle().tab_stop(true).tab_index(1)
  let q = app.focus_handle().tab_stop(true).tab_index(0)
  let entries = [("o1", o1), ("o2", o2), ("o3", o3), ("p", p), ("q", q)]
  frame(
    window,
    @ui.div()
    .child(tab_item("o1", o1))
    .child(tab_item("o2", o2))
    .child(
      // 组在外层的位置是 3；组自己的容器不是停靠点
      @ui.div()
      .id("group")
      .tab_group()
      .tab_index(3)
      .tab_stop(false)
      .child(tab_item("p", p))
      .child(tab_item("q", q)),
    )
    .child(tab_item("o3", o3)),
  )
  assert_eq(tab_walk(window, entries, 6), ["o3", "o1", "q", "p", "o2", "o3"])
}

///|
test "Tab 组：容器自己的句柄登记在组里面，聚焦容器再按 Tab 进到这个组的第一站（GPUI 的 focus_next_from_tab_group_container_enters_that_group）" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let group_a = app.focus_handle()
  let item_a = app.focus_handle().tab_stop(true)
  let group_b = app.focus_handle()
  let item_b = app.focus_handle().tab_stop(true)
  let group = (
    container : @ui.FocusHandle,
    item : @ui.FocusHandle,
    name : String,
  ) => {
    @ui.div()
    .id(name)
    .track_focus(container)
    .tab_group()
    .child(tab_item(name + "-item", item))
  }
  frame(
    window,
    @ui.div()
    .child(group(group_a, item_a, "a"))
    .child(group(group_b, item_b, "b")),
  )
  group_b.focus(window)
  window.focus_next()
  assert_true(item_b.is_focused(window))
  group_a.focus(window)
  window.focus_next()
  assert_true(item_a.is_focused(window))
  // 往前：第二个组的元素之前的停靠点是第一个组的元素（容器不是停靠点）
  item_b.focus(window)
  window.focus_next(reverse=true)
  assert_true(item_a.is_focused(window))
  // 从第二个容器往前也一样
  group_b.focus(window)
  window.focus_next(reverse=true)
  assert_true(item_a.is_focused(window))
}

///|
test "焦点陷阱：陷阱里按同样的顺序循环，出不去；出现时把焦点移到顺序里的第一站，不是绘制的第一个" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let outside = app.focus_handle().tab_stop(true).tab_index(0)
  let container = app.focus_handle()
  let a = app.focus_handle().tab_stop(true).tab_index(2)
  let b = app.focus_handle().tab_stop(true).tab_index(0)
  let c = app.focus_handle().tab_stop(true).tab_index(1)
  let entries = [("outside", outside), ("a", a), ("b", b), ("c", c)]
  let tree = () => {
    @ui.div()
    .child(tab_item("outside", outside))
    .child(
      @ui.div()
      .id("trap")
      .focus_trap(container)
      .child(tab_item("a", a))
      .child(tab_item("b", b))
      .child(tab_item("c", c)),
    )
  }
  window.focus_next()
  frame(window, tree())
  // 陷阱出现的这一帧末，焦点移进去：第一站是 tab_index 最小的 b
  assert_eq(tab_focused(window, entries), "b")
  assert_eq(tab_walk(window, entries, 4), ["c", "a", "b", "c"])
  assert_eq(tab_walk(window, entries, 4, reverse=true), ["b", "a", "c", "b"])
}

///|
test "缓存视图：沿用上一帧时，里面的 Tab 登记按所在的组重放，顺序不变" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let o1 = app.focus_handle().tab_stop(true).tab_index(0)
  let o2 = app.focus_handle().tab_stop(true).tab_index(3)
  let p = app.focus_handle().tab_stop(true).tab_index(2)
  let q = app.focus_handle().tab_stop(true).tab_index(1)
  let entries = [("o1", o1), ("o2", o2), ("p", p), ("q", q)]
  let (cached, renders) = panel(app, (_, _) => {
    @ui.div().size_full().child(tab_item("p", p)).child(tab_item("q", q))
  })
  let (root, _) = host(app, window, () => {
    @ui.div()
    .child(tab_item("o1", o1))
    .child(
      @ui.div()
      .id("group")
      .tab_group()
      .tab_index(5)
      .tab_stop(false)
      .child(@ui.cached_view(cached, box100())),
    )
    .child(tab_item("o2", o2))
  })
  render(window)
  root.notify(app)
  render(window)
  assert_eq(renders.val, 1)
  // 组在外层的位置是 5：o1(0)、o2(3) 之后才是组里的 q(1)、p(2)
  assert_eq(tab_walk(window, entries, 5), ["o1", "o2", "q", "p", "o1"])
}

///|
/// 自建焦点句柄的元素：按元素编号跨帧保存，获得焦点时记下名字。
fn tab_auto(name : String, log : Array[String]) -> @ui.Div {
  @ui.div().id(name).w(20.0).h(10.0).on_focus((_, _, _) => log.push(name))
}

///|
test "tab_index：没有 track_focus 的元素按编号自建焦点句柄，按 tab_index 排；没有编号的、只设 tab_stop 的不可获得焦点" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let log = []
  let tree = () => {
    @ui.div()
    .child(tab_auto("a", log).tab_index(2))
    .child(tab_auto("b", log).tab_index(1))
    // 只设 tab_stop 不会让元素可获得焦点
    .child(tab_auto("c", log).tab_stop(true))
    // 没有编号：没处保存句柄
    .child(
      @ui.div()
      .w(20.0)
      .h(10.0)
      .tab_index(0)
      .on_focus((_, _, _) => log.push("anonymous")),
    )
  }
  frame(window, tree())
  for _ in 0..<3 {
    key(window, "tab") |> ignore
    frame(window, tree())
  }
  assert_eq(log, ["b", "a", "b"])
  // 鼠标按下也能让它获得焦点
  log.clear()
  press_at(window, 5.0, 5.0)
  frame(window, tree())
  assert_eq(log, ["a"])
}

///|
test "tab_group 本身不是焦点：没有 tab_index 的组按 0 排，组里的元素跟在同一位置的元素之后" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let before = app.focus_handle().tab_stop(true)
  let inside = app.focus_handle().tab_stop(true)
  let after = app.focus_handle().tab_stop(true)
  let entries = [("before", before), ("inside", inside), ("after", after)]
  frame(
    window,
    @ui.div()
    .child(tab_item("before", before))
    .child(@ui.div().tab_group().child(tab_item("inside", inside)))
    .child(tab_item("after", after)),
  )
  // 路径：before [0]、after [0]、inside [0, 0]：外层同位置的元素排在组里的元素前面
  assert_eq(tab_walk(window, entries, 3), ["before", "after", "inside"])
}
