// 焦点陷阱 `Div::focus_trap`：Tab / Shift-Tab 只在里面循环，出现时移入焦点，
// 消失时还原焦点；嵌套时最内层接管，推迟绘制的元素和缓存视图里的也算。

///|
/// 10 x 10 的可获得焦点的元素。
fn trap_stop(handle : @ui.FocusHandle) -> @ui.Div {
  @ui.div().size(10.0).track_focus(handle)
}

///|
fn trap_stops(app : @ui.App, count : Int32) -> Array[@ui.FocusHandle] {
  let handles = []
  for _ in 0..<count {
    handles.push(app.focus_handle().tab_stop(true))
  }
  handles
}

///|
fn trap_tab(window : @ui.Window) -> Unit {
  key(window, "tab") |> ignore
}

///|
fn trap_shift_tab(window : @ui.Window) -> Unit {
  key(window, "shift-tab") |> ignore
}

///|
/// 陷阱前后各有两个背景上的停靠点：陷阱里依次是 `inside`。
fn trap_tree(
  before : Array[@ui.FocusHandle],
  after : Array[@ui.FocusHandle],
  trap : @ui.Div,
) -> @ui.Div {
  let root = @ui.div().size_full()
  for handle in before {
    root.child(trap_stop(handle)) |> ignore
  }
  root.child(trap) |> ignore
  for handle in after {
    root.child(trap_stop(handle)) |> ignore
  }
  root
}

///|
test "Tab 在陷阱里循环：到末尾回到开头，Shift-Tab 反向，焦点出不去" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let outside = trap_stops(app, 4)
  let inside = trap_stops(app, 3)
  let container = app.focus_handle()
  let tree = () => {
    let trap = @ui.div().size(100.0).focus_trap(container)
    for handle in inside {
      trap.child(trap_stop(handle)) |> ignore
    }
    trap_tree([outside[0], outside[1]], [outside[2], outside[3]], trap)
  }
  frame(window, tree())
  // 出现时焦点移到第一个停靠点
  assert_true(inside[0].is_focused(window))
  trap_tab(window)
  assert_true(inside[1].is_focused(window))
  trap_tab(window)
  assert_true(inside[2].is_focused(window))
  trap_tab(window)
  assert_true(inside[0].is_focused(window))
  trap_shift_tab(window)
  assert_true(inside[2].is_focused(window))
  trap_shift_tab(window)
  assert_true(inside[1].is_focused(window))
  // 转很多圈也没有碰过陷阱外面的停靠点
  for _ in 0..<20 {
    trap_tab(window)
    assert_true(container.contains_focused(window))
  }
  for handle in outside {
    assert_false(handle.is_focused(window))
  }
}

///|
test "焦点在陷阱外时，陷阱不拦截 Tab：按全窗口的顺序走" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let outside = trap_stops(app, 4)
  let inside = trap_stops(app, 2)
  let container = app.focus_handle()
  let tree = () => {
    let trap = @ui.div().size(100.0).focus_trap(container, auto_focus=false)
    for handle in inside {
      trap.child(trap_stop(handle)) |> ignore
    }
    trap_tree([outside[0], outside[1]], [outside[2], outside[3]], trap)
  }
  frame(window, tree())
  outside[1].focus(window)
  assert_true(window.active_focus_trap() is None)
  // 全窗口的顺序：outside[0], outside[1], inside[0], inside[1], outside[2], ...
  trap_tab(window)
  assert_true(inside[0].is_focused(window))
  assert_true(window.active_focus_trap() is Some(_))
  // 进了陷阱就出不去了
  trap_tab(window)
  trap_tab(window)
  assert_true(inside[0].is_focused(window))
  outside[2].focus(window)
  trap_tab(window)
  assert_true(outside[3].is_focused(window))
}

///|
test "嵌套的陷阱：焦点所在的最内层接管 Tab" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let outer_stops = trap_stops(app, 2)
  let inner_stops = trap_stops(app, 2)
  let outer = app.focus_handle()
  let inner = app.focus_handle()
  let tree = () => {
    @ui.div()
    .size_full()
    .child(
      @ui.div()
      .size(200.0)
      .focus_trap(outer, auto_focus=false)
      .child(trap_stop(outer_stops[0]))
      .child(
        @ui.div()
        .size(50.0)
        .focus_trap(inner, auto_focus=false)
        .child(trap_stop(inner_stops[0]))
        .child(trap_stop(inner_stops[1])),
      )
      .child(trap_stop(outer_stops[1])),
    )
  }
  frame(window, tree())
  // 在内层：只在内层的两个之间循环，碰不到外层的
  inner_stops[1].focus(window)
  assert_true(window.active_focus_trap() is Some(h) && h.id() == inner.id())
  trap_tab(window)
  assert_true(inner_stops[0].is_focused(window))
  trap_tab(window)
  assert_true(inner_stops[1].is_focused(window))
  trap_shift_tab(window)
  trap_shift_tab(window)
  assert_true(inner_stops[1].is_focused(window))
  // 在外层、内层之外：外层的循环包含内层的停靠点
  outer_stops[1].focus(window)
  assert_true(window.active_focus_trap() is Some(h) && h.id() == outer.id())
  trap_tab(window)
  assert_true(outer_stops[0].is_focused(window))
  trap_tab(window)
  assert_true(inner_stops[0].is_focused(window))
  trap_tab(window)
  // 进了内层，外层的 outer_stops[1] 就轮不到了
  assert_true(inner_stops[1].is_focused(window))
  trap_tab(window)
  assert_true(inner_stops[0].is_focused(window))
}

///|
test "出现时的初始焦点：指定的句柄优先，否则第一个停靠点，一个都没有就是容器" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let inside = trap_stops(app, 3)
  let container = app.focus_handle()
  let build = (initial : @ui.FocusHandle?) => {
    let trap = match initial {
      Some(handle) =>
        @ui.div().size(100.0).focus_trap(container, initial_focus=handle)
      None => @ui.div().size(100.0).focus_trap(container)
    }
    for handle in inside {
      trap.child(trap_stop(handle)) |> ignore
    }
    trap
  }
  // 指定了初始焦点
  frame(window, @ui.div().size_full())
  frame(window, @ui.div().size_full().child(build(Some(inside[2]))))
  assert_true(inside[2].is_focused(window))
  // 没指定：第一个停靠点
  frame(window, @ui.div().size_full())
  frame(window, @ui.div().size_full().child(build(None)))
  assert_true(inside[0].is_focused(window))
  // 指定的句柄不在陷阱里：忽略
  let stray = app.focus_handle().tab_stop(true)
  frame(window, @ui.div().size_full())
  frame(window, @ui.div().size_full().child(build(Some(stray))))
  assert_true(inside[0].is_focused(window))
  // 里面没有停靠点：焦点落在容器上，Tab 也留在容器上
  frame(window, @ui.div().size_full())
  frame(
    window,
    @ui.div().size_full().child(@ui.div().size(100.0).focus_trap(container)),
  )
  assert_true(container.is_focused(window))
  trap_tab(window)
  assert_true(container.is_focused(window))
  trap_shift_tab(window)
  assert_true(container.is_focused(window))
}

///|
test "焦点已经在陷阱里时，出现不抢焦点；auto_focus 为假时不移入" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let inside = trap_stops(app, 3)
  let container = app.focus_handle()
  let build = (auto_focus : Bool) => {
    let trap = @ui.div().size(100.0).focus_trap(container, auto_focus~)
    for handle in inside {
      trap.child(trap_stop(handle)) |> ignore
    }
    @ui.div().size_full().child(trap)
  }
  inside[1].focus(window)
  frame(window, build(true))
  assert_true(inside[1].is_focused(window))
  let other = app.focus_handle().tab_stop(true)
  frame(window, @ui.div().size_full().child(trap_stop(other)))
  other.focus(window)
  frame(window, build(false))
  assert_true(other.is_focused(window))
}

///|
test "陷阱消失后，焦点还给出现时有焦点的元素" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let opener = app.focus_handle().tab_stop(true)
  let inside = trap_stops(app, 2)
  let container = app.focus_handle()
  let tree = (open : Bool) => {
    let root = @ui.div().size_full().child(trap_stop(opener))
    if open {
      let trap = @ui.div().size(100.0).focus_trap(container)
      for handle in inside {
        trap.child(trap_stop(handle)) |> ignore
      }
      root.child(trap)
    } else {
      root
    }
  }
  frame(window, tree(false))
  opener.focus(window)
  frame(window, tree(true))
  assert_true(inside[0].is_focused(window))
  trap_tab(window)
  assert_true(inside[1].is_focused(window))
  frame(window, tree(false))
  assert_true(opener.is_focused(window))
  // 再打开一次：重新记下当时的焦点
  frame(window, tree(true))
  assert_true(inside[0].is_focused(window))
  frame(window, tree(false))
  assert_true(opener.is_focused(window))
}

///|
test "出现时没有焦点：消失后取消焦点，而不是停在已经不存在的元素上" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let inside = trap_stops(app, 2)
  let container = app.focus_handle()
  let tree = (open : Bool) => {
    let root = @ui.div().size_full()
    if open {
      let trap = @ui.div().size(100.0).focus_trap(container)
      for handle in inside {
        trap.child(trap_stop(handle)) |> ignore
      }
      root.child(trap)
    } else {
      root
    }
  }
  frame(window, tree(false))
  assert_true(window.focused_id() is None)
  frame(window, tree(true))
  assert_true(inside[0].is_focused(window))
  frame(window, tree(false))
  assert_true(window.focused_id() is None)
}

///|
test "消失时焦点已不在陷阱里：不还原；restore_focus 为假时不还原" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let opener = app.focus_handle().tab_stop(true)
  let elsewhere = app.focus_handle().tab_stop(true)
  let inside = trap_stops(app, 1)
  let container = app.focus_handle()
  let tree = (open : Bool, restore : Bool) => {
    let root = @ui.div()
      .size_full()
      .child(trap_stop(opener))
      .child(trap_stop(elsewhere))
    if open {
      let trap = @ui.div()
        .size(100.0)
        .focus_trap(container, restore_focus=restore)
      for handle in inside {
        trap.child(trap_stop(handle)) |> ignore
      }
      root.child(trap)
    } else {
      root
    }
  }
  frame(window, tree(false, true))
  opener.focus(window)
  frame(window, tree(true, true))
  assert_true(inside[0].is_focused(window))
  // 点到了陷阱外面的元素，之后陷阱消失：焦点留在 elsewhere
  elsewhere.focus(window)
  frame(window, tree(false, true))
  assert_true(elsewhere.is_focused(window))
  // restore_focus 为假：消失后不还原（焦点原样不动）
  opener.focus(window)
  frame(window, tree(true, false))
  assert_true(inside[0].is_focused(window))
  frame(window, tree(false, false))
  assert_true(inside[0].is_focused(window))
}

///|
test "嵌套的陷阱一起消失：还原到最外层出现时的焦点" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let opener = app.focus_handle().tab_stop(true)
  let outer_stop = app.focus_handle().tab_stop(true)
  let inner_stop = app.focus_handle().tab_stop(true)
  let outer = app.focus_handle()
  let inner = app.focus_handle()
  let tree = (outer_open : Bool, inner_open : Bool) => {
    let root = @ui.div().size_full().child(trap_stop(opener))
    if outer_open {
      let trap = @ui.div()
        .size(200.0)
        .focus_trap(outer)
        .child(trap_stop(outer_stop))
      if inner_open {
        trap.child(
          @ui.div().size(50.0).focus_trap(inner).child(trap_stop(inner_stop)),
        )
        |> ignore
      }
      root.child(trap)
    } else {
      root
    }
  }
  frame(window, tree(false, false))
  opener.focus(window)
  frame(window, tree(true, false))
  assert_true(outer_stop.is_focused(window))
  // 里层出现：焦点移进去
  frame(window, tree(true, true))
  assert_true(inner_stop.is_focused(window))
  // 只有里层消失：还给外层里原来的元素
  frame(window, tree(true, false))
  assert_true(outer_stop.is_focused(window))
  // 再来一次，这次一起消失：最终回到最外层出现时的焦点
  frame(window, tree(true, true))
  assert_true(inner_stop.is_focused(window))
  frame(window, tree(false, false))
  assert_true(opener.is_focused(window))
}

///|
test "推迟绘制的元素也算在陷阱里：Tab 循环包含它" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let outside = trap_stops(app, 2)
  let inside = trap_stops(app, 2)
  let menu = app.focus_handle().tab_stop(true)
  let container = app.focus_handle()
  let tree = () => {
    let trap = @ui.div()
      .size(100.0)
      .focus_trap(container)
      .child(trap_stop(inside[0]))
      .child(
        @ui.div()
        .size(20.0)
        .child(
          @ui.deferred(
            @ui.div()
            .absolute()
            .top(150.0)
            .left(150.0)
            .size(30.0)
            .track_focus(menu),
          ),
        ),
      )
      .child(trap_stop(inside[1]))
    trap_tree([outside[0]], [outside[1]], trap)
  }
  frame(window, tree())
  assert_true(inside[0].is_focused(window))
  // 推迟绘制的元素在绘制顺序的最后，Tab 顺序也在最后：陷阱里的顺序是
  // inside[0], inside[1], menu
  trap_tab(window)
  assert_true(inside[1].is_focused(window))
  trap_tab(window)
  assert_true(menu.is_focused(window))
  trap_tab(window)
  assert_true(inside[0].is_focused(window))
  trap_shift_tab(window)
  assert_true(menu.is_focused(window))
  // 焦点在推迟绘制的元素上，陷阱还是它所在的这个
  assert_true(window.active_focus_trap() is Some(h) && h.id() == container.id())
  assert_false(outside[0].is_focused(window))
  assert_false(outside[1].is_focused(window))
}

///|
test "缓存视图里的陷阱：重放时仍然有效，不会被当成消失而还原焦点" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let opener = app.focus_handle().tab_stop(true)
  let inside = trap_stops(app, 2)
  let container = app.focus_handle()
  let (cached, renders) = panel(app, (_, _) => {
    let trap = @ui.div().size_full().focus_trap(container)
    for handle in inside {
      trap.child(trap_stop(handle)) |> ignore
    }
    trap
  })
  let show = Ref(false)
  let (root, _) = host(app, window, () => {
    let root = @ui.div().child(trap_stop(opener))
    if show.val {
      root.child(@ui.cached_view(cached, box100()))
    } else {
      root
    }
  })
  render(window)
  opener.focus(window)
  show.val = true
  root.notify(app)
  render(window)
  assert_true(inside[0].is_focused(window))
  // 焦点变化让窗口整体重画；再画几帧，缓存视图重放，陷阱仍在
  for _ in 0..<3 {
    root.notify(app)
    render(window)
  }
  assert_true(renders.val < 6)
  assert_true(inside[0].is_focused(window))
  trap_tab(window)
  assert_true(inside[1].is_focused(window))
  trap_tab(window)
  assert_true(inside[0].is_focused(window))
  // 移走缓存视图：陷阱消失，焦点还给 opener
  show.val = false
  root.notify(app)
  render(window)
  assert_true(opener.is_focused(window))
}
