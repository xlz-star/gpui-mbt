// 把 Markdown 画成元素树：每个块一个元素，段落和标题是富文本。流式追加时
// 前面的块文字不变，排版直接命中文本系统的缓存，只有最后一块重新排版。

///|
/// Markdown 的外观。尺寸单位是逻辑像素。
#derive(Eq, Debug)
pub(all) struct MarkdownStyle {
  text : @scene.Rgba
  /// 引用、列表符号、代码块标题
  muted : @scene.Rgba
  /// 链接、勾选框
  link : @scene.Rgba
  /// 行内代码的文字和底色
  code : @scene.Rgba
  code_background : @scene.Rgba
  /// 代码块、表头的底色
  block_background : @scene.Rgba
  border : @scene.Rgba
  font_size : Float
  line_height : Float
  code_font_size : Float
  code_line_height : Float
  /// 块之间的距离；紧凑列表（项之间没有空行）的项之间用 4
  block_gap : Float
}

///|
/// 浅色外观。
pub fn MarkdownStyle::default() -> MarkdownStyle {
  {
    text: @scene.rgb(0x1F2328U),
    muted: @scene.rgb(0x59636EU),
    link: @scene.rgb(0x0969DAU),
    code: @scene.rgb(0x1F2328U),
    code_background: @scene.rgb(0xEFF1F3U),
    block_background: @scene.rgb(0xF6F8FAU),
    border: @scene.rgb(0xD1D9E0U),
    font_size: 14.0,
    line_height: 22.0,
    code_font_size: 13.0,
    code_line_height: 20.0,
    block_gap: 12.0,
  }
}

///|
priv struct Context {
  style : MarkdownStyle
  on_link : ((String, @ui.Window, @ui.App) -> Unit)?
}

///|
/// 画成元素树。点链接时调用 `on_link(目标地址)`；不给时链接不响应点击。代码
/// 块右上角的按钮把代码复制到剪贴板。
///
/// 里面的元素编号（复制按钮、可点击的段落）只在本文档内唯一，同一个窗口里
/// 有多篇文档时，外面要套一个带 `id` 的元素。
pub fn Markdown::render(
  self : Markdown,
  style : MarkdownStyle,
  on_link? : (String, @ui.Window, @ui.App) -> Unit,
) -> @ui.Div {
  let cx = { style, on_link, }
  let column = @ui.div()
    .flex_col()
    .gap(style.block_gap)
    .text_color(style.text)
    .text_size(style.font_size)
    .line_height(style.line_height)
  let mut i = 0
  for block in self.settled {
    column.child(render_block(cx, block, "b\{i}")) |> ignore
    i += 1
  }
  for block in self.tail {
    column.child(render_block(cx, block, "b\{i}")) |> ignore
    i += 1
  }
  column
}

///|
fn render_blocks(
  cx : Context,
  blocks : Array[@moonmd.Block],
  path : String,
  tight~ : Bool = false,
) -> @ui.Div {
  let column = @ui.div()
    .flex_col()
    .gap(if tight { 4.0 } else { cx.style.block_gap })
  for i, block in blocks {
    column.child(render_block(cx, block, "\{path}.\{i}")) |> ignore
  }
  column
}

///|
fn render_block(
  cx : Context,
  block : @moonmd.Block,
  id : String,
) -> @ui.AnyElement {
  let style = cx.style
  match block {
    Paragraph(content) => inline_text(cx, content, id).into_any()
    Heading(heading) => {
      let size : Float = match heading.level {
        1 => 22.0
        2 => 19.0
        3 => 17.0
        _ => 15.0
      }
      @ui.div()
      .pt(4.0)
      .text_size(size)
      .line_height((size * 1.4).round())
      .font_weight(600)
      .child(inline_text(cx, heading.content, id))
      .into_any()
    }
    Code(code) => code_block(cx, code, id).into_any()
    Quote(children) =>
      @ui.div()
      .pl(12.0)
      .border_l(3.0)
      .border_color(style.border)
      .text_color(style.muted)
      .child(render_blocks(cx, children, id))
      .into_any()
    List(list) => list_view(cx, list, id).into_any()
    Table(table) => table_view(cx, table, id).into_any()
    Html(html) =>
      @ui.div()
      .text_color(style.muted)
      .child(html.trim_end(chars="\n").to_owned())
      .into_any()
    Break => @ui.div().h(1.0).my(4.0).bg(style.border).into_any()
    Footnote(footnote) =>
      @ui.div()
      .flex_row()
      .gap(6.0)
      .text_color(style.muted)
      .child(@ui.div().flex_none().child("\{footnote.number}."))
      .child(
        @ui.div()
        .flex_1()
        .min_w(0.0)
        .child(render_blocks(cx, footnote.blocks, id)),
      )
      .into_any()
  }
}

// ---- 行内 ----

///|
/// 行内元素叠加起来的样式。
#derive(Eq)
priv struct Marks {
  strong : Bool
  emphasis : Bool
  strike : Bool
  link : Bool
  code : Bool
}

///|
let plain : Marks = {
  strong: false,
  emphasis: false,
  strike: false,
  link: false,
  code: false,
}

///|
/// 把行内元素拼成一段文字，记下各区间的样式和链接。
priv struct Inlines {
  buffer : StringBuilder
  mut length : Int32
  highlights : Array[(Int32, Int32, Marks)]
  links : Array[(Int32, Int32)]
  destinations : Array[String]
}

///|
fn Inlines::push(self : Inlines, text : String, marks : Marks) -> Unit {
  guard !text.is_empty() else { return }
  let start = self.length
  self.buffer.write_string(text)
  self.length += text.length()
  guard marks != plain else { return }
  // 和前一个区间相连、样式相同时合并：拆开塑形会丢掉两段之间的字距调整
  match self.highlights.last() {
    Some((s, e, m)) if e == start && m == marks =>
      self.highlights[self.highlights.length() - 1] = (s, self.length, m)
    _ => self.highlights.push((start, self.length, marks))
  }
}

///|
fn Inlines::walk(
  self : Inlines,
  inlines : Array[@moonmd.Inline],
  marks : Marks,
) -> Unit {
  for inline in inlines {
    match inline {
      Text(text) => self.push(text, marks)
      Code(code) => self.push(code, { ..marks, code: true, })
      Emphasis(children) => self.walk(children, { ..marks, emphasis: true, })
      Strong(children) => self.walk(children, { ..marks, strong: true, })
      Strike(children) => self.walk(children, { ..marks, strike: true, })
      Link(link) => self.link(link.dest, link.content, marks, "")
      // 图片先画成链接：替代文字，点开看原图
      Image(image) => self.link(image.dest, image.content, marks, image.dest)
      Html(html) => self.push(html, marks)
      Break(Soft) => self.push(" ", marks)
      Break(Hard) => self.push("\n", marks)
      FootnoteRef(reference) =>
        self.push("[\{reference.number}]", { ..marks, link: true, })
    }
  }
}

///|
/// 链接：内容为空时显示 `fallback`。
fn Inlines::link(
  self : Inlines,
  destination : String,
  content : Array[@moonmd.Inline],
  marks : Marks,
  fallback : String,
) -> Unit {
  let start = self.length
  self.walk(content, { ..marks, link: true, })
  if self.length == start {
    self.push(fallback, { ..marks, link: true, })
  }
  if self.length > start {
    self.links.push((start, self.length))
    self.destinations.push(destination)
  }
}

///|
fn highlight_style(marks : Marks, style : MarkdownStyle) -> @ui.HighlightStyle {
  @ui.HighlightStyle::new(
    color?=if marks.link {
      Some(style.link)
    } else if marks.code {
      Some(style.code)
    } else {
      None
    },
    background?=if marks.code { Some(style.code_background) } else { None },
    weight?=if marks.strong { Some(600) } else { None },
    italic?=if marks.emphasis { Some(true) } else { None },
    family?=if marks.code { Some(@text.monospace) } else { None },
    strikethrough?=if marks.strike { Some(true) } else { None },
  )
}

///|
/// 一串行内元素画成一段富文本，`id` 是可点击时的元素编号。
fn inline_text(
  cx : Context,
  inlines : Array[@moonmd.Inline],
  id : String,
) -> @ui.StyledText {
  let built = {
    buffer: StringBuilder(),
    length: 0,
    highlights: [],
    links: [],
    destinations: [],
  }
  built.walk(inlines, plain)
  let text = @ui.styled_text(built.buffer.to_string())
  for highlight in built.highlights {
    let (start, end, marks) = highlight
    text.highlight(start, end, highlight_style(marks, cx.style)) |> ignore
  }
  if cx.on_link is Some(on_link) && !built.links.is_empty() {
    let destinations = built.destinations
    text.on_click(id, built.links, (i, window, app) => {
      on_link(destinations[i], window, app)
    })
    |> ignore
  }
  text
}

// ---- 代码块、列表、表格 ----

///|
/// 代码块：标题栏写语言名，右边是复制按钮；代码用等宽字体，太长的行折行。
fn code_block(cx : Context, code : @moonmd.Code, id : String) -> @ui.Div {
  let style = cx.style
  let source = code.text
    .trim_end(chars="\n")
    .to_owned()
    .replace_all(old="\t", new="    ")
  let language = match code.info.split(" ").next() {
    Some(word) => word.to_owned()
    None => ""
  }
  @ui.div()
  .flex_col()
  .rounded(8.0)
  .border(1.0)
  .border_color(style.border)
  .bg(style.block_background)
  .overflow_hidden()
  .child(
    @ui.div()
    .flex_row()
    .items_center()
    .h(32.0)
    .pl(12.0)
    .pr(4.0)
    .border_b(1.0)
    .border_color(style.border)
    .text_size(12.0)
    .line_height(16.0)
    .text_color(style.muted)
    .child(@ui.div().flex_1().child(language))
    .child(
      @ui.div()
      .id("\{id}-copy")
      .flex_row()
      .items_center()
      .justify_center()
      .size(24.0)
      .rounded(6.0)
      .cursor_pointer()
      .hover(s => s.bg(style.border))
      .on_click((_, _, app) => app.write_clipboard(source))
      .child(@icons.icon(Copy).size(14.0)),
    ),
  )
  .child(
    @ui.div()
    .px(12.0)
    .py(10.0)
    .font_family(@text.monospace)
    .text_size(style.code_font_size)
    .line_height(style.code_line_height)
    .child(source),
  )
}

///|
fn list_view(cx : Context, list : @moonmd.ListBlock, id : String) -> @ui.Div {
  let style = cx.style
  let column = @ui.div()
    .flex_col()
    .gap(if list.tight { 4.0 } else { style.block_gap })
  for i, item in list.items {
    let marker = match item.task {
      Plain =>
        @ui.div()
        .flex_none()
        .flex_row()
        .justify_end()
        .min_w(16.0)
        .text_color(style.muted)
        .child(
          match list.kind {
            Bullet(_) => "•"
            Ordered(start, delimiter) => "\{start + i}\{delimiter}"
          },
        )
      task => checkbox(style, task is Checked)
    }
    column.child(
      @ui.div()
      .flex_row()
      .items_start()
      .gap(8.0)
      .child(marker)
      .child(
        @ui.div()
        .flex_1()
        .min_w(0.0)
        .child(render_blocks(cx, item.blocks, "\{id}.\{i}", tight=list.tight)),
      ),
    )
    |> ignore
  }
  column
}

///|
/// 任务列表的勾选框，和第一行文字竖直居中。
fn checkbox(style : MarkdownStyle, checked : Bool) -> @ui.Div {
  let checkbox = @ui.div()
    .flex_row()
    .items_center()
    .justify_center()
    .size(14.0)
    .rounded(3.0)
    .border(1.0)
  let checkbox = if checked {
    checkbox
    .bg(style.link)
    .border_color(style.link)
    .text_color(@scene.rgb(0xFFFFFFU))
    .child(@icons.icon(Check).size(11.0))
  } else {
    checkbox.border_color(style.muted)
  }
  @ui.div()
  .flex_none()
  .flex_row()
  .items_center()
  .h(style.line_height)
  .child(checkbox)
}

///|
/// 表格：各列等宽，表头加粗、带底色，单元格按列的对齐方式摆放。
fn table_view(cx : Context, table : @moonmd.Table, id : String) -> @ui.Div {
  let style = cx.style
  let columns = table.align.length()
  let row = (cells : Array[Array[@moonmd.Inline]], r : Int32) => {
    let row = @ui.div().flex_row()
    for c, cell in cells {
      let div = @ui.div().flex_1().min_w(0.0).flex_row().px(10.0).py(6.0)
      match table.align[c] {
        Right => div.justify_end() |> ignore
        Center => div.justify_center() |> ignore
        _ => ()
      }
      if c + 1 < columns {
        div.border_r(1.0).border_color(style.border) |> ignore
      }
      row.child(div.child(inline_text(cx, cell, "\{id}.\{r}.\{c}"))) |> ignore
    }
    row
  }
  let column = @ui.div()
    .flex_col()
    .rounded(8.0)
    .border(1.0)
    .border_color(style.border)
    .overflow_hidden()
    .child(row(table.head, 0).bg(style.block_background).font_weight(600))
  for r, cells in table.body {
    column.child(row(cells, r + 1).border_t(1.0).border_color(style.border))
    |> ignore
  }
  column
}
