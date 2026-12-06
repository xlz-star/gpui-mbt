// 按键上下文和上下文谓词的测试：移植自 GPUI `keymap/context.rs` 的测试（解析上下文、
// 标识符、取反、相等、布尔运算符、括号、`is_superset`、`>` 子孙运算符、`!` 的复杂
// 子孙情形、`Display` 往返），再加上错误文字、优先级、vim 运算符字符、非 ASCII
// 标识符、`depth_of` 和 `KeyContext` 的其它方法。

///|
fn kc_ctx(source : String) -> @ui.KeyContext {
  @ui.KeyContext::parse(source) catch {
    @ui.InvalidSyntax(message) =>
      abort("上下文 \{source} 解析失败：\{message}")
  }
}

///|
fn kc_pred(source : String) -> @ui.KeyBindingContextPredicate {
  @ui.KeyBindingContextPredicate::parse(source) catch {
    @ui.InvalidSyntax(message) =>
      abort("谓词 \{source} 解析失败：\{message}")
  }
}

///|
/// 谓词解析失败的错误文字；解析成功时是 `"没有错误"`。
fn kc_error(source : String) -> String {
  try {
    ignore(@ui.KeyBindingContextPredicate::parse(source))
    "没有错误"
  } catch {
    @ui.InvalidSyntax(message) => message
  }
}

///|
fn kc_id(name : String) -> @ui.KeyBindingContextPredicate {
  Identifier(name)
}

///|
fn kc_eq(key : String, value : String) -> @ui.KeyBindingContextPredicate {
  Equal(key, value)
}

///|
fn kc_neq(key : String, value : String) -> @ui.KeyBindingContextPredicate {
  NotEqual(key, value)
}

///|
fn kc_not(
  predicate : @ui.KeyBindingContextPredicate,
) -> @ui.KeyBindingContextPredicate {
  Not(predicate)
}

///|
fn kc_and(
  left : @ui.KeyBindingContextPredicate,
  right : @ui.KeyBindingContextPredicate,
) -> @ui.KeyBindingContextPredicate {
  And(left, right)
}

///|
fn kc_or(
  left : @ui.KeyBindingContextPredicate,
  right : @ui.KeyBindingContextPredicate,
) -> @ui.KeyBindingContextPredicate {
  Or(left, right)
}

///|
fn kc_desc(
  parent : @ui.KeyBindingContextPredicate,
  child : @ui.KeyBindingContextPredicate,
) -> @ui.KeyBindingContextPredicate {
  Descendant(parent, child)
}

///|
test "解析按键上下文：标识符和键值对，空白随意，重复的键只留第一个（移植自 GPUI）" {
  let expected = @ui.KeyContext::new()
  expected.add("baz")
  expected.set("foo", "bar")
  assert_eq(kc_ctx("baz foo=bar"), expected)
  assert_eq(kc_ctx("baz foo = bar"), expected)
  assert_eq(kc_ctx("  baz foo   =   bar baz"), expected)
  assert_eq(kc_ctx(" baz foo = bar"), expected)
}

///|
test "按键上下文：主要项是第一个没有值的项，其余是次要项；contains、get、merge、clear 和写法" {
  let context = kc_ctx("mode=full Editor vim")
  assert_eq(context.primary(), Some({ key: "Editor", value: None, }))
  assert_eq(context.secondary(), [
    { key: "mode", value: Some("full"), },
    { key: "vim", value: None, },
  ])
  assert_true(context.contains("mode"))
  assert_true(context.contains("vim"))
  assert_false(context.contains("full"))
  // 值只有键值对才有，标识符没有
  assert_eq(context.get("mode"), Some("full"))
  assert_eq(context.get("Editor"), None)
  assert_eq(context.get("missing"), None)
  // `Debug` 的写法和 GPUI 一致
  assert_eq(context.to_string(), "mode=full Editor vim")
  // 重复添加、设置：先出现的算数
  context.add("Editor")
  context.set("mode", "partial")
  assert_eq(context.to_string(), "mode=full Editor vim")
  // merge 只并进本上下文没有的键
  let other = kc_ctx("Editor mode=partial extra=1 tail")
  context.merge(other)
  assert_eq(context.to_string(), "mode=full Editor vim extra=1 tail")
  assert_false(context.is_empty())
  context.clear()
  assert_true(context.is_empty())
  assert_eq(context.primary(), None)
  assert_eq(context.to_string(), "")
}

///|
test "按键上下文：带宿主操作系统的默认上下文" {
  assert_eq(@ui.KeyContext::new_with_defaults(Mac).to_string(), "os=macos")
  assert_eq(@ui.KeyContext::new_with_defaults(Linux).to_string(), "os=linux")
  assert_eq(@ui.KeyContext::new_with_defaults(FreeBsd).to_string(), "os=linux")
  assert_eq(
    @ui.KeyContext::new_with_defaults(Windows).to_string(),
    "os=windows",
  )
  assert_eq(@ui.KeyContext::new_with_defaults(Ios).to_string(), "os=ios")
  assert_eq(
    @ui.KeyContext::new_with_defaults(Android).to_string(),
    "os=android",
  )
  assert_eq(
    @ui.KeyContext::new_with_defaults(Unknown).to_string(),
    "os=unknown",
  )
}

///|
test "按键上下文：键值对的值可以是空的；非标识符的字符报错而不是死循环" {
  let context = kc_ctx("a =")
  assert_eq(context.get("a"), Some(""))
  assert_eq(kc_ctx("").is_empty(), true)
  assert_eq(kc_ctx("   ").is_empty(), true)
  let error = try {
    ignore(@ui.KeyContext::parse("Editor !bad"))
    "没有错误"
  } catch {
    @ui.InvalidSyntax(message) => message
  }
  assert_eq(error, "unexpected character ''!''")
}

///|
test "解析标识符（移植自 GPUI）" {
  assert_eq(kc_pred("abc12"), kc_id("abc12"))
  assert_eq(kc_pred("_1a"), kc_id("_1a"))
  // 连字符也是标识符字符
  assert_eq(kc_pred("vim-mode"), kc_id("vim-mode"))
}

///|
test "解析取反（移植自 GPUI）" {
  assert_eq(kc_pred("!abc"), kc_not(kc_id("abc")))
  assert_eq(kc_pred(" ! ! abc"), kc_not(kc_not(kc_id("abc"))))
}

///|
test "解析相等运算符，操作数不是标识符时报错（移植自 GPUI）" {
  assert_eq(kc_pred("a == b"), kc_eq("a", "b"))
  assert_eq(kc_pred("c!=d"), kc_neq("c", "d"))
  assert_eq(kc_error("c == !d"), "operands of == must be identifiers")
  assert_eq(kc_error("c != !d"), "operands of != must be identifiers")
  // `==` 的优先级比 `!` 低：取反先结合，成了 `(!a) == b`
  assert_eq(kc_error("!a == b"), "operands of == must be identifiers")
  assert_eq(kc_error("a == b == c"), "operands of == must be identifiers")
}

///|
test "解析布尔运算符：`&&` 比 `||` 先结合，同级左结合（移植自 GPUI）" {
  assert_eq(kc_pred("a || b"), kc_or(kc_id("a"), kc_id("b")))
  assert_eq(
    kc_pred("a || !b && c"),
    kc_or(kc_id("a"), kc_and(kc_not(kc_id("b")), kc_id("c"))),
  )
  assert_eq(
    kc_pred("a && b || c&&d"),
    kc_or(kc_and(kc_id("a"), kc_id("b")), kc_and(kc_id("c"), kc_id("d"))),
  )
  assert_eq(
    kc_pred("a == b && c || d == e && f"),
    kc_or(
      kc_and(kc_eq("a", "b"), kc_id("c")),
      kc_and(kc_eq("d", "e"), kc_id("f")),
    ),
  )
  assert_eq(
    kc_pred("a && b && c && d"),
    kc_and(kc_and(kc_and(kc_id("a"), kc_id("b")), kc_id("c")), kc_id("d")),
  )
}

///|
test "解析括号表达式（移植自 GPUI）" {
  assert_eq(
    kc_pred("a && (b == c || d != e)"),
    kc_and(kc_id("a"), kc_or(kc_eq("b", "c"), kc_neq("d", "e"))),
  )
  assert_eq(kc_pred(" ( a || b ) "), kc_or(kc_id("a"), kc_id("b")))
}

///|
test "解析：`>` 的优先级最低，其余运算符先结合；vim 运算符字符属于标识符" {
  // `a > b && c` 是 `a > (b && c)`
  assert_eq(
    kc_pred("a > b && c"),
    kc_desc(kc_id("a"), kc_and(kc_id("b"), kc_id("c"))),
  )
  // `a && b > c` 是 `(a && b) > c`
  assert_eq(
    kc_pred("a && b > c"),
    kc_desc(kc_and(kc_id("a"), kc_id("b")), kc_id("c")),
  )
  // `>` 同级左结合
  assert_eq(
    kc_pred("a > b > c"),
    kc_desc(kc_desc(kc_id("a"), kc_id("b")), kc_id("c")),
  )
  assert_eq(kc_pred("a > b == c"), kc_desc(kc_id("a"), kc_eq("b", "c")))
  // 没有空白时 `>` 是标识符的一部分（vim 的 `>>`、`<`、`~`、`"`、`?` 这类键）
  assert_eq(kc_pred("a>b"), kc_id("a>b"))
  assert_eq(kc_pred("a<~b"), kc_id("a<~b"))
  assert_eq(kc_pred(">"), kc_id(">"))
  // 只有第一个字符是 vim 运算符字符时，只取这一个字符
  assert_eq(kc_pred("\""), kc_id("\""))
  assert_eq(kc_error("\"?"), "unexpected character ''?''")
  assert_eq(kc_pred("mode == >"), kc_eq("mode", ">"))
}

///|
test "解析：非 ASCII 的字母和数字也是标识符字符，标点不是" {
  assert_eq(
    kc_pred("编辑器 && 模式 == 全部"),
    kc_and(kc_id("编辑器"), kc_eq("模式", "全部")),
  )
  assert_eq(
    kc_ctx("编辑器 模式=全部").to_string(),
    "编辑器 模式=全部",
  )
  assert_eq(kc_pred("café2"), kc_id("café2"))
  assert_eq(kc_error("a，b"), "unexpected character ''，''")
}

///|
test "解析错误的文字和 GPUI 一致" {
  assert_eq(kc_error(""), "unexpected end")
  assert_eq(kc_error("   "), "unexpected end")
  assert_eq(kc_error("a &&"), "unexpected end")
  assert_eq(kc_error("!"), "unexpected end")
  assert_eq(kc_error("(a"), "expected a ')'")
  assert_eq(kc_error("(a || b"), "expected a ')'")
  // 解析完还有剩下的字符
  assert_eq(kc_error("a b"), "unexpected character ''b''")
  assert_eq(kc_error("a )"), "unexpected character '')''")
  // 一开头就是不认识的字符
  assert_eq(kc_error("&&a"), "unexpected character ''&''")
  assert_eq(kc_error("=a"), "unexpected character ''=''")
  // 字符按 Rust `{:?}` 的写法转义
  assert_eq(kc_error("a \n"), "没有错误")
  assert_eq(kc_error("a '"), "unexpected character ''\\'''")
  // 错误值的 `to_string` 就是这段文字
  let error : @ui.KeyContextError = @ui.InvalidSyntax("boom")
  assert_eq(error.to_string(), "boom")
}

///|
test "is_superset：一个谓词是否包含另一个能匹配的全部上下文（移植自 GPUI）" {
  let check = (a : String, b : String, expected : Bool) => {
    assert_eq(kc_pred(a).is_superset(kc_pred(b)), expected)
  }
  check("editor", "editor", true)
  check("editor", "workspace", false)
  check("editor", "editor && vim_mode", true)
  check("editor", "mode == full && editor", true)
  check("editor && mode == full", "editor", false)
  check("editor", "something > editor", true)
  check("editor", "editor > menu", false)
  check("foo || bar || baz", "bar", true)
  check("foo || bar || baz", "quux", false)
}

///|
test "子孙运算符 `>`（移植自 GPUI）" {
  let predicate = kc_pred("parent > child")
  let parent = kc_ctx("parent")
  let child = kc_ctx("child")
  assert_true(predicate.eval([parent, child]))
  assert_true(predicate.eval([kc_ctx("grandparent"), parent, child]))
  let other = kc_ctx("other")
  assert_false(predicate.eval([other, child]))
  assert_true(predicate.eval([parent, other, child]))
  assert_false(predicate.eval([]))
  assert_false(predicate.eval([child]))
  assert_false(predicate.eval([parent]))
  let zany = kc_pred("child > child")
  assert_false(zany.eval([child]))
  assert_true(zany.eval([child, child]))
}

///|
test "取反运算符 `!`：整个上下文栈里都没有才算（移植自 GPUI）" {
  let not_predicate = kc_pred("!editor")
  let editor = kc_ctx("editor")
  let workspace = kc_ctx("workspace")
  let parent = kc_ctx("parent")
  let child = kc_ctx("child")
  assert_true(not_predicate.eval([workspace]))
  assert_false(not_predicate.eval([editor]))
  assert_false(not_predicate.eval([editor, workspace]))
  assert_false(not_predicate.eval([workspace, editor]))
  let complex = kc_pred("!editor && workspace")
  assert_true(complex.eval([workspace]))
  assert_false(complex.eval([editor, workspace]))
  let not_mode = kc_pred("!(mode == full)")
  assert_false(not_mode.eval([kc_ctx("mode=full")]))
  assert_true(not_mode.eval([kc_ctx("mode=partial")]))
  let not_descendant = kc_pred("!(parent > child)")
  assert_true(not_descendant.eval([parent]))
  assert_true(not_descendant.eval([child]))
  assert_false(not_descendant.eval([parent, child]))
  let descendant_not = kc_pred("parent > !child")
  assert_false(descendant_not.eval([parent]))
  assert_false(descendant_not.eval([child]))
  assert_false(descendant_not.eval([parent, child]))
  let double_not = kc_pred("!!editor")
  assert_true(double_not.eval([editor]))
  assert_false(double_not.eval([workspace]))
  // 复杂的子孙情形
  let workspace = kc_ctx("Workspace")
  let pane = kc_ctx("Pane")
  let editor = kc_ctx("Editor")
  let workspace_pane_editor = [workspace, pane, editor]
  // Pane > (Pane > Editor)：不匹配
  assert_false(kc_pred("Pane > (Pane > Editor)").eval(workspace_pane_editor))
  assert_true(kc_pred("Workspace > Pane > Editor").eval(workspace_pane_editor))
  // (Pane > Pane) > Editor：不匹配
  assert_false(kc_pred("(Pane > Pane) > Editor").eval(workspace_pane_editor))
  // Pane > !Workspace：匹配
  let pane_not_workspace = kc_pred("Pane > !Workspace")
  assert_true(pane_not_workspace.eval([pane, editor]))
  assert_false(pane_not_workspace.eval([pane, workspace]))
  // !Workspace：栈里有 Workspace 时不匹配
  let not_workspace = kc_pred("!Workspace")
  assert_false(not_workspace.eval([workspace]))
  assert_true(not_workspace.eval([pane]))
  assert_true(not_workspace.eval([editor]))
  assert_false(not_workspace.eval(workspace_pane_editor))
}

///|
test "键值对：== 要有这个键且值相等；!= 没有这个键也算；标识符没有值" {
  let full = kc_ctx("Editor mode=full")
  let partial = kc_ctx("Editor mode=partial")
  let bare = kc_ctx("Editor")
  let equal = kc_pred("mode == full")
  assert_true(equal.eval([full]))
  assert_false(equal.eval([partial]))
  assert_false(equal.eval([bare]))
  let not_equal = kc_pred("mode != full")
  assert_false(not_equal.eval([full]))
  assert_true(not_equal.eval([partial]))
  assert_true(not_equal.eval([bare]))
  // 只看栈最里面一层：外层的 mode 不算
  assert_false(equal.eval([full, bare]))
  assert_true(equal.eval([bare, full]))
  // 标识符不是键值对：`Editor == x` 不成立
  assert_false(kc_pred("Editor == full").eval([full]))
}

///|
test "depth_of：谓词生效的最深层数；一层都不满足时为 None；空栈上什么都不满足" {
  let stack = [kc_ctx("workspace"), kc_ctx("editor mode=full"), kc_ctx("other")]
  assert_eq(kc_pred("workspace").depth_of(stack), Some(1))
  assert_eq(kc_pred("editor && mode == full").depth_of(stack), Some(2))
  assert_eq(kc_pred("editor && mode == partial").depth_of(stack), None)
  assert_eq(kc_pred("other").depth_of(stack), Some(3))
  // `||` 取满足的最深层
  assert_eq(kc_pred("workspace || other").depth_of(stack), Some(3))
  assert_eq(kc_pred("workspace || editor").depth_of(stack), Some(2))
  // 子孙：`workspace > other` 在整个栈上就满足
  assert_eq(kc_pred("workspace > other").depth_of(stack), Some(3))
  assert_eq(kc_pred("workspace > editor").depth_of(stack), Some(2))
  assert_eq(kc_pred("editor > workspace").depth_of(stack), None)
  // 空栈：连取反也不满足
  assert_eq(kc_pred("workspace").depth_of([]), None)
  assert_eq(kc_pred("!workspace").depth_of([]), None)
}

///|
test "depth_of：`Select && !Input`——Select 里面有 Input 时不生效，没有时生效" {
  let predicate = kc_pred("Select && !Input")
  assert_eq(predicate.depth_of([kc_ctx("Select")]), Some(1))
  assert_eq(predicate.depth_of([kc_ctx("Select"), kc_ctx("Other")]), Some(1))
  assert_eq(predicate.depth_of([kc_ctx("Select"), kc_ctx("Input")]), None)
  assert_eq(
    predicate.depth_of([kc_ctx("Select"), kc_ctx("Other"), kc_ctx("Input")]),
    None,
  )
  // Input 在外面也算在栈里
  assert_eq(predicate.depth_of([kc_ctx("Input"), kc_ctx("Select")]), None)
  assert_eq(predicate.depth_of([kc_ctx("Input")]), None)
}

///|
test "谓词的写法：逻辑运算摊平、只在必要处加括号，写出来的能解析回同一个谓词（移植自 GPUI）" {
  let cases = [
    (kc_id("a"), "a"),
    (kc_eq("a", "b"), "a == b"),
    (kc_neq("a", "b"), "a != b"),
    (kc_desc(kc_id("a"), kc_id("b")), "a > b"),
    (kc_not(kc_id("a")), "!a"),
    (kc_not(kc_and(kc_id("a"), kc_id("b"))), "!(a && b)"),
    (kc_not(kc_or(kc_id("a"), kc_id("b"))), "!(a || b)"),
    (kc_and(kc_id("a"), kc_id("b")), "a && b"),
    (kc_and(kc_and(kc_id("a"), kc_id("b")), kc_id("c")), "a && b && c"),
    (kc_or(kc_id("a"), kc_id("b")), "a || b"),
    (kc_or(kc_or(kc_id("a"), kc_id("b")), kc_id("c")), "a || b || c"),
    (kc_or(kc_id("a"), kc_and(kc_id("b"), kc_id("c"))), "a || (b && c)"),
    (
      kc_and(
        kc_and(
          kc_and(kc_id("a"), kc_eq("b", "c")),
          kc_not(kc_desc(kc_id("d"), kc_id("e"))),
        ),
        kc_eq("f", "g"),
      ),
      "a && b == c && !(d > e) && f == g",
    ),
    (
      kc_and(kc_and(kc_id("a"), kc_or(kc_id("b"), kc_id("c"))), kc_id("d")),
      "a && (b || c) && d",
    ),
    (
      kc_or(kc_or(kc_id("a"), kc_and(kc_id("b"), kc_id("c"))), kc_id("d")),
      "a || (b && c) || d",
    ),
  ]
  for entry in cases {
    let (predicate, expected) = entry
    let actual = predicate.to_string()
    assert_eq(actual, expected)
    assert_eq(kc_pred(actual), predicate)
  }
}

///|
test "标识符字符和 Rust 的 char::is_alphanumeric 一致：非 ASCII 的字母、数字都算" {
  // 字母：带音标的拉丁字母、汉字、希腊、西里尔、平假名、阿拉伯字母、大小写混合的 ǅ
  for letter in ["é", "中", "λ", "ж", "あ", "ب", "ǅ"] {
    assert_eq(kc_pred(letter), kc_id(letter))
  }
  // 数字：阿拉伯-印度数字 ٣（Nd）、上标 ²（No）、分数 ½（No）、罗马数字 Ⅷ（Nl）、
  // 全角数字 ３（Nd），夹在字母中间也一样
  for digit in ["٣", "²", "½", "Ⅷ", "３", "a٣b", "é٣中"] {
    assert_eq(kc_pred(digit), kc_id(digit))
  }
  // 键值对、上下文里同样
  assert_eq(kc_pred("名称 == 值٣"), kc_eq("名称", "值٣"))
  assert_eq(kc_ctx("é中٣ k٣=v٣").to_string(), "é中٣ k٣=v٣")
  // Alphabetic 属性不限于字母：带 Other_Alphabetic 的组合字符（U+0345）也是标识符字符
  assert_eq(kc_pred("a\u{345}"), kc_id("a\u{345}"))
}

///|
test "标识符字符：符号、标点、组合记号、控制符不是；错误文字按 Rust 的 {:?} 转义" {
  // 货币符号 €、箭头 →、符号 ✓、全角逗号 ，、间隔号 ·、表情 😀、连接标点 ‿、引号 “
  for symbol in ["€", "→", "✓", "，", "·", "😀", "‿", "“"] {
    assert_eq(kc_error(symbol), "unexpected character ''\{symbol}''")
    // 跟在标识符后面，标识符到这里为止，剩下的字符报错
    assert_eq(kc_error("a\{symbol}"), "unexpected character ''\{symbol}''")
    assert_eq(kc_error("a\{symbol}b"), "unexpected character ''\{symbol}''")
  }
  // 拆开写的 é：e 加组合重音符 U+0301 不是字母数字，Rust 的 {:?} 把它写成 \u{301}
  assert_eq(kc_error("e\u{301}"), "unexpected character ''\\u{301}''")
  // 不可打印的控制符也写成 \u{…}
  assert_eq(kc_error("a \u{7}"), "unexpected character ''\\u{7}''")
  assert_eq(kc_error("a \u{7f}"), "unexpected character ''\\u{7f}''")
  // 键值对的值里同样
  assert_eq(
    try {
      ignore(@ui.KeyContext::parse("k=v€"))
      "没有错误"
    } catch {
      @ui.InvalidSyntax(message) => message
    },
    "unexpected character ''€''",
  )
}

///|
test "空白按 Unicode 的 White_Space：全角空格、不换行空格也能隔开词" {
  assert_eq(kc_pred("a\u{3000}&&\u{a0}b"), kc_and(kc_id("a"), kc_id("b")))
  assert_eq(
    kc_ctx("\u{3000}Editor\u{a0}mode\u{2003}=\u{2009}full").to_string(),
    "Editor mode=full",
  )
}
