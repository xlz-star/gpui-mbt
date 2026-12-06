///|
test "agent 注册表：内置四个，Claude Code 和 Codex 经 npx 启动适配器" {
  let agents = builtin_agents(["omp", "--mode", "acp"])
  assert_eq(agents.map(a => a.id), ["omp", "claude", "codex", "opencode"])
  assert_eq(agents[0].command, ["omp", "--mode", "acp"])
  assert_eq(agents[1].command, [
    "npx", "-y", "@agentclientprotocol/claude-agent-acp",
  ])
  assert_eq(agents[1].needs, ["npx", "claude"])
  assert_eq(agents[2].command, ["npx", "-y", "@agentclientprotocol/codex-acp"])
  assert_eq(agents[2].needs, ["npx", "codex"])
  assert_eq(agents[3].command, ["opencode", "acp"])
  assert_eq(agents[3].needs, ["opencode"])
}

///|
test "在 PATH 里找程序：按目录顺序，空目录跳过，带斜杠的直接看路径" {
  let present = ["/usr/bin/git", "/opt/bin/claude", "/opt/bin/npx", "/x/run"]
  let exists = (p : String) => present.contains(p)
  assert_eq(
    find_program("claude", "/usr/bin::/opt/bin", exists),
    Some("/opt/bin/claude"),
  )
  assert_eq(find_program("codex", "/usr/bin:/opt/bin", exists), None)
  assert_eq(
    find_program("git", "/opt/bin:/usr/bin", exists),
    Some("/usr/bin/git"),
  )
  assert_eq(find_program("/x/run", "", exists), Some("/x/run"))
  assert_eq(find_program("/x/none", "/x", exists), None)
  assert_eq(find_program("git", "", exists), None)
}

///|
test "检测可用性：缺哪个程序记哪个，Claude Code 要 npx 和 claude 都在" {
  let agents = builtin_agents(["omp", "--mode", "acp"])
  let present = ["/b/omp", "/b/npx", "/b/codex", "/b/opencode"]
  detect_agents(agents, "/b", p => present.contains(p))
  assert_eq(agents.map(a => a.available()), [true, false, true, true])
  assert_eq(agents[1].missing, ["claude"])
  assert_true(agents[1].unavailable().contains("`claude`"))
  assert_true(agents[1].unavailable().contains("Claude Code"))
  assert_eq(agents[0].unavailable(), "")
  // 一个都没有：两个程序都缺，说明里都列出来
  let none = builtin_agents(["omp"])
  detect_agents(none, "/nowhere", _ => false)
  assert_eq(none[2].missing, ["npx", "codex"])
  assert_true(none[2].unavailable().contains("`npx`、`codex`"))
}

///|
test "默认 agent：上次选的还能用就用它，否则第一个能用的" {
  let agents = builtin_agents(["omp"])
  detect_agents(agents, "/b", p => p == "/b/npx" || p == "/b/codex")
  // omp、claude、opencode 都没有，codex 能用
  assert_eq(pick_default_agent(agents, Some("codex")), "codex")
  assert_eq(pick_default_agent(agents, Some("claude")), "codex")
  assert_eq(pick_default_agent(agents, Some("zzz")), "codex")
  assert_eq(pick_default_agent(agents, None), "codex")
  let nothing = builtin_agents(["omp"])
  detect_agents(nothing, "/b", _ => false)
  assert_eq(pick_default_agent(nothing, None), "omp")
}

///|
test "不认识的 agent：没有命令、不可用，说明里写出编号" {
  let unknown = AgentSpec::unknown("gemini")
  assert_false(unknown.available())
  assert_eq(unknown.command, [])
  assert_true(unknown.unavailable().contains("gemini"))
  assert_true(find_agent(builtin_agents(["omp"]), "gemini") is None)
}

///|
test "没登录：-32000 和各家的说法都算，别的错误不算" {
  assert_true(is_auth_error(Some(-32000.0), "whatever"))
  assert_true(is_auth_error(None, "Authentication required"))
  assert_true(is_auth_error(None, "Please run /login · Invalid API key"))
  assert_true(is_auth_error(Some(401.0), "Unauthorized"))
  assert_false(is_auth_error(Some(-32603.0), "Internal error"))
  assert_false(is_auth_error(None, "session not found"))
  let claude = builtin_agents(["omp"])[1]
  assert_true(claude.login_notice().contains("`claude`"))
}

///|
test "启动中的状态：npx 启动的适配器慢了才提示在下载" {
  let agents = builtin_agents(["omp"])
  assert_eq(agents[1].starting_text(false), "正在启动 Claude Code…")
  assert_true(agents[1].starting_text(true).contains("下载"))
  assert_eq(agents[0].starting_text(true), "正在启动 omp…")
  assert_true(agents[2].startup_stalled(90000.0).contains("90 秒"))
  assert_true(agents[2].startup_stalled(90000.0).contains("codex-acp"))
  // 不经 npx 的 agent 不会下载适配器
  assert_false(agents[0].startup_stalled(90000.0).contains("下载"))
  assert_true(agents[2].startup_stalled(90000.0).contains("下载"))
}

///|
test "旧协议的 modes / models 转成设置项，configOptions 里已有的不重复" {
  let result = @json.parse(
    (
      #|{"sessionId":"s","modes":{"currentModeId":"read-only","availableModes":[
      #|  {"id":"read-only","name":"Read-only","description":"先问再改"},
      #|  {"id":"agent","name":"Auto review"}]},
      #| "models":{"currentModelId":"m1","availableModels":[
      #|  {"modelId":"m1","name":"模型一"},{"modelId":"m2"}]}}
    ),
  )
  let config = parse_session_config(result)
  assert_eq(config.map(o => (o.id, o.category, o.current)), [
    ("mode", "mode", "read-only"),
    ("model", "model", "m1"),
  ])
  assert_eq(config[0].choices.map(c => c.name), ["Read-only", "Auto review"])
  assert_eq(config[1].choices.map(c => c.name), ["模型一", "m2"])
  // 设置项用旧协议的请求去改
  let (name, params) = config[0].request("s1", "agent")
  assert_eq(name, "session/set_mode")
  assert_eq(params.stringify(), "{\"sessionId\":\"s1\",\"modeId\":\"agent\"}")
  let (name, params) = config[1].request("s1", "m2")
  assert_eq(name, "session/set_model")
  assert_eq(params.stringify(), "{\"sessionId\":\"s1\",\"modelId\":\"m2\"}")
  // configOptions 里有同类的设置项时，旧字段不再重复
  let both = @json.parse(
    (
      #|{"sessionId":"s","modes":{"currentModeId":"a","availableModes":[{"id":"a"}]},
      #| "configOptions":[
      #|  {"id":"mode","name":"Mode","category":"mode","type":"select","currentValue":"a",
      #|   "options":[{"value":"a","name":"A"}]},
      #|  {"id":"model","name":"Model","category":"model","type":"select","currentValue":"x",
      #|   "options":[{"value":"x","name":"X"}]}],
      #| "models":{"currentModelId":"x","availableModels":[{"modelId":"x"}]}}
    ),
  )
  let config = parse_session_config(both)
  assert_eq(config.map(o => o.id), ["mode", "model"])
  let (name, params) = config[0].request("s1", "b")
  assert_eq(name, "session/set_config_option")
  assert_eq(
    params.stringify(),
    "{\"sessionId\":\"s1\",\"configId\":\"mode\",\"value\":\"b\"}",
  )
}

///|
test "没有可选项的旧字段不生成设置项" {
  let result = @json.parse(
    "{\"modes\":{\"currentModeId\":\"a\",\"availableModes\":[]},\"models\":{\"availableModels\":[{\"modelId\":\"m\"}]}}",
  )
  assert_eq(parse_session_config(result).length(), 0)
}

///|
test "current_mode_update 改模式设置项的当前值" {
  let config = parse_session_config(
    @json.parse(
      "{\"modes\":{\"currentModeId\":\"plan\",\"availableModes\":[{\"id\":\"plan\"},{\"id\":\"default\"}]}}",
    ),
  )
  apply_mode_update(config, @json.parse("{\"currentModeId\":\"default\"}"))
  assert_eq(config[0].current, "default")
  apply_mode_update(config, @json.parse("{}"))
  assert_eq(config[0].current, "default")
}

///|
test "Codex 适配器的状态：重连、连接失败、系统错误，其它更新不算" {
  let retry = @json.parse(
    "{\"_meta\":{\"codex\":{\"error\":{\"message\":\"Reconnecting... 2/5\",\"additionalDetails\":\"502\",\"willRetry\":true}}}}",
  )
  assert_true(
    parse_codex_status(retry) is Some(Retrying("Reconnecting... 2/5")),
  )
  let failed = @json.parse(
    "{\"_meta\":{\"codex\":{\"error\":{\"message\":\"连不上\",\"additionalDetails\":\"502 Bad Gateway\",\"willRetry\":false}}}}",
  )
  assert_true(
    parse_codex_status(failed) is Some(Failed("连不上：502 Bad Gateway")),
  )
  let system = @json.parse(
    "{\"_meta\":{\"codex\":{\"threadStatus\":{\"type\":\"systemError\"}}}}",
  )
  assert_true(parse_codex_status(system) is Some(SystemError))
  let active = @json.parse(
    "{\"_meta\":{\"codex\":{\"threadStatus\":{\"type\":\"active\",\"activeFlags\":[]}}}}",
  )
  assert_true(parse_codex_status(active) is None)
  assert_true(parse_codex_status(@json.parse("{\"title\":\"t\"}")) is None)
}

///|
test "项目目录里的判断：agent 报的 /private/tmp 路径和项目的 /tmp 写法算同一个目录" {
  assert_true(path_inside("/private/tmp/p/a.txt", "/tmp/p"))
  assert_true(path_inside("/tmp/p/a.txt", "/private/tmp/p/"))
  assert_true(path_inside("/private/var/folders/x/a", "/var/folders/x"))
  assert_false(path_inside("/private/tmp/p2/a.txt", "/tmp/p"))
  assert_false(path_inside("/private/other/p/a.txt", "/other/p"))
  assert_false(path_inside("/private/tmp/p/../x", "/tmp/p"))
}

///|
test "自动批准编辑：Claude 的编辑请求选“允许一次”，不替用户选整个会话都允许" {
  let options : Array[PermissionOption] = [
    { id: "allow-once", name: "Yes", kind: "allow_once", },
    {
      id: "allow-with-updates",
      name: "Yes, allow all edits in p/ during this session",
      kind: "allow_always",
    },
    { id: "reject", name: "No", kind: "reject_once", },
  ]
  let pick = (mode : PermissionMode, kind : String, path : String) => {
    auto_approve(mode, kind, [path], "/tmp/p", options).map(o => o.id)
  }
  assert_eq(
    pick(AcceptEdits, "edit", "/private/tmp/p/a.txt"),
    Some("allow-once"),
  )
  assert_eq(
    pick(FullAccess, "execute", "/private/tmp/p/a.txt"),
    Some("allow-once"),
  )
  assert_eq(pick(AcceptEdits, "execute", "/private/tmp/p/a.txt"), None)
  assert_eq(pick(AcceptEdits, "edit", "/private/tmp/q/a.txt"), None)
  assert_eq(pick(Supervised, "edit", "/private/tmp/p/a.txt"), None)
}

///|
test "Claude 适配器的工具输出：rawOutput 是文字时直接用，只有 content 时去掉围栏" {
  let raw = @json.parse(
    "{\"rawOutput\":\"hi\\n\",\"content\":[{\"type\":\"content\",\"content\":{\"type\":\"text\",\"text\":\"```console\\nhi\\n```\"}}]}",
  )
  assert_eq(tool_output(raw, Some("echo hi")), Some("hi"))
  let fenced = @json.parse(
    "{\"content\":[{\"type\":\"content\",\"content\":{\"type\":\"text\",\"text\":\"```\\n1\\thello\\n```\"}}]}",
  )
  assert_eq(tool_output(fenced, None), Some("1\thello"))
  // OpenCode：rawOutput 里只有元数据，输出在 content 里
  let opencode = @json.parse(
    "{\"content\":[{\"type\":\"content\",\"content\":{\"type\":\"text\",\"text\":\"hi\\n\"}}],\"rawOutput\":{\"metadata\":{\"exit\":0}}}",
  )
  assert_eq(tool_output(opencode, Some("echo hi")), Some("hi"))
}

///|
test "围栏只在整段文字被包住时去掉" {
  assert_eq(strip_code_fence("```\na\nb\n```"), "a\nb\n")
  assert_eq(strip_code_fence("```python\nx = 1\n```\n"), "x = 1\n")
  assert_eq(
    strip_code_fence("前面有字\n```\na\n```"),
    "前面有字\n```\na\n```",
  )
  assert_eq(strip_code_fence("```\n没有结尾"), "```\n没有结尾")
  assert_eq(strip_code_fence("``````"), "``````")
  assert_eq(strip_code_fence("普通输出"), "普通输出")
}

///|
test "Codex 的工具调用开头标题是空串：不盖掉后面的标题，审批卡用命令当标题" {
  let transcript = Transcript::new()
  transcript.apply(
    @json.parse(
      "{\"sessionUpdate\":\"tool_call\",\"toolCallId\":\"c1\",\"title\":\"\",\"status\":\"pending\"}",
    ),
  )
  assert_eq(transcript.entries()[0].text, "工具调用")
  transcript.apply(
    @json.parse(
      "{\"sessionUpdate\":\"tool_call_update\",\"toolCallId\":\"c1\",\"title\":\"ls -la\"}",
    ),
  )
  transcript.apply(
    @json.parse(
      "{\"sessionUpdate\":\"tool_call_update\",\"toolCallId\":\"c1\",\"title\":\"\",\"status\":\"completed\"}",
    ),
  )
  assert_eq(transcript.entries()[0].text, "ls -la")
  assert_eq(transcript.entries()[0].status, "completed")
  let meta = ToolMeta::new()
  let tool = @json.parse(
    "{\"title\":\"\",\"rawInput\":{\"command\":\"git status\"}}",
  )
  meta.merge(tool)
  assert_eq(permission_title(tool, meta), "git status")
  assert_eq(
    permission_title(@json.parse("{\"title\":\"Edit a.txt\"}"), meta),
    "Edit a.txt",
  )
  assert_eq(
    permission_title(@json.parse("{}"), ToolMeta::new()),
    "工具调用",
  )
}

///|
test "路径显示：/private/tmp 开头的路径在 /tmp 下的项目里显示相对路径" {
  assert_eq(display_path("/tmp/p", "/private/tmp/p/src/a.txt"), "src/a.txt")
  assert_eq(display_path("/tmp/p/", "/tmp/p/a.txt"), "a.txt")
  assert_eq(display_path("/tmp/p", "/etc/hosts"), "/etc/hosts")
}

///|
fn claude_spec() -> AgentSpec {
  {
    id: "claude",
    name: "Claude Code",
    command: ["true"],
    needs: [],
    login: "在终端里运行 `claude`",
    missing: [],
  }
}

///|
fn saved_thread(agent : String, session : String) -> SavedThread {
  {
    id: "t1",
    project: "/p",
    cwd: "/tmp",
    session,
    agent,
    title: "标题",
    worktree: None,
    turns: [{ duration: 1.0, before: None, after: None, }],
    custom_title: None,
    pinned: false,
    archived: false,
    last_active: 0.0,
    unread: false,
    side: None,
  }
}

///|
/// 恢复一个线程（嵌在 `update` 里：创建输入框时的通知等聊天登记好之后才处理）。
fn restored(
  app : @ui.App,
  spec : AgentSpec,
  saved : SavedThread,
) -> @ui.Entity[Chat] {
  app.update(() => {
    app.new_entity(cx => {
      Chat::restore(cx, spec, saved, Preferences::new(), idle_timeout=1000.0)
    })
  })
}

///|
test "分叉的线程和旁聊沿用父线程的 agent，存盘的 agent 编号一致" {
  let app = @ui.App::new()
  let parent = restored(app, claude_spec(), saved_thread("claude", "s1"))
  assert_eq(parent.read(app).saved("/p").map(t => t.agent), Some("claude"))
  let (fork, side) = app.update(() => {
    let fork = app.new_entity(cx => {
      Chat::forked(
        cx,
        parent.read(app),
        copy=true,
        side=None,
        prompt=None,
        idle_timeout=1000.0,
      )
    })
    let side = app.new_entity(cx => {
      Chat::forked(
        cx,
        parent.read(app),
        copy=false,
        side=Some({ parent: "t1", parent_title: "标题", skip: 0, }),
        prompt=Some("问一句"),
        idle_timeout=1000.0,
      )
    })
    (fork, side)
  })
  assert_eq(fork.read(app).agent_spec.id, "claude")
  assert_eq(fork.read(app).command, ["true"])
  assert_eq(side.read(app).agent_spec.id, "claude")
  assert_eq(side.read(app).command, ["true"])
}

///|
test "不认识的 agent：线程留着、能存盘，启动时说明原因而不是启动" {
  let app = @ui.App::new()
  let saved = saved_thread("gemini", "s9")
  let unknown = restored(app, AgentSpec::unknown("gemini"), saved)
  unknown.update(app, (chat, cx) => chat.wake(cx))
  let chat = unknown.read(app)
  assert_true(chat.phase is Failed)
  assert_true(chat.child is None)
  assert_true(
    chat.transcript.entries().iter().any(e => e.text.contains("gemini")),
  )
  // 还能存盘：下次装了它的版本能接着恢复
  assert_eq(
    chat.saved("/p").map(t => (t.agent, t.session, t.turns.length())),
    Some(("gemini", "s9", 1)),
  )
}

///|
test "已知但本机没装的 agent：线程留着，启动时说明缺什么而不是启动" {
  let app = @ui.App::new()
  let missing : AgentSpec = { ..claude_spec(), missing: ["claude"], }
  let blocked = restored(app, missing, saved_thread("claude", "s2"))
  blocked.update(app, (chat, cx) => chat.wake(cx))
  let chat = blocked.read(app)
  assert_true(chat.phase is Failed)
  assert_true(chat.child is None)
  assert_true(
    chat.transcript.entries().iter().any(e => e.text.contains("`claude`")),
  )
  assert_eq(chat.saved("/p").map(t => t.agent), Some("claude"))
}

///|
test "各 agent 的设置项偏好互不影响：键里带 agent 编号" {
  let app = @ui.App::new()
  let chat = restored(app, claude_spec(), saved_thread("claude", "s3"))
  assert_eq(chat.read(app).pref_key("model"), "claude/model")
}
