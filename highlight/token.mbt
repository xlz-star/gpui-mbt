// 语法高亮的 token 种类。模式（`bobzhang/codemirror-lang`）给的是 CodeMirror 5
// 的样式名，一段文字可以带几个，用空格隔开（`tag bracket`、`header header-2`）；
// 这里收敛成一个小枚举，配色按枚举来，不必认识 CodeMirror 的全部样式名。

///|
/// token 的种类。没有颜色的文字（空白、普通标识符以外的空隙）不属于任何种类。
#derive(Eq, Hash, Debug)
pub(all) enum Token {
  /// `fn`、`if`、`return`
  Keyword
  /// `"abc"`、字符、模板字符串
  String
  /// 特殊的字符串：正则、转义、`$变量` 之类（CodeMirror 的 `string-2`）
  StringSpecial
  Number
  Comment
  /// 声明处的名字：函数、变量、类型的定义（`def`）
  Definition
  /// 类型名（`type`、`variable-3`）
  Type
  /// 普通标识符（`variable`）
  Variable
  /// 局部变量、特殊变量（`variable-2`）
  Variable2
  /// 属性、字段、JSON 的键
  Property
  Operator
  /// 括号、逗号、分号
  Punctuation
  /// HTML / XML 的标签名
  Tag
  /// HTML 的属性名、注解、修饰符（`attribute`、`qualifier`）
  Attribute
  /// `true`、`null`、枚举常量（`atom`）
  Constant
  /// 内建的函数、命令、类型
  Builtin
  /// 预处理指令、`@@` 行、shebang、文档元信息
  Meta
  /// Markdown 的标题、配置文件的段名
  Heading
  /// Markdown 的引用
  Quote
  Emphasis
  Strong
  /// 链接
  Link
  /// diff 里新增的行
  Inserted
  /// diff 里删除的行
  Deleted
  Error
}

///|
/// 同一段文字带几个样式名时取哪一个：数字小的优先。
fn Token::rank(self : Token) -> Int32 {
  match self {
    Error => 0
    Property => 1
    Punctuation => 2
    Inserted => 3
    Deleted => 4
    Heading => 5
    Link => 6
    Definition => 7
    Keyword => 8
    Builtin => 9
    Type => 10
    Tag => 11
    Attribute => 12
    Constant => 13
    Number => 14
    StringSpecial => 15
    String => 16
    Comment => 17
    Meta => 18
    Variable2 => 19
    Variable => 20
    Operator => 21
    Quote => 22
    Emphasis => 23
    Strong => 24
  }
}

///|
/// 一个 CodeMirror 样式名对应的种类；不认识的名字（`header-2`、`apl-null`）
/// 返回 `None`。
fn word_token(word : StringView) -> Token? {
  match word {
    "keyword" => Some(Keyword)
    "string" => Some(String)
    "string-2" | "regex" => Some(StringSpecial)
    "number" => Some(Number)
    "comment" => Some(Comment)
    "def" => Some(Definition)
    "type" | "variable-3" => Some(Type)
    "variable" => Some(Variable)
    "variable-2" => Some(Variable2)
    "property" => Some(Property)
    "operator" => Some(Operator)
    "bracket" | "punctuation" | "hr" => Some(Punctuation)
    "tag" => Some(Tag)
    "attribute" | "qualifier" => Some(Attribute)
    "atom" => Some(Constant)
    "builtin" => Some(Builtin)
    "meta" => Some(Meta)
    "header" => Some(Heading)
    "quote" => Some(Quote)
    "em" => Some(Emphasis)
    "strong" => Some(Strong)
    "link" => Some(Link)
    "positive" => Some(Inserted)
    "negative" => Some(Deleted)
    "error" | "invalidchar" => Some(Error)
    _ => None
  }
}

///|
/// 把 CodeMirror 的样式名收敛成 token 种类。带几个样式名时取最要紧的一个：
/// `tag bracket` 是标点，`string property`（JSON 的键）是属性，`tag error`
/// 是错误。一个也不认识时返回 `None`。
pub fn Token::from_style(style : String) -> Token? {
  if !style.contains(" ") {
    return word_token(style)
  }
  let mut best : Token? = None
  for word in style.split(" ") {
    if word_token(word) is Some(token) {
      match best {
        Some(b) if b.rank() <= token.rank() => ()
        _ => best = Some(token)
      }
    }
  }
  best
}
