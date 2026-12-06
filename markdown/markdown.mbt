// 可以不断追加的 Markdown 文档，解析用 moonmd（CommonMark 0.31.2 + GFM）。
//
// agent 的回复是一段一段到的。每来一段都整篇重新解析的话，30 KB 的回复累计
// 要解析约 300 ms；这里只重新解析还没定型的末尾。moonmd 的 `Stream` 只交出
// 定型的块，正在写的最后一块（包括没写完的一行）正是要实时显示的，所以定型
// 的判断照它的规则（只看完整的行）自己做，末尾每次都解析。

///|
/// 聊天消息用的方言：GFM，段落里的换行就是换行（和消息框一样）。
let chat_flavor : @moonmd.Flavor = { ..@moonmd.gfm, breaks: true, }

///|
/// 一篇可以不断追加的 Markdown 文档。
///
/// 顶层的块后面的完整行里已经出现下一个块时，它就不会再变，从此不再解析；
/// 最后一块可能还没写完，每次追加都重新解析。例外是链接引用定义（`[label]: url`、
/// 脚注 `[^label]:`），它作用于整篇文档：出现过之后每次都整篇重新解析。
pub struct Markdown {
  priv mut source : String
  /// 已经定型的块
  priv settled : Array[@moonmd.Block]
  /// 没定型的末尾在 `source` 里的起点（UTF-16 偏移）
  priv mut tail_start : Int32
  /// 末尾解析出的块
  priv mut tail : Array[@moonmd.Block]
  /// 出现过链接引用定义：每次都整篇重新解析
  priv mut whole : Bool
  /// 代码块的高亮结果，按元素编号缓存（见 `render.mbt`）
  priv codes : Map[String, CodeEntry]
  /// 按项切分的结果（见 `Markdown::item_count`），追加后重算
  priv mut pieces : Array[Piece]?
}

///|
pub fn Markdown::new(source : String) -> Markdown {
  let markdown = {
    source: "",
    settled: [],
    tail_start: 0,
    tail: [],
    whole: false,
    codes: Map([]),
    pieces: None,
  }
  markdown.append(source)
  markdown
}

///|
pub fn Markdown::source(self : Markdown) -> String {
  self.source
}

///|
/// 在末尾追加 `text`（可以在一行的中间断开）。
pub fn Markdown::append(self : Markdown, text : String) -> Unit {
  guard !text.is_empty() else { return }
  self.pieces = None
  self.source = self.source + text
  if !self.whole &&
    has_definition(self.source.clamped_view(start=self.tail_start)) {
    self.whole = true
    self.settled.clear()
    self.tail_start = 0
  }
  // 新来的文字没有换行时，完整的行没有变，定型的块也不会变
  if !self.whole && (text.contains_char('\n') || text.contains_char('\r')) {
    self.settle()
  }
  self.tail = @moonmd.parse(
    self.source.clamped_view(start=self.tail_start),
    flavor=chat_flavor,
  ).blocks()
}

///|
/// 只解析末尾完整的行：最后一块前面的块已经被后面的行关上，移进 `settled`。
/// 没写完的一行不算，它写完后可能换一种解释：`#` 是空标题，`#5` 却是上一段
/// 的续行。
fn Markdown::settle(self : Markdown) -> Unit {
  let tail = self.source.clamped_view(start=self.tail_start)
  let complete = complete_lines(tail)
  guard complete > 0 else { return }
  let document = @moonmd.parse(
    tail.clamped_view(end=complete),
    flavor=chat_flavor,
  )
  let blocks = document.blocks()
  let lines = document.lines()
  guard blocks.length() >= 2 && lines.length() == blocks.length() else {
    return
  }
  let last = blocks.length() - 1
  for i in 0..<last {
    self.settled.push(blocks[i])
  }
  self.tail_start += line_start(tail, lines[last].first)
}

///|
/// `text` 里完整的行一共多长：到最后一个换行符为止，没有换行符时为 0。
fn complete_lines(text : StringView) -> Int32 {
  for i = text.length() - 1; i >= 0; i = i - 1 {
    match text.code_unit_at(i) {
      0x0A | 0x0D => return i + 1
      _ => ()
    }
  }
  0
}

///|
/// 全部的块：定型的在前，末尾的在后。
pub fn Markdown::blocks(self : Markdown) -> Array[@moonmd.Block] {
  [..self.settled, ..self.tail]
}

///|
/// 有没有一行像链接引用定义：去掉行首的空格和 `>` 后以 `[` 开头，并且含有
/// `]:`。宁可多算：多算只是退回整篇解析。
fn has_definition(text : StringView) -> Bool {
  let mut line_head = true
  let mut bracket = false
  let mut previous = ' '
  for c in text {
    if c == '\n' || c == '\r' {
      line_head = true
      bracket = false
    } else if line_head && (c == ' ' || c == '>' || c == '\t') {
      ()
    } else {
      if line_head {
        bracket = c == '['
        line_head = false
      }
      if bracket && previous == ']' && c == ':' {
        return true
      }
    }
    previous = c
  }
  false
}

///|
/// 第 `line` 行（从 1 数起）在 `text` 里的起点；换行符认 `\n`、`\r\n` 和 `\r`，
/// 与 moonmd 一致。
fn line_start(text : StringView, line : Int32) -> Int32 {
  let mut current = 1
  let mut i = 0
  let n = text.length()
  while i < n && current < line {
    match text.code_unit_at(i) {
      0x0A => current += 1
      0x0D => {
        if i + 1 < n && text.code_unit_at(i + 1) == 0x0A {
          i += 1
        }
        current += 1
      }
      _ => ()
    }
    i += 1
  }
  i
}
