// 上下文谓词在真实分发里的行为：元素的 `key_context`（含 `key=value`）、按键绑定的
// `context` 谓词（`&&`、`!`、`==`、`!=`、`||`、`>`）、深度优先级、反查快捷键和
// `bindings_for_action`、`NoAction`。

///|
/// 一棵焦点在最里面元素上的树：`contexts` 从外到内，每层一个带 `key_context` 的 div，
/// 最里面那个可以获得焦点。动作 `actions` 都登记在最外层，记到 `log` 里。
fn kcd_tree(
  contexts : Array[String],
  focus : @ui.FocusHandle,
  actions : Array[@ui.Action],
  log : Array[String],
) -> @ui.Div {
  let mut node = @ui.div()
    .size(50.0)
    .key_context(contexts[contexts.length() - 1])
  node = node.track_focus(focus)
  for i = contexts.length() - 2; i >= 0; i = i - 1 {
    node = @ui.div().size(100.0).key_context(contexts[i]).child(node)
  }
  for action in actions {
    node = node.on_action(action, (_, _) => log.push(action.name))
  }
  node
}

///|
test "谓词：key=value、==、!=、&& 在真实的按键分发里生效" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let full = @ui.action("test::full")
  let partial = @ui.action("test::partial")
  let not_partial = @ui.action("test::not_partial")
  let wrong_name = @ui.action("test::wrong_name")
  app.bind_keys([
    @ui.KeyBinding::new("x", full, context="Editor && mode == full"),
    @ui.KeyBinding::new("y", partial, context="Editor && mode == partial"),
    @ui.KeyBinding::new("z", not_partial, context="Editor && mode != partial"),
    @ui.KeyBinding::new("w", wrong_name, context="Terminal || mode == other"),
  ])
  let log = []
  let focus = app.focus_handle()
  frame(
    window,
    kcd_tree(
      ["Editor mode=full"],
      focus,
      [full, partial, not_partial, wrong_name],
      log,
    ),
  )
  focus.focus(window)
  assert_true(key(window, "x"))
  assert_false(key(window, "y"))
  assert_true(key(window, "z"))
  assert_false(key(window, "w"))
  assert_eq(log, ["test::full", "test::not_partial"])
}

///|
test "谓词：Select && !Input——焦点在 Input 里时不生效，在 Select 的其它地方生效" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let space = @ui.action("test::SelectSpace")
  app.bind_keys([
    @ui.KeyBinding::new("space", space, context="Select && !Input"),
  ])
  let log = []
  let item = app.focus_handle()
  let input = app.focus_handle()
  let tree = () => {
    @ui.div()
    .size(200.0)
    .key_context("Select")
    .on_action(space, (_, _) => log.push("space"))
    .child(@ui.div().size(50.0).track_focus(item))
    .child(@ui.div().size(50.0).key_context("Input").track_focus(input))
  }
  frame(window, tree())
  item.focus(window)
  assert_true(key(window, "space"))
  assert_eq(log, ["space"])
  // 焦点进了 Select 里面的 Input：绑定不生效，按键没人处理，留给输入框自己
  input.focus(window)
  assert_false(key(window, "space"))
  assert_eq(log, ["space"])
  // 回到 Select 的其它地方又生效
  item.focus(window)
  assert_true(key(window, "space"))
  assert_eq(log, ["space", "space"])
}

///|
test "谓词：Pane > Editor 要求 Pane 在 Editor 外面；Editor 在别处时不生效" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let go = @ui.action("test::go")
  app.bind_keys([@ui.KeyBinding::new("w", go, context="Pane > Editor")])
  let log = []
  let focus = app.focus_handle()
  frame(window, kcd_tree(["Workspace", "Pane", "Editor"], focus, [go], log))
  focus.focus(window)
  assert_true(key(window, "w"))
  assert_eq(log, ["test::go"])
  // Editor 外面没有 Pane
  let other = @ui.Window::new(app)
  let log2 = []
  let focus2 = app.focus_handle()
  frame(other, kcd_tree(["Workspace", "Editor"], focus2, [go], log2))
  focus2.focus(other)
  assert_false(key(other, "w"))
  assert_eq(log2, [])
  // Pane 在 Editor 里面（顺序反了）
  let reversed = @ui.Window::new(app)
  let log3 = []
  let focus3 = app.focus_handle()
  frame(reversed, kcd_tree(["Editor", "Pane"], focus3, [go], log3))
  focus3.focus(reversed)
  assert_false(key(reversed, "w"))
  assert_eq(log3, [])
}

///|
test "优先级：谓词生效的最深层数决定谁先，`||` 取满足的最深层" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let shallow = @ui.action("test::shallow")
  let deep = @ui.action("test::deep")
  let either = @ui.action("test::either")
  // either 先登记，但它的 `Pane || Editor` 在 Editor 层（2）生效，压过 Pane 层（1）的
  // shallow；deep 的 `Editor && mode == full` 同样在第 2 层，后登记的 deep 优先
  app.bind_keys([
    @ui.KeyBinding::new("x", either, context="Pane || Editor"),
    @ui.KeyBinding::new("x", shallow, context="Pane"),
    @ui.KeyBinding::new("x", deep, context="Editor && mode == full"),
  ])
  let log = []
  let focus = app.focus_handle()
  frame(
    window,
    kcd_tree(["Pane", "Editor mode=full"], focus, [shallow, deep, either], log),
  )
  focus.focus(window)
  assert_true(key(window, "x"))
  assert_eq(log, ["test::deep"])
  // 里层不满足 mode == full：deep 不生效，either（2）压过 shallow（1）
  let other = @ui.Window::new(app)
  let log2 = []
  let focus2 = app.focus_handle()
  frame(
    other,
    kcd_tree(
      ["Pane", "Editor mode=partial"],
      focus2,
      [shallow, deep, either],
      log2,
    ),
  )
  focus2.focus(other)
  assert_true(key(other, "x"))
  assert_eq(log2, ["test::either"])
}

///|
test "NoAction 按谓词禁用：键值对不满足时不生效，外层的绑定照常触发" {
  let app = @ui.App::new()
  let outer = @ui.action("test::outer")
  app.bind_keys([
    @ui.KeyBinding::new("x", outer, context="Outer"),
    @ui.KeyBinding::new("x", @ui.no_action(), context="Inner && mode == a"),
  ])
  let run = (mode : String) => {
    let window = @ui.Window::new(app)
    let log = []
    let focus = app.focus_handle()
    frame(
      window,
      kcd_tree(["Outer", "Inner mode=\{mode}"], focus, [outer], log),
    )
    focus.focus(window)
    let handled = key(window, "x")
    (handled, log)
  }
  assert_eq(run("a"), (false, []))
  assert_eq(run("b"), (true, ["test::outer"]))
}

///|
test "key_context_of：程序里拼出来的 KeyContext 和写成字符串的一样生效" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let act = @ui.action("test::act")
  app.bind_keys([
    @ui.KeyBinding::new("x", act, context="Editor && mode == full"),
  ])
  let context = @ui.KeyContext::new()
  context.add("Editor")
  context.set("mode", "full")
  let log = []
  let focus = app.focus_handle()
  frame(
    window,
    @ui.div()
    .size(50.0)
    .key_context_of(context)
    .track_focus(focus)
    .on_action(act, (_, _) => log.push("act")),
  )
  focus.focus(window)
  assert_true(key(window, "x"))
  assert_eq(log, ["act"])
}

///|
test "同一个元素上的几个标识符：任何一个标识符或它们的 && 都能匹配" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let a = @ui.action("test::a")
  let b = @ui.action("test::b")
  let c = @ui.action("test::c")
  app.bind_keys([
    @ui.KeyBinding::new("a", a, context="ChatMenu"),
    @ui.KeyBinding::new("b", b, context="TextInput && ChatMenu"),
    @ui.KeyBinding::new("c", c, context="TextInput && Other"),
  ])
  let log = []
  let focus = app.focus_handle()
  frame(window, kcd_tree(["TextInput ChatMenu"], focus, [a, b, c], log))
  focus.focus(window)
  assert_true(key(window, "a"))
  assert_true(key(window, "b"))
  assert_false(key(window, "c"))
  assert_eq(log, ["test::a", "test::b"])
}

///|
test "反查快捷键：焦点位置、指定焦点句柄和上下文字符串都按谓词判断" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let copy = @ui.action("test::copy")
  app.bind_keys([
    @ui.KeyBinding::new("cmd-c", copy, context="Editor && mode == full"),
  ])
  let full = app.focus_handle()
  let partial = app.focus_handle()
  frame(
    window,
    @ui.div()
    .child(
      @ui.div().size(50.0).key_context("Editor mode=full").track_focus(full),
    )
    .child(
      @ui.div()
      .size(50.0)
      .key_context("Editor mode=partial")
      .track_focus(partial),
    ),
  )
  let keys = (binding : @ui.KeyBinding?) => binding.map(b => b.keystroke)
  let cmd_c = Some(@ui.Keystroke::parse("cmd-c"))
  full.focus(window)
  assert_eq(keys(window.binding_for_action(copy)), cmd_c)
  assert_eq(keys(window.binding_for_action_in(copy, full)), cmd_c)
  assert_eq(keys(window.binding_for_action_in(copy, partial)), None)
  partial.focus(window)
  assert_eq(keys(window.binding_for_action(copy)), None)
  assert_eq(
    keys(app.binding_for_action_in_context(copy, Some("Editor mode=full"))),
    cmd_c,
  )
  assert_eq(
    keys(app.binding_for_action_in_context(copy, Some("Editor mode=partial"))),
    None,
  )
  assert_eq(keys(app.binding_for_action_in_context(copy, Some("Editor"))), None)
  assert_eq(keys(app.binding_for_action_in_context(copy, None)), None)
}

///|
test "bindings_for_action：NoAction 的谓词包含绑定的谓词才禁用它（移植自 GPUI test_bindings_for_action）" {
  let app = @ui.App::new()
  let alpha = @ui.action("test_only::ActionAlpha")
  let beta = @ui.action("test_only::ActionBeta")
  let gamma = @ui.action("test_only::ActionGamma")
  app.bind_keys([
    @ui.KeyBinding::new("ctrl-a", alpha, context="pane"),
    @ui.KeyBinding::new("ctrl-b", beta, context="editor && mode == full"),
    @ui.KeyBinding::new("ctrl-c", gamma, context="workspace"),
    @ui.KeyBinding::new("ctrl-a", @ui.no_action(), context="pane && active"),
    @ui.KeyBinding::new("ctrl-b", @ui.no_action(), context="editor"),
  ])
  let keystrokes = (action : @ui.Action) => {
    app.bindings_for_action(action).map(binding => binding.keystroke)
  }
  // `pane && active` 比 `pane` 窄，禁用不了它
  assert_eq(keystrokes(alpha), [@ui.Keystroke::parse("ctrl-a")])
  // `editor` 比 `editor && mode == full` 宽，禁用了它
  assert_eq(keystrokes(beta), [])
  assert_eq(keystrokes(gamma), [@ui.Keystroke::parse("ctrl-c")])
}

///|
test "bindings_for_action：没有上下文的 NoAction 禁用同一个键的所有绑定；有上下文的 NoAction 禁用不了没有上下文的绑定" {
  let app = @ui.App::new()
  let copy = @ui.action("test::copy")
  app.bind_keys([
    @ui.KeyBinding::new("ctrl-a", copy),
    @ui.KeyBinding::new("ctrl-b", copy, context="editor"),
    @ui.KeyBinding::new("ctrl-c", copy),
    @ui.KeyBinding::new("ctrl-a", @ui.no_action()),
    @ui.KeyBinding::new("ctrl-b", @ui.no_action()),
    @ui.KeyBinding::new("ctrl-c", @ui.no_action(), context="editor"),
  ])
  assert_eq(app.bindings_for_action(copy).map(binding => binding.keystroke), [
    @ui.Keystroke::parse("ctrl-c"),
  ])
}

///|
test "KeyBinding：load 对不合法的谓词返回错误；new 记下原文和解析出来的谓词" {
  let act = @ui.action("test::act")
  let error = try {
    ignore(@ui.KeyBinding::load("x", act, context="a =="))
    "没有错误"
  } catch {
    @ui.InvalidSyntax(message) => message
  }
  assert_eq(error, "unexpected end")
  let binding = @ui.KeyBinding::new("x", act, context="Editor && mode == full")
  assert_eq(binding.context, Some("Editor && mode == full"))
  assert_eq(
    binding.context_predicate,
    Some(And(Identifier("Editor"), Equal("mode", "full"))),
  )
  let global = @ui.KeyBinding::new("x", act)
  assert_eq(global.context, None)
  assert_eq(global.context_predicate, None)
}
