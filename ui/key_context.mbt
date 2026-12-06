// 按键上下文和上下文谓词，移植自 GPUI 的 `keymap/context.rs`（Apache-2.0）。
//
// - `KeyContext`：元素上声明的上下文，一组标识符（`Editor`）和键值对（`mode=full`），
//   用空白隔开：`.key_context("Editor mode=full")`。
// - `KeyBindingContextPredicate`：按键绑定的 `context` 字符串解析出来的谓词，描述
//   绑定在哪些上下文里生效：标识符、`key == value`、`key != value`、`!`、`&&`、
//   `||`、`>`（子孙）和括号。绑定在焦点路径上各层元素的上下文（从外到内的
//   `Array[KeyContext]`）下生效，`depth_of` 给出生效的最深层数，按键冲突时按它排序。
//
// 和 GPUI 的不同：
// - GPUI 的 `KeyContext::parse` 遇到既不是标识符、也不是 `=` 的字符（比如 `!`）时会
//   无限递归；这里报错 `unexpected character`。
// - 标识符字符的判断和 GPUI 完全一致：Rust 的 `char::is_alphanumeric`（Unicode 的
//   Alphabetic 属性，或者通用类别是 Nd、Nl、No 的数字）、`_` 和 `-`；数据取自
//   `unicode-data`。

///|
/// 按键上下文、上下文谓词的解析错误。错误文字和 GPUI 的 `anyhow` 错误一致，
/// 比如 `operands of == must be identifiers`。
pub(all) suberror KeyContextError {
  InvalidSyntax(String)
}

///|
/// 错误文字（没有构造器名），`to_string` 得到的就是它。
pub impl Show for KeyContextError with fn output(self, logger) {
  let InvalidSyntax(message) = self
  logger.write_string(message)
}

///|
pub extend KeyContextError with Show::{to_string}

///|
/// 宿主操作系统，`KeyContext::new_with_defaults` 用它设置 `os` 键。
pub(all) enum OperatingSystem {
  Mac
  Linux
  FreeBsd
  Windows
  Ios
  Android
  Unknown
}

///|
/// 上下文里的一项：标识符（没有值）或键值对。
#derive(Eq, Debug)
pub(all) struct ContextEntry {
  /// 键（没有值时是标识符本身）
  key : String
  value : String?
}

///|
/// 一个元素上的按键上下文：一组标识符和键值对。
#derive(Eq, Debug)
pub struct KeyContext {
  priv entries : Array[ContextEntry]
}

///|
/// 空的上下文。
pub fn KeyContext::new() -> KeyContext {
  { entries: [], }
}

///|
/// 带宿主操作系统的上下文：`os=macos` 之类。
pub fn KeyContext::new_with_defaults(os : OperatingSystem) -> KeyContext {
  let context = KeyContext::new()
  context.set(
    "os",
    match os {
      Mac => "macos"
      Linux | FreeBsd => "linux"
      Windows => "windows"
      Ios => "ios"
      Android => "android"
      Unknown => "unknown"
    },
  )
  context
}

///|
/// 主要的一项（一般是组件的名字）：第一个没有值的项。
pub fn KeyContext::primary(self : KeyContext) -> ContextEntry? {
  self.entries.iter().find_first(entry => entry.value is None)
}

///|
/// 除主要项以外的所有项。
pub fn KeyContext::secondary(self : KeyContext) -> Array[ContextEntry] {
  let primary = self.primary()
  self.entries.filter(entry => Some(entry) != primary)
}

///|
/// 解析按键上下文：
/// - 单个标识符，比如 `StatusBar`；
/// - 或者键值对，比如 `mode = visible`；
/// - 用空白隔开，比如 `StatusBar mode = visible`。
///
/// 已经有的键不会重复添加（先出现的算数）。
pub fn KeyContext::parse(source : String) -> KeyContext raise KeyContextError {
  let chars = chars_of(source)
  let context = KeyContext::new()
  let mut pos = skip_whitespace(chars, 0)
  while pos < chars.length() {
    let key_end = take_identifier(chars, pos)
    if key_end == pos && chars[pos] != '=' {
      raise InvalidSyntax("unexpected character '\{char_debug(chars[pos])}'")
    }
    let key = substring(chars, pos, key_end)
    pos = skip_whitespace(chars, key_end)
    if pos < chars.length() && chars[pos] == '=' {
      pos = skip_whitespace(chars, pos + 1)
      let value_end = take_identifier(chars, pos)
      let value = substring(chars, pos, value_end)
      pos = skip_whitespace(chars, value_end)
      context.set(key, value)
    } else {
      context.add(key)
    }
  }
  context
}

///|
pub fn KeyContext::is_empty(self : KeyContext) -> Bool {
  self.entries.is_empty()
}

///|
pub fn KeyContext::clear(self : KeyContext) -> Unit {
  self.entries.clear()
}

///|
/// 把 `other` 里本上下文没有的键并进来（GPUI 的 `extend`，MoonBit 里 `extend` 是
/// 关键字）。
pub fn KeyContext::merge(self : KeyContext, other : KeyContext) -> Unit {
  for entry in other.entries {
    if !self.contains(entry.key) {
      self.entries.push(entry)
    }
  }
}

///|
/// 添加标识符，已经有同名的键时不加。
pub fn KeyContext::add(self : KeyContext, identifier : String) -> Unit {
  if !self.contains(identifier) {
    self.entries.push({ key: identifier, value: None, })
  }
}

///|
/// 设置键值对，已经有同名的键时不改。
pub fn KeyContext::set(self : KeyContext, key : String, value : String) -> Unit {
  if !self.contains(key) {
    self.entries.push({ key, value: Some(value), })
  }
}

///|
/// 有没有这个标识符或键。
pub fn KeyContext::contains(self : KeyContext, key : String) -> Bool {
  self.entries.iter().any(entry => entry.key == key)
}

///|
/// 这个键的值；没有这个键、或者它是没有值的标识符时为 `None`。
pub fn KeyContext::get(self : KeyContext, key : String) -> String? {
  match self.entries.iter().find_first(entry => entry.key == key) {
    Some(entry) => entry.value
    None => None
  }
}

///|
/// `Editor mode=full` 的写法，和 GPUI 的 `Debug` 一致。
pub impl Show for KeyContext with fn output(self, logger) {
  for i, entry in self.entries {
    if i > 0 {
      logger.write_string(" ")
    }
    match entry.value {
      Some(value) => logger.write_string("\{entry.key}=\{value}")
      None => logger.write_string(entry.key)
    }
  }
}

///|
pub extend KeyContext with Show::{to_string}

///|
/// 按键绑定的上下文谓词：描述绑定在哪些上下文里生效。
#derive(Eq, Debug)
pub(all) enum KeyBindingContextPredicate {
  /// 上下文里有这个标识符
  Identifier(String)
  /// 上下文里这个键的值是给定的值
  Equal(String, String)
  /// 上下文里这个键的值不是给定的值（没有这个键也算）
  NotEqual(String, String)
  /// 前一个谓词在元素树里比后一个更靠外：`StatusBar > mode == visible`
  Descendant(KeyBindingContextPredicate, KeyBindingContextPredicate)
  /// 取反
  Not(KeyBindingContextPredicate)
  /// 两个都满足
  And(KeyBindingContextPredicate, KeyBindingContextPredicate)
  /// 满足其中一个
  Or(KeyBindingContextPredicate, KeyBindingContextPredicate)
}

// 运算符的优先级：数大的先结合

///|
let precedence_child : Int32 = 1

///|
let precedence_or : Int32 = 2

///|
let precedence_and : Int32 = 3

///|
let precedence_eq : Int32 = 4

///|
let precedence_not : Int32 = 5

///|
/// 解析谓词用的运算符。
priv enum PredicateOp {
  Child
  AndOp
  OrOp
  EqOp
  NeqOp
}

///|
/// 按这个顺序试：`>`、`&&`、`||`、`==`、`!=`（和 GPUI 的顺序一致）。
let predicate_ops : Array[(String, Int32, PredicateOp)] = [
  (">", precedence_child, Child),
  ("&&", precedence_and, AndOp),
  ("||", precedence_or, OrOp),
  ("==", precedence_eq, EqOp),
  ("!=", precedence_eq, NeqOp),
]

///|
/// 解析谓词，写法和按键绑定的 `context` 字段相同。
///
/// - `StatusBar`：上下文里有标识符 `StatusBar`；
/// - `mode == visible`：键 `mode` 的值是 `visible`；
/// - `StatusBar && mode == visible`：两个都满足；
/// - `StatusBar > mode == visible`：`StatusBar` 在元素树里比有 `mode == visible` 的
///   上下文更靠外；
/// - 还有 `!=`、`||`，`!` 取反，括号分组。
///
/// 优先级从高到低：`!`、`==` `!=`、`&&`、`||`、`>`。
pub fn KeyBindingContextPredicate::parse(
  source : String,
) -> KeyBindingContextPredicate raise KeyContextError {
  let chars = chars_of(source)
  let start = skip_whitespace(chars, 0)
  let (predicate, rest) = parse_expr(chars, start, 0)
  if rest < chars.length() {
    raise InvalidSyntax("unexpected character '\{char_debug(chars[rest])}'")
  }
  predicate
}

///|
fn parse_expr(
  chars : Array[Char],
  start : Int32,
  min_precedence : Int32,
) -> (KeyBindingContextPredicate, Int32) raise KeyContextError {
  let (first, after_first) = parse_primary(chars, start)
  let mut predicate = first
  let mut pos = after_first
  while true {
    let mut matched = false
    for entry in predicate_ops {
      let (operator, precedence, op) = entry
      if starts_with(chars, pos, operator) && precedence >= min_precedence {
        pos = skip_whitespace(chars, pos + operator.length())
        let (right, rest) = parse_expr(chars, pos, precedence + 1)
        predicate = combine(op, predicate, right)
        pos = rest
        matched = true
        break
      }
    }
    if !matched {
      break
    }
  }
  (predicate, pos)
}

///|
fn parse_primary(
  chars : Array[Char],
  start : Int32,
) -> (KeyBindingContextPredicate, Int32) raise KeyContextError {
  guard start < chars.length() else { raise InvalidSyntax("unexpected end") }
  let next = chars[start]
  if next == '(' {
    let inner = skip_whitespace(chars, start + 1)
    let (predicate, rest) = parse_expr(chars, inner, 0)
    guard rest < chars.length() && chars[rest] == ')' else {
      raise InvalidSyntax("expected a ')'")
    }
    (predicate, skip_whitespace(chars, rest + 1))
  } else if next == '!' {
    let inner = skip_whitespace(chars, start + 1)
    let (predicate, rest) = parse_expr(chars, inner, precedence_not)
    (Not(predicate), rest)
  } else if is_identifier_char(next) {
    // 标识符里还可以带 vim 的运算符字符：`a>b` 是一个标识符，`a > b` 才是子孙
    let mut end = start
    while end < chars.length() &&
          (is_identifier_char(chars[end]) || is_vim_operator_char(chars[end])) {
      end += 1
    }
    (Identifier(substring(chars, start, end)), skip_whitespace(chars, end))
  } else if is_vim_operator_char(next) {
    (Identifier(next.to_string()), skip_whitespace(chars, start + 1))
  } else {
    raise InvalidSyntax("unexpected character '\{char_debug(next)}'")
  }
}

///|
fn combine(
  op : PredicateOp,
  left : KeyBindingContextPredicate,
  right : KeyBindingContextPredicate,
) -> KeyBindingContextPredicate raise KeyContextError {
  match op {
    Child => Descendant(left, right)
    AndOp => And(left, right)
    OrOp => Or(left, right)
    EqOp =>
      match (left, right) {
        (Identifier(key), Identifier(value)) => Equal(key, value)
        _ => raise InvalidSyntax("operands of == must be identifiers")
      }
    NeqOp =>
      match (left, right) {
        (Identifier(key), Identifier(value)) => NotEqual(key, value)
        _ => raise InvalidSyntax("operands of != must be identifiers")
      }
  }
}

///|
/// 谓词生效的最深层数：`contexts` 是焦点路径上从外到内的上下文，取前 `depth` 层
/// 看谓词是否满足，从最深（全部）往浅找。一层也不满足时为 `None`；`Some(0)` 不会
/// 出现，空的上下文栈上什么谓词都不满足。
pub fn KeyBindingContextPredicate::depth_of(
  self : KeyBindingContextPredicate,
  contexts : ArrayView[KeyContext],
) -> Int32? {
  for depth = contexts.length(); depth >= 0; depth = depth - 1 {
    if self.eval_inner(contexts[0:depth], contexts) {
      return Some(depth)
    }
  }
  None
}

///|
/// 谓词在 `contexts`（从外到内）下是否满足。
pub fn KeyBindingContextPredicate::eval(
  self : KeyBindingContextPredicate,
  contexts : ArrayView[KeyContext],
) -> Bool {
  self.eval_inner(contexts, contexts)
}

///|
/// 谓词在 `contexts`（从外到内）下是否满足：最里面一层是当前层，`all_contexts` 是
/// 完整的栈（`!` 要看整个栈里有没有满足的层）。
pub fn KeyBindingContextPredicate::eval_inner(
  self : KeyBindingContextPredicate,
  contexts : ArrayView[KeyContext],
  all_contexts : ArrayView[KeyContext],
) -> Bool {
  guard contexts.length() > 0 else { return false }
  let context = contexts[contexts.length() - 1]
  match self {
    Identifier(name) => context.contains(name)
    Equal(left, right) =>
      match context.get(left) {
        Some(value) => value == right
        None => false
      }
    NotEqual(left, right) =>
      match context.get(left) {
        Some(value) => value != right
        None => true
      }
    Not(predicate) => {
      for i in 0..<all_contexts.length() {
        if predicate.eval_inner(all_contexts[0:i + 1], all_contexts) {
          return false
        }
      }
      true
    }
    // Workspace > Pane > Editor
    //
    // Pane > (Pane > Editor) // 不匹配
    // (Pane > Pane) > Editor // 不匹配
    // Pane > !Workspace      // 匹配
    // !Workspace             // 栈里有 Workspace 时不匹配
    Descendant(parent, child) => {
      for i in 0..<(contexts.length() - 1) {
        // [Workspace > Pane], [Editor]
        if parent.eval_inner(contexts[0:i + 1], all_contexts) {
          let rest = contexts[i + 1:]
          return child.eval_inner(rest, rest)
        }
      }
      false
    }
    And(left, right) =>
      left.eval_inner(contexts, all_contexts) &&
      right.eval_inner(contexts, all_contexts)
    Or(left, right) =>
      left.eval_inner(contexts, all_contexts) ||
      right.eval_inner(contexts, all_contexts)
  }
}

///|
/// 本谓词是否包含 `other` 能匹配的所有上下文。`NoAction` 绑定禁用别的绑定时用它
/// 判断范围（`App::bindings_for_action`）。
pub fn KeyBindingContextPredicate::is_superset(
  self : KeyBindingContextPredicate,
  other : KeyBindingContextPredicate,
) -> Bool {
  if self == other {
    return true
  }
  if self is Or(left, right) {
    return left.is_superset(other) || right.is_superset(other)
  }
  match other {
    Descendant(_, child) => self.is_superset(child)
    And(left, right) => self.is_superset(left) || self.is_superset(right)
    Identifier(_) | Equal(_, _) | NotEqual(_, _) | Not(_) | Or(_, _) => false
  }
}

///|
pub extend KeyBindingContextPredicate with Show::{to_string}

///|
/// 谓词的写法：能原样解析回同一个谓词。
pub impl Show for KeyBindingContextPredicate with fn output(self, logger) {
  match self {
    Identifier(name) => logger.write_string(name)
    Equal(left, right) => logger.write_string("\{left} == \{right}")
    NotEqual(left, right) => logger.write_string("\{left} != \{right}")
    Descendant(parent, child) => logger.write_string("\{parent} > \{child}")
    Not(predicate) =>
      match predicate {
        Identifier(name) => logger.write_string("!\{name}")
        _ => logger.write_string("!(\{predicate})")
      }
    And(_, _) => write_joined(self, logger, " && ", true, [true])
    Or(_, _) => write_joined(self, logger, " || ", false, [true])
  }
}

///|
/// 连着的 `&&`（`is_and`）或 `||` 摊平成一串，用 `separator` 连接；串里的项如果是
/// 另一种逻辑运算要加括号。`first` 只有一个元素：现在是不是第一项。
fn write_joined(
  node : KeyBindingContextPredicate,
  logger : &Logger,
  separator : String,
  is_and : Bool,
  first : Array[Bool],
) -> Unit {
  match (is_and, node) {
    (true, And(left, right)) | (false, Or(left, right)) => {
      write_joined(left, logger, separator, is_and, first)
      write_joined(right, logger, separator, is_and, first)
    }
    _ => {
      if !first[0] {
        logger.write_string(separator)
      }
      first[0] = false
      let needs_parens = if is_and {
        node is Or(_, _)
      } else {
        node is And(_, _)
      }
      if needs_parens {
        logger.write_string("(\{node})")
      } else {
        logger.write_string("\{node}")
      }
    }
  }
}

///|
/// GPUI 词法分析里的标识符字符：字母数字、`_`、`-`。
fn is_identifier_char(c : Char) -> Bool {
  is_alphanumeric(c) || c == '_' || c == '-'
}

///|
/// Rust 的 `char::is_alphanumeric`：有 Unicode 的 Alphabetic 属性，或者通用类别
/// 是数字（Nd、Nl、No）。
fn is_alphanumeric(c : Char) -> Bool {
  if c.is_ascii() {
    return c.is_ascii_alphabetic() || c.is_ascii_digit()
  }
  @ucd.is_alphabetic(c) || @ucd.general_category(c) is (Nd | Nl | No)
}

///|
fn is_vim_operator_char(c : Char) -> Bool {
  c == '>' || c == '<' || c == '~' || c == '"' || c == '?'
}

///|
fn chars_of(source : String) -> Array[Char] {
  let chars = []
  for c in source {
    chars.push(c)
  }
  chars
}

///|
/// `from` 起第一个不是空白的位置。
fn skip_whitespace(chars : Array[Char], from : Int32) -> Int32 {
  let mut pos = from
  while pos < chars.length() && chars[pos].is_whitespace() {
    pos += 1
  }
  pos
}

///|
/// `from` 起连续的标识符字符到哪里结束。
fn take_identifier(chars : Array[Char], from : Int32) -> Int32 {
  let mut pos = from
  while pos < chars.length() && is_identifier_char(chars[pos]) {
    pos += 1
  }
  pos
}

///|
fn starts_with(chars : Array[Char], pos : Int32, prefix : String) -> Bool {
  let length = prefix.length()
  if pos + length > chars.length() {
    return false
  }
  for i, c in prefix {
    if chars[pos + i] != c {
      return false
    }
  }
  true
}

///|
fn substring(chars : Array[Char], from : Int32, to : Int32) -> String {
  let builder = StringBuilder()
  for i in from..<to {
    builder.write_char(chars[i])
  }
  builder.to_string()
}

///|
/// Rust 的 `{:?}` 写字符的样子：单引号括起来，特殊字符转义。错误文字里用到。
fn char_debug(c : Char) -> String {
  let body = match c {
    '\n' => "\\n"
    '\r' => "\\r"
    '\t' => "\\t"
    '\\' => "\\\\"
    '\'' => "\\'"
    '\u{0}' => "\\0"
    // Rust 的 `escape_debug`：组合用的字符（Grapheme_Extend）和不可打印的字符写成
    // `\u{…}`
    _ =>
      if @ucd.is_grapheme_extend(c) || !c.is_printable() {
        "\\u{\{hex_digits(c.to_int())}}"
      } else {
        c.to_string()
      }
  }
  "'\{body}'"
}

///|
fn hex_digits(value : Int32) -> String {
  if value == 0 {
    return "0"
  }
  let digits = []
  let mut rest = value
  while rest > 0 {
    let digit = rest % 16
    digits.push(
      if digit < 10 {
        ('0'.to_int() + digit).unsafe_to_char()
      } else {
        ('a'.to_int() + digit - 10).unsafe_to_char()
      },
    )
    rest = rest / 16
  }
  let builder = StringBuilder()
  for i = digits.length() - 1; i >= 0; i = i - 1 {
    builder.write_char(digits[i])
  }
  builder.to_string()
}
