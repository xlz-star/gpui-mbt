// 回答里的文件名：行内代码是工作目录里的文件时显示成链接，点了在右面板的“文件”
// 页打开，带行号（`a.mbt:12`、`a.mbt:12:3`、`a.mbt#L12`）时跳到那一行。

///|
/// 行内代码 `text` 指的文件：(绝对路径, 行号)。可以是相对工作目录的路径或绝对
/// 路径；文件要存在。查过的路径记在 `file_refs` 里，每轮结束时清掉。
fn Chat::file_ref(self : Chat, text : String) -> (String, Int32?)? {
  guard looks_like_path(text) else { return None }
  let (path, line) = split_line_suffix(text)
  let path = if path.has_prefix("./") {
    path.clamped_view(start=2).to_owned()
  } else {
    path
  }
  guard !path.is_empty() else { return None }
  let full = if path.has_prefix("/") {
    path
  } else {
    "\{self.cwd.trim_end(chars="/")}/\{path}"
  }
  let exists = match self.file_refs.get(full) {
    Some(exists) => exists
    None => {
      let exists = @fs.is_file(full) catch { _ => false }
      self.file_refs.set(full, exists)
      exists
    }
  }
  if exists {
    Some((full, line))
  } else {
    None
  }
}

///|
/// 点了回答里的文件名：让工作区在右面板打开它。
fn Chat::open_file_ref(
  self : Chat,
  text : String,
  cx : @ui.Context[Chat],
) -> Unit {
  if self.file_ref(text) is Some((path, line)) {
    cx.emit(self.events, OpenFile(path, line))
  }
}

///|
/// 像个路径：不长、没有空白和括号引号之类的符号，含 `/` 或 `.`。只是先筛一遍，
/// 是不是文件还要看文件系统。
fn looks_like_path(text : String) -> Bool {
  guard text.length() > 0 && text.length() <= 300 else { return false }
  let mut separator = false
  for c in text {
    match c {
      '/' | '.' => separator = true
      'a'..<='z'
      | 'A'..<='Z'
      | '0'..<='9'
      | '_'
      | '-'
      | '+'
      | '@'
      | '~'
      | ':'
      | '#' => ()
      c if c.to_int() > 127 => ()
      _ => return false
    }
  }
  separator
}

///|
/// 去掉末尾的 `:行号`、`:行号:列号` 或 `#L行号`，返回路径和行号（从 1 数）。
fn split_line_suffix(text : String) -> (String, Int32?) {
  if text.find("#L") is Some(i) &&
    line_number(text.clamped_view(start=i + 2)) is Some(n) {
    return (text.clamped_view(end=i).to_owned(), Some(n))
  }
  guard text.find(":") is Some(i) else { return (text, None) }
  let rest = text.clamped_view(start=i + 1)
  let digits = match rest.find(":") {
    Some(j) => rest.clamped_view(end=j)
    None => rest
  }
  match line_number(digits) {
    Some(n) => (text.clamped_view(end=i).to_owned(), Some(n))
    None => (text, None)
  }
}

///|
/// 全是数字的正整数。
fn line_number(digits : StringView) -> Int32? {
  guard digits.length() > 0 && digits.length() <= 9 else { return None }
  let mut n = 0
  for c in digits {
    guard c >= '0' && c <= '9' else { return None }
    n = n * 10 + (c.to_int() - '0'.to_int())
  }
  if n > 0 {
    Some(n)
  } else {
    None
  }
}
