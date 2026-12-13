// 会话设置：agent 给的设置项（ACP 的 `configOptions`：模式、模型、思考强度等）、
// agent 的斜杠命令，以及客户端这边的权限档位。

///|
priv struct ConfigChoice {
  value : String
  name : String
  description : String
}

///|
/// 会话设置项，只认 `select` 类型（`boolean` 类型要客户端声明支持，没有声明）。
priv struct ConfigOption {
  id : String
  name : String
  /// `mode`、`model`、`thought_level`、`model_config`、`speed` 等，可能为空
  category : String
  mut current : String
  choices : Array[ConfigChoice]
  /// 用哪个请求去改
  via : ConfigVia
}

///|
/// 当前值对应的选项；agent 给的当前值不在列表里时用值本身当名字。
fn ConfigOption::current_name(self : ConfigOption) -> String {
  for choice in self.choices {
    if choice.value == self.current {
      return choice.name
    }
  }
  self.current
}

///|
/// 解析 `json` 里的 `configOptions`（`session/new`、`session/set_config_option`
/// 的回复和 `config_option_update` 通知都带完整的一份）；分组的值展开成一个
/// 列表。
fn parse_config_options(json : Json) -> Array[ConfigOption] {
  let out = []
  for item in get_array(json, "configOptions") {
    guard get_string(item, "type") == Some("select") &&
      get_string(item, "id") is Some(id) &&
      get_string(item, "currentValue") is Some(current) else {
      continue
    }
    let choices = []
    let push = (entry : Json) => {
      if get_string(entry, "value") is Some(value) {
        choices.push({
          value,
          name: get_string(entry, "name").unwrap_or(value),
          description: get_string(entry, "description").unwrap_or(""),
        })
      }
    }
    for entry in get_array(item, "options") {
      if field(entry, "group") is Some(_) {
        for choice in get_array(entry, "options") {
          push(choice)
        }
      } else {
        push(entry)
      }
    }
    out.push({
      id,
      name: get_string(item, "name").unwrap_or(id),
      category: get_string(item, "category").unwrap_or(""),
      current,
      choices,
      via: SetOption,
    })
  }
  out
}

///|
/// agent 的斜杠命令（`available_commands_update`）。技能以 `skill:名字` 出现。
priv struct AgentCommand {
  name : String
  description : String
  /// 参数的提示，没有参数时为空
  hint : String
}

///|
fn AgentCommand::is_skill(self : AgentCommand) -> Bool {
  self.name.has_prefix("skill:")
}

///|
fn parse_commands(update : Json) -> Array[AgentCommand] {
  let out = []
  for item in get_array(update, "availableCommands") {
    guard get_string(item, "name") is Some(name) else { continue }
    let hint = match field(item, "input") {
      Some(input) => get_string(input, "hint").unwrap_or("")
      None => ""
    }
    out.push({
      name,
      description: get_string(item, "description").unwrap_or(""),
      hint,
    })
  }
  out
}

///|
/// 权限档位（与 T3 Code 一致）：agent 请求审批时，客户端按档位替用户回复，
/// 或者显示审批卡让用户选。
#derive(Eq)
priv enum PermissionMode {
  /// 每个请求都问用户
  Supervised
  /// 工作目录里的文件编辑自动批准，其余照常问
  AcceptEdits
  /// 全部自动批准
  FullAccess
}

///|
let permission_modes : Array[PermissionMode] = [
  Supervised,
  AcceptEdits,
  FullAccess,
]

///|
fn PermissionMode::label(self : PermissionMode) -> String {
  match self {
    Supervised => "逐项审批"
    AcceptEdits => "自动批准编辑"
    FullAccess => "完全访问"
  }
}

///|
fn PermissionMode::description(self : PermissionMode) -> String {
  match self {
    Supervised => "执行命令、修改文件前都先问你"
    AcceptEdits =>
      "工作目录里的文件修改自动批准，其余照常询问"
    FullAccess => "所有请求自动批准"
  }
}

///|
fn PermissionMode::icon(self : PermissionMode) -> @icons.IconName {
  match self {
    Supervised => Shield
    AcceptEdits => ShieldCheck
    FullAccess => ShieldExclamationPoint
  }
}

///|
fn PermissionMode::color(self : PermissionMode) -> @scene.Rgba {
  match self {
    Supervised => text_muted
    AcceptEdits => accent
    FullAccess => warning
  }
}

///|
/// macOS 上 `/tmp`、`/var`、`/etc` 是指向 `/private` 下的符号链接：agent 报的是
/// 解析过的路径（`/private/tmp/…`），项目目录却可能是用户给的 `/tmp/…`。去掉
/// 这层 `/private`，两种写法才比得上。
fn comparison_path(path : String) -> String {
  guard @host.MACOS else { return @host.slashes(path) }
  for prefix in ["/private/tmp", "/private/var", "/private/etc"] {
    if path == prefix || path.has_prefix(prefix + "/") {
      return path.clamped_view(start="/private".length()).to_owned()
    }
  }
  path
}

///|
/// `path` 在目录 `dir` 里面（含 `dir` 本身）。带 `..` 的路径一律不算，免得
/// 绕出去。
fn path_inside(path : String, dir : String) -> Bool {
  let path = comparison_path(path)
  guard !path.contains("/../") && !path.has_suffix("/..") else { return false }
  let dir = comparison_path(dir)
  guard !dir.is_empty() && !path.is_empty() else { return false }
  let prefix = dir.trim_end(chars="/").to_owned()
  if path == prefix {
    // C: 指向该盘的当前目录，不等于盘符根目录 C:/。
    return !@host.drive_rooted(dir) || prefix.length() > 2
  }
  path.has_prefix(prefix + "/")
}

///|
/// 按权限档位替用户回复审批请求：返回要选的选项，`None` 表示要问用户。`kind`
/// 是工具调用的类别（`edit`、`execute`、`read` 等），`paths` 是它涉及的文件。
/// 只选“允许这一次”，不替用户做“以后都允许”的决定；agent 只给了后者时才选它。
fn auto_approve(
  mode : PermissionMode,
  kind : String,
  paths : Array[String],
  cwd : String,
  options : Array[PermissionOption],
) -> PermissionOption? {
  let allowed = match mode {
    Supervised => false
    FullAccess => true
    AcceptEdits =>
      kind == "edit" &&
      !paths.is_empty() &&
      paths.iter().all(path => path_inside(path, cwd))
  }
  guard allowed else { return None }
  for option in options {
    if option.kind == "allow_once" {
      return Some(option)
    }
  }
  for option in options {
    if option.kind == "allow_always" {
      return Some(option)
    }
  }
  None
}

///|
/// 工具调用的类别、涉及的文件、对文件的改动、参数、输出和子 agent，从
/// `tool_call` / `tool_call_update` 里记下：审批请求里不一定带全。
priv struct ToolMeta {
  mut kind : String
  /// 工具名（omp 带 `name`，比如 `bash`、`task`、`wait`；其它 agent 可能没有）
  mut name : String
  paths : Array[String]
  /// 内容里的 `diff`，一个文件一条
  mut diffs : Array[FileDiff]
  /// 要执行的命令（`rawInput.command`）
  mut command : String?
  /// 其余参数：名字和显示用的值，见 `input_params`
  mut params : Array[(String, String)]
  /// 最新的输出文字，见 `tool_output`
  mut output : String
  /// 派出的子 agent 和各自的进度（omp 的 `task` 工具）
  mut subagents : Array[Subagent]
}

///|
fn ToolMeta::new() -> ToolMeta {
  {
    kind: "",
    name: "",
    paths: [],
    diffs: [],
    command: None,
    params: [],
    output: "",
    subagents: [],
  }
}

///|
/// 把 `tool_call`、`tool_call_update` 或审批请求里的 `toolCall` 并进 `meta`。
/// 协议里更新的 `content` 整份替换；这里只在新内容带 `diff` 时替换改动、带
/// 文字时替换输出，后面只报状态的更新不把它们冲掉。
fn ToolMeta::merge(self : ToolMeta, tool : Json) -> Unit {
  if get_string(tool, "kind") is Some(kind) {
    self.kind = kind
  }
  if get_string(tool, "name") is Some(name) {
    self.name = name
  }
  for location in get_array(tool, "locations") {
    if get_string(location, "path") is Some(path) && !self.paths.contains(path) {
      self.paths.push(path)
    }
  }
  let diffs = parse_diffs(get_array(tool, "content"))
  if !diffs.is_empty() {
    self.diffs = diffs
  }
  if field(tool, "rawInput") is Some(Object(input)) {
    self.command = match input.get("command") {
      Some(String(command)) => Some(command)
      _ => self.command
    }
    if self.name != "task" {
      self.params = input_params(input)
    }
  }
  if tool_output(tool, self.command) is Some(output) {
    self.output = output
  }
  if field(tool, "rawOutput") is Some(raw) &&
    field(raw, "details") is Some(details) &&
    field(details, "progress") is Some(Array(progress)) {
    self.subagents = progress.map(parse_subagent)
  }
}

///|
/// 同一个窗口里的线程共用的选择：新线程沿用用户最近选的设置项和权限档位。
priv struct Preferences {
  /// “agent 编号/设置项编号” → 值：各 agent 的设置项互不影响
  config : Map[String, String]
  mut permission : PermissionMode
}

///|
fn Preferences::new() -> Preferences {
  { config: Map([]), permission: Supervised, }
}
