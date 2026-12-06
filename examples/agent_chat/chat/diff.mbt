// `git diff` 的统一 diff 输出按文件拆开、标好行号，给右侧的改动面板和改动
// 汇总卡用。只认 git 的格式：每个文件以 `diff --git` 开头。

///|
priv enum FileStatus {
  Modified
  Added
  Deleted
  Renamed
}

///|
#derive(Eq)
priv enum LineKind {
  /// `@@ -12,7 +12,9 @@ 所在函数`
  Hunk
  Context
  Added
  Removed
  /// `\ No newline at end of file`
  NoNewline
}

///|
priv struct DiffLine {
  kind : LineKind
  /// 在旧文件、新文件里的行号，从 1 开始；这一侧没有这行时是 0
  old_no : Int32
  new_no : Int32
  /// 去掉开头的 `+`、`-`、空格，制表符展开成空格
  text : String
}

///|
/// 一个文件的改动。路径相对仓库根目录。
priv struct DiffFile {
  /// 新路径；删除的文件是原来的路径
  mut path : String
  /// 改名前的路径，没改名时和 `path` 相同
  mut old_path : String
  mut status : FileStatus
  mut binary : Bool
  mut added : Int32
  mut removed : Int32
  lines : Array[DiffLine]
  /// 语法高亮，第一次显示时才建，见 `diff_syntax.mbt`
  mut syntax : DiffSyntax?
  /// 改动前后的全文，语法高亮用
  mut sources : FileSources
}

///|
/// 一组文件改动的合计：（文件数，增加的行数，删掉的行数）。
fn diff_totals(files : ArrayView[DiffFile]) -> (Int32, Int32, Int32) {
  let mut added = 0
  let mut removed = 0
  for file in files {
    added += file.added
    removed += file.removed
  }
  (files.length(), added, removed)
}

///|
/// 制表符展开成空格，按 4 列对齐。
fn expand_tabs(text : StringView) -> String {
  guard text.contains_char('\t') else { return text.to_owned() }
  let out = StringBuilder()
  let mut column = 0
  for c in text {
    if c == '\t' {
      let spaces = 4 - column % 4
      for _ in 0..<spaces {
        out.write_char(' ')
      }
      column += spaces
    } else {
      out.write_char(c)
      column += 1
    }
  }
  out.to_string()
}

///|
/// git 用 C 语言的写法给特殊路径加引号（`"a/x\ty"`、`"\346\226\207"`）：去掉
/// 引号、还原转义；八进制转义是 UTF-8 字节。不带引号时原样返回。
fn unquote_path(text : StringView) -> String {
  guard text.length() >= 2 && text.has_prefix("\"") && text.has_suffix("\"") else {
    return text.to_owned()
  }
  let inner = text.clamped_view(start=1, end=text.length() - 1)
  let bytes = Buffer()
  let chars = inner.to_array()
  let mut i = 0
  while i < chars.length() {
    let c = chars[i]
    if c != '\\' || i + 1 == chars.length() {
      bytes.write_bytesview(@utf8.encode(c.to_string()))
      i += 1
      continue
    }
    let next = chars[i + 1]
    i += 2
    let byte = match next {
      'a' => 7
      'b' => 8
      't' => 9
      'n' => 10
      'v' => 11
      'f' => 12
      'r' => 13
      '0'..<='7' => {
        let mut value = next.to_int() - '0'.to_int()
        let mut digits = 1
        while digits < 3 && i < chars.length() && chars[i] is ('0'..<='7') {
          value = value * 8 + chars[i].to_int() - '0'.to_int()
          i += 1
          digits += 1
        }
        value
      }
      other => other.to_int()
    }
    bytes.write_byte((byte & 0xFF).to_byte())
  }
  @utf8.decode_lossy(bytes.to_bytes())
}

///|
/// `--- a/路径`、`+++ b/路径` 里的路径；`/dev/null` 返回 `None`。路径带空格时
/// git 在末尾加一个制表符。
fn header_path(text : StringView) -> String? {
  let text = if text.has_suffix("\t") {
    text.clamped_view(end=text.length() - 1)
  } else {
    text
  }
  guard text != "/dev/null" else { return None }
  let path = unquote_path(text)
  if path.has_prefix("a/") || path.has_prefix("b/") {
    Some(path.clamped_view(start=2).to_owned())
  } else {
    Some(path)
  }
}

///|
/// `diff --git a/X b/Y` 里的路径，没有 `---` / `+++` 行时（二进制文件、只改
/// 权限、只改名）用。两边路径相同时能从长度推出；带引号时按引号切开。
fn git_line_path(rest : StringView) -> String {
  if rest.has_prefix("\"") {
    let chars = rest.to_array()
    let mut i = 1
    while i < chars.length() && chars[i] != '"' {
      if chars[i] == '\\' {
        i += 1
      }
      i += 1
    }
    let first = rest.clamped_view(end=i + 1)
    return header_path(first).unwrap_or("")
  }
  let length = rest.length()
  let half = (length - 5) / 2
  if length >= 5 &&
    (length - 5) % 2 == 0 &&
    rest.has_prefix("a/") &&
    rest.clamped_view(start=2, end=2 + half) ==
    rest.clamped_view(start=length - half) {
    return rest.clamped_view(start=2, end=2 + half).to_owned()
  }
  match rest.find(" b/") {
    Some(i) => header_path(rest.clamped_view(end=i)).unwrap_or("")
    None => rest.to_owned()
  }
}

///|
/// `@@ -12,7 +12,9 @@` 里两边的起始行号。
fn hunk_start(line : StringView) -> (Int32, Int32) {
  let number = (from : Int32) => {
    let mut value = 0
    let mut i = from
    while i < line.length() &&
          line.code_unit_at(i) >= '0' &&
          line.code_unit_at(i) <= '9' {
      value = value * 10 + (line.code_unit_at(i).to_int() - '0'.to_int())
      i += 1
    }
    value
  }
  let old = match line.find("-") {
    Some(i) => number(i + 1)
    None => 0
  }
  let new = match line.find(" +") {
    Some(i) => number(i + 2)
    None => 0
  }
  (old, new)
}

///|
/// 解析 `git diff` 的输出（每项一行，不带换行符）。
fn parse_diff(lines : ArrayView[String]) -> Array[DiffFile] {
  let files : Array[DiffFile] = []
  let mut in_hunk = false
  let mut old_no = 0
  let mut new_no = 0
  for line in lines {
    if line.has_prefix("diff --git ") {
      let path = git_line_path(line.clamped_view(start=11))
      files.push({
        path,
        old_path: path,
        status: Modified,
        binary: false,
        added: 0,
        removed: 0,
        lines: [],
        syntax: None,
        sources: Unavailable,
      })
      in_hunk = false
      continue
    }
    guard files.last() is Some(file) else { continue }
    if line.has_prefix("@@ ") {
      let (old, new) = hunk_start(line)
      old_no = old
      new_no = new
      in_hunk = true
      file.lines.push({ kind: Hunk, old_no: 0, new_no: 0, text: line, })
      continue
    }
    if in_hunk {
      let text = expand_tabs(
        if line.is_empty() {
          line
        } else {
          line.clamped_view(start=1)
        },
      )
      match line.get_char(0) {
        Some('+') => {
          file.lines.push({ kind: Added, old_no: 0, new_no, text, })
          file.added += 1
          new_no += 1
        }
        Some('-') => {
          file.lines.push({ kind: Removed, old_no, new_no: 0, text, })
          file.removed += 1
          old_no += 1
        }
        Some('\\') =>
          file.lines.push({ kind: NoNewline, old_no: 0, new_no: 0, text, })
        // 空行当作去掉了行尾空格的上下文行
        Some(' ') | None => {
          file.lines.push({ kind: Context, old_no, new_no, text, })
          old_no += 1
          new_no += 1
        }
        Some(_) => ()
      }
      continue
    }
    if line.has_prefix("new file mode") {
      file.status = Added
    } else if line.has_prefix("deleted file mode") {
      file.status = Deleted
    } else if line.has_prefix("rename from ") {
      file.old_path = unquote_path(line.clamped_view(start=12))
      file.status = Renamed
    } else if line.has_prefix("rename to ") {
      file.path = unquote_path(line.clamped_view(start=10))
      file.status = Renamed
    } else if line.has_prefix("Binary files ") || line == "GIT binary patch" {
      file.binary = true
    } else if line.has_prefix("--- ") {
      if header_path(line.clamped_view(start=4)) is Some(path) {
        file.old_path = path
        if file.status is Deleted {
          file.path = path
        }
      }
    } else if line.has_prefix("+++ ") {
      if header_path(line.clamped_view(start=4)) is Some(path) {
        file.path = path
      }
    }
  }
  files
}

///|
/// 改动面板里的一行：文件标题、文件里的一行、没有内容可显示的说明，或者挂在
/// 某一行下面的批注。
priv enum DiffRow {
  /// 第几个文件的标题
  FileHeader(Int32)
  /// 第几个文件的第几行
  Line(Int32, Int32)
  /// 二进制文件，或者只改了名字、权限
  NoContent(Int32)
  /// 第几条批注（编辑它时显示输入框）
  Note(Int32)
  /// 正在给上面那一行写新批注的输入框
  NewNote
}

///|
/// 一行的键：路径加两边的行号。同一份 diff 里一行只有一个键，批注靠它找到
/// 自己挂在哪一行下面。
fn line_key(path : String, line : DiffLine) -> String {
  "\{path}:\{line.old_no}:\{line.new_no}"
}

///|
/// 按折叠状态把文件展开成行：折叠的文件只有标题。`notes` 是各行的键对应的批注
/// 编号，批注排在所在行的下面；`draft` 是正在写新批注的那一行的键，输入框排在
/// 那一行的批注后面。
fn diff_rows(
  files : ArrayView[DiffFile],
  collapsed : Map[String, Bool],
  notes~ : Map[String, Array[Int32]] = Map([]),
  draft~ : String? = None,
) -> Array[DiffRow] {
  let rows = []
  let annotated = !notes.is_empty() || draft is Some(_)
  for i, file in files {
    rows.push(FileHeader(i))
    guard !collapsed.contains(file.path) else { continue }
    if file.lines.is_empty() {
      rows.push(NoContent(i))
    }
    for j in 0..<file.lines.length() {
      rows.push(Line(i, j))
      if annotated {
        let line = file.lines[j]
        if line.kind is (Context | Added | Removed) {
          let key = line_key(file.path, line)
          if notes.get(key) is Some(indexes) {
            for index in indexes {
              rows.push(Note(index))
            }
          }
          if draft == Some(key) {
            rows.push(NewNote)
          }
        }
      }
    }
  }
  rows
}

// ---- 词级高亮 ----

///|
/// 同一处改动里成对的删除行和新增行：先删后增，第 k 条删除行配第 k 条新增行
/// （两段之间可以隔一行“文件末尾没有换行”）。返回 `index` 这一行的另一半在
/// `lines` 里的下标；上下文行和数量对不上的多余行没有配对，返回 `None`。
fn paired_line(lines : Array[DiffLine], index : Int32) -> Int32? {
  let count = lines.length()
  match lines[index].kind {
    Removed => {
      let mut start = index
      while start > 0 && lines[start - 1].kind is Removed {
        start -= 1
      }
      let mut end = index + 1
      while end < count && lines[end].kind is Removed {
        end += 1
      }
      if end < count && lines[end].kind is NoNewline {
        end += 1
      }
      let mut added_end = end
      while added_end < count && lines[added_end].kind is Added {
        added_end += 1
      }
      let partner = end + (index - start)
      if partner < added_end {
        Some(partner)
      } else {
        None
      }
    }
    Added => {
      let mut start = index
      while start > 0 && lines[start - 1].kind is Added {
        start -= 1
      }
      let mut removed_end = start
      if removed_end > 0 && lines[removed_end - 1].kind is NoNewline {
        removed_end -= 1
      }
      let mut removed_start = removed_end
      while removed_start > 0 && lines[removed_start - 1].kind is Removed {
        removed_start -= 1
      }
      let partner = removed_start + (index - start)
      if partner < removed_end && lines[partner].kind is Removed {
        Some(partner)
      } else {
        None
      }
    }
    _ => None
  }
}

///|
priv enum TokenClass {
  Space
  /// 连续的字母数字下划线算一个词
  Word
  /// 标点、汉字、假名等：一个字符一项
  Single
}

///|
fn token_class(c : Char) -> TokenClass {
  let n = c.to_int()
  if c == ' ' || c == '\t' {
    Space
  } else if (n >= '0'.to_int() && n <= '9'.to_int()) ||
    (n >= 'a'.to_int() && n <= 'z'.to_int()) ||
    (n >= 'A'.to_int() && n <= 'Z'.to_int()) ||
    c == '_' ||
    // 带重音的拉丁字母、希腊字母、西里尔字母
    (n >= 0xC0 && n <= 0x24F) ||
    (n >= 0x370 && n <= 0x4FF) {
    Word
  } else {
    Single
  }
}

///|
/// 一行切成的片段：空白一段、字母数字一段，其余每个字符一段。返回各段在文字里
/// 的范围（UTF-16 下标，左闭右开）。
fn tokenize(text : String) -> Array[(Int32, Int32)] {
  let tokens = []
  let mut offset = 0
  let mut run_start = -1
  let mut run_class = Space
  for c in text {
    let class = token_class(c)
    let width = c.utf16_len()
    let continues = match (run_class, class) {
      (Space, Space) | (Word, Word) => run_start >= 0
      _ => false
    }
    if !continues && run_start >= 0 {
      tokens.push((run_start, offset))
      run_start = -1
    }
    match class {
      Single => tokens.push((offset, offset + width))
      Space | Word =>
        if run_start < 0 {
          run_start = offset
          run_class = class
        }
    }
    offset += width
  }
  if run_start >= 0 {
    tokens.push((run_start, offset))
  }
  tokens
}

///|
/// 太长的行不做词级比较。
let max_word_tokens : Int32 = 1500

///|
/// 一对删除行和新增行里各自变化的片段（UTF-16 下标，左闭右开，相邻的合并）。
/// 按片段比较：空白、字母数字、标点各算一段，每个汉字一段。两行不同的部分占大
/// 头（相同的非空白文字不到总量的三成）、两行相同或者只剩空白时返回 `None`，
/// 整行的底色已经说明了问题。
fn word_diff(
  old : String,
  new : String,
) -> (Array[(Int32, Int32)], Array[(Int32, Int32)])? {
  guard old != new else { return None }
  let old_tokens = tokenize(old)
  let new_tokens = tokenize(new)
  guard old_tokens.length() <= max_word_tokens &&
    new_tokens.length() <= max_word_tokens else {
    return None
  }
  let piece = (text : String, range : (Int32, Int32)) => {
    text.clamped_view(start=range.0, end=range.1).to_owned()
  }
  let old_pieces = old_tokens.map(r => piece(old, r))
  let new_pieces = new_tokens.map(r => piece(new, r))
  let old_changed = Array::make(old_tokens.length(), false)
  let new_changed = Array::make(new_tokens.length(), false)
  // 不算空白的字符数：两边加起来的、其中相同的
  let width = (text : String) => {
    let mut n = 0
    for c in text {
      if !(token_class(c) is Space) {
        n += c.utf16_len()
      }
    }
    n
  }
  let mut total = 0
  let mut same = 0
  for p in old_pieces {
    total += width(p)
  }
  for p in new_pieces {
    total += width(p)
  }
  guard total > 0 else { return None }
  for edit in @piediff.Diff(old=old_pieces[:], new=new_pieces[:]).edits {
    match edit {
      Equal(old_index~, len~, ..) =>
        for k in old_index..<(old_index + len) {
          same += width(old_pieces[k]) * 2
        }
      Delete(old_index~, len~, ..) =>
        for k in old_index..<(old_index + len) {
          old_changed[k] = true
        }
      Insert(new_index~, len~, ..) =>
        for k in new_index..<(new_index + len) {
          new_changed[k] = true
        }
    }
  }
  guard same * 10 >= total * 3 else { return None }
  let ranges = (tokens : Array[(Int32, Int32)], changed : Array[Bool]) => {
    let out : Array[(Int32, Int32)] = []
    for i, range in tokens {
      guard changed[i] else { continue }
      match out.last() {
        Some((start, end)) if end == range.0 =>
          out[out.length() - 1] = (start, range.1)
        _ => out.push(range)
      }
    }
    out
  }
  Some((ranges(old_tokens, old_changed), ranges(new_tokens, new_changed)))
}

///|
/// 第 `index` 行里要加深底色的片段：它是成对的删除或新增行时，和另一半比较
/// 得到的变化片段；没有配对或者两行差得太多时是空的。
fn line_emphasis(
  lines : Array[DiffLine],
  index : Int32,
) -> Array[(Int32, Int32)] {
  guard paired_line(lines, index) is Some(other) else { return [] }
  let line = lines[index]
  if line.kind is Removed {
    match word_diff(line.text, lines[other].text) {
      Some((old, _)) => old
      None => []
    }
  } else {
    match word_diff(lines[other].text, line.text) {
      Some((_, new)) => new
      None => []
    }
  }
}
