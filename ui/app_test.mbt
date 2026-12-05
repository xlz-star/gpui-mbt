///|
struct Model {
  mut value : Int32
  changed : @ui.EventEmitter[Int32]
}

///|
fn model(app : @ui.App) -> @ui.Entity[Model] {
  app.new_entity(_ => { value: 0, changed: @ui.EventEmitter::new(), })
}

///|
test "观察者在最外层更新结束后才被调用，看到的是更新完成后的状态" {
  let app = @ui.App::new()
  let m = model(app)
  let seen = []
  app.observe(m, (m, app) => seen.push(m.read(app).value)) |> ignore
  m.update(app, (state, cx) => {
    state.value = 1
    cx.notify()
    // 通知已排队，但还没投递
    assert_eq(seen, []) catch {
      _ => abort("观察者被提前调用")
    }
    state.value = 2
    cx.notify()
  })
  // 同一实体在一次更新里的多次通知合并成一次
  assert_eq(seen, [2])
}

///|
test "嵌套在其他实体更新里的通知，等最外层更新结束才投递" {
  let app = @ui.App::new()
  let a = model(app)
  let b = model(app)
  let log = []
  app.observe(b, (_, _) => log.push("observer")) |> ignore
  a.update(app, (_, _) => {
    b.update(app, (state, cx) => {
      state.value = 5
      cx.notify()
    })
    log.push("a 更新结束前")
  })
  assert_eq(log, ["a 更新结束前", "observer"])
}

///|
struct Watcher {
  seen : Array[Int32]
}

///|
test "Context::observe：被观察实体变化后在观察者自己的更新里回调；观察者释放后不再回调" {
  let app = @ui.App::new()
  let m = model(app)
  let watcher = app.new_entity(cx => {
    cx.observe(m, (this : Watcher, m, cx) => {
      this.seen.push(m.read(cx.app()).value)
    })
    |> ignore
    { seen: [], }
  })
  m.update(app, (state, cx) => {
    state.value = 3
    cx.notify()
  })
  assert_eq(watcher.read(app).seen, [3])
  let weak = watcher.downgrade()
  app.release(watcher)
  assert_true(weak.upgrade() is None)
  m.update(app, (state, cx) => {
    state.value = 4
    cx.notify()
  })
}

///|
test "事件：订阅者在更新结束后收到事件，取消订阅后收不到" {
  let app = @ui.App::new()
  let m = model(app)
  let received = []
  let subscription = m.read(app).changed.subscribe((event, _) => {
    received.push(event)
  })
  m.update(app, (state, cx) => {
    cx.emit(state.changed, 10)
    assert_eq(received, []) catch {
      _ => abort("事件被提前投递")
    }
  })
  assert_eq(received, [10])
  subscription.unsubscribe()
  m.update(app, (state, cx) => cx.emit(state.changed, 11))
  assert_eq(received, [10])
}

///|
test "事件订阅者在回调里更新其他实体并通知，后续效果在同一轮里处理完" {
  let app = @ui.App::new()
  let source = model(app)
  let target = model(app)
  let notified = []
  app.observe(target, (t, app) => notified.push(t.read(app).value)) |> ignore
  source.read(app).changed.subscribe((event, app) => {
    target.update(app, (state, cx) => {
      state.value = event * 2
      cx.notify()
    })
  })
  |> ignore
  source.update(app, (state, cx) => cx.emit(state.changed, 21))
  assert_eq(notified, [42])
}

///|
test "按键描述解析：修饰键、符号键和 `-` 本身" {
  let k = @ui.Keystroke::parse("cmd-shift-a")
  assert_eq(k.key, "a")
  assert_true(k.modifiers.platform && k.modifiers.shift && !k.modifiers.control)
  assert_eq(@ui.Keystroke::parse("ctrl--").key, "-")
  assert_eq(@ui.Keystroke::parse("-").key, "-")
  assert_eq(@ui.Keystroke::parse("enter").modifiers, @ui.Modifiers::none())
}

///|
test "按键匹配：键名加修饰键，或按输入的字符匹配（此时忽略 Shift）" {
  let shift : @ui.Modifiers = { ..@ui.Modifiers::none(), shift: true, }
  let plus : @ui.Keystroke = {
    modifiers: shift,
    key: "=",
    key_char: Some("+"),
  }
  assert_true(@ui.Keystroke::parse("+").matches(plus))
  assert_true(@ui.Keystroke::parse("shift-=").matches(plus))
  assert_false(@ui.Keystroke::parse("=").matches(plus))
  let cmd_plus = { ..plus, modifiers: { ..shift, platform: true, }, }
  assert_false(@ui.Keystroke::parse("+").matches(cmd_plus))
  assert_true(@ui.Keystroke::parse("cmd-+").matches(cmd_plus))
}
