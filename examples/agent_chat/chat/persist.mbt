// 线程持久化：项目、线程（会话编号、工作目录、worktree）和每轮的用时、前后
// 快照写到 `~/.agent-chat/state.json`。聊天记录不存：恢复的线程第一次用到时启动
// agent，`session/load` 回放会话，再按存下的每轮用时和快照重建轮次和改动。
// 没有发过消息的线程不存。

///|
/// 存下的一轮。
priv struct SavedTurn {
  /// 回复用时（毫秒）
  duration : Double
  /// 发出提示前、回复结束后的快照（tree 的对象名）
  before : String?
  after : String?
}

///|
/// 存下的一个线程。
priv struct SavedThread {
  id : String
  /// 所在项目的路径
  project : String
  cwd : String
  session : String
  /// 用的 agent 的编号；旧文件里没有，按 omp
  agent : String
  /// 自动标题（第一条消息的第一行）
  title : String
  /// 开在 worktree 里时：worktree 的根目录、分支、起点 commit
  worktree : (String, String, String)?
  turns : Array[SavedTurn]
  /// 用户改的标题，优先于自动标题
  custom_title : String?
  pinned : Bool
  archived : Bool
  /// 最后活动的时间（墙钟，毫秒）；没有记录时是 0
  last_active : Double
  /// 后台结束了一轮（或来了审批请求）而用户还没看过
  unread : Bool
  /// 旁聊：它从哪个线程（编号）分出来，和分出来时主线程已有的轮数（恢复时回放
  /// 出来的前这么多轮是主线程的，要藏起来）；不是旁聊时是 `None`
  side : (String, Int32)?
}

///|
priv struct SavedState {
  /// 项目的路径和是否折叠，按侧栏里的顺序
  projects : Array[(String, Bool)]
  threads : Array[SavedThread]
  /// 当前线程的编号
  active : String?
  /// 侧栏的分组方式
  group : GroupMode
  /// 侧栏底部的“已归档”是否展开
  archive_open : Bool
  /// 新线程默认用的 agent（上次选的）；旧文件里没有
  agent : String?
}

///|
fn state_path() -> String {
  "\{data_dir()}/state.json"
}

///|
fn SavedTurn::to_json(self : SavedTurn) -> Json {
  let obj : Map[String, Json] = { "duration": Json::number(self.duration) }
  if self.before is Some(before) {
    obj["before"] = Json::string(before)
  }
  if self.after is Some(after) {
    obj["after"] = Json::string(after)
  }
  Json::object(obj)
}

///|
fn SavedThread::to_json(self : SavedThread) -> Json {
  let obj : Map[String, Json] = {
    "id": Json::string(self.id),
    "project": Json::string(self.project),
    "cwd": Json::string(self.cwd),
    "session": Json::string(self.session),
    "agent": Json::string(self.agent),
    "title": Json::string(self.title),
    "turns": Json::array(self.turns.map(turn => turn.to_json())),
  }
  if self.worktree is Some((root, branch, base)) {
    obj["worktree"] = {
      "root": Json::string(root),
      "branch": Json::string(branch),
      "base": Json::string(base),
    }
  }
  if self.custom_title is Some(title) {
    obj["custom_title"] = Json::string(title)
  }
  if self.pinned {
    obj["pinned"] = Json::boolean(true)
  }
  if self.archived {
    obj["archived"] = Json::boolean(true)
  }
  if self.last_active > 0.0 {
    obj["last_active"] = Json::number(self.last_active)
  }
  if self.unread {
    obj["unread"] = Json::boolean(true)
  }
  if self.side is Some((parent, skip)) {
    obj["side"] = {
      "parent": Json::string(parent),
      "skip": Json::number(skip.to_double()),
    }
  }
  Json::object(obj)
}

///|
fn SavedState::to_json(self : SavedState) -> Json {
  let obj : Map[String, Json] = {
    "version": 1,
    "projects": Json::array(
      self.projects.map(project => {
        "path": Json::string(project.0),
        "collapsed": Json::boolean(project.1),
      }),
    ),
    "threads": Json::array(self.threads.map(thread => thread.to_json())),
    "group": Json::string(self.group.name()),
    "archive_open": Json::boolean(self.archive_open),
  }
  if self.agent is Some(agent) {
    obj["agent"] = Json::string(agent)
  }
  if self.active is Some(active) {
    obj["active"] = Json::string(active)
  }
  Json::object(obj)
}

///|
/// 缺了必需字段的线程跳过。
fn parse_thread(json : Json) -> SavedThread? {
  guard get_string(json, "id") is Some(id) &&
    get_string(json, "project") is Some(project) &&
    get_string(json, "cwd") is Some(cwd) &&
    get_string(json, "session") is Some(session) else {
    return None
  }
  let worktree = match field(json, "worktree") {
    Some(w) =>
      match
        (get_string(w, "root"), get_string(w, "branch"), get_string(w, "base")) {
        (Some(root), Some(branch), Some(base)) => Some((root, branch, base))
        _ => None
      }
    None => None
  }
  Some({
    id,
    project,
    cwd,
    session,
    agent: get_string(json, "agent").unwrap_or(default_agent_id),
    title: get_string(json, "title").unwrap_or("新线程"),
    worktree,
    turns: get_array(json, "turns").map(turn => {
      duration: get_number(turn, "duration").unwrap_or(0.0),
      before: get_string(turn, "before"),
      after: get_string(turn, "after"),
    }),
    custom_title: get_string(json, "custom_title"),
    pinned: field(json, "pinned") is Some(True),
    archived: field(json, "archived") is Some(True),
    last_active: get_number(json, "last_active").unwrap_or(0.0),
    unread: field(json, "unread") is Some(True),
    side: match field(json, "side") {
      Some(side) =>
        match (get_string(side, "parent"), get_number(side, "skip")) {
          (Some(parent), Some(skip)) => Some((parent, skip.to_int()))
          _ => None
        }
      None => None
    },
  })
}

///|
fn parse_state(json : Json) -> SavedState {
  {
    projects: get_array(json, "projects").filter_map(project => {
      guard get_string(project, "path") is Some(path) else { None }
      Some((path, field(project, "collapsed") is Some(True)))
    }),
    threads: get_array(json, "threads").filter_map(parse_thread),
    active: get_string(json, "active"),
    group: GroupMode::parse(get_string(json, "group")),
    archive_open: field(json, "archive_open") is Some(True),
    agent: get_string(json, "agent"),
  }
}

///|
/// 读 `state.json`；没有或者读不懂时返回 `None`。
fn load_state() -> SavedState? {
  let text = @fs.read_file_to_string(state_path()) catch { _ => return None }
  let json = @json.parse(text) catch { _ => return None }
  Some(parse_state(json))
}

///|
#borrow(from, to)
extern "C" fn rename_ffi(from : Bytes, to : Bytes) -> Int32 = "agent_chat_rename"

///|
fn c_path(path : String) -> Bytes {
  let out = Buffer()
  out.write_bytesview(@utf8.encode(path))
  out.write_byte(b'\x00')
  out.to_bytes()
}

///|
/// 写 `state.json`：先写临时文件再改名替换，写到一半退出也不会留下半个文件。
/// 写不了时放弃（下次再存）。
fn save_state(state : SavedState) -> Unit {
  let dir = data_dir()
  if !@fs.path_exists(dir) {
    @fs.create_dir(dir) catch {
      _ => return
    }
  }
  let path = state_path()
  let tmp = "\{path}.tmp"
  @fs.write_string_to_file(tmp, state.to_json().stringify(indent=2)) catch {
    _ => return
  }
  rename_ffi(c_path(tmp), c_path(path)) |> ignore
}

///|
/// 线程要存的内容（`project` 是所在项目的路径）；还没有会话或者没发过消息时
/// 是 `None`。恢复的线程回放完之前沿用存下的轮次。
fn Chat::saved(self : Chat, project : String) -> SavedThread? {
  guard self.session is Some(session) else { return None }
  let turns = if self.replay is Apply || self.transcript.turns().is_empty() {
    self.saved_turns
  } else {
    let turns = []
    for t, turn in self.transcript.turns() {
      let (before, after) = if t < self.turn_git.length() {
        (self.turn_git[t].before, self.turn_git[t].after)
      } else {
        (None, None)
      }
      turns.push({ duration: turn.duration.unwrap_or(0.0), before, after, })
    }
    turns
  }
  guard !turns.is_empty() else { return None }
  let worktree = match self.repo {
    Repo({ root, worktree: Some(worktree), .. }) =>
      Some((root, worktree.branch, worktree.base))
    _ => None
  }
  Some({
    id: self.thread_id,
    project,
    cwd: self.cwd,
    session,
    agent: self.agent_spec.id,
    title: self.title(),
    worktree,
    turns,
    custom_title: None,
    pinned: false,
    archived: false,
    last_active: 0.0,
    unread: false,
    side: self.side.map(side => (side.parent, side.skip)),
  })
}
