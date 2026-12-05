// 和一个 ACP（Agent Client Protocol）agent 对话：agent 作为子进程运行，双方通过
// 它的标准输入输出收发 JSON-RPC 2.0，一行一条消息。
//
// 这一版只用到协议的一小部分：initialize、session/new、session/prompt、
// session/cancel，agent 发来的 session/update 和 session/request_permission。
// 不提供读写文件和终端的能力（initialize 里声明为 false），agent 用自己的工具。

///|
pub let send_action : @ui.Action = @ui.action("chat::send")

///|
/// 聊天窗口的按键：输入框里按回车发送。
pub fn bind_keys(app : @ui.App) -> Unit {
  app.bind_keys([@ui.KeyBinding::new("enter", send_action, context="Chat")])
}

///|
priv enum Phase {
  /// 子进程已启动，正在初始化、建立会话
  Starting
  /// 会话已建立，可以发消息
  Ready
  /// 正在等 agent 回复
  Prompting
  /// 子进程退出，带上退出状态
  Exited(Int32)
  /// 启动或通信失败（原因记在聊天记录里）
  Failed
}

///|
/// 发出去、还没收到回复的请求。
priv enum Pending {
  Initialize
  NewSession
  Prompt
}

///|
priv struct PermissionOption {
  id : String
  name : String
  /// `allow_once`、`allow_always`、`reject_once`、`reject_always`
  kind : String
}

///|
/// agent 发来、等用户选择的权限请求。
priv struct Permission {
  /// 请求的编号，回复时原样带回
  id : Json
  title : String
  options : Array[PermissionOption]
}

///|
/// 聊天视图：和一个 agent 子进程的会话、聊天记录和输入框。
struct Chat {
  mut child : @process.Child?
  cwd : String
  /// agent 的名字和版本（initialize 的回复里带）
  mut agent : String
  mut phase : Phase
  mut session : String?
  mut next_id : Int32
  pending : Map[Int32, Pending]
  transcript : Transcript
  mut permission : Permission?
  /// 会话建立后自动发出的第一条消息
  mut queued : String?
  /// agent 标准错误的最后几行，退出时显示
  stderr_tail : Array[String]
  input : @ui.Entity[@ui.TextInput]
  scroll : @ui.ScrollHandle
  /// agent 回复解析成的 Markdown，按聊天记录里的下标；回复只会在末尾追加
  markdowns : Map[Int32, @markdown.Markdown]
}

///|
/// 启动 agent（`command` 是程序和参数），在 `cwd`（绝对路径）下建立会话。给了
/// `prompt` 时，会话建立后自动发出它。
fn Chat::new(
  cx : @ui.Context[Chat],
  command : Array[String],
  cwd : String,
  prompt? : String,
) -> Chat {
  let chat = {
    child: None,
    cwd,
    agent: command[0],
    phase: Starting,
    session: None,
    next_id: 0,
    pending: Map([]),
    transcript: Transcript::new(),
    permission: None,
    queued: prompt,
    stderr_tail: [],
    input: cx.new_entity(cx => {
      @ui.TextInput::new(cx, placeholder="给 agent 发消息，回车发送", style={
        padding_x: 2.0,
        padding_y: 4.0,
        corner_radius: 0.0,
        border_width: 0.0,
        border_color: @scene.transparent,
        focus_border_color: @scene.transparent,
        background: @scene.transparent,
        text_color: Some(text_primary),
        placeholder_color: text_subtle,
        selection_color: selection,
        caret_color: accent,
      })
    }),
    scroll: @ui.ScrollHandle::new(),
    markdowns: Map([]),
  }
  let child = @process.spawn(command[0], command[1:].to_owned(), cwd~) catch {
    @process.ProcessError(message) => {
      chat.fail(message)
      return chat
    }
  }
  chat.child = Some(child)
  cx.listen(
    child.stdout(),
    (this, bytes, cx) => this.on_line(@utf8.decode_lossy(bytes), cx),
    on_finished=(this, code, cx) => this.on_exit(code, cx),
  )
  cx.listen(child.stderr(), (this, bytes, _) => {
    this.stderr_tail.push(@utf8.decode_lossy(bytes))
    if this.stderr_tail.length() > 20 {
      this.stderr_tail.remove(0) |> ignore
    }
  })
  chat.request(Initialize, "initialize", {
    "protocolVersion": 1,
    "clientCapabilities": {
      "fs": { "readTextFile": false, "writeTextFile": false },
      "terminal": false,
    },
    "clientInfo": { "name": "gpui-mbt agent_chat", "version": "0.1.0" },
  })
  chat
}

///|
pub fn Chat::transcript(self : Chat) -> Transcript {
  self.transcript
}

// ---- 收发 ----

///|
fn Chat::write_message(self : Chat, message : Json) -> Unit {
  guard self.child is Some(child) else { return }
  child.write_line(message.stringify()) catch {
    @process.ProcessError(error) => self.fail("写入 agent 失败：\{error}")
  }
}

///|
fn Chat::request(
  self : Chat,
  kind : Pending,
  name : String,
  params : Json,
) -> Unit {
  let id = self.next_id
  self.next_id += 1
  self.pending.set(id, kind)
  self.write_message({
    "jsonrpc": "2.0",
    "id": Json::number(id.to_double()),
    "method": Json::string(name),
    "params": params,
  })
}

///|
fn Chat::respond(self : Chat, id : Json, result : Json) -> Unit {
  self.write_message({ "jsonrpc": "2.0", "id": id, "result": result })
}

///|
fn Chat::fail(self : Chat, message : String) -> Unit {
  self.phase = Failed
  self.transcript.push(Notice, message)
}

///|
/// agent 标准输出的一行：一条 JSON-RPC 消息。
fn Chat::on_line(self : Chat, line : String, cx : @ui.Context[Chat]) -> Unit {
  let message = @json.parse(line) catch {
    _ => {
      self.transcript.push(
        Notice,
        "agent 输出了无法解析的一行：\{line}",
      )
      cx.notify()
      return
    }
  }
  // 原来就在底部时，新内容进来后继续贴着底部
  let stick = self.scroll.offset() >= self.scroll.max_offset() - 24.0
  let params = field(message, "params").unwrap_or(Json::null())
  match (get_string(message, "method"), field(message, "id")) {
    (Some(name), Some(id)) => self.on_request(id, name, params)
    (Some("session/update"), None) =>
      if field(params, "update") is Some(update) {
        self.transcript.apply(update)
      }
    (None, Some(id)) => self.on_response(id, message)
    _ => ()
  }
  if stick {
    self.scroll.scroll_to(1.0e9)
  }
  cx.notify()
}

///|
fn Chat::on_response(self : Chat, id : Json, message : Json) -> Unit {
  guard id is Number(number, ..) &&
    self.pending.get(number.to_int()) is Some(kind) else {
    return
  }
  self.pending.remove(number.to_int())
  if field(message, "error") is Some(error) {
    let text = get_string(error, "message").unwrap_or(error.stringify())
    match kind {
      Prompt => {
        self.phase = Ready
        self.transcript.push(Notice, "agent 返回错误：\{text}")
      }
      _ => self.fail("agent 返回错误：\{text}")
    }
    return
  }
  let result = field(message, "result").unwrap_or(Json::null())
  match kind {
    Initialize => {
      if field(result, "agentInfo") is Some(info) {
        let name = match get_string(info, "title") {
          Some(title) => title
          None => get_string(info, "name").unwrap_or(self.agent)
        }
        self.agent = match get_string(info, "version") {
          Some(version) => "\{name} \{version}"
          None => name
        }
      }
      self.request(NewSession, "session/new", {
        "cwd": Json::string(self.cwd),
        "mcpServers": [],
      })
    }
    NewSession => {
      self.session = get_string(result, "sessionId")
      self.phase = Ready
      if self.queued is Some(text) {
        self.queued = None
        self.prompt(text)
      }
    }
    Prompt => {
      self.phase = Ready
      match get_string(result, "stopReason") {
        Some("end_turn") => ()
        Some("cancelled") => self.transcript.push(Notice, "已停止")
        Some(reason) => self.transcript.push(Notice, "回复结束：\{reason}")
        None => ()
      }
    }
  }
}

///|
/// agent 发来的请求。只处理权限请求，其余回复“不支持”。
fn Chat::on_request(
  self : Chat,
  id : Json,
  name : String,
  params : Json,
) -> Unit {
  guard name == "session/request_permission" else {
    self.write_message({
      "jsonrpc": "2.0",
      "id": id,
      "error": {
        "code": Json::number(-32601.0),
        "message": Json::string("客户端不支持 \{name}"),
      },
    })
  }
  let title = match field(params, "toolCall") {
    Some(tool) => get_string(tool, "title").unwrap_or("工具调用")
    None => "工具调用"
  }
  let options = get_array(params, "options").map(item => {
    id: get_string(item, "optionId").unwrap_or(""),
    name: get_string(item, "name").unwrap_or(""),
    kind: get_string(item, "kind").unwrap_or(""),
  })
  self.permission = Some({ id, title, options, })
}

///|
fn Chat::on_exit(self : Chat, code : Int32, cx : @ui.Context[Chat]) -> Unit {
  self.phase = Exited(code)
  self.pending.clear()
  self.permission = None
  let message = if code == 0 {
    "agent 已退出"
  } else {
    "agent 异常退出（状态 \{code}）"
  }
  self.transcript.push(Notice, message)
  if code != 0 && !self.stderr_tail.is_empty() {
    self.transcript.push(Notice, self.stderr_tail.join("\n"))
  }
  cx.notify()
}

// ---- 用户操作 ----

///|
fn Chat::prompt(self : Chat, text : String) -> Unit {
  guard self.session is Some(session) else { return }
  self.transcript.push(User, text)
  self.request(Prompt, "session/prompt", {
    "sessionId": Json::string(session),
    "prompt": [{ "type": "text", "text": Json::string(text) }],
  })
  self.phase = Prompting
  self.scroll.scroll_to(1.0e9)
}

///|
/// 发出输入框里的文字并清空输入框。只有空白、或 agent 还没就绪时不发。
fn Chat::send(self : Chat, cx : @ui.Context[Chat]) -> Unit {
  guard self.phase is Ready else { return }
  let app = cx.app()
  let text = self.input.read(app).text().trim().to_owned()
  guard !text.is_empty() else { return }
  self.input.update(app, (input, cx) => input.set_text("", cx))
  self.prompt(text)
  cx.notify()
}

///|
/// 停止当前回复：通知 agent 取消，等着的权限请求按取消回复。
fn Chat::cancel(self : Chat, cx : @ui.Context[Chat]) -> Unit {
  guard self.phase is Prompting && self.session is Some(session) else { return }
  if self.permission is Some(permission) {
    self.respond(permission.id, { "outcome": { "outcome": "cancelled" } })
    self.permission = None
  }
  self.write_message({
    "jsonrpc": "2.0",
    "method": "session/cancel",
    "params": { "sessionId": Json::string(session) },
  })
  cx.notify()
}

///|
fn Chat::choose(
  self : Chat,
  option : PermissionOption,
  cx : @ui.Context[Chat],
) -> Unit {
  guard self.permission is Some(permission) else { return }
  self.respond(permission.id, {
    "outcome": { "outcome": "selected", "optionId": Json::string(option.id) },
  })
  self.transcript.push(Notice, "\{option.name}：\{permission.title}")
  self.permission = None
  cx.notify()
}

// ---- 界面 ----

///|
/// 对话区的状态文字和颜色。
fn Chat::status(self : Chat) -> (String, @scene.Rgba) {
  match self.phase {
    Starting => ("正在连接…", text_subtle)
    Ready => ("就绪", success)
    Prompting => ("回复中…", accent)
    Exited(code) => ("已退出（\{code}）", danger)
    Failed => ("出错", danger)
  }
}

///|
/// 线程标题：第一条用户消息的第一行，还没有时为“新线程”。
fn Chat::title(self : Chat) -> String {
  for entry in self.transcript.entries() {
    if entry.kind is User {
      return first_line(entry.text, 48)
    }
  }
  "新线程"
}

///|
/// 线程在侧栏里的状态：图标、颜色和文字。
fn Chat::thread_state(self : Chat) -> (@icons.IconName, @scene.Rgba, String) {
  if self.permission is Some(_) {
    return (ShieldExclamationPoint, warning, "要审批")
  }
  match self.phase {
    Starting => (LoaderCircle, text_subtle, "连接中")
    Prompting => (LoaderCircle, accent, "运行中")
    Ready =>
      if self.transcript.entries().iter().any(e => e.kind is Agent) {
        (CircleCheck, success, "完成")
      } else {
        (MessageSquare, text_subtle, "")
      }
    Exited(0) => (Circle, text_subtle, "已退出")
    Exited(_) | Failed => (CircleExclamationPoint, danger, "出错")
  }
}

///|
/// `text` 的第一行，超过 `max` 个字符时截断并加省略号。
fn first_line(text : String, max : Int32) -> String {
  let builder = StringBuilder()
  let mut count = 0
  for c in text {
    if c == '\n' {
      break
    }
    if count == max {
      builder.write_char('…')
      break
    }
    builder.write_char(c)
    count += 1
  }
  builder.to_string()
}

///|
fn usage_text(usage : (Double, Double, Double?)?) -> String {
  guard usage is Some((used, size, cost)) else { return "" }
  let k = (v : Double) => "\{(v / 1000.0).round().to_int()}k"
  let base = "上下文 \{k(used)} / \{k(size)}"
  match cost {
    Some(cost) => "\{base} · $\{(cost * 100.0).round() / 100.0}"
    None => base
  }
}

///|
/// 对话内容的最大宽度，窗口更宽时居中。
let content_width : Float = 800.0

///|
pub impl @ui.Render for Chat with fn render(self, window, cx) {
  // 打开窗口就能直接输入
  if window.focused_id() is None {
    self.input.read(cx.app()).focus_handle().focus(window)
  }
  let column = @ui.div()
    .w_full()
    .max_w(content_width)
    .self_center()
    .flex_col()
    .gap(16.0)
    .px(24.0)
    .py(20.0)
  for i, entry in self.transcript.entries() {
    column.child(self.entry_view(i, entry)) |> ignore
  }
  if self.transcript.entries().is_empty() {
    column.child(self.empty_state()) |> ignore
  }
  let root = @ui.div()
    .flex_1()
    .min_h(0.0)
    .flex_col()
    .key_context("Chat")
    .on_action(send_action, cx.handler((this, _, cx) => this.send(cx)))
    .child(
      @ui.div()
      .flex_1()
      .min_h(0.0)
      .flex_col()
      .overflow_y_scroll(self.scroll)
      .child(column),
    )
  if self.permission is Some(permission) {
    root.child(permission_view(permission, cx)) |> ignore
  }
  root.child(self.composer(cx)).into_any()
}

///|
/// 还没有消息时的提示。
fn Chat::empty_state(self : Chat) -> @ui.Div {
  @ui.div()
  .flex_col()
  .items_center()
  .gap(10.0)
  .pt(120.0)
  .text_color(text_subtle)
  .child(@icons.icon(MessageSquare).size(28.0))
  .child(
    @ui.div().text_size(15.0).text_color(text_muted).child("开始一个对话"),
  )
  .child(@ui.div().text_size(12.0).child("工作目录：\{self.cwd}"))
}

///|
/// 输入框卡片：输入框，下面是 agent 名字和发送 / 停止按钮。
fn Chat::composer(self : Chat, cx : @ui.Context[Chat]) -> @ui.Div {
  let button = @ui.div()
    .id("send")
    .flex_none()
    .flex_row()
    .items_center()
    .justify_center()
    .size(30.0)
    .rounded(15.0)
    .text_color(on_accent)
  match self.phase {
    Prompting =>
      button
      .bg(danger)
      .hover(s => s.bg(danger_hover))
      .cursor_pointer()
      .on_click(cx.listener((this, _, _, cx) => this.cancel(cx)))
      .child(@icons.icon(Square).size(12.0))
      |> ignore
    Ready =>
      button
      .bg(accent)
      .hover(s => s.bg(accent_hover))
      .cursor_pointer()
      .on_click(cx.listener((this, _, _, cx) => this.send(cx)))
      .child(@icons.icon(ArrowUp))
      |> ignore
    _ =>
      button
      .bg(surface_hover)
      .text_color(text_subtle)
      .child(@icons.icon(ArrowUp))
      |> ignore
  }
  @ui.div()
  .flex_none()
  .w_full()
  .max_w(content_width)
  .self_center()
  .px(24.0)
  .pt(4.0)
  .pb(20.0)
  .child(
    @ui.div()
    .flex_col()
    .gap(10.0)
    .px(14.0)
    .pt(12.0)
    .pb(10.0)
    .rounded(16.0)
    .bg(surface)
    .border(1.0)
    .border_color(border_strong)
    .child(self.input)
    .child(
      @ui.div()
      .flex_row()
      .items_center()
      .gap(6.0)
      .text_size(12.0)
      .text_color(text_subtle)
      .child(@icons.icon(Cpu).size(14.0))
      .child(@ui.div().flex_1().child(self.agent))
      .child(button),
    ),
  )
}

///|
/// 审批卡：agent 请求权限时显示在输入框上方。
fn permission_view(permission : Permission, cx : @ui.Context[Chat]) -> @ui.Div {
  let buttons = @ui.div().flex_row().gap(8.0)
  for i, option in permission.options {
    let allow = option.kind.has_prefix("allow")
    let button = @ui.div()
      .id("permission-\{i}")
      .px(12.0)
      .py(6.0)
      .rounded(8.0)
      .text_size(13.0)
      .font_weight(600)
      .cursor_pointer()
      .on_click(cx.listener((this, _, _, cx) => this.choose(option, cx)))
      .child(option.name)
    if allow {
      button.bg(accent).text_color(on_accent).hover(s => s.bg(accent_hover))
      |> ignore
    } else {
      button
      .bg(surface_hover)
      .border(1.0)
      .border_color(border_strong)
      .hover(s => s.bg(border_strong))
      |> ignore
    }
    buttons.child(button) |> ignore
  }
  @ui.div()
  .flex_none()
  .w_full()
  .max_w(content_width)
  .self_center()
  .px(24.0)
  .pb(8.0)
  .child(
    @ui.div()
    .flex_col()
    .gap(10.0)
    .p(14.0)
    .rounded(12.0)
    .bg(surface)
    .border(1.0)
    .border_color(warning.opacity(0.45))
    .child(
      @ui.div()
      .flex_row()
      .items_center()
      .gap(6.0)
      .text_size(12.0)
      .font_weight(600)
      .text_color(warning)
      .child(@icons.icon(ShieldExclamationPoint).size(14.0))
      .child("需要审批"),
    )
    .child(@ui.div().text_size(13.0).line_height(20.0).child(permission.title))
    .child(buttons),
  )
}

///|
fn notice(text : String) -> @ui.Div {
  @ui.div()
  .flex_row()
  .justify_center()
  .text_size(12.0)
  .line_height(18.0)
  .text_color(text_subtle)
  .child(text)
}

///|
/// 工具调用状态的颜色和文字。
fn tool_status(status : String) -> (@scene.Rgba, String) {
  match status {
    "completed" => (success, "完成")
    "failed" => (danger, "失败")
    "in_progress" => (accent, "进行中")
    _ => (text_subtle, "等待")
  }
}

///|
/// 第 `index` 条回复的 Markdown：回复变长时只把新来的部分追加进去。
fn Chat::markdown(
  self : Chat,
  index : Int32,
  text : String,
) -> @markdown.Markdown {
  match self.markdowns.get(index) {
    Some(markdown) if markdown.source().length() <= text.length() => {
      let parsed = markdown.source().length()
      if parsed < text.length() {
        markdown.append(text.clamped_view(start=parsed).to_owned())
      }
      markdown
    }
    _ => {
      let markdown = @markdown.Markdown::new(text)
      self.markdowns.set(index, markdown)
      markdown
    }
  }
}

///|
/// 用系统默认的程序打开回复里的链接；只打开网页和邮件地址。
fn open_link(url : String, _window : @ui.Window, _app : @ui.App) -> Unit {
  guard url.has_prefix("https://") ||
    url.has_prefix("http://") ||
    url.has_prefix("mailto:") else {
    return
  }
  (@process.spawn("/usr/bin/open", [url]) catch { _ => return }) |> ignore
}

///|
fn Chat::entry_view(self : Chat, index : Int32, entry : Entry) -> @ui.Div {
  match entry.kind {
    User =>
      @ui.div()
      .flex_row()
      .justify_end()
      .child(
        @ui.div()
        .max_w(600.0)
        .px(14.0)
        .py(10.0)
        .rounded(16.0)
        .bg(surface_hover)
        .line_height(22.0)
        .child(entry.text),
      )
    Agent =>
      @ui.div()
      .id("entry-\{index}")
      .child(
        self
        .markdown(index, entry.text)
        .render(markdown_style, on_link=open_link),
      )
    Thought =>
      @ui.div()
      .flex_row()
      .items_start()
      .gap(8.0)
      .text_size(12.0)
      .line_height(18.0)
      .text_color(text_subtle)
      .child(@ui.div().flex_none().pt(2.0).child(@icons.icon(Brain).size(14.0)))
      // agent 的思考末尾常带空行（omp 以 "\n\n" 结尾），原样显示会多出空白
      .child(@ui.div().flex_1().child(entry.text.trim().to_owned()))
    Tool => {
      let (color, label) = tool_status(entry.status)
      @ui.div()
      .flex_row()
      .items_center()
      .gap(8.0)
      .text_size(13.0)
      .text_color(text_muted)
      .child(@icons.icon(Wrench).size(14.0).text_color(color))
      .child(@ui.div().flex_1().child(entry.text))
      .child(@ui.div().text_size(12.0).text_color(text_subtle).child(label))
    }
    Plan =>
      @ui.div()
      .flex_col()
      .gap(6.0)
      .p(12.0)
      .rounded(10.0)
      .bg(surface)
      .border(1.0)
      .border_color(border)
      .text_size(13.0)
      .child(
        @ui.div()
        .flex_row()
        .items_center()
        .gap(6.0)
        .font_weight(600)
        .child(@icons.icon(ListTodo).size(14.0))
        .child("计划"),
      )
      .child(
        @ui.div().line_height(20.0).text_color(text_muted).child(entry.text),
      )
    Notice => notice(entry.text)
  }
}
