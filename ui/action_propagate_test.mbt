// 动作传递：处理函数里调用 `Window::propagate` 后，动作继续交给焦点路径上更外层
// 的处理函数；不调用就和以前一样，第一个处理的就停。

///|
struct PropRig {
  app : @ui.App
  window : @ui.Window
  inner : @ui.FocusHandle
  act : @ui.Action
  log : Array[String]
}

///|
fn prop_rig() -> PropRig {
  let app = @ui.App::new()
  {
    app,
    window: @ui.Window::new(app),
    inner: app.focus_handle(),
    act: @ui.action("test::Act"),
    log: [],
  }
}

///|
/// 外层、中层、内层各有一个处理函数；`inner_propagates` / `middle_propagates` 控制它们是否继续传递。
fn PropRig::tree(
  self : PropRig,
  inner_propagates~ : Bool = false,
  middle_propagates~ : Bool = false,
  outer_propagates~ : Bool = false,
) -> @ui.Div {
  let handler = (name : String, propagates : Bool) => {
    (window : @ui.Window, _ : @ui.App) => {
      self.log.push(name)
      if propagates {
        window.propagate()
      }
    }
  }
  @ui.div()
  .size(200.0)
  .on_action(self.act, handler("outer", outer_propagates))
  .child(
    @ui.div()
    .size(100.0)
    .on_action(self.act, handler("middle", middle_propagates))
    .child(
      @ui.div()
      .size(50.0)
      .track_focus(self.inner)
      .on_action(self.act, handler("inner", inner_propagates)),
    ),
  )
}

///|
fn PropRig::show(self : PropRig, tree : @ui.Div) -> Unit {
  frame(self.window, tree)
  self.inner.focus(self.window)
  frame(self.window, tree)
}

///|
test "动作：默认第一个处理的就停，调用 propagate 才交给更外层" {
  let rig = prop_rig()
  rig.show(rig.tree())
  assert_true(rig.window.dispatch_action(rig.act))
  assert_eq(rig.log, ["inner"])
  rig.log.clear()
  frame(rig.window, rig.tree(inner_propagates=true))
  assert_true(rig.window.dispatch_action(rig.act))
  assert_eq(rig.log, ["inner", "middle"])
  rig.log.clear()
  frame(rig.window, rig.tree(inner_propagates=true, middle_propagates=true))
  assert_true(rig.window.dispatch_action(rig.act))
  assert_eq(rig.log, ["inner", "middle", "outer"])
}

///|
test "动作：中间的处理函数传递、内层没有，外层照样收不到" {
  let rig = prop_rig()
  rig.show(rig.tree(middle_propagates=true))
  assert_true(rig.window.dispatch_action(rig.act))
  assert_eq(rig.log, ["inner"])
}

///|
test "动作：所有处理函数都传递下去时没有人处理，返回 false" {
  let rig = prop_rig()
  rig.show(
    rig.tree(
      inner_propagates=true,
      middle_propagates=true,
      outer_propagates=true,
    ),
  )
  assert_false(rig.window.dispatch_action(rig.act))
  assert_eq(rig.log, ["inner", "middle", "outer"])
}

///|
test "动作：同一个元素上登记的几个处理函数，前一个传递后一个接着调用" {
  let rig = prop_rig()
  let tree = (propagates : Bool) => {
    @ui.div()
    .size(100.0)
    .track_focus(rig.inner)
    .on_action(rig.act, (window, _) => {
      rig.log.push("first")
      if propagates {
        window.propagate()
      }
    })
    .on_action(rig.act, (_, _) => rig.log.push("second"))
  }
  rig.show(tree(false))
  assert_true(rig.window.dispatch_action(rig.act))
  assert_eq(rig.log, ["first"])
  rig.log.clear()
  frame(rig.window, tree(true))
  assert_true(rig.window.dispatch_action(rig.act))
  assert_eq(rig.log, ["first", "second"])
}

///|
test "按键：所有处理函数都传递下去后，轮到同一个键的下一个绑定，最后是 on_key_down" {
  let rig = prop_rig()
  let first = @ui.action("test::First")
  let second = @ui.action("test::Second")
  rig.app.bind_keys([
    @ui.KeyBinding::new("x", second),
    @ui.KeyBinding::new("x", first, context="Inner"),
  ])
  let tree = (propagates : Bool) => {
    @ui.div()
    .size(100.0)
    .on_action(second, (_, _) => rig.log.push("second"))
    .on_key_down((_, _, _) => rig.log.push("key_down"))
    .child(
      @ui.div()
      .size(50.0)
      .key_context("Inner")
      .track_focus(rig.inner)
      .on_action(first, (window, _) => {
        rig.log.push("first")
        if propagates {
          window.propagate()
        }
      }),
    )
  }
  rig.show(tree(false))
  assert_true(key(rig.window, "x"))
  assert_eq(rig.log, ["first"])
  rig.log.clear()
  // 传递出去：没有外层的 first 处理函数，接着是 second，它处理了就停
  frame(rig.window, tree(true))
  assert_true(key(rig.window, "x"))
  assert_eq(rig.log, ["first", "second"])
}

///|
test "按键：绑定的动作传递后没人处理，按键继续交给 on_key_down" {
  let rig = prop_rig()
  rig.app.bind_keys([@ui.KeyBinding::new("x", rig.act)])
  rig.show(
    @ui.div()
    .size(100.0)
    .track_focus(rig.inner)
    .on_action(rig.act, (window, _) => {
      rig.log.push("action")
      window.propagate()
    })
    .on_key_down((_, _, _) => rig.log.push("key_down")),
  )
  key(rig.window, "x") |> ignore
  assert_eq(rig.log, ["action", "key_down"])
}

///|
test "动作：capture_action 照旧，不停止传递就继续到 on_action，停止了就收不到" {
  let rig = prop_rig()
  let tree = (stops : Bool) => {
    @ui.div()
    .size(100.0)
    .track_focus(rig.inner)
    .capture_action(rig.act, (window, _) => {
      rig.log.push("capture")
      if stops {
        window.stop_propagation()
      }
    })
    .on_action(rig.act, (_, _) => rig.log.push("action"))
  }
  rig.show(tree(false))
  assert_true(rig.window.dispatch_action(rig.act))
  assert_eq(rig.log, ["capture", "action"])
  rig.log.clear()
  frame(rig.window, tree(true))
  assert_true(rig.window.dispatch_action(rig.act))
  assert_eq(rig.log, ["capture"])
}
