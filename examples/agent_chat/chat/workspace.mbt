// 主窗口：左侧栏是线程列表，中间是当前线程的对话，右侧是可开关的详情面板。
// 拖动侧栏和面板的边缘改宽度。

///|
let sidebar_min : Float = 180.0

///|
let sidebar_max : Float = 420.0

///|
let panel_min : Float = 260.0

///|
let panel_max : Float = 640.0

///|
/// 主窗口的根视图。每个线程是一个 agent 会话，各自一个子进程。
struct Workspace {
  /// agent 的程序和参数
  command : Array[String]
  cwd : String
  threads : Array[@ui.Entity[Chat]]
  mut active : Int32
  thread_scroll : @ui.ScrollHandle
  mut sidebar_open : Bool
  mut sidebar_width : Float
  mut panel_open : Bool
  mut panel_width : Float
  /// 开始拖动边缘时的宽度
  mut drag_from : Float
  /// 新线程沿用的设置项和权限档位
  prefs : Preferences
}

///|
/// 打开第一个线程：启动 agent（`command` 是程序和参数），在 `cwd`（绝对路径）
/// 下建立会话。给了 `prompt` 时，会话建立后自动发出它。
pub fn Workspace::new(
  cx : @ui.Context[Workspace],
  command : Array[String],
  cwd : String,
  prompt? : String,
) -> Workspace {
  let prefs = Preferences::new()
  {
    command,
    cwd,
    threads: [cx.new_entity(cx => Chat::new(cx, command, cwd, prefs, prompt?))],
    active: 0,
    thread_scroll: @ui.ScrollHandle::new(),
    sidebar_open: true,
    sidebar_width: 260.0,
    panel_open: false,
    panel_width: 320.0,
    drag_from: 0.0,
    prefs,
  }
}

///|
/// 新建线程：再启动一个 agent 会话，切换过去。
fn Workspace::new_thread(
  self : Workspace,
  window : @ui.Window,
  cx : @ui.Context[Workspace],
) -> Unit {
  let command = self.command
  let cwd = self.cwd
  let prefs = self.prefs
  self.threads.push(cx.new_entity(cx => Chat::new(cx, command, cwd, prefs)))
  self.select(self.threads.length() - 1, window, cx)
}

///|
fn Workspace::select(
  self : Workspace,
  index : Int32,
  window : @ui.Window,
  cx : @ui.Context[Workspace],
) -> Unit {
  self.active = index
  // 输入焦点跟着线程走
  let app = cx.app()
  self.threads[index].read(app).input.read(app).focus_handle().focus(window)
  cx.notify()
}

///|
pub impl @ui.Render for Workspace with fn render(self, _window, cx) {
  let chat = self.threads[self.active]
  let state = chat.read(cx.app())
  let root = @ui.div()
    .size_full()
    .flex_row()
    .bg(background)
    .text_color(text_primary)
    .text_size(14.0)
  if self.sidebar_open {
    root
    .child(self.sidebar(cx))
    .child(
      splitter(
        "sidebar-resize",
        cx.listener((this, event, _, cx) => {
          match event {
            Start(_) => this.drag_from = this.sidebar_width
            Move(start~, position~) => {
              this.sidebar_width = (this.drag_from + position.x - start.x)
                .max(sidebar_min)
                .min(sidebar_max)
              cx.notify()
            }
            End => ()
          }
        }),
      ),
    )
    |> ignore
  }
  root.child(
    @ui.div()
    .flex_1()
    .min_w(0.0)
    .h_full()
    .flex_col()
    .child(self.top_bar(state, cx))
    .child(chat),
  )
  |> ignore
  if self.panel_open {
    root
    .child(
      splitter(
        "panel-resize",
        cx.listener((this, event, _, cx) => {
          match event {
            Start(_) => this.drag_from = this.panel_width
            Move(start~, position~) => {
              this.panel_width = (this.drag_from - (position.x - start.x))
                .max(panel_min)
                .min(panel_max)
              cx.notify()
            }
            End => ()
          }
        }),
      ),
    )
    .child(self.panel(state, cx))
    |> ignore
  }
  root.into_any()
}

///|
/// 左侧栏：标题和新建按钮、项目名、线程列表。
fn Workspace::sidebar(self : Workspace, cx : @ui.Context[Workspace]) -> @ui.Div {
  let app = cx.app()
  let list = @ui.div()
    .flex_1()
    .min_h(0.0)
    .flex_col()
    .gap(2.0)
    .px(8.0)
    .pb(8.0)
    .overflow_y_scroll(self.thread_scroll)
  for i, thread in self.threads {
    list.child(thread_row(i, thread.read(app), i == self.active, cx)) |> ignore
  }
  @ui.div()
  .flex_none()
  .w(self.sidebar_width)
  .h_full()
  .flex_col()
  .bg(panel_bg)
  .child(
    @ui.div()
    .flex_none()
    .flex_row()
    .items_center()
    .h(48.0)
    .pl(16.0)
    .pr(10.0)
    .child(@ui.div().flex_1().font_weight(600).child("Agent Chat"))
    .child(
      icon_button("new-thread", Plus).on_click(
        cx.listener((this, _, window, cx) => this.new_thread(window, cx)),
      ),
    ),
  )
  .child(
    @ui.div()
    .flex_none()
    .flex_row()
    .items_center()
    .gap(6.0)
    .px(16.0)
    .pt(6.0)
    .pb(6.0)
    .text_size(12.0)
    .text_color(text_subtle)
    .child(@icons.icon(Folder).size(14.0))
    .child(basename(self.cwd)),
  )
  .child(list)
}

///|
/// 侧栏里的一个线程：状态图标、标题、状态文字。
fn thread_row(
  index : Int32,
  chat : Chat,
  active : Bool,
  cx : @ui.Context[Workspace],
) -> @ui.Div {
  let (icon, color, label) = chat.thread_state()
  let row = @ui.div()
    .id("thread-\{index}")
    .flex_none()
    .flex_row()
    .items_center()
    .gap(8.0)
    .h(32.0)
    .px(8.0)
    .rounded(6.0)
    .cursor_pointer()
    .hover(s => s.bg(surface_hover))
    .on_click(
      cx.listener((this, _, window, cx) => this.select(index, window, cx)),
    )
    .child(@icons.icon(icon).size(14.0).text_color(color))
    .child(
      @ui.div()
      .flex_1()
      .min_w(0.0)
      .truncate()
      .text_color(if active { text_primary } else { text_muted })
      .child(chat.title()),
    )
    .child(
      @ui.div().flex_none().text_size(11.0).text_color(text_subtle).child(label),
    )
  if active {
    row.bg(surface_hover) |> ignore
  }
  row
}

///|
/// 对话上方的标题栏：开关侧栏、项目 / 线程标题、状态、用量、开关右面板。
fn Workspace::top_bar(
  self : Workspace,
  chat : Chat,
  cx : @ui.Context[Workspace],
) -> @ui.Div {
  let (status, status_color) = chat.status()
  @ui.div()
  .flex_none()
  .flex_row()
  .items_center()
  .gap(8.0)
  .h(48.0)
  .px(10.0)
  .border_b(1.0)
  .border_color(border)
  .child(
    icon_button("toggle-sidebar", PanelLeft).on_click(
      cx.listener((this, _, _, cx) => {
        this.sidebar_open = !this.sidebar_open
        cx.notify()
      }),
    ),
  )
  .child(
    @ui.div()
    .flex_none()
    .text_color(text_subtle)
    .child("\{basename(self.cwd)} /"),
  )
  .child(
    @ui.div()
    .flex_1()
    .min_w(0.0)
    .truncate()
    .font_weight(600)
    .child(chat.title()),
  )
  .child(
    @ui.div()
    .flex_none()
    .flex_row()
    .items_center()
    .gap(6.0)
    .text_size(12.0)
    .text_color(status_color)
    .child(@ui.div().size(7.0).rounded(3.5).bg(status_color))
    .child(status),
  )
  .child(
    @ui.div()
    .flex_none()
    .px(4.0)
    .text_size(12.0)
    .text_color(text_subtle)
    .child(usage_text(chat.transcript.usage())),
  )
  .child(
    icon_button("toggle-panel", PanelRight).on_click(
      cx.listener((this, _, _, cx) => {
        this.panel_open = !this.panel_open
        cx.notify()
      }),
    ),
  )
}

///|
/// 右面板：当前线程的详情。
fn Workspace::panel(
  self : Workspace,
  chat : Chat,
  cx : @ui.Context[Workspace],
) -> @ui.Div {
  let (status, _) = chat.status()
  let usage = usage_text(chat.transcript.usage())
  @ui.div()
  .flex_none()
  .w(self.panel_width)
  .h_full()
  .flex_col()
  .bg(panel_bg)
  .child(
    @ui.div()
    .flex_none()
    .flex_row()
    .items_center()
    .h(48.0)
    .pl(16.0)
    .pr(10.0)
    .border_b(1.0)
    .border_color(border)
    .child(@ui.div().flex_1().font_weight(600).child("详情"))
    .child(
      icon_button("close-panel", X).on_click(
        cx.listener((this, _, _, cx) => {
          this.panel_open = false
          cx.notify()
        }),
      ),
    ),
  )
  .child(
    @ui.div()
    .flex_col()
    .gap(16.0)
    .p(16.0)
    .child(detail("Agent", chat.agent))
    .child(detail("状态", status))
    .child(detail("工作目录", chat.cwd))
    .child(detail("会话", chat.session.unwrap_or("未建立")))
    .child(detail("上下文", if usage.is_empty() { "—" } else { usage })),
  )
}

///|
fn detail(label : String, value : String) -> @ui.Div {
  @ui.div()
  .flex_col()
  .gap(4.0)
  .child(@ui.div().text_size(11.0).text_color(text_subtle).child(label))
  .child(@ui.div().text_size(13.0).line_height(18.0).child(value))
}

///|
/// 竖直分隔线：1 px 的线，两侧各 3 px 也能拖。拖动的区域置顶绘制，盖在两边
/// 的内容上。
fn splitter(
  id : String,
  on_drag : (@ui.DragEvent, @ui.Window, @ui.App) -> Unit,
) -> @ui.Div {
  @ui.div()
  .flex_none()
  .w(1.0)
  .h_full()
  .bg(border)
  .child(
    @ui.deferred(
      @ui.div()
      .id(id)
      .absolute()
      .top(0.0)
      .bottom(0.0)
      .left(-3.0)
      .w(7.0)
      .cursor(ResizeColumn)
      .on_drag(on_drag),
    ),
  )
}

///|
/// 方形的图标按钮，悬停时加底色。
fn icon_button(id : String, icon : @icons.IconName) -> @ui.Div {
  @ui.div()
  .id(id)
  .flex_none()
  .flex_row()
  .items_center()
  .justify_center()
  .size(28.0)
  .rounded(6.0)
  .text_color(text_muted)
  .cursor_pointer()
  .hover(s => s.bg(surface_hover))
  .child(@icons.icon(icon))
}

///|
/// 路径的最后一段。
fn basename(path : String) -> String {
  let mut last = path
  for part in path.split("/") {
    if !part.is_empty() {
      last = part.to_owned()
    }
  }
  last
}
