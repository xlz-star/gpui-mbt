// 内置的 ACP agent：每个线程可以挑一个。agent 是一条启动命令，加上判断本机装没装
// 的程序名。Claude Code 和 Codex 自己不讲 ACP，经 npm 上的适配器（`npx -y <包>`）
// 连接，用 CLI 已有的登录；OpenCode 和 omp 原生支持 ACP。

///|
/// 一个内置的 agent。
priv struct AgentSpec {
  /// 存进 state.json 的编号
  id : String
  /// 界面上的名字
  name : String
  /// 启动命令（程序和参数）
  command : Array[String]
  /// 要在 PATH 里找得到的程序，缺哪个这个 agent 就不能用
  needs : Array[String]
  /// 没登录时让用户在终端里做的事
  login : String
  /// 启动时检测到缺的程序，空表示可用，见 `detect_agents`
  mut missing : Array[String]
}

///|
/// 默认的 agent 编号：旧的 state.json 和没选过时用它。
let default_agent_id : String = "omp"

///|
/// 内置的 agent，按菜单里的顺序。`omp_command` 是 omp 的启动命令。
fn builtin_agents(omp_command : Array[String]) -> Array[AgentSpec] {
  [
    {
      id: "omp",
      name: "omp",
      command: omp_command,
      needs: [omp_command[0]],
      login: "在终端里运行 `omp`，按提示登录",
      missing: [],
    },
    {
      id: "claude",
      name: "Claude Code",
      command: ["npx", "-y", "@agentclientprotocol/claude-agent-acp"],
      needs: ["npx", "claude"],
      login: "在终端里运行 `claude`，按提示登录",
      missing: [],
    },
    {
      id: "codex",
      name: "Codex",
      command: ["npx", "-y", "@agentclientprotocol/codex-acp"],
      needs: ["npx", "codex"],
      login: "在终端里运行 `codex login`，按提示登录",
      missing: [],
    },
    {
      id: "opencode",
      name: "OpenCode",
      command: ["opencode", "acp"],
      needs: ["opencode"],
      login: "在终端里运行 `opencode auth login`，按提示登录",
      missing: [],
    },
  ]
}

///|
/// 在 `path`（冒号分隔的目录）里找程序 `name`，返回完整路径；`name` 带斜杠时
/// 直接看它在不在。`exists` 判断一个路径在不在。
fn find_program(
  name : String,
  path : String,
  exists : (String) -> Bool,
) -> String? {
  if name.contains("/") {
    return if exists(name) { Some(name) } else { None }
  }
  for dir in path.split(":") {
    guard dir.length() > 0 else { continue }
    let candidate = "\{dir}/\{name}"
    if exists(candidate) {
      return Some(candidate)
    }
  }
  None
}

///|
/// 检测各 agent 缺哪些程序，在 PATH 里找（只查文件在不在，不启动任何进程，
/// 耗时可以忽略，不用放到后台）。要在 PATH 换成登录 shell 的之后调用。
fn detect_agents(
  agents : Array[AgentSpec],
  path : String,
  exists : (String) -> Bool,
) -> Unit {
  for agent in agents {
    agent.missing = agent.needs.filter(name => {
      find_program(name, path, exists) is None
    })
  }
}

///|
fn AgentSpec::available(self : AgentSpec) -> Bool {
  !self.command.is_empty() && self.missing.is_empty()
}

///|
/// 缺的程序对应的安装提示。
fn program_hint(name : String) -> String {
  match name {
    "npx" => "Node.js（npx）"
    "claude" => "Claude Code CLI"
    "codex" => "Codex CLI"
    "opencode" => "OpenCode"
    "omp" => "omp"
    other => other
  }
}

///|
/// 不能用的原因（一句完整的话），可用时为空。
fn AgentSpec::unavailable(self : AgentSpec) -> String {
  if self.command.is_empty() {
    return "这个版本不认识 agent「\{self.id}」"
  }
  if self.missing.is_empty() {
    return ""
  }
  let names = self.missing.map(name => "`\{name}`").join("、")
  "\{self.name} 不能用：没有找到 \{names}，请先安装 \{self.missing.map(program_hint).join("、")}"
}

///|
/// 编号对应的 agent。
fn find_agent(agents : Array[AgentSpec], id : String) -> AgentSpec? {
  for agent in agents {
    if agent.id == id {
      return Some(agent)
    }
  }
  None
}

///|
/// 新线程默认用的 agent：上次选的（还能用时），否则第一个能用的，一个都不能
/// 用时是默认的 omp（启动时再报错）。
fn pick_default_agent(agents : Array[AgentSpec], saved : String?) -> String {
  if saved is Some(id) &&
    find_agent(agents, id) is Some(agent) &&
    agent.available() {
    return id
  }
  for agent in agents {
    if agent.available() {
      return agent.id
    }
  }
  default_agent_id
}

///|
/// 启动这么久（毫秒）还没有响应，状态里提一句可能在下载。
let startup_hint_delay : Double = 5000.0

///|
/// 启动这么久（毫秒）还没有响应时，在聊天记录里提示一次。
let startup_timeout : Double = 90000.0

///|
/// 启动中的状态文字。经 `npx` 启动的适配器第一次要下载，可能要一分钟：启动
/// 慢了（`slow`，见 `startup_hint_delay`）才加上这句。
fn AgentSpec::starting_text(self : AgentSpec, slow : Bool) -> String {
  if slow && self.command[0] == "npx" {
    "正在启动 \{self.name}（可能在下载适配器）…"
  } else {
    "正在启动 \{self.name}…"
  }
}

///|
/// agent 返回的错误是不是“没登录”：ACP 用 -32000 表示要认证，各适配器的说法
/// 不一，文字也认一下。
fn is_auth_error(code : Double?, message : String) -> Bool {
  if code == Some(-32000.0) {
    return true
  }
  let text = message.to_lower()
  text.contains("authentication required") ||
  text.contains("auth_required") ||
  text.contains("not logged in") ||
  text.contains("please log in") ||
  text.contains("please run /login") ||
  text.contains("invalid api key") ||
  text.contains("unauthorized")
}

///|
/// 没登录时显示的说明。
fn AgentSpec::login_notice(self : AgentSpec) -> String {
  "\{self.name} 还没有登录：\{self.login}，登录后重新发送；还不行的话重新开一个线程"
}

///|
/// 启动超时的说明。
fn AgentSpec::startup_stalled(self : AgentSpec, timeout : Double) -> String {
  let seconds = (timeout / 1000.0).to_int()
  let download = if self.command[0] == "npx" {
    "第一次运行要下载适配器；"
  } else {
    ""
  }
  "\{self.name} 启动超过 \{seconds} 秒还没有响应。\{download}一直没有反应时，在终端里手动运行 `\{self.command.join(" ")}` 看看哪里出错"
}

///|
/// 不认识的 agent（state.json 里的编号这个版本里没有）：没有启动命令，线程
/// 只能看，不能启动。
fn AgentSpec::unknown(id : String) -> AgentSpec {
  { id, name: id, command: [], needs: [], login: "", missing: [], }
}
