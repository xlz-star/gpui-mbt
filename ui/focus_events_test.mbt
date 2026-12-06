// 焦点变化事件：`Window::on_focus` 等订阅、`Context` 里的订阅、元素上的监听者、
// 丢失焦点和恢复目标。事件在焦点变化之后画完的那一帧投递。

///|
priv struct FeRig {
  app : @ui.App
  window : @ui.Window
  /// 容器，里面有 a、b
  c : @ui.FocusHandle
  a : @ui.FocusHandle
  b : @ui.FocusHandle
  /// 容器外面的
  d : @ui.FocusHandle
  log : Array[String]
}

///|
fn fe_rig() -> FeRig {
  let app = @ui.App::new()
  {
    app,
    window: @ui.Window::new(app),
    c: app.focus_handle(),
    a: app.focus_handle().tab_stop(true),
    b: app.focus_handle().tab_stop(true),
    d: app.focus_handle().tab_stop(true),
    log: [],
  }
}

///|
/// 容器 c 里有 a（和 `with_b` 时的 b），容器外有 d。
fn FeRig::tree(self : FeRig, with_b~ : Bool = true) -> @ui.Div {
  let container = @ui.div()
    .size(200.0)
    .track_focus(self.c)
    .child(@ui.div().size(20.0).track_focus(self.a))
  if with_b {
    container.child(@ui.div().size(20.0).track_focus(self.b)) |> ignore
  }
  @ui.div()
  .size_full()
  .child(container)
  .child(@ui.div().size(20.0).track_focus(self.d))
}

///|
fn FeRig::draw(self : FeRig, with_b~ : Bool = true) -> Unit {
  frame(self.window, self.tree(with_b~))
}

///|
/// 往 `log` 里写 `label` 的监听者。
fn FeRig::note(
  self : FeRig,
  label : String,
) -> (@ui.FocusEvent, @ui.Window, @ui.App) -> Unit {
  (_, _, _) => self.log.push(label)
}

///|
test "焦点事件：按订阅顺序，在焦点变化之后画完的那一帧投递" {
  let rig = fe_rig()
  let outs = []
  rig.window.on_focus(rig.a, rig.note("focus a")) |> ignore
  rig.window.on_blur(rig.a, rig.note("blur a")) |> ignore
  rig.window.on_focus(rig.b, rig.note("focus b")) |> ignore
  rig.window.on_blur(rig.b, rig.note("blur b")) |> ignore
  rig.window.on_focus_in(rig.c, rig.note("in c")) |> ignore
  rig.window.on_focus_out(rig.c, (e, _, _) => {
    outs.push(e)
    rig.log.push("out c")
  })
  |> ignore
  rig.window.on_focus(rig.d, rig.note("focus d")) |> ignore
  rig.draw()
  assert_eq(rig.log, [])
  // 改了焦点，但还没画：不投递
  rig.a.focus(rig.window)
  assert_eq(rig.log, [])
  rig.draw()
  // 没有焦点 -> a：a 得到焦点，焦点移进 c
  assert_eq(rig.log, ["focus a", "in c"])
  rig.log.clear()
  // 画几次，没有变化就不再投递
  rig.draw()
  rig.draw()
  assert_eq(rig.log, [])
  // a -> b（都在 c 里）：只有 a 失焦、b 得焦，c 没有进出
  rig.b.focus(rig.window)
  rig.draw()
  assert_eq(rig.log, ["blur a", "focus b"])
  rig.log.clear()
  // b -> d（出了 c）：b 失焦、焦点离开 c、d 得焦
  rig.d.focus(rig.window)
  rig.draw()
  assert_eq(rig.log, ["blur b", "out c", "focus d"])
  assert_eq(outs, [{ blurred: Some(rig.b.id()), focused: Some(rig.d.id()), }])
  rig.log.clear()
  // d -> a：又移进 c
  rig.a.focus(rig.window)
  rig.draw()
  assert_eq(rig.log, ["focus a", "in c"])
}

///|
test "焦点事件：失焦（blur）只算焦点本来就在句柄自己身上，移到里面的元素不算焦点离开" {
  let rig = fe_rig()
  rig.window.on_blur(rig.c, rig.note("blur c")) |> ignore
  rig.window.on_focus(rig.c, rig.note("focus c")) |> ignore
  rig.window.on_focus_out(rig.c, rig.note("out c")) |> ignore
  rig.window.on_focus_in(rig.c, rig.note("in c")) |> ignore
  rig.draw()
  rig.c.focus(rig.window)
  rig.draw()
  assert_eq(rig.log, ["focus c", "in c"])
  rig.log.clear()
  // 容器 -> 里面的 a：容器失焦，但焦点没有离开它
  rig.a.focus(rig.window)
  rig.draw()
  assert_eq(rig.log, ["blur c"])
  rig.log.clear()
  // a -> 容器：容器得焦，没有进出
  rig.c.focus(rig.window)
  rig.draw()
  assert_eq(rig.log, ["focus c"])
}

///|
test "焦点事件：取消订阅后不再调用；监听者里取消后面的订阅，本轮也不调用" {
  let rig = fe_rig()
  let first = rig.window.on_focus(rig.a, rig.note("first"))
  let second = rig.window.on_focus(rig.a, rig.note("second"))
  let _ = rig.window.on_focus(rig.a, rig.note("third"))
  rig.draw()
  first.unsubscribe()
  rig.a.focus(rig.window)
  rig.draw()
  assert_eq(rig.log, ["second", "third"])
  rig.log.clear()
  // 先调用的监听者取消了 `fourth`：本轮 `fourth` 不再被调用
  rig.d.focus(rig.window)
  rig.draw()
  let canceler : Ref[@ui.Subscription?] = Ref(None)
  let _ = rig.window.on_focus(rig.a, (_, _, _) => {
    rig.log.push("canceler")
    if canceler.val is Some(s) {
      s.unsubscribe()
    }
  })
  canceler.val = Some(rig.window.on_focus(rig.a, rig.note("fourth")))
  second.unsubscribe()
  rig.a.focus(rig.window)
  rig.draw()
  assert_eq(rig.log, ["third", "canceler"])
}

///|
test "监听者里改焦点会请求重绘，下一帧接着投递" {
  let rig = fe_rig()
  rig.window.on_focus(rig.a, (_, window, _) => {
    rig.log.push("focus a")
    rig.b.focus(window)
  })
  |> ignore
  rig.window.on_blur(rig.a, rig.note("blur a")) |> ignore
  rig.window.on_focus(rig.b, rig.note("focus b")) |> ignore
  rig.draw()
  rig.a.focus(rig.window)
  rig.draw()
  assert_eq(rig.log, ["focus a"])
  assert_true(rig.window.is_dirty())
  assert_true(rig.b.is_focused(rig.window))
  rig.draw()
  assert_eq(rig.log, ["focus a", "blur a", "focus b"])
}

///|
test "窗口不在前台时按没有焦点算：失去、重新得到前台时元素收到失焦、得焦" {
  let rig = fe_rig()
  rig.window.on_focus(rig.a, rig.note("focus a")) |> ignore
  rig.window.on_blur(rig.a, rig.note("blur a")) |> ignore
  rig.window.on_focus_out(rig.c, rig.note("out c")) |> ignore
  rig.draw()
  rig.a.focus(rig.window)
  rig.draw()
  rig.log.clear()
  rig.window.set_active(false)
  rig.draw()
  assert_eq(rig.log, ["blur a", "out c"])
  rig.log.clear()
  rig.window.set_active(true)
  rig.draw()
  assert_eq(rig.log, ["focus a"])
}

///|
test "元素上的监听者：焦点句柄的各种事件，窗口上的订阅先于元素上的" {
  let rig = fe_rig()
  let tree = () => {
    @ui.div()
    .size_full()
    .child(
      @ui.div()
      .size(200.0)
      .track_focus(rig.c)
      .on_focus(rig.note("el focus c"))
      .on_blur(rig.note("el blur c"))
      .on_focus_in(rig.note("el in c"))
      .on_focus_out(rig.note("el out c"))
      .child(
        @ui.div()
        .size(20.0)
        .track_focus(rig.a)
        .on_focus(rig.note("el focus a"))
        .on_blur(rig.note("el blur a")),
      ),
    )
    .child(@ui.div().size(20.0).track_focus(rig.d))
  }
  rig.window.on_focus_in(rig.c, rig.note("win in c")) |> ignore
  frame(rig.window, tree())
  rig.a.focus(rig.window)
  frame(rig.window, tree())
  assert_eq(rig.log, ["win in c", "el in c", "el focus a"])
  rig.log.clear()
  rig.c.focus(rig.window)
  frame(rig.window, tree())
  // 元素上的监听者按树里的顺序：容器在前
  assert_eq(rig.log, ["el focus c", "el blur a"])
  rig.log.clear()
  rig.d.focus(rig.window)
  frame(rig.window, tree())
  assert_eq(rig.log, ["el blur c", "el out c"])
}

///|
test "元素第一次画出来的那一帧，它已经有焦点：得焦事件照常投递" {
  let rig = fe_rig()
  rig.window.on_focus(rig.a, rig.note("focus a")) |> ignore
  rig.a.focus(rig.window)
  // 焦点句柄还没有出现在树里
  frame(rig.window, @ui.div().size_full())
  assert_eq(rig.log, [])
  rig.draw()
  assert_eq(rig.log, ["focus a"])
}

///|
test "FocusHandle::contains：自己和里面的元素算，外面的不算" {
  let rig = fe_rig()
  rig.draw()
  assert_true(rig.c.contains(rig.a, rig.window))
  assert_true(rig.c.contains(rig.c, rig.window))
  assert_false(rig.a.contains(rig.c, rig.window))
  assert_false(rig.c.contains(rig.d, rig.window))
  // 不在树里的句柄
  let stray = rig.app.focus_handle()
  assert_false(rig.c.contains(stray, rig.window))
}

///|
struct FeProbe {
  log : Array[String]
}

///|
test "Context 里的订阅：在实体的更新中调用，实体释放后自动取消" {
  let rig = fe_rig()
  let probe = rig.app.new_entity(_ => FeProbe::{ log: [], })
  probe.update(rig.app, (_, cx) => {
    cx.on_focus(rig.a, rig.window, (state, _, _) => state.log.push("focus a"))
    |> ignore
    cx.on_blur(rig.a, rig.window, (state, _, _) => state.log.push("blur a"))
    |> ignore
    cx.on_focus_in(rig.c, rig.window, (state, _, _) => state.log.push("in c"))
    |> ignore
    cx.on_focus_out(rig.c, rig.window, (state, event, _, _) => {
      state.log.push(
        if event.blurred == Some(rig.a.id()) {
          "out c from a"
        } else {
          "out c"
        },
      )
    })
    |> ignore
    cx.on_focus_lost(rig.window, (state, _, _) => state.log.push("lost"))
    |> ignore
  })
  rig.draw()
  rig.a.focus(rig.window)
  rig.draw()
  rig.d.focus(rig.window)
  rig.draw()
  assert_eq(probe.read(rig.app).log, [
    "focus a", "in c", "blur a", "out c from a",
  ])
  rig.d.focus(rig.window)
  rig.draw(with_b=false)
  rig.window.blur()
  rig.draw()
  let log = probe.read(rig.app).log
  assert_eq(log.length(), 5)
  assert_eq(log[4], "lost")
  // 释放后再有焦点变化，不会再调用（也不会访问已释放的实体）
  rig.app.release(probe)
  rig.a.focus(rig.window)
  rig.draw()
  rig.window.blur()
  rig.draw()
  assert_eq(log.length(), 5)
}

///|
/// 容器 o 里有 c，c 里有 m，m 里有 b；`levels` 是保留几层（从外往里）。
fn fe_nested(
  o : @ui.FocusHandle,
  c : @ui.FocusHandle,
  m : @ui.FocusHandle,
  b : @ui.FocusHandle,
  levels : Int32,
) -> @ui.Div {
  let root = @ui.div().size_full()
  if levels >= 1 {
    let outer = @ui.div().size(200.0).track_focus(o)
    if levels >= 2 {
      let middle = @ui.div().size(100.0).track_focus(c)
      if levels >= 3 {
        let inner = @ui.div().size(50.0).track_focus(m)
        if levels >= 4 {
          inner.child(@ui.div().size(10.0).track_focus(b)) |> ignore
        }
        middle.child(inner) |> ignore
      }
      outer.child(middle) |> ignore
    }
    root.child(outer) |> ignore
  }
  root
}

///|
test "丢失焦点：获得焦点的元素从树里消失后触发一次，恢复目标是还在树里的最近祖先" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let o = app.focus_handle()
  let c = app.focus_handle()
  let m = app.focus_handle()
  let b = app.focus_handle()
  let lost = []
  window.on_focus_lost((window, _) => {
    lost.push(window.focus_lost_restore_target().map(handle => handle.id()))
  })
  |> ignore
  let show = (levels : Int32) => frame(window, fe_nested(o, c, m, b, levels))
  show(4)
  b.focus(window)
  show(4)
  assert_eq(lost, [])
  assert_eq(window.focus_lost_restore_target().map(handle => handle.id()), None)
  // 只有 b 消失：最近的祖先是 m
  show(3)
  assert_eq(lost, [Some(m.id())])
  // 之后的帧不再重复触发，取走的目标也清掉
  show(3)
  show(3)
  assert_eq(lost.length(), 1)
  assert_eq(window.focus_lost_restore_target().map(handle => handle.id()), None)
  // m、b 一起消失：c
  show(4)
  b.focus(window)
  show(4)
  show(2)
  assert_eq(lost, [Some(m.id()), Some(c.id())])
  // 里面三层都消失：o
  show(4)
  b.focus(window)
  show(4)
  show(1)
  assert_eq(lost.length(), 3)
  assert_eq(lost[2], Some(o.id()))
  // 整棵都没了：没有目标
  show(4)
  b.focus(window)
  show(4)
  show(0)
  assert_eq(lost.length(), 4)
  assert_eq(lost[3], None)
}

///|
test "丢失焦点：回调里把焦点交给恢复目标，重绘后焦点在目标上并投递得焦事件" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let o = app.focus_handle()
  let c = app.focus_handle()
  let m = app.focus_handle()
  let b = app.focus_handle()
  let log = []
  window.on_focus_lost((window, _) => {
    log.push("lost")
    if window.focus_lost_restore_target() is Some(target) {
      target.focus(window)
    }
  })
  |> ignore
  window.on_focus(c, (_, _, _) => log.push("focus c")) |> ignore
  window.on_focus_in(o, (_, _, _) => log.push("in o")) |> ignore
  let show = (levels : Int32) => frame(window, fe_nested(o, c, m, b, levels))
  show(4)
  b.focus(window)
  show(4)
  assert_eq(log, ["in o"])
  log.clear()
  show(2)
  assert_eq(log, ["lost"])
  assert_true(window.is_dirty())
  assert_true(c.is_focused(window))
  show(2)
  // 丢失焦点的那一帧焦点路径是空的，所以 o 又收到焦点移进的事件
  assert_eq(log, ["lost", "focus c", "in o"])
}

///|
test "丢失焦点：取消焦点（blur）同样触发；没有焦点时画帧不会触发" {
  let rig = fe_rig()
  let log = []
  rig.window.on_focus_lost((window, _) => {
    log.push(window.focus_lost_restore_target().map(handle => handle.id()))
  })
  |> ignore
  rig.draw()
  rig.draw()
  assert_eq(log, [])
  rig.a.focus(rig.window)
  rig.draw()
  assert_eq(log, [])
  // 从有焦点的树里取走焦点：祖先 c 仍在树里
  rig.window.blur()
  rig.draw()
  assert_eq(log, [Some(rig.c.id())])
  rig.draw()
  assert_eq(log.length(), 1)
}

///|
test "丢失焦点：发生在其它焦点事件之前，窗口不在前台时不算丢失" {
  let rig = fe_rig()
  rig.window.on_blur(rig.a, rig.note("blur a")) |> ignore
  rig.window.on_focus_lost((_, _) => rig.log.push("lost")) |> ignore
  rig.draw()
  rig.a.focus(rig.window)
  rig.draw()
  rig.window.blur()
  rig.draw()
  assert_eq(rig.log, ["lost", "blur a"])
  rig.log.clear()
  rig.a.focus(rig.window)
  rig.draw()
  rig.window.set_active(false)
  rig.draw()
  assert_eq(rig.log, ["blur a"])
}
