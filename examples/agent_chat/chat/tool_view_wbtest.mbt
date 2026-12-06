///|
fn tool_json(text : String) -> Json {
  @json.parse(text) catch {
    e => abort("测试数据不是合法 JSON：\{e}")
  }
}

///|
test "命令工具：参数里的命令单独记下，输出取 rawOutput，跳过 content 里重复的“$ 命令”；只报状态的更新不冲掉输出" {
  let meta = ToolMeta::new()
  meta.merge(
    tool_json(
      (
        #|{"sessionUpdate":"tool_call","toolCallId":"t1","name":"bash","title":"$ sleep 8; seq 1 5","kind":"execute","status":"pending",
        #| "rawInput":{"command":"sleep 8; seq 1 5","timeout":30},
        #| "content":[{"type":"content","content":{"type":"text","text":"$ sleep 8; seq 1 5"}}]}
      ),
    ),
  )
  assert_eq(meta.command, Some("sleep 8; seq 1 5"))
  assert_eq(meta.params, [("timeout", "30")])
  assert_eq(meta.output, "")
  meta.merge(
    tool_json(
      (
        #|{"toolCallId":"t1","status":"in_progress","rawOutput":{"content":[{"type":"text","text":"1\n2\n3\n"}],"details":{}}}
      ),
    ),
  )
  assert_eq(meta.output, "1\n2\n3")
  meta.merge(tool_json("{\"toolCallId\":\"t1\",\"status\":\"completed\"}"))
  assert_eq(meta.output, "1\n2\n3")
  // 只给标准 content 的 agent：取 content 里的文字
  let other = ToolMeta::new()
  other.merge(
    tool_json(
      (
        #|{"kind":"read","rawInput":{"path":"/a/b.txt","limit":null,"nested":{"x":[1,2]}},
        #| "content":[{"type":"content","content":{"type":"text","text":"文件内容"}}]}
      ),
    ),
  )
  assert_eq(other.params, [("path", "/a/b.txt"), ("nested", "{\"x\":[1,2]}")])
  assert_eq(other.output, "文件内容")
}

///|
test "子 agent：取最新的 progress，最近的动作优先用工具调用，没有时用最后一行输出；任务说明跳过标题" {
  let meta = ToolMeta::new()
  meta.merge(
    tool_json(
      (
        #|{"name":"task","kind":"other","rawInput":{"context":"很长的上下文","tasks":[{"name":"A"}]}}
      ),
    ),
  )
  // task 工具的参数太长，不显示
  assert_eq(meta.params, [])
  meta.merge(
    tool_json(
      (
        #|{"status":"completed","rawOutput":{"content":[{"type":"text","text":"Running agent A..."}],"details":{"progress":[
        #|  {"id":"ListFiles","agent":"scout","status":"running","assignment":"# Target\n列出目录\n# Change\n无",
        #|   "recentTools":[{"tool":"glob","args":".*"},{"tool":"read","args":"a.txt"}],"toolCount":3,"durationMs":4652},
        #|  {"id":"ReadA","agent":"scout","status":"pending","assignment":"读 a.txt","recentTools":[],
        #|   "recentOutput":["第一行","最后一行",""],"toolCount":0,"durationMs":0}]}}}
      ),
    ),
  )
  assert_eq(meta.subagents.map(a => (a.id, a.status, a.activity)), [
    ("ListFiles", "running", "read a.txt"),
    ("ReadA", "pending", "最后一行"),
  ])
  assert_eq(meta.subagents[0].assignment, "列出目录")
  assert_eq(meta.subagent_counts(), (2, 2))
  // 工具调用先报了“完成”，之后的进度照样更新子 agent
  meta.merge(
    tool_json(
      (
        #|{"status":"completed","rawOutput":{"details":{"progress":[
        #|  {"id":"ListFiles","status":"completed"},{"id":"ReadA","status":"failed"}]}}}
      ),
    ),
  )
  assert_eq(meta.subagent_counts(), (0, 2))
}

///|
test "截短：按行数和字符数截，截掉时加省略号" {
  assert_eq(clip("a\nb\nc", 2, 100), "a\nb…")
  assert_eq(clip("一二三四五", 3, 3), "一二三…")
  assert_eq(clip("短", 3, 3), "短")
}
