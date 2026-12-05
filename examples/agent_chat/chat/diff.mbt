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
/// 改动面板里的一行：文件标题、文件里的一行，或者没有内容可显示的说明。
priv enum DiffRow {
  /// 第几个文件的标题
  FileHeader(Int32)
  /// 第几个文件的第几行
  Line(Int32, Int32)
  /// 二进制文件，或者只改了名字、权限
  NoContent(Int32)
}

///|
/// 按折叠状态把文件展开成行：折叠的文件只有标题。
fn diff_rows(
  files : ArrayView[DiffFile],
  collapsed : Map[String, Bool],
) -> Array[DiffRow] {
  let rows = []
  for i, file in files {
    rows.push(FileHeader(i))
    guard !collapsed.contains(file.path) else { continue }
    if file.lines.is_empty() {
      rows.push(NoContent(i))
    }
    for j in 0..<file.lines.length() {
      rows.push(Line(i, j))
    }
  }
  rows
}
