// 适配器和各家 agent 的方言：协议里的几处旧写法和扩展，统一成界面用的形状。
//
// - 旧协议用 `modes` / `models` 字段、`session/set_mode` / `session/set_model`
//   请求描述模式和模型，新协议用 `configOptions`；agent 只给旧写法时（或者两种都
//   给，但 `configOptions` 里缺了模式 / 模型）转成设置项
// - Codex 的适配器把重连、系统错误放在 `session_info_update` 的 `_meta.codex` 里

///|
/// 设置项用哪个请求去改。
priv enum ConfigVia {
  /// `session/set_config_option`
  SetOption
  /// 旧协议的 `session/set_mode`
  SetMode
  /// 旧协议的 `session/set_model`
  SetModel
}

///|
/// 旧协议里的 `modes` / `models`，转成设置项；`existing`（`configOptions`）里
/// 已经有同类（`mode`、`model`）的不重复。
fn parse_legacy_options(
  json : Json,
  existing : Array[ConfigOption],
) -> Array[ConfigOption] {
  let out = []
  let has = (category : String) => {
    existing.iter().any(option => option.category == category)
  }
  if !has("mode") && field(json, "modes") is Some(modes) {
    let choices = get_array(modes, "availableModes").filter_map(item => {
      guard get_string(item, "id") is Some(value) else { None }
      Some({
        value,
        name: get_string(item, "name").unwrap_or(value),
        description: get_string(item, "description").unwrap_or(""),
      })
    })
    if get_string(modes, "currentModeId") is Some(current) &&
      !choices.is_empty() {
      out.push({
        id: "mode",
        name: "模式",
        category: "mode",
        current,
        choices,
        via: SetMode,
      })
    }
  }
  if !has("model") && field(json, "models") is Some(models) {
    let choices = get_array(models, "availableModels").filter_map(item => {
      guard get_string(item, "modelId") is Some(value) else { None }
      Some({
        value,
        name: get_string(item, "name").unwrap_or(value),
        description: get_string(item, "description").unwrap_or(""),
      })
    })
    if get_string(models, "currentModelId") is Some(current) &&
      !choices.is_empty() {
      out.push({
        id: "model",
        name: "模型",
        category: "model",
        current,
        choices,
        via: SetModel,
      })
    }
  }
  out
}

///|
/// `session/new`、`session/load`、`session/resume` 回复里的设置项：
/// `configOptions`，加上只在旧写法里有的模式和模型。
fn parse_session_config(result : Json) -> Array[ConfigOption] {
  let config = parse_config_options(result)
  config.append(parse_legacy_options(result, config))
  config
}

///|
/// 改设置项的请求：方法名和参数。
fn ConfigOption::request(
  self : ConfigOption,
  session : String,
  value : String,
) -> (String, Json) {
  let session = Json::string(session)
  let value = Json::string(value)
  match self.via {
    SetOption =>
      (
        "session/set_config_option",
        {
          "sessionId": session,
          "configId": Json::string(self.id),
          "value": value,
        },
      )
    SetMode => ("session/set_mode", { "sessionId": session, "modeId": value })
    SetModel =>
      ("session/set_model", { "sessionId": session, "modelId": value })
  }
}

///|
/// `current_mode_update`：agent 自己切了模式（比如 Claude 批准计划后退出计划
/// 模式），把模式设置项的当前值改过来。
fn apply_mode_update(config : Array[ConfigOption], update : Json) -> Unit {
  guard get_string(update, "currentModeId") is Some(mode) else { return }
  for option in config {
    if option.category == "mode" {
      option.current = mode
    }
  }
}

///|
/// Codex 适配器在一轮里报告的状态（`session_info_update` 的 `_meta.codex`）。
priv enum CodexStatus {
  /// 连接模型出了问题，正在重试：重试的说明（“Reconnecting... 2/5”）
  Retrying(String)
  /// 连接模型失败，不再重试：错误信息
  Failed(String)
  /// 线程进入系统错误状态（错误文字另有一条回复带来）
  SystemError
}

///|
/// 读 `session_info_update` 里 Codex 带的状态；没有时返回 `None`。
fn parse_codex_status(update : Json) -> CodexStatus? {
  guard field(update, "_meta") is Some(meta) &&
    field(meta, "codex") is Some(codex) else {
    return None
  }
  if field(codex, "error") is Some(error) {
    let message = get_string(error, "message").unwrap_or("连接失败")
    if field(error, "willRetry") is Some(True) {
      return Some(Retrying(message))
    }
    return Some(
      Failed(
        match get_string(error, "additionalDetails") {
          Some(details) => "\{message}：\{details}"
          None => message
        },
      ),
    )
  }
  if field(codex, "threadStatus") is Some(status) &&
    get_string(status, "type") == Some("systemError") {
    return Some(SystemError)
  }
  None
}

///|
/// `session_info_update`：Codex 适配器用它报告重连和系统错误。
fn Chat::on_session_info(self : Chat, update : Json) -> Unit {
  match parse_codex_status(update) {
    Some(Retrying(note)) => self.retrying = Some(note)
    Some(Failed(text)) => {
      self.retrying = None
      self.transcript.push(
        Notice,
        "\{self.agent_spec.name} 连接失败：\{text}",
      )
    }
    Some(SystemError) => self.system_error = true
    None => ()
  }
}

///|
/// 设置项在 `prefs` 里的键：各 agent 的设置项互不影响（编号常常相同，比如
/// `model`、`mode`，值却不通用）。
fn Chat::pref_key(self : Chat, option : String) -> String {
  "\{self.agent_spec.id}/\{option}"
}

///|
/// 去掉包着整段文字的代码围栏：Claude 的适配器把工具输出包在 ``` 里（第一行
/// 是围栏和语言名）。
fn strip_code_fence(text : String) -> String {
  let body = text.trim().to_owned()
  guard body.length() >= 6 && body.has_prefix("```") && body.has_suffix("```") else {
    return text
  }
  match body.find("\n") {
    Some(i) if i + 1 <= body.length() - 3 =>
      body.clamped_view(start=i + 1, end=body.length() - 3).to_owned()
    _ => text
  }
}

///|
/// 审批卡上的标题：工具调用的标题；Codex 的适配器标题可能是空的，这时用要执行
/// 的命令。
fn permission_title(tool : Json, meta : ToolMeta) -> String {
  match get_string(tool, "title") {
    Some(title) if !title.is_empty() => title
    _ =>
      match meta.command {
        Some(command) => command
        None => "工具调用"
      }
  }
}
