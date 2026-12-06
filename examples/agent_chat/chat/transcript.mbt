///|
/// 聊天记录里一条的类别。
#derive(Eq, Debug)
pub(all) enum EntryKind {
  /// 用户发出的提示
  User
  /// agent 的回复正文
  Agent
  /// agent 的思考过程
  Thought
  /// 工具调用：`text` 是标题，`status` 是状态
  Tool
  /// agent 的计划：`text` 每行一项
  Plan
  /// 界面自己加的说明（出错、停止等）
  Notice
}

///|
#derive(Eq, Debug)
pub(all) struct Entry {
  kind : EntryKind
  /// agent 给的编号：回复和思考是 `messageId`，工具调用是 `toolCallId`
  key : String
  mut text : String
  mut status : String
}

///|
/// 一轮对话：从用户发出提示到 agent 回复结束。
pub struct Turn {
  /// 用户提示在聊天记录里的下标
  start : Int32
  /// 发出提示的时间（毫秒）
  started_at : Double
  /// 回复用了多久（毫秒），回复结束前是 `None`
  mut duration : Double?
}

///|
/// 一个会话的聊天记录：把 ACP 的 `session/update` 合并成一条条记录。
struct Transcript {
  entries : Array[Entry]
  turns : Array[Turn]
  /// 上下文用量：（已用 token，上限，累计花费，单位美元）
  mut usage : (Double, Double, Double?)?
  /// 用户消息带的附件，按记录下标：本地文件的路径；回放出来的是文件名，图片
  /// 只有“图片”两个字（回放里只有图片数据，没有路径）
  attachments : Map[Int32, Array[String]]
}

///|
pub fn Transcript::new() -> Transcript {
  { entries: [], turns: [], usage: None, attachments: Map([]), }
}

///|
pub fn Transcript::entries(self : Transcript) -> ArrayView[Entry] {
  self.entries[:]
}

///|
pub fn Transcript::usage(self : Transcript) -> (Double, Double, Double?)? {
  self.usage
}

///|
/// 第 `index` 条用户消息加上附件。
pub fn Transcript::attach(
  self : Transcript,
  index : Int32,
  paths : Array[String],
) -> Unit {
  guard !paths.is_empty() else { return }
  self.attachments.get_or_init(index, () => []).append(paths)
}

///|
/// 第 `index` 条用户消息的附件。
pub fn Transcript::attachments(
  self : Transcript,
  index : Int32,
) -> ArrayView[String] {
  match self.attachments.get(index) {
    Some(paths) => paths[:]
    None => [][:]
  }
}

///|
/// 追加一条（界面的说明，或者不开启新一轮的用户提示）。
pub fn Transcript::push(
  self : Transcript,
  kind : EntryKind,
  text : String,
) -> Unit {
  self.entries.push({ kind, key: "", text, status: "", })
}

///|
pub fn Transcript::turns(self : Transcript) -> ArrayView[Turn] {
  self.turns[:]
}

///|
/// 用户在 `now`（毫秒）发出提示，开始新的一轮。
pub fn Transcript::start_turn(
  self : Transcript,
  text : String,
  now : Double,
) -> Unit {
  self.turns.push({
    start: self.entries.length(),
    started_at: now,
    duration: None,
  })
  self.push(User, text)
}

///|
/// 当前一轮在 `now`（毫秒）结束；已经结束或者没有开始过时什么都不做。
pub fn Transcript::finish_turn(self : Transcript, now : Double) -> Unit {
  if self.turns.last() is Some(turn) && turn.duration is None {
    turn.duration = Some(now - turn.started_at)
  }
}

///|
/// 第 `turn` 轮里 agent 一侧的记录：[用户提示的下一条, 下一轮的用户提示)。
pub fn Transcript::turn_range(
  self : Transcript,
  turn : Int32,
) -> (Int32, Int32) {
  let end = if turn + 1 < self.turns.length() {
    self.turns[turn + 1].start
  } else {
    self.entries.length()
  }
  (self.turns[turn].start + 1, end)
}

///|
/// 第 `turn` 轮的最后一条回复；没有回复时返回 `None`。
pub fn Transcript::answer(self : Transcript, turn : Int32) -> Int32? {
  let (start, end) = self.turn_range(turn)
  for i = end - 1; i >= start; i = i - 1 {
    if self.entries[i].kind == Agent {
      return Some(i)
    }
  }
  None
}

///|
/// 第 `index` 条是不是工作过程（`answer` 是这一轮的最后一条回复）：思考、工具
/// 调用、计划，和最后一条之前的回复。回复结束后这些折成一行；界面的说明不折。
pub fn Transcript::is_work(
  self : Transcript,
  index : Int32,
  answer : Int32?,
) -> Bool {
  match self.entries[index].kind {
    Thought | Tool | Plan => true
    Agent => answer != Some(index)
    User | Notice => false
  }
}

///|
/// `json` 是对象时取它的字段 `key`。
fn field(json : Json, key : String) -> Json? {
  if json is Object(obj) {
    obj.get(key)
  } else {
    None
  }
}

///|
/// `json` 的字段 `key`，是字符串时返回它。
fn get_string(json : Json, key : String) -> String? {
  if field(json, key) is Some(String(s)) {
    Some(s)
  } else {
    None
  }
}

///|
fn get_number(json : Json, key : String) -> Double? {
  if field(json, key) is Some(Number(n, ..)) {
    Some(n)
  } else {
    None
  }
}

///|
/// `json` 的字段 `key`，是数组时返回它，否则返回空数组。
fn get_array(json : Json, key : String) -> Array[Json] {
  if field(json, key) is Some(Array(items)) {
    items
  } else {
    []
  }
}

///|
/// 合并一条 `session/update` 通知里的 `update`。不认识的更新忽略。
pub fn Transcript::apply(self : Transcript, update : Json) -> Unit {
  let key = (field : String) => get_string(update, field).unwrap_or("")
  match key("sessionUpdate") {
    "agent_message_chunk" => self.append_chunk(Agent, key("messageId"), update)
    "agent_thought_chunk" =>
      self.append_chunk(Thought, key("messageId"), update)
    "user_message_chunk" => self.append_chunk(User, key("messageId"), update)
    "tool_call" => {
      let entry = self.tool(key("toolCallId"))
      // Codex 的适配器开头给的标题是空串，等后面的更新补上
      if get_string(update, "title") is Some(title) && !title.is_empty() {
        entry.text = title
      }
      entry.status = get_string(update, "status").unwrap_or("pending")
    }
    "tool_call_update" => {
      let entry = self.tool(key("toolCallId"))
      if get_string(update, "title") is Some(title) && !title.is_empty() {
        entry.text = title
      }
      if get_string(update, "status") is Some(status) {
        entry.status = status
      }
    }
    "plan" => self.set_plan(update)
    "usage_update" =>
      if get_number(update, "used") is Some(used) &&
        get_number(update, "size") is Some(size) {
        let cost = match field(update, "cost") {
          Some(cost) => get_number(cost, "amount")
          None => None
        }
        self.usage = Some((used, size, cost))
      }
    _ => ()
  }
}

///|
/// `session/load` 回放的一条更新：用户消息开始新的一轮（同一条消息的后续片段
/// 接在后面），其余同 `apply`。回放完调用 `finish_replay`。
pub fn Transcript::replay(self : Transcript, update : Json) -> Unit {
  guard get_string(update, "sessionUpdate") == Some("user_message_chunk") else {
    self.apply(update)
  }
  guard field(update, "content") is Some(content) else { return }
  // 用户消息里的图片和文件链接记成附件，挂在这条消息上
  match get_string(content, "type") {
    Some("image") | Some("resource_link") | Some("resource") => {
      if self.entries.last() is Some(last) && last.kind == User {
        let label = match get_string(content, "name") {
          Some(name) => name
          None => "图片"
        }
        // 正文里 `@路径` 引用的文件也作为链接发过，不重复显示
        if !last.text.contains("@\{label}") {
          self.attach(self.entries.length() - 1, [label])
        }
      }
      return
    }
    _ => ()
  }
  guard get_string(content, "type") == Some("text") &&
    get_string(content, "text") is Some(text) else {
    return
  }
  let key = get_string(update, "messageId").unwrap_or("")
  match (self.entries.last(), self.turns.last()) {
    (Some(last), Some(turn)) if last.kind == User &&
      last.key == key &&
      turn.start == self.entries.length() - 1 => last.text = last.text + text
    _ => {
      self.turns.push({
        start: self.entries.length(),
        started_at: 0.0,
        duration: None,
      })
      self.entries.push({ kind: User, key, text, status: "", })
    }
  }
}

///|
/// 回放结束：回放出来的第 `i` 轮按 `durations[i]`（毫秒）结束，没有的按 0。
pub fn Transcript::finish_replay(
  self : Transcript,
  durations : Array[Double],
) -> Unit {
  for i, turn in self.turns {
    if turn.duration is None {
      turn.duration = Some(
        if i < durations.length() {
          durations[i]
        } else {
          0.0
        },
      )
    }
  }
}

///|
/// 去掉前 `count` 轮和它们的记录：旁聊的会话是从主线程分叉出来的，`session/load`
/// 回放时前面是主线程的轮次，不属于旁聊。剩下的轮次的 `start` 和附件的下标跟着
/// 前移，第一轮之前的界面说明留着。
fn Transcript::drop_turns(self : Transcript, count : Int32) -> Unit {
  let count = count.min(self.turns.length())
  guard count > 0 else { return }
  let from = self.turns[0].start
  let to = if count < self.turns.length() {
    self.turns[count].start
  } else {
    self.entries.length()
  }
  let removed = to - from
  let entries = [..self.entries[:from], ..self.entries[to:]]
  self.entries.clear()
  self.entries.append(entries)
  let turns = self.turns[count:].map(turn => {
    start: turn.start - removed,
    started_at: turn.started_at,
    duration: turn.duration,
  })
  self.turns.clear()
  self.turns.append(turns)
  let attachments : Map[Int32, Array[String]] = Map([])
  for index, paths in self.attachments {
    if index < from {
      attachments.set(index, paths)
    } else if index >= to {
      attachments.set(index - removed, paths)
    }
  }
  self.attachments.clear()
  for index, paths in attachments {
    self.attachments.set(index, paths)
  }
}

///|
/// 复制一份：记录、轮次、附件和用量各自独立。分叉出来的线程在这份上接着写，
/// 不能影响原来的线程。
fn Transcript::copy(self : Transcript) -> Transcript {
  let attachments : Map[Int32, Array[String]] = Map([])
  for index, paths in self.attachments {
    attachments.set(index, paths.copy())
  }
  {
    entries: self.entries.map(entry => {
      kind: entry.kind,
      key: entry.key,
      text: entry.text,
      status: entry.status,
    }),
    turns: self.turns.map(turn => {
      start: turn.start,
      started_at: turn.started_at,
      duration: turn.duration,
    }),
    usage: self.usage,
    attachments,
  }
}

///|
/// 把一段文字接到同类、同编号的最后一条后面，否则另起一条。只处理文字内容。
fn Transcript::append_chunk(
  self : Transcript,
  kind : EntryKind,
  key : String,
  update : Json,
) -> Unit {
  guard field(update, "content") is Some(content) &&
    get_string(content, "type") == Some("text") &&
    get_string(content, "text") is Some(text) else {
    return
  }
  match self.entries.last() {
    Some(last) if last.kind == kind && last.key == key =>
      last.text = last.text + text
    _ => self.entries.push({ kind, key, text, status: "", })
  }
}

///|
/// 编号为 `id` 的工具调用，没有就新建一条。
fn Transcript::tool(self : Transcript, id : String) -> Entry {
  for entry in self.entries {
    if entry.kind == Tool && entry.key == id {
      return entry
    }
  }
  let entry = { kind: Tool, key: id, text: "工具调用", status: "pending", }
  self.entries.push(entry)
  entry
}

///|
/// 计划每次整份发来：这一轮已有计划时原地替换，否则追加。
fn Transcript::set_plan(self : Transcript, update : Json) -> Unit {
  let lines = []
  for item in get_array(update, "entries") {
    let mark = match get_string(item, "status") {
      Some("completed") => "✓"
      Some("in_progress") => "▸"
      _ => "○"
    }
    lines.push("\{mark} \{get_string(item, "content").unwrap_or("")}")
  }
  let text = lines.join("\n")
  let from = match self.turns.last() {
    Some(turn) => turn.start
    None => 0
  }
  for entry in self.entries[from:] {
    if entry.kind == Plan {
      entry.text = text
      return
    }
  }
  self.entries.push({ kind: Plan, key: "plan", text, status: "", })
}
