// 单行文字输入框：光标、选区、按字形簇移动、剪贴板和输入法预编辑。
//
// 预编辑文字直接写进内容并记成预编辑区（与 GPUI / macOS 的 marked text 一致），
// 输入法提交时用提交的文字替换它。偏移都是 UTF-16。

///|
pub let input_backspace : Action = action("input::backspace")

///|
pub let input_delete : Action = action("input::delete")

///|
pub let input_left : Action = action("input::left")

///|
pub let input_right : Action = action("input::right")

///|
pub let input_select_left : Action = action("input::select_left")

///|
pub let input_select_right : Action = action("input::select_right")

///|
pub let input_home : Action = action("input::home")

///|
pub let input_end : Action = action("input::end")

///|
pub let input_select_home : Action = action("input::select_home")

///|
pub let input_select_end : Action = action("input::select_end")

///|
pub let input_select_all : Action = action("input::select_all")

///|
pub let input_copy : Action = action("input::copy")

///|
pub let input_cut : Action = action("input::cut")

///|
pub let input_paste : Action = action("input::paste")

///|
/// 输入框的默认按键（macOS 习惯），`App::new` 自动登记；之后登记的同名绑定优先。
fn text_input_bindings() -> Array[KeyBinding] {
  let context = "TextInput"
  [
    ("backspace", input_backspace),
    ("delete", input_delete),
    ("left", input_left),
    ("right", input_right),
    ("shift-left", input_select_left),
    ("shift-right", input_select_right),
    ("home", input_home),
    ("cmd-left", input_home),
    ("end", input_end),
    ("cmd-right", input_end),
    ("shift-home", input_select_home),
    ("cmd-shift-left", input_select_home),
    ("shift-end", input_select_end),
    ("cmd-shift-right", input_select_end),
    ("cmd-a", input_select_all),
    ("cmd-c", input_copy),
    ("cmd-x", input_cut),
    ("cmd-v", input_paste),
  ].map(entry => KeyBinding::new(entry.0, entry.1, context~))
}

///|
/// 单行输入框的状态。用 `App::new_entity(cx => TextInput::new(cx))` 创建，
/// 作为子元素放进元素树；宽度占满父元素，高度为一行文字加内边距。
struct TextInput {
  mut content : String
  placeholder : String
  /// 选区，起点不大于终点；为空时就是光标位置
  mut selected : (Int32, Int32)
  /// 光标在选区起点（向左扩选）
  mut reversed : Bool
  /// 输入法预编辑区
  mut marked : (Int32, Int32)?
  focus : FocusHandle
  /// 按下鼠标后拖动选择中
  mut selecting : Bool
  // ---- 上一帧的排版结果，鼠标定位和候选框位置用 ----
  /// 内容的排版；内容为空（显示占位文字）时为 `None`
  mut layout : @text.TextLayout?
  /// 文字区域在窗口中的位置
  mut bounds : @scene.Bounds
  /// 内容比输入框宽时向左滚动的距离
  mut scroll_x : Float
}

///|
pub fn TextInput::new(
  cx : Context[TextInput],
  placeholder~ : String = "",
) -> TextInput {
  {
    content: "",
    placeholder,
    selected: (0, 0),
    reversed: false,
    marked: None,
    focus: cx.focus_handle().tab_stop(true),
    selecting: false,
    layout: None,
    bounds: @scene.Bounds::new(0.0, 0.0, 0.0, 0.0),
    scroll_x: 0.0,
  }
}

///|
pub fn TextInput::text(self : TextInput) -> String {
  self.content
}

///|
/// 替换全部内容，光标移到末尾。
pub fn TextInput::set_text(
  self : TextInput,
  text : String,
  cx : Context[TextInput],
) -> Unit {
  self.content = single_line(text)
  let end = self.content.length()
  self.selected = (end, end)
  self.reversed = false
  self.marked = None
  cx.notify()
}

///|
pub fn TextInput::focus_handle(self : TextInput) -> FocusHandle {
  self.focus
}

///|
pub fn TextInput::selected_range(self : TextInput) -> (Int32, Int32) {
  self.selected
}

///|
pub fn TextInput::marked_range(self : TextInput) -> (Int32, Int32)? {
  self.marked
}

///|
fn TextInput::cursor_offset(self : TextInput) -> Int32 {
  if self.reversed {
    self.selected.0
  } else {
    self.selected.1
  }
}

///|
fn TextInput::move_to(
  self : TextInput,
  offset : Int32,
  cx : Context[TextInput],
) -> Unit {
  self.selected = (offset, offset)
  self.reversed = false
  cx.notify()
}

///|
/// 光标移到 `offset`，选区另一端不动。
fn TextInput::select_to(
  self : TextInput,
  offset : Int32,
  cx : Context[TextInput],
) -> Unit {
  let before = (self.selected, self.reversed)
  if self.reversed {
    self.selected = (offset, self.selected.1)
  } else {
    self.selected = (self.selected.0, offset)
  }
  if self.selected.0 > self.selected.1 {
    self.selected = (self.selected.1, self.selected.0)
    self.reversed = !self.reversed
  }
  if (self.selected, self.reversed) != before {
    cx.notify()
  }
}

///|
/// 编辑的目标范围：给定的范围，否则预编辑区，否则选区。
fn TextInput::target_range(
  self : TextInput,
  range : (Int32, Int32)?,
) -> (Int32, Int32) {
  match (range, self.marked) {
    (Some(r), _) | (None, Some(r)) => self.clamp_range(r)
    (None, None) => self.selected
  }
}

///|
fn TextInput::clamp_range(
  self : TextInput,
  range : (Int32, Int32),
) -> (Int32, Int32) {
  let len = self.content.length()
  let start = range.0.clamp(min=0, max=len)
  (start, range.1.clamp(min=start, max=len))
}

///|
/// 输入处理器的 `replace_text`：省略范围时替换预编辑区，没有预编辑区时替换选区。
pub fn TextInput::replace_text_in_range(
  self : TextInput,
  range : (Int32, Int32)?,
  text : String,
  cx : Context[TextInput],
) -> Unit {
  let text = single_line(text)
  let (start, end) = self.target_range(range)
  self.content = splice(self.content, start, end, text)
  let cursor = start + text.length()
  self.selected = (cursor, cursor)
  self.reversed = false
  self.marked = None
  cx.notify()
}

///|
/// 输入处理器的 `replace_and_mark_text`：替换后把新文字标成预编辑区。
pub fn TextInput::replace_and_mark_text_in_range(
  self : TextInput,
  range : (Int32, Int32)?,
  text : String,
  selected : (Int32, Int32)?,
  cx : Context[TextInput],
) -> Unit {
  let text = single_line(text)
  let (start, end) = self.target_range(range)
  self.content = splice(self.content, start, end, text)
  let len = text.length()
  self.marked = if len == 0 { None } else { Some((start, start + len)) }
  self.selected = match selected {
    Some((a, b)) => {
      let a = a.clamp(min=0, max=len)
      (start + a, start + b.clamp(min=a, max=len))
    }
    None => (start + len, start + len)
  }
  self.reversed = false
  cx.notify()
}

///|
fn TextInput::left(self : TextInput, cx : Context[TextInput]) -> Unit {
  let (start, end) = self.selected
  if start == end {
    self.move_to(previous_boundary(self.content, start), cx)
  } else {
    self.move_to(start, cx)
  }
}

///|
fn TextInput::right(self : TextInput, cx : Context[TextInput]) -> Unit {
  let (start, end) = self.selected
  if start == end {
    self.move_to(next_boundary(self.content, end), cx)
  } else {
    self.move_to(end, cx)
  }
}

///|
fn TextInput::backspace(self : TextInput, cx : Context[TextInput]) -> Unit {
  if self.selected.0 == self.selected.1 {
    self.select_to(previous_boundary(self.content, self.cursor_offset()), cx)
  }
  self.replace_text_in_range(Some(self.selected), "", cx)
}

///|
fn TextInput::delete(self : TextInput, cx : Context[TextInput]) -> Unit {
  if self.selected.0 == self.selected.1 {
    self.select_to(next_boundary(self.content, self.cursor_offset()), cx)
  }
  self.replace_text_in_range(Some(self.selected), "", cx)
}

///|
fn TextInput::select_all(self : TextInput, cx : Context[TextInput]) -> Unit {
  self.selected = (0, self.content.length())
  self.reversed = false
  cx.notify()
}

///|
fn TextInput::selected_text(self : TextInput) -> String {
  let (start, end) = self.selected
  self.content.clamped_view(start~, end~).to_owned()
}

///|
fn TextInput::copy(self : TextInput, cx : Context[TextInput]) -> Unit {
  if self.selected.0 != self.selected.1 {
    cx.app().write_clipboard(self.selected_text())
  }
}

///|
fn TextInput::cut(self : TextInput, cx : Context[TextInput]) -> Unit {
  if self.selected.0 != self.selected.1 {
    cx.app().write_clipboard(self.selected_text())
    self.replace_text_in_range(Some(self.selected), "", cx)
  }
}

///|
fn TextInput::paste(self : TextInput, cx : Context[TextInput]) -> Unit {
  if cx.app().read_clipboard() is Some(text) {
    self.replace_text_in_range(None, text, cx)
  }
}

///|
/// 鼠标位置（窗口坐标）对应的文本偏移。
fn TextInput::index_for_mouse(self : TextInput, position : Point) -> Int32 {
  match self.layout {
    Some(layout) =>
      layout.index_for_position(
        position.x - self.bounds.x + self.scroll_x,
        position.y - self.bounds.y,
      )
    None => 0
  }
}

///|
/// 文本偏移在窗口中的 x。
fn TextInput::x_for_index(self : TextInput, index : Int32) -> Float {
  let x = match self.layout {
    Some(layout) => layout.position_for_index(index).0
    None => 0.0
  }
  self.bounds.x - self.scroll_x + x
}

///|
/// 光标（有预编辑时为预编辑区起点）在窗口中的矩形。
fn TextInput::cursor_bounds(self : TextInput) -> @scene.Bounds {
  let index = match self.marked {
    Some((start, _)) => start
    None => self.cursor_offset()
  }
  @scene.Bounds::new(
    self.x_for_index(index),
    self.bounds.y,
    cursor_width,
    self.bounds.height,
  )
}

///|
let cursor_width : Float = 2.0

///|
pub impl Render for TextInput with fn render(self, _window, cx) {
  div()
  .w_full()
  .px(10.0)
  .py(6.0)
  .rounded(8.0)
  .border(1.0)
  .border_color(@scene.rgb(0xCBD5E1U))
  .bg(@scene.rgb(0xFFFFFFU))
  .focus(s => s.border_color(@scene.rgb(0x2563EBU)))
  .cursor(Text)
  .track_focus(self.focus)
  .key_context("TextInput")
  .on_action(input_backspace, cx.handler((this, _, cx) => this.backspace(cx)))
  .on_action(input_delete, cx.handler((this, _, cx) => this.delete(cx)))
  .on_action(input_left, cx.handler((this, _, cx) => this.left(cx)))
  .on_action(input_right, cx.handler((this, _, cx) => this.right(cx)))
  .on_action(
    input_select_left,
    cx.handler((this, _, cx) => {
      this.select_to(previous_boundary(this.content, this.cursor_offset()), cx)
    }),
  )
  .on_action(
    input_select_right,
    cx.handler((this, _, cx) => {
      this.select_to(next_boundary(this.content, this.cursor_offset()), cx)
    }),
  )
  .on_action(input_home, cx.handler((this, _, cx) => this.move_to(0, cx)))
  .on_action(
    input_end,
    cx.handler((this, _, cx) => this.move_to(this.content.length(), cx)),
  )
  .on_action(
    input_select_home,
    cx.handler((this, _, cx) => this.select_to(0, cx)),
  )
  .on_action(
    input_select_end,
    cx.handler((this, _, cx) => this.select_to(this.content.length(), cx)),
  )
  .on_action(input_select_all, cx.handler((this, _, cx) => this.select_all(cx)))
  .on_action(input_copy, cx.handler((this, _, cx) => this.copy(cx)))
  .on_action(input_cut, cx.handler((this, _, cx) => this.cut(cx)))
  .on_action(input_paste, cx.handler((this, _, cx) => this.paste(cx)))
  .child(
    AnyElement::new(TextInputElement::{
      input: cx.entity(),
      style: default_text,
      display: None,
      hitbox: None,
    }),
  )
  .into_any()
}

///|
/// 输入框里的文字区域：一行高，宽度占满父元素；绘制选区、文字、预编辑下划线和光标，
/// 获得焦点时登记输入处理器。
priv struct TextInputElement {
  input : Entity[TextInput]
  mut style : ResolvedText
  /// 本帧要画的排版（内容或占位文字）
  mut display : @text.TextLayout?
  mut hitbox : HitboxId?
}

///|
impl Element for TextInputElement with fn request_layout(self, window) {
  self.style = window.text_style()
  window.request_layout(
    {
      ..Style::new(),
      width: Fraction(1.0),
      height: Px(self.style.style.line_height),
    },
    [],
  )
}

///|
impl Element for TextInputElement with fn prepaint(self, bounds, window) {
  let state = self.input.read(window.app())
  let text_system = window.text_system()
  state.bounds = bounds
  if state.content.is_empty() {
    state.layout = None
    state.scroll_x = 0.0
    self.display = if state.placeholder.is_empty() {
      None
    } else {
      Some(text_system.layout(state.placeholder, self.style.style))
    }
  } else {
    let layout = text_system.layout(state.content, self.style.style)
    state.layout = Some(layout)
    self.display = Some(layout)
    // 让光标留在可见范围内
    let x = layout.position_for_index(state.cursor_offset()).0
    let visible = bounds.width - cursor_width
    let mut scroll = state.scroll_x
    if x - scroll > visible {
      scroll = x - visible
    }
    if x < scroll {
      scroll = x
    }
    state.scroll_x = scroll.clamp(
      min=0.0,
      max=(layout.width() - visible).max(0.0),
    )
  }
  self.hitbox = Some(window.insert_hitbox(bounds, cursor=Text))
}

///|
impl Element for TextInputElement with fn paint(self, bounds, window) {
  let app = window.app()
  let input = self.input
  let state = input.read(app)
  let focused = state.focus.is_focused(window)
  window.with_content_mask(bounds, () => {
    let (start, end) = state.selected
    if focused && start != end && state.layout is Some(_) {
      let x0 = state.x_for_index(start)
      window.paint_quad(
        @scene.Bounds::new(
          x0,
          bounds.y,
          state.x_for_index(end) - x0,
          bounds.height,
        ),
        background=@scene.rgba(0x2563EB40U),
      )
    }
    if self.display is Some(layout) {
      let color = if state.content.is_empty() {
        @scene.rgb(0x94A3B8U)
      } else {
        self.style.color
      }
      window.paint_text(layout, bounds.x - state.scroll_x, bounds.y, color)
    }
    if state.marked is Some((m0, m1)) && state.layout is Some(_) {
      let x0 = state.x_for_index(m0)
      window.paint_quad(
        @scene.Bounds::new(
          x0,
          bounds.bottom() - 1.0,
          state.x_for_index(m1) - x0,
          1.0,
        ),
        background=self.style.color,
      )
    }
    if focused && start == end {
      window.paint_quad(
        @scene.Bounds::new(
          state.x_for_index(state.cursor_offset()),
          bounds.y,
          cursor_width,
          bounds.height,
        ),
        background=@scene.rgb(0x2563EBU),
      )
    }
  })
  window.handle_input(state.focus, {
    replace_text: (range, text) => {
      input.update(app, (this, cx) => {
        this.replace_text_in_range(range, text, cx)
      })
    },
    replace_and_mark_text: (range, text, selected) => {
      input.update(app, (this, cx) => {
        this.replace_and_mark_text_in_range(range, text, selected, cx)
      })
    },
    cursor_bounds: () => Some(input.read(app).cursor_bounds()),
  })
  guard self.hitbox is Some(hitbox) else { return }
  // 按下定位光标（按住 Shift 时扩选），拖动时扩选；松开结束拖动，不论鼠标在哪
  window.on_mouse_event((event, phase, window, app) => {
    guard phase is Bubble else { return }
    match event {
      Down(e) if e.button is Left && window.is_hovered(hitbox) =>
        input.update(app, (this, cx) => {
          this.selecting = true
          let index = this.index_for_mouse(e.position)
          if e.modifiers.shift {
            this.select_to(index, cx)
          } else {
            this.move_to(index, cx)
          }
        })
      Move(e) if input.read(app).selecting =>
        input.update(app, (this, cx) => {
          this.select_to(this.index_for_mouse(e.position), cx)
        })
      Up(e) if e.button is Left => input.read(app).selecting = false
      _ => ()
    }
  })
}

///|
/// 把 `text` 的 [`start`, `end`) 换成 `insert`。
fn splice(text : String, start : Int32, end : Int32, insert : String) -> String {
  let builder = StringBuilder()
  builder.write_view(text.clamped_view(start=0, end=start))
  builder.write_string(insert)
  builder.write_view(text.clamped_view(start=end, end=text.length()))
  builder.to_string()
}

///|
/// 单行输入框不接受换行，粘贴进来的换行换成空格。
fn single_line(text : String) -> String {
  if text.contains_char('\n') || text.contains_char('\r') {
    text
    .replace_all(old="\r\n", new=" ")
    .replace_all(old="\n", new=" ")
    .replace_all(old="\r", new=" ")
  } else {
    text
  }
}

///|
/// 字形簇边界（UTF-16 偏移），含 0 和文本长度。
fn grapheme_boundaries(text : String) -> Array[Int32] {
  let boundaries = [0]
  let mut offset = 0
  for g in @segmentation.graphemes(text[:]).iter() {
    offset += g.length()
    boundaries.push(offset)
  }
  boundaries
}

///|
/// `offset` 之前最近的字形簇边界。
fn previous_boundary(text : String, offset : Int32) -> Int32 {
  let mut previous = 0
  for b in grapheme_boundaries(text) {
    if b >= offset {
      break
    }
    previous = b
  }
  previous
}

///|
/// `offset` 之后最近的字形簇边界。
fn next_boundary(text : String, offset : Int32) -> Int32 {
  for b in grapheme_boundaries(text) {
    if b > offset {
      return b
    }
  }
  text.length()
}
