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

///|
test "按轮：最后一条回复之外的思考、工具调用、中间回复是工作过程，说明不算；计划只在本轮里替换" {
  let t = @chat.Transcript::new()
  t.start_turn("改一下", 1000.0)
  update(
    t,
    (
      #|{"sessionUpdate":"agent_thought_chunk","content":{"type":"text","text":"想"},"messageId":"m1"}
    ),
  )
  update(
    t,
    (
      #|{"sessionUpdate":"agent_message_chunk","content":{"type":"text","text":"我先看看"},"messageId":"m1"}
    ),
  )
  update(
    t,
    (
      #|{"sessionUpdate":"tool_call","toolCallId":"t1","title":"读取","status":"completed"}
    ),
  )
  update(
    t,
    (
      #|{"sessionUpdate":"plan","entries":[{"content":"改代码","status":"in_progress"}]}
    ),
  )
  update(
    t,
    (
      #|{"sessionUpdate":"agent_message_chunk","content":{"type":"text","text":"改好了"},"messageId":"m2"}
    ),
  )
  t.push(Notice, "已停止")
  t.finish_turn(66000.0)
  // 已经结束的一轮不再改时长
  t.finish_turn(99000.0)
  assert_eq(t.turns()[0].duration, Some(65000.0))
  assert_eq(t.turn_range(0), (1, 7))
  let answer = t.answer(0)
  assert_eq(answer, Some(5))
  assert_eq([1, 2, 3, 4, 5, 6].map(i => t.is_work(i, answer)), [
    true, true, true, true, false, false,
  ])
  // 第二轮：新的计划另起一条，不改上一轮的；只有工具调用时没有回复
  t.start_turn("再来", 100000.0)
  update(
    t,
    (
      #|{"sessionUpdate":"plan","entries":[{"content":"再改","status":"pending"}]}
    ),
  )
  assert_eq(t.turns()[1].duration, None)
  assert_eq(t.turn_range(0), (1, 7))
  assert_eq(t.turn_range(1), (8, 9))
  assert_eq(t.answer(1), None)
  assert_eq(t.entries()[4].text, "▸ 改代码")
  assert_eq(t.entries()[8].text, "○ 再改")
}

///|
fn replay(t : @chat.Transcript, json : String) -> Unit {
  let parsed = @json.parse(json) catch {
    e => abort("测试数据不是合法 JSON：\{e}")
  }
  t.replay(parsed)
}

///|
test "回放：用户消息开始新的一轮，同一条消息的片段接在后面；回放完按存下的用时结束各轮，没存的按 0" {
  let t = @chat.Transcript::new()
  replay(
    t,
    (
      #|{"sessionUpdate":"user_message_chunk","messageId":"u1","content":{"type":"text","text":"第一"}}
    ),
  )
  replay(
    t,
    (
      #|{"sessionUpdate":"user_message_chunk","messageId":"u1","content":{"type":"text","text":"轮"}}
    ),
  )
  replay(
    t,
    (
      #|{"sessionUpdate":"agent_message_chunk","messageId":"m1","content":{"type":"text","text":"好"}}
    ),
  )
  replay(
    t,
    (
      #|{"sessionUpdate":"user_message_chunk","messageId":"u2","content":{"type":"text","text":"第二轮"}}
    ),
  )
  replay(
    t,
    (
      #|{"sessionUpdate":"user_message_chunk","messageId":"u3","content":{"type":"text","text":"第三轮"}}
    ),
  )
  replay(
    t,
    (
      #|{"sessionUpdate":"agent_message_chunk","messageId":"m3","content":{"type":"text","text":"也好"}}
    ),
  )
  t.finish_replay([1000.0, 2000.0])
  assert_eq(texts(t), [
    (User, "第一轮"),
    (Agent, "好"),
    (User, "第二轮"),
    (User, "第三轮"),
    (Agent, "也好"),
  ])
  assert_eq(t.turns().iter().map(turn => turn.start).to_array(), [0, 2, 3])
  assert_eq(t.turns().iter().map(turn => turn.duration).to_array(), [
    Some(1000.0),
    Some(2000.0),
    Some(0.0),
  ])
  assert_eq(t.answer(1), None)
  assert_eq(t.answer(2), Some(4))
}
