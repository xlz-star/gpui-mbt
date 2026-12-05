///|
fn update(t : @chat.Transcript, json : String) -> Unit {
  let parsed = @json.parse(json) catch {
    e => abort("测试数据不是合法 JSON：\{e}")
  }
  t.apply(parsed)
}

///|
fn texts(t : @chat.Transcript) -> Array[(@chat.EntryKind, String)] {
  t.entries().iter().map(e => (e.kind, e.text)).to_array()
}

///|
test "回复和思考：同一编号的片段合并成一条，换类别或换编号另起一条" {
  let t = @chat.Transcript::new()
  t.push(User, "你好")
  update(
    t,
    (
      #|{"sessionUpdate":"agent_thought_chunk","content":{"type":"text","text":"想"},"messageId":"m1"}
    ),
  )
  update(
    t,
    (
      #|{"sessionUpdate":"agent_thought_chunk","content":{"type":"text","text":"一下"},"messageId":"m1"}
    ),
  )
  update(
    t,
    (
      #|{"sessionUpdate":"agent_message_chunk","content":{"type":"text","text":"你"},"messageId":"m1"}
    ),
  )
  update(
    t,
    (
      #|{"sessionUpdate":"agent_message_chunk","content":{"type":"text","text":"好！\n- 一"},"messageId":"m1"}
    ),
  )
  update(
    t,
    (
      #|{"sessionUpdate":"agent_message_chunk","content":{"type":"text","text":"下一条"},"messageId":"m2"}
    ),
  )
  // 不是文字的内容忽略
  update(
    t,
    (
      #|{"sessionUpdate":"agent_message_chunk","content":{"type":"image","data":"..."},"messageId":"m2"}
    ),
  )
  assert_eq(texts(t), [
    (User, "你好"),
    (Thought, "想一下"),
    (Agent, "你好！\n- 一"),
    (Agent, "下一条"),
  ])
}

///|
test "工具调用：按编号更新标题和状态；计划原地替换；记下用量；不认识的更新忽略" {
  let t = @chat.Transcript::new()
  update(
    t,
    (
      #|{"sessionUpdate":"tool_call","toolCallId":"t1","title":"读取文件","kind":"read","status":"pending"}
    ),
  )
  update(
    t,
    (
      #|{"sessionUpdate":"plan","entries":[{"content":"读代码","status":"in_progress"},{"content":"改代码","status":"pending"}]}
    ),
  )
  update(
    t,
    (
      #|{"sessionUpdate":"tool_call_update","toolCallId":"t1","status":"completed","title":"读取 a.mbt"}
    ),
  )
  update(
    t,
    (
      #|{"sessionUpdate":"plan","entries":[{"content":"读代码","status":"completed"},{"content":"改代码","status":"in_progress"}]}
    ),
  )
  update(
    t,
    (
      #|{"sessionUpdate":"usage_update","size":1000000,"used":23044,"cost":{"amount":0.19,"currency":"USD"}}
    ),
  )
  update(
    t,
    (
      #|{"sessionUpdate":"available_commands_update","availableCommands":[]}
    ),
  )
  assert_eq(texts(t), [
    (Tool, "读取 a.mbt"),
    (Plan, "✓ 读代码\n▸ 改代码"),
  ])
  assert_eq(t.entries()[0].status, "completed")
  assert_eq(t.usage(), Some((23044.0, 1000000.0, Some(0.19))))
}
