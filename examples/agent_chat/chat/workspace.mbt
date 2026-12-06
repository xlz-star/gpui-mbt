// 主窗口（T3 Code 的组织方式）：左侧栏按项目分组列出线程，项目是一个文件夹；
// 中间是当前线程的对话；右侧是可开关的面板，分“改动”和“详情”两页。新线程开
// 在项目目录里，或者开在新的 worktree 里（独立的分支和目录）。拖动侧栏和面板
// 的边缘改宽度。

///|
let sidebar_min : Float = 180.0

///|
let sidebar_max : Float = 420.0

///|
let panel_min : Float = 300.0

///|
let panel_max : Float = 960.0

///|
/// 侧栏里的项目：一个文件夹。
priv struct Project {
  /// 绝对路径
  path : String
  /// git 仓库的根目录；不是仓库或者还没查完时是 `None`
  mut repo : String?
  mut collapsed : Bool
}

///|
priv struct Thread {
  /// 所在项目的下标
  project : Int32
  chat : @ui.Entity[Chat]
}

///|
#derive(Eq)
priv enum PanelTab {
  Changes
  Details
}

///|
/// 主窗口的根视图。每个线程是一个 agent 会话，各自一个子进程。
struct Workspace {
  /// agent 的程序和参数
  command : Array[String]
  projects : Array[Project]
  threads : Array[Thread]
  mut active : Int32
  thread_scroll : @ui.ScrollHandle
  mut sidebar_open : Bool
  mut sidebar_width : Float
  mut panel_open : Bool
  mut panel_width : Float
  mut panel_tab : PanelTab
  /// 开始拖动边缘时的宽度
  mut drag_from : Float
  /// 打开了新线程菜单的项目
  mut thread_menu : Int32?
  /// 下一帧把输入焦点交给当前线程（新开的线程）
  mut focus_active : Bool
  /// 新线程沿用的设置项和权限档位
  prefs : Preferences
  /// 不显示的线程空闲多久（毫秒）后 agent 退出
  idle_timeout : Double
}

///|
/// 打开项目 `dirs`（绝对路径，至少一个）和上次存下的项目、线程（见
/// `persist.mbt`）。第一个项目里有存下的线程时切到上次用的那个（agent 这时才
/// 启动并恢复会话），否则开新线程：启动 agent（`command` 是程序和参数）。给了
/// `prompt` 时总是开新线程，会话建立后自动发出它。不显示的线程空闲
/// `idle_timeout` 毫秒后 agent 退出，再用时恢复会话。
pub fn Workspace::new(
  cx : @ui.Context[Workspace],
  command : Array[String],
  dirs : Array[String],
  prompt? : String,
  idle_timeout~ : Double = 600000.0,
) -> Workspace {
  let prefs = Preferences::new()
  let workspace = {
    command,
    projects: [],
    threads: [],
    active: 0,
    thread_scroll: @ui.ScrollHandle::new(),
    sidebar_open: true,
    sidebar_width: 260.0,
    panel_open: false,
    panel_width: 480.0,
    panel_tab: Changes,
    drag_from: 0.0,
    thread_menu: None,
    focus_active: false,
    prefs,
    idle_timeout,
  }
  let saved = load_state()
  if saved is Some(state) {
    for project in state.projects {
      let index = workspace.add_project(project.0, cx)
      workspace.projects[index].collapsed = project.1
    }
  }
  for dir in dirs {
    workspace.add_project(dir, cx) |> ignore
  }
  let first = workspace.add_project(dirs[0], cx)
  // 第一个项目里要切过去的线程，和它是不是上次用的那个
  let mut reopen : (Int32, Bool)? = None
  if saved is Some(state) {
    for thread in state.threads {
      let project = workspace.add_project(thread.project, cx)
      let chat = cx.new_entity(cx => {
        Chat::restore(cx, command, thread, prefs, idle_timeout~)
      })
      workspace.add_thread(project, chat, cx)
      // 上次用的线程优先，没有时用这个项目最后一个线程
      if project == first && !(reopen is Some((_, true))) {
        reopen = Some(
          (workspace.threads.length() - 1, state.active == Some(thread.id)),
        )
      }
    }
  }
  match (reopen, prompt) {
    (Some((index, _)), None) => workspace.active = index
    _ => {
      let chat = cx.new_entity(cx => {
        Chat::new(cx, command, dirs[0], prefs, prompt?, idle_timeout~)
      })
      workspace.add_thread(first, chat, cx)
      workspace.active = workspace.threads.length() - 1
    }
  }
  workspace.threads[workspace.active].chat.update(cx.app(), (chat, cx) => {
    chat.set_foreground(true, cx)
  })
  workspace
}

///|
/// 加入项目（已经有了就不重复加），返回它的下标；查一下它是不是 git 仓库。
fn Workspace::add_project(
  self : Workspace,
  path : String,
  cx : @ui.Context[Workspace],
) -> Int32 {
  let path = if path.length() > 1 {
    path.trim_end(chars="/").to_owned()
  } else {
    path
  }
  for i, project in self.projects {
    if project.path == path {
      return i
    }
  }
  let index = self.projects.length()
  self.projects.push({ path, repo: None, collapsed: false, })
  run_command(self, cx, "git", ["rev-parse", "--show-toplevel"], path, (
    this,
    result,
    cx,
  ) => {
    if result.code == 0 && result.out.length() > 0 {
      this.projects[index].repo = Some(result.out[0])
      cx.notify()
    }
  })
  index
}

///|
/// 用系统的文件夹选择框加项目，加好后在里面开一个线程。
fn Workspace::pick_project(
  self : Workspace,
  cx : @ui.Context[Workspace],
) -> Unit {
  run_command(
    self,
    cx,
    "/usr/bin/osascript",
    [
      "-e", "POSIX path of (choose folder with prompt \"选择项目文件夹\")",
    ],
    "/",
    (this, result, cx) => {
      // 取消时退出状态不是 0
      guard result.code == 0 && result.out.length() > 0 else { return }
      let index = this.add_project(result.out[0], cx)
      this.projects[index].collapsed = false
      this.open_thread(index, false, cx)
    },
  )
}

///|
/// 登记线程，订阅它的事件：点了改动卡就打开面板的改动页，要存盘的状态变了
/// 就存盘。
fn Workspace::add_thread(
  self : Workspace,
  project : Int32,
  chat : @ui.Entity[Chat],
  cx : @ui.Context[Workspace],
) -> Unit {
  self.threads.push({ project, chat, })
  cx.subscribe(chat.read(cx.app()).events, (this, event, cx) => {
    match event {
      OpenChanges => {
        this.panel_open = true
        this.panel_tab = Changes
        this.sync_diff(cx)
        cx.notify()
      }
      Changed => this.save(cx)
    }
  })
  |> ignore
}

///|
/// 在项目里开新线程（`worktree` 为真时开在新的 worktree 里），切换过去。
fn Workspace::open_thread(
  self : Workspace,
  project : Int32,
  worktree : Bool,
  cx : @ui.Context[Workspace],
) -> Unit {
  let command = self.command
  let path = self.projects[project].path
  let prefs = self.prefs
  let idle_timeout = self.idle_timeout
  let chat = cx.new_entity(cx => {
    Chat::new(cx, command, path, prefs, worktree~, idle_timeout~)
  })
  self.add_thread(project, chat, cx)
  self.thread_menu = None
  self.focus_active = true
  self.activate(self.threads.length() - 1, cx)
}

///|
fn Workspace::select(
  self : Workspace,
  index : Int32,
  window : @ui.Window,
  cx : @ui.Context[Workspace],
) -> Unit {
  self.activate(index, cx)
  // 输入焦点跟着线程走
  let app = cx.app()
  self.threads[index].chat.read(app).input
  .read(app)
  .focus_handle()
  .focus(window)
}

///|
/// 切换当前线程：它的 agent 没在运行时启动并恢复会话，原来的线程开始计空闲。
fn Workspace::activate(
  self : Workspace,
  index : Int32,
  cx : @ui.Context[Workspace],
) -> Unit {
  let app = cx.app()
  let previous = self.active
  self.active = index
  if previous != index {
    self.threads[previous].chat.update(app, (chat, cx) => {
      chat.set_foreground(false, cx)
    })
  }
  self.threads[index].chat.update(app, (chat, cx) => {
    chat.set_foreground(true, cx)
  })
  self.sync_diff(cx)
  self.save(cx)
  cx.notify()
}

///|
/// 把项目和线程存进 state.json（见 `persist.mbt`）。
fn Workspace::save(self : Workspace, cx : @ui.Context[Workspace]) -> Unit {
  let app = cx.app()
  let threads = []
  for thread in self.threads {
    let project = self.projects[thread.project].path
    if thread.chat.read(app).saved(project) is Some(saved) {
      threads.push(saved)
    }
  }
  save_state({
    projects: self.projects.map(project => (project.path, project.collapsed)),
    threads,
    active: Some(self.threads[self.active].chat.read(app).thread_id),
  })
}

///|
/// 告诉各线程面板是不是正显示着它的改动页：只有那个线程去取改动。
fn Workspace::sync_diff(self : Workspace, cx : @ui.Context[Workspace]) -> Unit {
  let app = cx.app()
  for i, thread in self.threads {
    let visible = self.panel_open &&
      self.panel_tab == Changes &&
      i == self.active
    thread.chat.update(app, (chat, cx) => chat.set_diff_visible(visible, cx))
  }
}

///|
pub impl @ui.Render for Workspace with fn render(self, window, cx) {
  let thread = self.threads[self.active]
  let state = thread.chat.read(cx.app())
  if self.focus_active {
    self.focus_active = false
    state.input.read(cx.app()).focus_handle().focus(window)
  }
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
    .child(thread.chat),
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
    .child(self.panel(thread.chat, state, cx))
    |> ignore
  }
  root.into_any()
}

///|
/// 左侧栏：标题、加项目和新线程按钮，下面按项目分组的线程列表。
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
  for p, project in self.projects {
    list.child(self.project_row(p, project, cx)) |> ignore
    if project.collapsed {
      continue
    }
    for i, thread in self.threads {
      if thread.project == p {
        list.child(thread_row(i, thread.chat.read(app), i == self.active, cx))
        |> ignore
      }
    }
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
    .gap(2.0)
    .h(48.0)
    .pl(16.0)
    .pr(10.0)
    .child(@ui.div().flex_1().font_weight(600).child("Agent Chat"))
    .child(
      icon_button("add-project", FolderPlus).on_click(
        cx.listener((this, _, _, cx) => this.pick_project(cx)),
      ),
    )
    .child(
      // 在当前线程的项目里开新线程
      icon_button("new-thread", Plus).on_click(
        cx.listener((this, _, _, cx) => {
          this.open_thread(this.threads[this.active].project, false, cx)
        }),
      ),
    ),
  )
  .child(list)
}

///|
/// 侧栏里的项目：折叠箭头、文件夹名，右边是开新线程的按钮（git 仓库可以选
/// 开在新 worktree 里）。
fn Workspace::project_row(
  self : Workspace,
  index : Int32,
  project : Project,
  cx : @ui.Context[Workspace],
) -> @ui.Div {
  let add = icon_button("project-add-\{index}", Plus)
    .size(22.0)
    .on_click(
      cx.listener((this, _, window, cx) => {
        if this.projects[index].repo is None {
          this.open_thread(index, false, cx)
        } else {
          this.thread_menu = if this.thread_menu == Some(index) {
            None
          } else {
            Some(index)
          }
          cx.notify()
        }
        window.stop_propagation()
      }),
    )
  let wrapper = @ui.div().flex_none().child(add)
  if self.thread_menu == Some(index) {
    wrapper.child(@ui.deferred(self.thread_menu_card(index, cx))) |> ignore
  }
  @ui.div()
  .id("project-\{index}")
  .flex_none()
  .flex_row()
  .items_center()
  .gap(6.0)
  .h(30.0)
  .pl(6.0)
  .pr(4.0)
  .mt(if index == 0 { 0.0 } else { 8.0 })
  .rounded(6.0)
  .text_size(12.0)
  .text_color(text_subtle)
  .cursor_pointer()
  .hover(s => s.bg(surface_hover))
  .on_click(
    cx.listener((this, _, _, cx) => {
      this.projects[index].collapsed = !this.projects[index].collapsed
      this.save(cx)
      cx.notify()
    }),
  )
  .child(
    @icons.icon(if project.collapsed { ChevronRight } else { ChevronDown }).size(
      13.0,
    ),
  )
  .child(@icons.icon(Folder).size(14.0))
  .child(
    @ui.div()
    .flex_1()
    .min_w(0.0)
    .truncate()
    .font_weight(600)
    .child(basename(project.path)),
  )
  .child(wrapper)
}

///|
/// 新线程菜单：开在项目目录里，或者开在新的 worktree 里。
fn Workspace::thread_menu_card(
  self : Workspace,
  index : Int32,
  cx : @ui.Context[Workspace],
) -> @ui.Div {
  ignore(self)
  let item = (
    id : String,
    icon : @icons.IconName,
    label : String,
    detail : String,
    worktree : Bool,
  ) => {
    @ui.div()
    .id(id)
    .flex_row()
    .items_start()
    .gap(10.0)
    .px(10.0)
    .py(8.0)
    .rounded(6.0)
    .cursor_pointer()
    .hover(s => s.bg(surface_hover))
    .on_click(
      cx.listener((this, _, _, cx) => this.open_thread(index, worktree, cx)),
    )
    .child(
      @ui.div()
      .flex_none()
      .pt(2.0)
      .child(@icons.icon(icon).size(14.0).text_color(text_muted)),
    )
    .child(
      @ui.div()
      .flex_col()
      .gap(2.0)
      .child(@ui.div().line_height(18.0).child(label))
      .child(
        @ui.div()
        .text_size(12.0)
        .line_height(16.0)
        .text_color(text_subtle)
        .child(detail),
      ),
    )
  }
  @ui.div()
  .absolute()
  .top(26.0)
  .right(0.0)
  .child(
    menu_card()
    .w(240.0)
    .occlude()
    .on_mouse_down_out(
      cx.listener((this, _, window, cx) => {
        this.thread_menu = None
        cx.notify()
        window.stop_propagation()
      }),
    )
    .child(item("menu-local", Folder, "新线程", "在项目目录里", false))
    .child(
      item(
        "menu-worktree",
        GitBranch,
        "新线程（新 worktree）",
        "独立的分支和目录",
        true,
      ),
    ),
  )
}

///|
/// 侧栏里的一个线程：状态图标、标题、状态文字；开在 worktree 里的线程标题后面
/// 有分支图标。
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
    .pl(22.0)
    .pr(8.0)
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
  if chat.branch() is Some(_) {
    row.child(@icons.icon(GitBranch).size(12.0).text_color(text_subtle))
    |> ignore
  }
  row.child(
    @ui.div().flex_none().text_size(11.0).text_color(text_subtle).child(label),
  )
  |> ignore
  if active {
    row.bg(surface_hover) |> ignore
  }
  row
}

///|
/// 对话上方的标题栏：开关侧栏、项目 / 线程标题、分支、状态、用量、开关右面板。
fn Workspace::top_bar(
  self : Workspace,
  chat : Chat,
  cx : @ui.Context[Workspace],
) -> @ui.Div {
  let (status, status_color) = chat.status()
  let project = self.projects[self.threads[self.active].project]
  let bar = @ui.div()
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
      .child("\{basename(project.path)} /"),
    )
    .child(
      @ui.div()
      .flex_1()
      .min_w(120.0)
      .truncate()
      .font_weight(600)
      .child(chat.title()),
    )
  if chat.branch() is Some(branch) {
    bar.child(
      @ui.div()
      .min_w(0.0)
      .flex_row()
      .items_center()
      .gap(4.0)
      .px(6.0)
      .h(22.0)
      .rounded(6.0)
      .bg(surface)
      .text_size(12.0)
      .text_color(text_muted)
      .child(@icons.icon(GitBranch).size(12.0))
      .child(@ui.div().min_w(0.0).max_w(160.0).truncate().child(branch)),
    )
    |> ignore
  }
  bar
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
    .min_w(0.0)
    .truncate()
    .px(4.0)
    .text_size(12.0)
    .text_color(text_subtle)
    .child(usage_text(chat.transcript.usage())),
  )
  .child(
    icon_button("toggle-panel", PanelRight).on_click(
      cx.listener((this, _, _, cx) => {
        this.panel_open = !this.panel_open
        this.sync_diff(cx)
        cx.notify()
      }),
    ),
  )
}

///|
/// 右面板：上面切换“改动”和“详情”两页。
fn Workspace::panel(
  self : Workspace,
  entity : @ui.Entity[Chat],
  chat : Chat,
  cx : @ui.Context[Workspace],
) -> @ui.Div {
  let tab = (id : String, label : String, value : PanelTab) => {
    segment(
      id,
      label,
      self.panel_tab == value,
      cx.listener((this, _, _, cx) => {
        this.panel_tab = value
        this.sync_diff(cx)
        cx.notify()
      }),
    )
  }
  let content = match self.panel_tab {
    Changes => diff_panel(entity, chat)
    Details => details(chat)
  }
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
    .gap(2.0)
    .h(48.0)
    .pl(12.0)
    .pr(10.0)
    .border_b(1.0)
    .border_color(border)
    .child(tab("tab-changes", "改动", Changes))
    .child(tab("tab-details", "详情", Details))
    .child(@ui.div().flex_1())
    .child(
      icon_button("close-panel", X).on_click(
        cx.listener((this, _, _, cx) => {
          this.panel_open = false
          this.sync_diff(cx)
          cx.notify()
        }),
      ),
    ),
  )
  .child(content)
}

///|
/// 详情页：agent、状态、工作目录、分支、会话、上下文用量。
fn details(chat : Chat) -> @ui.Div {
  let (status, _) = chat.status()
  let usage = usage_text(chat.transcript.usage())
  let page = @ui.div()
    .flex_col()
    .gap(16.0)
    .p(16.0)
    .child(detail("Agent", chat.agent))
    .child(detail("状态", status))
    .child(detail("工作目录", chat.cwd))
  if chat.repo is Repo({ worktree: Some(worktree), .. }) {
    page
    .child(detail("分支", worktree.branch))
    .child(detail("起点", worktree.base))
    |> ignore
  }
  page
  .child(detail("会话", chat.session.unwrap_or("未建立")))
  .child(detail("上下文", if usage.is_empty() { "—" } else { usage }))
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
