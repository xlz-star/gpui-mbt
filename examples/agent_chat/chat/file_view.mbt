// 右面板的“文件”页：只读查看一个文件。文本用等高的虚拟列表显示，带行号、等宽
// 字体，制表符展开、长行截短；二进制文件和超过 2 MB 的文件只给提示；图片用 `img`
// 显示。顶部是路径，可以复制路径、用默认程序打开。

///|
/// 文件超过这么大（字节）就不显示内容。
let max_view_bytes : Int64 = 2097152L

///|
/// 一行最多显示这么多个字符，再长的截断并加省略号。
let max_line_chars : Int32 = 1000

///|
/// 制表符对齐到的列宽。
let tab_width : Int32 = 4

///|
let file_line_height : Float = 20.0

///|
priv enum FileContent {
  /// 文本：已经展开制表符、截短过的各行
  Lines(Array[String])
  /// 图片：文件的绝对路径
  Picture(String)
  /// 不显示内容，只给原因（二进制、太大、读不了）
  Message(String)
}

///|
priv struct FileView {
  /// 绝对路径
  path : String
  /// 显示用的路径：在工作目录里的是相对路径
  rel : String
  content : FileContent
  scroll : @ui.ScrollHandle
}

///|
/// 扩展名是图片（`img` 能解码的 PNG、JPEG）。`name` 要先转成小写。
fn is_image_name(name : String) -> Bool {
  name.has_suffix(".png") || name.has_suffix(".jpg") || name.has_suffix(".jpeg")
}

///|
/// 一行文字显示出来的样子：制表符按 `tab_width` 对齐到列，超过 `max_line_chars`
/// 个字符的截断并加省略号，去掉行尾的 `\r`。
fn display_line(text : String) -> String {
  let out = StringBuilder()
  let mut column = 0
  for c in text {
    if c == '\r' {
      continue
    }
    if column >= max_line_chars {
      out.write_char('…')
      break
    }
    if c == '\t' {
      let pad = tab_width - column % tab_width
      for _ in 0..<pad {
        out.write_char(' ')
      }
      column += pad
    } else {
      out.write_char(c)
      column += 1
    }
  }
  out.to_string()
}

///|
/// 文本拆成显示的行：文件以换行结尾时不多出一个空行。
fn text_lines(text : String) -> Array[String] {
  let lines = []
  for line in text.split("\n") {
    lines.push(display_line(line.to_owned()))
  }
  if lines.length() > 1 && lines[lines.length() - 1].is_empty() {
    lines.pop() |> ignore
  }
  lines
}

///|
/// 一位小数的数。
fn one_decimal(value : Double) -> String {
  let tenths = (value * 10.0).round().to_int()
  "\{tenths / 10}.\{tenths % 10}"
}

///|
/// 字节数的显示。
fn size_text(bytes : Int64) -> String {
  if bytes < 1024L {
    "\{bytes} 字节"
  } else if bytes < 1048576L {
    "\{one_decimal(bytes.to_double() / 1024.0)} KB"
  } else {
    "\{one_decimal(bytes.to_double() / 1048576.0)} MB"
  }
}

///|
/// 读出文件内容：图片按扩展名认，其余的先看大小，再看前 8000 字节里有没有 NUL
/// （有就当二进制）。
fn load_file_content(path : String, name : String) -> FileContent {
  if is_image_name(name.to_lower()) {
    return Picture(path)
  }
  let size = @fs.file_size(path) catch {
    _ => return Message("文件不存在或者读不了")
  }
  if size > max_view_bytes {
    return Message(
      "文件有 \{size_text(size)}，超过 2 MB，不显示内容",
    )
  }
  let bytes = @fs.read_file_to_bytes(path) catch {
    _ => return Message("文件读不了")
  }
  for i = 0; i < bytes.length() && i < 8000; i = i + 1 {
    if bytes[i] == b'\x00' {
      return Message(
        "二进制文件（\{size_text(size)}），不显示内容",
      )
    }
  }
  Lines(text_lines(@utf8.decode_lossy(bytes)))
}

///|
/// 在右面板的“文件”页查看 `path`（绝对路径，或者相对当前线程工作目录的路径）。
/// 对话里点文件名、侧栏文件树里点文件都调用它。
fn Workspace::open_file(
  self : Workspace,
  path : String,
  cx : @ui.Context[Workspace],
) -> Unit {
  let cwd = self.threads[self.active].chat.read(cx.app()).cwd
  let full = if path.has_prefix("/") { path } else { "\{cwd}/\{path}" }
  let prefix = cwd.trim_end(chars="/").to_owned() + "/"
  let rel = if full.has_prefix(prefix) {
    full.clamped_view(start=prefix.length()).to_owned()
  } else {
    full
  }
  self.file_view = Some({
    path: full,
    rel,
    content: load_file_content(full, basename(full)),
    scroll: @ui.ScrollHandle::new(),
  })
  self.panel_open = true
  self.panel_tab = Files
  self.sync_diff(cx)
  cx.notify()
}

///|
/// 文件里一行的文字。语法高亮、Markdown 渲染从这里接入：`path` 是文件的路径，
/// `line` 是已经展开制表符、截短过的一行。
fn file_line(path : String, line : String) -> @ui.Div {
  ignore(path)
  @ui.div().flex_1().min_w(0.0).truncate().child(line)
}

///|
/// “文件”页：路径和按钮，下面是内容。
fn file_page_view(view : FileView, cx : @ui.Context[Workspace]) -> @ui.Div {
  let path = view.path
  let header = @ui.div()
    .flex_none()
    .flex_row()
    .items_center()
    .gap(4.0)
    .h(36.0)
    .pl(12.0)
    .pr(8.0)
    .border_b(1.0)
    .border_color(border)
    .child(
      @icons.icon(file_icon(basename(path))).size(14.0).text_color(text_subtle),
    )
    .child(
      @ui.div()
      .flex_1()
      .min_w(0.0)
      .truncate()
      .text_size(12.0)
      .text_color(text_muted)
      .child(view.rel),
    )
    .child(
      icon_button("file-copy-path", Copy)
      .size(24.0)
      .on_click(cx.listener((this, _, _, cx) => this.copy_file_path(path, cx))),
    )
    .child(
      icon_button("file-open", ExternalLink)
      .size(24.0)
      .on_click(
        cx.listener((_, _, _, _) => {
          (@process.spawn("/usr/bin/open", [path]) catch { _ => return })
          |> ignore
        }),
      ),
    )
  let body = match view.content {
    Message(message) =>
      @ui.div()
      .flex_1()
      .min_h(0.0)
      .flex_col()
      .items_center()
      .justify_center()
      .gap(8.0)
      .text_size(13.0)
      .text_color(text_subtle)
      .child(@icons.icon(File).size(24.0))
      .child(message)
    Picture(path) =>
      @ui.div()
      .flex_1()
      .min_h(0.0)
      .p(16.0)
      .child(
        @ui.img(@ui.ImageSource::File(path))
        .w_full()
        .object_fit(ScaleDown)
        .fallback(
          @ui.div()
          .text_size(13.0)
          .text_color(text_subtle)
          .child("图片解码失败"),
        ),
      )
    Lines(lines) => {
      let digits = lines.length().to_string().length()
      let gutter = Float::from_int(digits) * 7.3 + 16.0
      let rel = view.rel
      let list = @ui.div()
        .flex_1()
        .min_h(0.0)
        .flex_col()
        .font_family("monospace")
        .text_size(12.0)
      @ui.div()
      .flex_1()
      .min_h(0.0)
      .flex_col()
      .child(
        list
        |> @ui.uniform_list(view.scroll, lines.length(), file_line_height, (
          start,
          end,
        ) => {
          Array::makei(end - start, k => {
            let n = start + k
            @ui.div()
            .flex_row()
            .items_center()
            .h_full()
            .child(
              @ui.div()
              .flex_none()
              .w(gutter)
              .pr(10.0)
              .flex_row()
              .justify_end()
              .text_color(text_subtle)
              .child((n + 1).to_string()),
            )
            .child(file_line(rel, lines[n]))
          })
        }),
      )
    }
  }
  @ui.div().flex_1().min_h(0.0).flex_col().child(header).child(body)
}

///|
fn Workspace::copy_file_path(
  self : Workspace,
  path : String,
  cx : @ui.Context[Workspace],
) -> Unit {
  cx.app().write_clipboard(path)
  self.show_toast("已复制路径", cx)
}
