// 配色：token 种类 -> 富文本区间的样式。

///|
/// 全部的种类，顺序和 `Token::index` 一致。
let all_tokens : Array[Token] = [
  Keyword,
  String,
  StringSpecial,
  Number,
  Comment,
  Definition,
  Type,
  Variable,
  Variable2,
  Property,
  Operator,
  Punctuation,
  Tag,
  Attribute,
  Constant,
  Builtin,
  Meta,
  Heading,
  Quote,
  Emphasis,
  Strong,
  Link,
  Inserted,
  Deleted,
  Error,
]

///|
fn Token::index(self : Token) -> Int32 {
  match self {
    Keyword => 0
    String => 1
    StringSpecial => 2
    Number => 3
    Comment => 4
    Definition => 5
    Type => 6
    Variable => 7
    Variable2 => 8
    Property => 9
    Operator => 10
    Punctuation => 11
    Tag => 12
    Attribute => 13
    Constant => 14
    Builtin => 15
    Meta => 16
    Heading => 17
    Quote => 18
    Emphasis => 19
    Strong => 20
    Link => 21
    Inserted => 22
    Deleted => 23
    Error => 24
  }
}

///|
/// 配色：每种 token 一个样式（颜色、字重、斜体……），`None` 表示不着色，沿用
/// 周围的文字样式。
pub struct Theme {
  priv styles : Array[@ui.HighlightStyle?]
}

///|
/// 按 `style` 给每种 token 取样式，构造一套配色。
pub fn Theme::new(style : (Token) -> @ui.HighlightStyle?) -> Theme {
  { styles: all_tokens.map(style), }
}

///|
pub fn Theme::style(self : Theme, token : Token) -> @ui.HighlightStyle? {
  self.styles[token.index()]
}

///|
/// 把 `spans` 加到富文本 `text` 上，返回 `text`。`offset` 是行首在 `text` 里的
/// 位置（UTF-16）：整篇源码一个元素时传各行的起点，行前面加了别的字（diff 的
/// `+`、行号）时传前缀的长度。区间要按起点从小到大、互不重叠，同一个元素上
/// 按行从前往后加。
pub fn Theme::apply(
  self : Theme,
  text : @ui.StyledText,
  spans : Array[TokenSpan],
  offset~ : Int32 = 0,
) -> @ui.StyledText {
  for span in spans {
    if self.styles[span.token.index()] is Some(style) {
      text.highlight(offset + span.start, offset + span.end, style) |> ignore
    }
  }
  text
}

///|
fn colored(
  hex : UInt32,
  weight? : Int32,
  italic? : Bool,
  underline? : Bool,
) -> @ui.HighlightStyle? {
  Some(
    @ui.HighlightStyle::new(color=@scene.rgb(hex), weight?, italic?, underline?),
  )
}

///|
/// 深色背景用的配色（GitHub Dark），和 agent_chat 的深色主题配套。普通标识符
/// 和标点不着色。
pub fn Theme::dark() -> Theme {
  Theme::new(token => {
    match token {
      Keyword | Operator => colored(0xFF7B72U)
      String => colored(0xA5D6FFU)
      StringSpecial | Tag | Inserted => colored(0x7EE787U)
      Number | Property | Attribute | Constant | Meta => colored(0x79C0FFU)
      Comment | Quote => colored(0x8B949EU)
      Definition => colored(0xD2A8FFU)
      Type | Builtin => colored(0xFFA657U)
      Heading => colored(0x79C0FFU, weight=600)
      Emphasis => Some(@ui.HighlightStyle::new(italic=true))
      Strong => Some(@ui.HighlightStyle::new(weight=600))
      Link => colored(0x58A6FFU, underline=true)
      Deleted => colored(0xFFA198U)
      Error => colored(0xF85149U)
      Variable | Variable2 | Punctuation => None
    }
  })
}

///|
/// 浅色背景用的配色（GitHub Light）。
pub fn Theme::light() -> Theme {
  Theme::new(token => {
    match token {
      Keyword | Operator | Error => colored(0xCF222EU)
      String => colored(0x0A3069U)
      StringSpecial | Tag | Inserted => colored(0x116329U)
      Number | Property | Attribute | Constant | Meta => colored(0x0550AEU)
      Comment | Quote => colored(0x6E7781U)
      Definition => colored(0x8250DFU)
      Type | Builtin => colored(0x953800U)
      Heading => colored(0x0550AEU, weight=600)
      Emphasis => Some(@ui.HighlightStyle::new(italic=true))
      Strong => Some(@ui.HighlightStyle::new(weight=600))
      Link => colored(0x0969DAU, underline=true)
      Deleted => colored(0x82071EU)
      Variable | Variable2 | Punctuation => None
    }
  })
}
