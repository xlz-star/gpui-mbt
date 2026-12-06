// `no_action()`（GPUI 的 `NoAction`）：绑到它的键不分发，还盖住这个键上优先级
// 排在它后面的绑定；反查不报告被盖住的绑定。优先级按 GPUI 的 `binding_enabled`：
// 没有上下文的绑定算在最深处（层数等于焦点路径上带上下文的元素个数），上下文
// 绑定取栈里最里面一个带这个上下文的层数；同一深度后登记的优先。

///|
priv struct NaRig {
  app : @ui.App
  window : @ui.Window
  /// 上下文栈（从外到内）：Outer（根）、Inner、Deep
  deep : @ui.FocusHandle
  inner : @ui.FocusHandle
  outside : @ui.FocusHandle
  global : @ui.Action
  outer : @ui.Action
  deepest : @ui.Action
  log : Array[String]
}

///|
fn na_rig() -> NaRig {
  let app = @ui.App::new()
  {
    app,
    window: @ui.Window::new(app),
    deep: app.focus_handle(),
    inner: app.focus_handle(),
    outside: app.focus_handle(),
    global: @ui.action("test::Global"),
    outer: @ui.action("test::Outer"),
    deepest: @ui.action("test::Deep"),
    log: [],
  }
}

///|
/// Outer（根）> Inner > Deep；Outer 里还有一个没有上下文的 outside。
fn NaRig::tree(self : NaRig) -> @ui.Div {
  @ui.div()
  .size_full()
  .key_context("Outer")
  .on_action(self.global, (_, _) => self.log.push("global"))
  .on_action(self.outer, (_, _) => self.log.push("outer"))
  .on_key_down((_, _, _) => self.log.push("key_down"))
  .child(
    @ui.div()
    .size(200.0)
    .key_context("Inner")
    .track_focus(self.inner)
    .child(
      @ui.div()
      .size(100.0)
      .key_context("Deep")
      .track_focus(self.deep)
      .on_action(self.deepest, (_, _) => self.log.push("deep")),
    ),
  )
  .child(@ui.div().size(20.0).track_focus(self.outside))
}

///|
fn NaRig::show(self : NaRig, focus : @ui.FocusHandle) -> Unit {
  frame(self.window, self.tree())
  focus.focus(self.window)
  frame(self.window, self.tree())
}

///|
fn NaRig::keys(binding : @ui.KeyBinding?) -> @ui.Keystroke? {
  binding.map(b => b.keystroke)
}

///|
test "NoAction：是一个固定的动作，可以判断" {
  assert_eq(@ui.no_action(), @ui.no_action())
  assert_true(@ui.no_action().is_no_action())
  assert_false(@ui.action("test::Other").is_no_action())
}

///|
test "NoAction：在栈顶上下文里，和没有上下文的绑定同一深度，后登记的赢，盖住排在它后面的外层绑定" {
  // 焦点在 Inner（栈 [Outer, Inner]）：没有上下文的深度 2，Inner 的 NoAction 也是 2，Outer 的是 1
  let rig = na_rig()
  rig.app.bind_keys([
    @ui.KeyBinding::new("x", rig.global),
    @ui.KeyBinding::new("x", rig.outer, context="Outer"),
    @ui.KeyBinding::new("x", @ui.no_action(), context="Inner"),
  ])
  rig.show(rig.inner)
  // NoAction 后登记：先到它，全局的和外层的都被盖住，这个键什么也不触发
  assert_false(key(rig.window, "x"))
  // 键盘事件没有被绑定截走，继续交给 on_key_down
  assert_eq(rig.log, ["key_down"])
  // NoAction 先登记：全局的在它前面，照常触发；外层的被盖住
  let other = na_rig()
  other.app.bind_keys([
    @ui.KeyBinding::new("x", @ui.no_action(), context="Inner"),
    @ui.KeyBinding::new("x", other.global),
    @ui.KeyBinding::new("x", other.outer, context="Outer"),
  ])
  other.show(other.inner)
  assert_true(key(other.window, "x"))
  assert_eq(other.log, ["global"])
}

///|
test "NoAction：不在栈顶的上下文里盖不住没有上下文的绑定，只盖住比它浅的" {
  // 焦点在 Deep（栈 [Outer, Inner, Deep]）：没有上下文的深度 3，Inner 的 NoAction 是 2
  let rig = na_rig()
  rig.app.bind_keys([
    @ui.KeyBinding::new("x", rig.outer, context="Outer"),
    @ui.KeyBinding::new("x", @ui.no_action(), context="Inner"),
    @ui.KeyBinding::new("x", rig.global),
  ])
  rig.show(rig.deep)
  assert_true(key(rig.window, "x"))
  assert_eq(rig.log, ["global"])
  // 全局的绑定没人处理时，也轮不到被 NoAction 盖住的外层绑定
  let orphan = na_rig()
  orphan.app.bind_keys([
    @ui.KeyBinding::new("x", orphan.outer, context="Outer"),
    @ui.KeyBinding::new("x", @ui.no_action(), context="Inner"),
    @ui.KeyBinding::new("x", @ui.action("test::Nobody")),
  ])
  orphan.show(orphan.deep)
  assert_false(key(orphan.window, "x"))
  assert_eq(orphan.log, ["key_down"])
}

///|
test "优先级：没有上下文的绑定压过比栈顶浅的上下文的，不论登记先后；和栈顶上下文的同一深度，后登记的优先" {
  let rig = na_rig()
  // 栈 [Outer, Inner, Deep]：全局的深度 3，Outer 的是 1：全局先登记，Outer 后登记，全局仍然在前
  rig.app.bind_keys([
    @ui.KeyBinding::new("x", rig.global),
    @ui.KeyBinding::new("x", rig.outer, context="Outer"),
  ])
  rig.show(rig.deep)
  assert_true(key(rig.window, "x"))
  assert_eq(rig.log, ["global"])
  // 栈只有 [Outer]：Outer 就是栈顶，和全局的同一深度，后登记的 Outer 先试
  let top = na_rig()
  top.app.bind_keys([
    @ui.KeyBinding::new("x", top.global),
    @ui.KeyBinding::new("x", top.outer, context="Outer"),
  ])
  top.show(top.outside)
  assert_true(key(top.window, "x"))
  assert_eq(top.log, ["outer"])
  // 栈顶上下文的绑定和全局的同一深度：Deep 后登记的先试
  let deep_last = na_rig()
  deep_last.app.bind_keys([
    @ui.KeyBinding::new("x", deep_last.global),
    @ui.KeyBinding::new("x", deep_last.deepest, context="Deep"),
  ])
  deep_last.show(deep_last.deep)
  assert_true(key(deep_last.window, "x"))
  assert_eq(deep_last.log, ["deep"])
  // 全局后登记：全局的先试，抢走这个键
  let global_last = na_rig()
  global_last.app.bind_keys([
    @ui.KeyBinding::new("x", global_last.deepest, context="Deep"),
    @ui.KeyBinding::new("x", global_last.global),
  ])
  global_last.show(global_last.deep)
  assert_true(key(global_last.window, "x"))
  assert_eq(global_last.log, ["global"])
}

///|
test "NoAction：更深的上下文里的绑定压过外层的 NoAction，被它盖住的外层绑定不触发" {
  let rig = na_rig()
  rig.app.bind_keys([
    @ui.KeyBinding::new("x", rig.outer, context="Outer"),
    @ui.KeyBinding::new("x", @ui.no_action(), context="Outer"),
    @ui.KeyBinding::new("x", rig.deepest, context="Deep"),
  ])
  rig.show(rig.deep)
  assert_true(key(rig.window, "x"))
  assert_eq(rig.log, ["deep"])
  // 焦点在 Deep 外面时，Outer 里同一层的 NoAction 盖住先登记的 Outer 绑定
  let outside = na_rig()
  outside.app.bind_keys([
    @ui.KeyBinding::new("x", outside.outer, context="Outer"),
    @ui.KeyBinding::new("x", @ui.no_action(), context="Outer"),
  ])
  outside.show(outside.outside)
  assert_false(key(outside.window, "x"))
}

///|
test "NoAction：上下文不在焦点路径上时不生效，外层绑定照常触发" {
  let rig = na_rig()
  rig.app.bind_keys([
    @ui.KeyBinding::new("x", rig.outer, context="Outer"),
    @ui.KeyBinding::new("x", @ui.no_action(), context="Inner"),
  ])
  rig.show(rig.outside)
  assert_true(key(rig.window, "x"))
  assert_eq(rig.log, ["outer"])
}

///|
test "NoAction：同一深度上，后登记的 NoAction 盖住先登记的绑定，先登记的 NoAction 不盖后登记的" {
  let rig = na_rig()
  rig.app.bind_keys([
    @ui.KeyBinding::new("y", rig.outer, context="Outer"),
    @ui.KeyBinding::new("y", @ui.no_action(), context="Outer"),
    @ui.KeyBinding::new("z", @ui.no_action(), context="Outer"),
    @ui.KeyBinding::new("z", rig.outer, context="Outer"),
  ])
  rig.show(rig.outside)
  assert_false(key(rig.window, "y"))
  assert_eq(rig.log, ["key_down"])
  rig.log.clear()
  assert_true(key(rig.window, "z"))
  assert_eq(rig.log, ["outer"])
}

///|
test "NoAction：排在前面的绑定没人处理时，轮到下一个，但不会越过 NoAction" {
  let rig = na_rig()
  let orphan = @ui.action("test::Orphan")
  rig.app.bind_keys([
    @ui.KeyBinding::new("x", rig.outer, context="Outer"),
    @ui.KeyBinding::new("x", @ui.no_action(), context="Inner"),
    @ui.KeyBinding::new("x", rig.deepest, context="Deep"),
    @ui.KeyBinding::new("x", orphan, context="Deep"),
  ])
  rig.show(rig.deep)
  // 栈 [Outer, Inner, Deep]：orphan、deepest 在深度 3（orphan 后登记，先试，没人处理），
  // 然后 deepest 处理；深度 2 的 NoAction 盖住了 Outer 的
  assert_true(key(rig.window, "x"))
  assert_eq(rig.log, ["deep"])
}

///|
test "反查：被 NoAction 盖住的绑定不报告，没被盖住的（全局的、栈顶的）照常报告" {
  let rig = na_rig()
  let x = @ui.Keystroke::parse("x")
  rig.app.bind_keys([
    @ui.KeyBinding::new("x", rig.global),
    @ui.KeyBinding::new("x", rig.outer, context="Outer"),
    @ui.KeyBinding::new("x", @ui.no_action(), context="Inner"),
    @ui.KeyBinding::new("x", rig.deepest, context="Deep"),
  ])
  rig.show(rig.inner)
  // 焦点在 Inner（栈 [Outer, Inner]）：NoAction 在栈顶，后登记，盖住全局的和 Outer 的
  assert_eq(NaRig::keys(rig.window.binding_for_action(rig.global)), None)
  assert_eq(NaRig::keys(rig.window.binding_for_action(rig.outer)), None)
  // 焦点在 Deep（栈 [Outer, Inner, Deep]）：全局的深度 3 在 Deep 的后面…… 先登记，
  // Deep 的后登记，先试；全局的第二，没被盖住；NoAction 盖住 Outer 的
  assert_eq(
    NaRig::keys(rig.window.binding_for_action_in(rig.deepest, rig.deep)),
    Some(x),
  )
  // x 这个键上第一个是 Deep 的动作：全局动作排在第二，按它不会触发，不报告
  assert_eq(
    NaRig::keys(rig.window.binding_for_action_in(rig.global, rig.deep)),
    None,
  )
  assert_eq(
    NaRig::keys(rig.window.binding_for_action_in(rig.outer, rig.deep)),
    None,
  )
  // 焦点在 Deep 外面（栈只有 [Outer]）：Outer 是栈顶，和全局的同一深度，后登记的 Outer 的先，
  // 全局的被它盖住；Inner 的 NoAction 不在栈里
  assert_eq(
    NaRig::keys(rig.window.binding_for_action_in(rig.outer, rig.outside)),
    Some(x),
  )
  assert_eq(
    NaRig::keys(rig.window.binding_for_action_in(rig.global, rig.outside)),
    None,
  )
}

///|
test "反查：全局的先试时，不在栈顶的 NoAction 不影响它" {
  let rig = na_rig()
  let x = @ui.Keystroke::parse("x")
  rig.app.bind_keys([
    @ui.KeyBinding::new("x", rig.outer, context="Outer"),
    @ui.KeyBinding::new("x", @ui.no_action(), context="Inner"),
    @ui.KeyBinding::new("x", rig.global),
  ])
  rig.show(rig.deep)
  assert_eq(NaRig::keys(rig.window.binding_for_action(rig.global)), Some(x))
  assert_eq(NaRig::keys(rig.window.binding_for_action(rig.outer)), None)
}

///|
test "反查：同一个键上被别的动作的绑定盖住的也不报告（全局的压过上下文的）" {
  let rig = na_rig()
  rig.app.bind_keys([
    @ui.KeyBinding::new("x", rig.global),
    @ui.KeyBinding::new("x", rig.outer, context="Outer"),
    @ui.KeyBinding::new("c", rig.outer, context="Outer"),
  ])
  rig.show(rig.deep)
  // 栈 [Outer, Inner, Deep]：x 上全局的深度 3 在前（后登记的 Outer 绑定反而被盖住），outer 动作只剩 c
  assert_eq(
    NaRig::keys(rig.window.binding_for_action(rig.global)),
    Some(@ui.Keystroke::parse("x")),
  )
  assert_eq(
    NaRig::keys(rig.window.binding_for_action(rig.outer)),
    Some(@ui.Keystroke::parse("c")),
  )
}

///|
test "按上下文反查：NoAction 盖住的不报告；全部绑定里去掉被后面的 NoAction 禁用的" {
  let app = @ui.App::new()
  let copy = @ui.action("test::Copy")
  app.bind_keys([
    @ui.KeyBinding::new("cmd-c", copy),
    @ui.KeyBinding::new("ctrl-c", copy, context="Editor"),
    @ui.KeyBinding::new("alt-c", copy, context="Editor"),
    @ui.KeyBinding::new("alt-c", @ui.no_action(), context="Editor"),
    @ui.KeyBinding::new("cmd-c", @ui.no_action(), context="Menu"),
  ])
  let keys = (binding : @ui.KeyBinding?) => binding.map(b => b.keystroke)
  // Editor 里：alt-c 被后面的 NoAction 盖住，剩 ctrl-c（比全局的 cmd-c 后登记）
  assert_eq(
    keys(app.binding_for_action_in_context(copy, Some("Editor"))),
    Some(@ui.Keystroke::parse("ctrl-c")),
  )
  // Menu 里：cmd-c 被同一深度后登记的 Menu 的 NoAction 盖住，没有别的了
  assert_eq(app.binding_for_action_in_context(copy, Some("Menu")), None)
  assert_eq(
    keys(app.binding_for_action_in_context(copy, None)),
    Some(@ui.Keystroke::parse("cmd-c")),
  )
  // 全部绑定：alt-c 被同一个上下文里后登记的 NoAction 禁用；cmd-c 的 NoAction 在 Menu
  // 上下文里，盖不住没有上下文的
  assert_eq(app.bindings_for_action(copy).map(b => b.keystroke), [
    @ui.Keystroke::parse("ctrl-c"),
    @ui.Keystroke::parse("cmd-c"),
  ])
  // 没有上下文的 NoAction 禁用此前所有同一个键的绑定
  app.bind_keys([@ui.KeyBinding::new("ctrl-c", @ui.no_action())])
  assert_eq(app.bindings_for_action(copy).map(b => b.keystroke), [
    @ui.Keystroke::parse("cmd-c"),
  ])
}
