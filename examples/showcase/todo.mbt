///|
/// 待办窗口的逻辑尺寸。
pub let todo_width : Float = 480.0

///|
pub let todo_height : Float = 560.0

///|
pub let add_todo : @ui.Action = @ui.action("todo::add")

///|
/// 待办的按键：输入框里按回车添加。
pub fn bind_todo_keys(app : @ui.App) -> Unit {
  app.bind_keys([@ui.KeyBinding::new("enter", add_todo, context="Todo")])
}

///|
priv struct TodoItem {
  text : String
  mut done : Bool
}

///|
/// 待办视图：输入框 + 添加按钮 + 可勾选、可删除的列表。
struct Todo {
  input : @ui.Entity[@ui.TextInput]
  items : Array[TodoItem]
  scroll : @ui.ScrollHandle
}

///|
pub fn Todo::new(cx : @ui.Context[Todo]) -> Todo {
  {
    input: cx.new_entity(cx => {
      @ui.TextInput::new(cx, placeholder="要做什么？回车添加")
    }),
    items: [],
    scroll: @ui.ScrollHandle::new(),
  }
}

///|
pub fn Todo::input(self : Todo) -> @ui.Entity[@ui.TextInput] {
  self.input
}

///|
/// 每一项的 (文字, 是否已完成)。
pub fn Todo::items(self : Todo) -> Array[(String, Bool)] {
  self.items.map(item => (item.text, item.done))
}

///|
/// 把输入框里的文字加成一项并清空输入框；只有空白时不添加。
pub fn Todo::add(self : Todo, cx : @ui.Context[Todo]) -> Unit {
  let app = cx.app()
  let text = self.input.read(app).text().trim().to_owned()
  guard !text.is_empty() else { return }
  self.items.push({ text, done: false, })
  self.input.update(app, (input, cx) => input.set_text("", cx))
  cx.notify()
}

///|
pub fn Todo::toggle(self : Todo, index : Int32, cx : @ui.Context[Todo]) -> Unit {
  self.items[index].done = !self.items[index].done
  cx.notify()
}

///|
pub fn Todo::remove(self : Todo, index : Int32, cx : @ui.Context[Todo]) -> Unit {
  self.items.remove(index) |> ignore
  cx.notify()
}

///|
pub impl @ui.Render for Todo with fn render(self, window, cx) {
  // 打开窗口就能直接输入：没有元素获得焦点时把焦点给输入框
  if window.focused_id() is None {
    self.input.read(cx.app()).focus_handle().focus(window)
  }
  let list = @ui.div()
    .flex_1()
    .min_h(0.0)
    .flex_col()
    .gap(8.0)
    .overflow_y_scroll(self.scroll)
  for i, item in self.items {
    list.child(todo_row(i, item, cx)) |> ignore
  }
  if self.items.is_empty() {
    list.child(
      @ui.div()
      .py(24.0)
      .flex_row()
      .justify_center()
      .text_color(@scene.rgb(0x94A3B8U))
      .child("还没有待办，在上面输入一项"),
    )
    |> ignore
  }
  let remaining = self.items.iter().filter(item => !item.done).count()
  @ui.div()
  .size_full()
  .flex_col()
  .gap(16.0)
  .p(24.0)
  .bg(@scene.rgb(0xF8FAFCU))
  .text_color(@scene.rgb(0x0F172AU))
  .key_context("Todo")
  .on_action(add_todo, cx.handler((this, _, cx) => this.add(cx)))
  .child(@ui.div().text_size(24.0).font_weight(700).child("待办 Todos"))
  .child(
    @ui.div()
    .flex_row()
    .items_center()
    .gap(8.0)
    .child(@ui.div().flex_1().child(self.input))
    .child(
      @ui.div()
      .id("add")
      .px(16.0)
      .py(7.0)
      .rounded(8.0)
      .bg(@scene.rgb(0x2563EBU))
      .hover(s => s.bg(@scene.rgb(0x1D4ED8U)))
      .active(s => s.bg(@scene.rgb(0x1E40AFU)))
      .text_color(@scene.rgb(0xFFFFFFU))
      .font_weight(600)
      .cursor_pointer()
      .on_click(cx.listener((this, _, _, cx) => this.add(cx)))
      .child("添加"),
    ),
  )
  .child(list)
  .child(
    @ui.div()
    .text_size(12.0)
    .text_color(@scene.rgb(0x64748BU))
    .child("\{remaining} 项未完成 · 共 \{self.items.length()} 项"),
  )
  .into_any()
}

///|
fn todo_row(i : Int32, item : TodoItem, cx : @ui.Context[Todo]) -> @ui.Div {
  let green = @scene.rgb(0x16A34AU)
  let check = @ui.div()
    .id("check")
    .size(20.0)
    .flex_none()
    .rounded(5.0)
    .border(2.0)
    .flex_row()
    .items_center()
    .justify_center()
    .cursor_pointer()
    .on_click(cx.listener((this, _, _, cx) => this.toggle(i, cx)))
  @ui.div()
  .id("todo-\{i}")
  .flex_none()
  .flex_row()
  .items_center()
  .gap(12.0)
  .px(12.0)
  .py(10.0)
  .rounded(8.0)
  .bg(@scene.rgb(0xFFFFFFU))
  .shadow_sm()
  .child(
    if item.done {
      check
      .bg(green)
      .border_color(green)
      .text_size(12.0)
      .text_color(@scene.rgb(0xFFFFFFU))
      .child("✓")
    } else {
      check
      .bg(@scene.rgb(0xFFFFFFU))
      .border_color(@scene.rgb(0xCBD5E1U))
      .hover(s => s.border_color(@scene.rgb(0x94A3B8U)))
    },
  )
  .child(
    @ui.div()
    .flex_1()
    .text_color(
      if item.done {
        @scene.rgb(0x94A3B8U)
      } else {
        @scene.rgb(0x0F172AU)
      },
    )
    .child(item.text),
  )
  .child(
    @ui.div()
    .id("remove")
    .px(8.0)
    .py(2.0)
    .rounded(6.0)
    .text_size(12.0)
    .text_color(@scene.rgb(0x94A3B8U))
    .hover(s => s.bg(@scene.rgb(0xFEE2E2U)))
    .cursor_pointer()
    .on_click(cx.listener((this, _, _, cx) => this.remove(i, cx)))
    .child("删除"),
  )
}
