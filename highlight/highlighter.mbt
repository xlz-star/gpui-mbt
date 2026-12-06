// 按行高亮。`bobzhang/codemirror-lang` 的模式从头到尾顺序扫描，每行的结果依赖
// 前面的行（块注释、多行字符串），所以不能随便从中间某一行开始；但前缀的
// 结果和整篇一样。`Highlighter` 利用这一点：只算到调用方要看的那一行为止
// （一次多算一倍，至少 128 行），结果留着，再要前面的行不重新算。

///|
/// 一个有颜色的区间：行内偏移（UTF-16，和 `StyledText::highlight` 同一个单位），
/// 左闭右开。没有颜色的文字（空白、不认识的样式）不出现在结果里。
#derive(Eq, Debug)
pub(all) struct TokenSpan {
  start : Int32
  end : Int32
  token : Token
}

///|
/// 把模式给的一行 span 收敛成 token 区间：丢掉没有样式和不认识的样式，相连的
/// 同种 token 合成一段（塑形时少切几刀）。
fn convert_line(spans : Array[@tokenizer.Span]) -> Array[TokenSpan] {
  let result : Array[TokenSpan] = []
  for span in spans {
    guard span.style is Some(style) else { continue }
    guard Token::from_style(style) is Some(token) else { continue }
    match result.last() {
      Some(previous) if previous.end == span.start && previous.token == token =>
        result[result.length() - 1] = { ..previous, end: span.end, }
      _ => result.push({ start: span.start, end: span.end, token, })
    }
  }
  result
}

///|
/// 一次性高亮整篇源码：每行一组 token 区间，偏移相对行首。行按 `\n`、`\r\n`、
/// `\r` 切分，源码以换行结尾时最后多一个空行。语言名不认识时返回 `None`。
///
/// 只要部分行（文件查看器、diff 面板）时用 `Highlighter`，不必整篇重新算。
pub fn tokenize(language : String, source : String) -> Array[Array[TokenSpan]]? {
  match @codemirror.tokenize(language, source) {
    Some(lines) => Some(lines.map(convert_line))
    None => None
  }
}

///|
/// 第一次最少算多少行。
let initial_lines : Int32 = 128

///|
/// 一篇源码的高亮结果，按需逐段计算：要某一行时才算到那一行，结果缓存在里面。
///
/// ```moonbit nocheck
/// let highlighter = @highlight.Highlighter::new("moonbit", source).unwrap()
/// // 只画看得见的行
/// for i in first..<last {
///   let line = highlighter.styled_line(i, theme)
///   ...
/// }
/// ```
///
/// 同一篇源码要反复画（每帧都重建元素）时，保留同一个 `Highlighter`；源码变了
/// 就重新 `new`。
pub struct Highlighter {
  priv language : String
  priv source : String
  /// 各行的起点和终点（不含换行符），UTF-16 偏移，和模式切分的行一一对应
  priv starts : Array[Int32]
  priv ends : Array[Int32]
  /// 已经算好的前缀
  priv lines : Array[Array[TokenSpan]]
  priv mut complete : Bool
}

///|
/// 切分行，规则和模式一致：`\n`、`\r\n`、`\r` 都算换行，源码以换行结尾时最后
/// 还有一个空行。
fn split_lines(source : String) -> (Array[Int32], Array[Int32]) {
  let starts = []
  let ends = []
  let n = source.length()
  let mut start = 0
  let mut i = 0
  while true {
    while i < n && source[i] != '\n' && source[i] != '\r' {
      i += 1
    }
    starts.push(start)
    ends.push(i)
    if i >= n {
      break
    }
    i += if source[i] == '\r' && i + 1 < n && source[i + 1] == '\n' {
      2
    } else {
      1
    }
    start = i
  }
  (starts, ends)
}

///|
/// `language` 是 `language_for_path`、`language_for_fence` 给的名字，或 `tokenize`
/// 认识的其他名字；不认识时返回 `None`。不会马上开始计算。
pub fn Highlighter::new(language : String, source : String) -> Highlighter? {
  guard is_known(language) else { return None }
  let (starts, ends) = split_lines(source)
  Some({ language, source, starts, ends, lines: [], complete: false, })
}

///|
pub fn Highlighter::language(self : Highlighter) -> String {
  self.language
}

///|
pub fn Highlighter::source(self : Highlighter) -> String {
  self.source
}

///|
/// 行数。源码以换行结尾时最后多一个空行，显示行号的调用方通常要减掉它。
pub fn Highlighter::line_count(self : Highlighter) -> Int32 {
  self.starts.length()
}

///|
/// 第 `line` 行（从 0 数起）在源码里的范围：UTF-16 偏移，左闭右开，不含换行
/// 符。越界时返回 `(0, 0)`。
pub fn Highlighter::line_range(
  self : Highlighter,
  line : Int32,
) -> (Int32, Int32) {
  if line >= 0 && line < self.starts.length() {
    (self.starts[line], self.ends[line])
  } else {
    (0, 0)
  }
}

///|
/// 第 `line` 行的文字，不含换行符。越界时是空串。
pub fn Highlighter::line_text(self : Highlighter, line : Int32) -> StringView {
  let (start, end) = self.line_range(line)
  self.source.clamped_view(start~, end~)
}

///|
/// 把前缀算到至少包含第 `line` 行。
fn Highlighter::ensure(self : Highlighter, line : Int32) -> Unit {
  let done = self.lines.length()
  guard !self.complete && line >= done else { return }
  let total = self.starts.length()
  let target = (line + 1).max(done * 2).max(initial_lines)
  let (count, end) = if target >= total {
    (total, self.source.length())
  } else {
    (target, self.ends[target - 1])
  }
  // 前缀在行尾截断，里面的行和整篇的结果一样
  let prefix = self.source.clamped_view(end~).to_owned()
  guard @codemirror.tokenize(self.language, prefix) is Some(computed) else {
    return
  }
  for i in done..<computed.length().min(count) {
    self.lines.push(convert_line(computed[i]))
  }
  self.complete = count >= total
}

///|
/// 第 `line` 行（从 0 数起）的 token 区间，偏移相对行首；越界时是空数组。
/// 第一次要靠后的行时才算到那里，已经算过的不重新算。
pub fn Highlighter::tokens(
  self : Highlighter,
  line : Int32,
) -> Array[TokenSpan] {
  guard line >= 0 && line < self.starts.length() else { return [] }
  self.ensure(line)
  if line < self.lines.length() {
    self.lines[line]
  } else {
    []
  }
}

///|
/// 第 `line` 行的文字（不含换行符）配上颜色，可以直接当元素用。
pub fn Highlighter::styled_line(
  self : Highlighter,
  line : Int32,
  theme : Theme,
) -> @ui.StyledText {
  theme.apply(
    @ui.styled_text(self.line_text(line).to_owned()),
    self.tokens(line),
  )
}

///|
/// 整篇源码配上颜色，一个富文本元素：换行符保留，偏移已经换成整篇里的位置。
/// 会把全部的行算完；代码不长的场合（Markdown 的代码块）用它。
pub fn Highlighter::styled_text(
  self : Highlighter,
  theme : Theme,
) -> @ui.StyledText {
  let text = @ui.styled_text(self.source)
  for line in 0..<self.starts.length() {
    theme.apply(text, self.tokens(line), offset=self.starts[line]) |> ignore
  }
  text
}

///|
/// 第 `first` 行起的 `count` 行配上颜色，一个富文本元素：行之间用原来的换行符
/// 连着，偏移相对这段文字的开头；超出的行不要。只算到最后一行为止，不必把
/// 整篇算完，适合分块显示长代码（文件查看器、代码块切成几段）。`count` 不是
/// 正数或 `first` 越界时是空文字。
pub fn Highlighter::styled_lines(
  self : Highlighter,
  first : Int32,
  count : Int32,
  theme : Theme,
) -> @ui.StyledText {
  let last = (first + count).min(self.starts.length())
  let first = first.max(0)
  guard first < last else { return @ui.styled_text("") }
  let start = self.starts[first]
  let text = @ui.styled_text(
    self.source.clamped_view(start~, end=self.ends[last - 1]).to_owned(),
  )
  for line in first..<last {
    theme.apply(text, self.tokens(line), offset=self.starts[line] - start)
    |> ignore
  }
  text
}
