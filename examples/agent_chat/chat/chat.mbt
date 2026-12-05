// 和一个 ACP（Agent Client Protocol）agent 对话：agent 作为子进程运行，双方通过
// 它的标准输入输出收发 JSON-RPC 2.0，一行一条消息。
//
// 这一版只用到协议的一小部分：initialize、session/new、session/prompt、
// session/cancel，agent 发来的 session/update 和 session/request_permission。
// 不提供读写文件和终端的能力（initialize 里声明为 false），agent 用自己的工具。

///|
/// 窗口背景色。
pub let background : @scene.Rgba = @scene.rgb(0xF8FAFCU)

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
}

///|
/// 启动 agent（`command` 是程序和参数），在 `cwd`（绝对路径）下建立会话。给了
/// `prompt` 时，会话建立后自动发出它。
pub fn Chat::new(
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
      @ui.TextInput::new(cx, placeholder="给 agent 发消息，回车发送")
    }),
    scroll: @ui.ScrollHandle::new(),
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
fn Chat::status(self : Chat) -> (String, UInt32) {
  match self.phase {
    Starting => ("正在连接…", 0x94A3B8U)
    Ready => ("就绪", 0x16A34AU)
    Prompting => ("回复中…", 0x2563EBU)
    Exited(code) => ("已退出（\{code}）", 0xDC2626U)
    Failed => ("出错", 0xDC2626U)
  }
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
pub impl @ui.Render for Chat with fn render(self, window, cx) {
  // 打开窗口就能直接输入
  if window.focused_id() is None {
    self.input.read(cx.app()).focus_handle().focus(window)
  }
  let (status, status_color) = self.status()
  let header = @ui.div()
    .flex_none()
    .flex_row()
    .items_center()
    .gap(10.0)
    .px(20.0)
    .py(12.0)
    .border_b(1.0)
    .border_color(@scene.rgb(0xE2E8F0U))
    .bg(@scene.rgb(0xFFFFFFU))
    .child(@ui.div().font_weight(700).child(self.agent))
    .child(
      @ui.div()
      .flex_row()
      .items_center()
      .gap(6.0)
      .text_size(12.0)
      .text_color(@scene.rgb(status_color))
      .child(@ui.div().size(8.0).rounded(4.0).bg(@scene.rgb(status_color)))
      .child(status),
    )
    .child(@ui.div().flex_1())
    .child(
      @ui.div()
      .text_size(12.0)
      .text_color(@scene.rgb(0x64748BU))
      .child(usage_text(self.transcript.usage())),
    )
  let list = @ui.div()
    .flex_1()
    .min_h(0.0)
    .flex_col()
    .gap(12.0)
    .px(20.0)
    .py(16.0)
    .overflow_y_scroll(self.scroll)
  for entry in self.transcript.entries() {
    list.child(entry_view(entry)) |> ignore
  }
  if self.transcript.entries().is_empty() {
    list.child(notice("工作目录：\{self.cwd}")) |> ignore
  }
  let root = @ui.div()
    .size_full()
    .flex_col()
    .bg(background)
    .text_color(@scene.rgb(0x0F172AU))
    .key_context("Chat")
    .on_action(send_action, cx.handler((this, _, cx) => this.send(cx)))
    .child(header)
    .child(list)
  if self.permission is Some(permission) {
    root.child(permission_view(permission, cx)) |> ignore
  }
  root.child(self.composer(cx)).into_any()
}

///|
/// 输入框和发送 / 停止按钮。
fn Chat::composer(self : Chat, cx : @ui.Context[Chat]) -> @ui.Div {
  let prompting = self.phase is Prompting
  let ready = self.phase is Ready
  let button = @ui.div()
    .id("send")
    .flex_none()
    .px(16.0)
    .py(7.0)
    .rounded(8.0)
    .font_weight(600)
    .text_color(@scene.rgb(0xFFFFFFU))
  @ui.div()
  .flex_none()
  .flex_row()
  .items_center()
  .gap(8.0)
  .px(20.0)
  .py(12.0)
  .border_t(1.0)
  .border_color(@scene.rgb(0xE2E8F0U))
  .bg(@scene.rgb(0xFFFFFFU))
  .child(@ui.div().flex_1().child(self.input))
  .child(
    if prompting {
      button
      .bg(@scene.rgb(0xDC2626U))
      .hover(s => s.bg(@scene.rgb(0xB91C1CU)))
      .cursor_pointer()
      .on_click(cx.listener((this, _, _, cx) => this.cancel(cx)))
      .child("停止")
    } else if ready {
      button
      .bg(@scene.rgb(0x2563EBU))
      .hover(s => s.bg(@scene.rgb(0x1D4ED8U)))
      .cursor_pointer()
      .on_click(cx.listener((this, _, _, cx) => this.send(cx)))
      .child("发送")
    } else {
      button.bg(@scene.rgb(0xCBD5E1U)).child("发送")
    },
  )
}

///|
fn permission_view(permission : Permission, cx : @ui.Context[Chat]) -> @ui.Div {
  let buttons = @ui.div().flex_row().gap(8.0)
  for i, option in permission.options {
    let allow = option.kind.has_prefix("allow")
    buttons.child(
      @ui.div()
      .id("permission-\{i}")
      .px(12.0)
      .py(6.0)
      .rounded(6.0)
      .text_size(13.0)
      .font_weight(600)
      .cursor_pointer()
      .bg(@scene.rgb(if allow { 0x16A34AU } else { 0xFFFFFFU }))
      .text_color(@scene.rgb(if allow { 0xFFFFFFU } else { 0x334155U }))
      .border(1.0)
      .border_color(@scene.rgb(if allow { 0x16A34AU } else { 0xCBD5E1U }))
      .on_click(cx.listener((this, _, _, cx) => this.choose(option, cx)))
      .child(option.name),
    )
    |> ignore
  }
  @ui.div()
  .flex_none()
  .flex_col()
  .gap(8.0)
  .mx(20.0)
  .mb(8.0)
  .p(12.0)
  .rounded(8.0)
  .bg(@scene.rgb(0xFFFBEBU))
  .border(1.0)
  .border_color(@scene.rgb(0xFCD34DU))
  .child(
    @ui.div().text_size(13.0).child("agent 请求权限：\{permission.title}"),
  )
  .child(buttons)
}

///|
fn notice(text : String) -> @ui.Div {
  @ui.div()
  .flex_row()
  .justify_center()
  .text_size(12.0)
  .text_color(@scene.rgb(0x94A3B8U))
  .child(text)
}

///|
fn entry_view(entry : Entry) -> @ui.Div {
  match entry.kind {
    User =>
      @ui.div()
      .flex_row()
      .justify_end()
      .child(
        @ui.div()
        .max_w(560.0)
        .px(14.0)
        .py(10.0)
        .rounded(12.0)
        .bg(@scene.rgb(0x2563EBU))
        .text_color(@scene.rgb(0xFFFFFFU))
        .line_height(22.0)
        .child(entry.text),
      )
    Agent => @ui.div().line_height(22.0).child(entry.text)
    Thought =>
      @ui.div()
      .text_size(12.0)
      .line_height(18.0)
      .text_color(@scene.rgb(0x94A3B8U))
      .child("思考：\{entry.text}")
    Tool => {
      let color = match entry.status {
        "completed" => 0x16A34AU
        "failed" => 0xDC2626U
        "in_progress" => 0x2563EBU
        _ => 0x94A3B8U
      }
      @ui.div()
      .flex_row()
      .items_center()
      .gap(8.0)
      .px(12.0)
      .py(8.0)
      .rounded(8.0)
      .bg(@scene.rgb(0xF1F5F9U))
      .text_size(13.0)
      .child(@ui.div().size(8.0).flex_none().rounded(4.0).bg(@scene.rgb(color)))
      .child(@ui.div().flex_1().child(entry.text))
      .child(@ui.div().text_color(@scene.rgb(0x64748BU)).child(entry.status))
    }
    Plan =>
      @ui.div()
      .px(12.0)
      .py(8.0)
      .rounded(8.0)
      .border(1.0)
      .border_color(@scene.rgb(0xE2E8F0U))
      .text_size(13.0)
      .line_height(20.0)
      .child("计划\n\{entry.text}")
    Notice => notice(entry.text)
  }
}
