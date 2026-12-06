///|
fn fork_state(
  can_fork~ : Bool = true,
  has_session~ : Bool = true,
  replaying~ : Bool = false,
  prompting~ : Bool = false,
  turns~ : Int32 = 2,
  side~ : Bool = false,
) -> ForkState {
  { can_fork, has_session, replaying, prompting, turns, side, }
}

///|
test "分叉：agent 支持、有会话、这一轮结束了、有回复才能从最新的回复分叉" {
  assert_eq(fork_blocker(fork_state()), None)
  // 回复中、没有会话、正在恢复、一轮都没有：都不行
  assert_true(fork_blocker(fork_state(prompting=true)) is Some(_))
  assert_true(fork_blocker(fork_state(has_session=false)) is Some(_))
  assert_true(fork_blocker(fork_state(replaying=true)) is Some(_))
  assert_true(fork_blocker(fork_state(turns=0)) is Some(_))
  // agent 没声明 `session/fork`：不提供
  assert_eq(
    fork_blocker(fork_state(can_fork=false)),
    Some("这个 agent 不支持分叉"),
  )
  // 旁聊不再分叉
  assert_true(fork_blocker(fork_state(side=true)) is Some(_))
}

///|
test "旁聊：回复中也能开，其余条件和分叉一样，旁聊里不能再开旁聊" {
  assert_eq(side_blocker(fork_state()), None)
  assert_eq(side_blocker(fork_state(prompting=true)), None)
  assert_true(side_blocker(fork_state(can_fork=false)) is Some(_))
  assert_true(side_blocker(fork_state(has_session=false)) is Some(_))
  assert_true(side_blocker(fork_state(replaying=true)) is Some(_))
  assert_true(side_blocker(fork_state(turns=0)) is Some(_))
  assert_true(side_blocker(fork_state(side=true)) is Some(_))
}

///|
test "客户端命令：/fork、/side、/btw 认得出来，别的斜杠命令留给 agent" {
  assert_true(parse_client_command("/fork") is Some(ForkLatest))
  assert_true(parse_client_command("  /fork  ") is Some(ForkLatest))
  // `/fork` 后面不能再跟文字：那是 agent 自己的命令
  assert_true(parse_client_command("/fork 一下") is None)
  assert_true(parse_client_command("/forked") is None)
  assert_true(parse_client_command("fork") is None)
  assert_true(parse_client_command("/compact") is None)
  assert_true(parse_client_command("看看 /side") is None)
  match parse_client_command("/side 这个函数是干什么的？") {
    Some(AskSide(question)) =>
      assert_eq(question, "这个函数是干什么的？")
    _ => fail("应该是 /side")
  }
  match parse_client_command("/btw\n换行后的问题") {
    Some(AskSide(question)) => assert_eq(question, "换行后的问题")
    _ => fail("应该是 /btw")
  }
  // 没有问题：开一个空的旁聊
  match parse_client_command("/side") {
    Some(AskSide(question)) => assert_eq(question, "")
    _ => fail("应该是 /side")
  }
  assert_true(is_client_command_name("fork"))
  assert_true(is_client_command_name("btw"))
  assert_false(is_client_command_name("compact"))
}

///|
fn replayed_turn(
  t : Transcript,
  id : String,
  user : String,
  agent : String,
) -> Unit {
  let user_chunk : Json = {
    "sessionUpdate": "user_message_chunk",
    "messageId": Json::string(id + "u"),
    "content": { "type": "text", "text": Json::string(user) },
  }
  let agent_chunk : Json = {
    "sessionUpdate": "agent_message_chunk",
    "messageId": Json::string(id + "a"),
    "content": { "type": "text", "text": Json::string(agent) },
  }
  t.replay(user_chunk)
  if !agent.is_empty() {
    t.replay(agent_chunk)
  }
}

///|
test "旁聊回放：前面主线程的轮次连同记录和附件一起去掉，自己的轮次下标前移" {
  let t = Transcript::new()
  t.push(Notice, "开头的说明")
  replayed_turn(t, "p1", "主线程一", "主线程回复一")
  replayed_turn(t, "p2", "主线程二（回放时只有这一句）", "")
  replayed_turn(t, "s1", "旁聊的问题", "旁聊的回答")
  replayed_turn(t, "s2", "旁聊的追问", "旁聊的回答二")
  // 主线程第一轮的附件、旁聊第二轮的附件
  t.attach(1, ["a.png"])
  t.attach(t.turns[3].start, ["b.png"])
  t.drop_turns(2)
  assert_eq(t.turns.length(), 2)
  assert_eq(t.entries.map(e => (e.kind, e.text)), [
    (Notice, "开头的说明"),
    (User, "旁聊的问题"),
    (Agent, "旁聊的回答"),
    (User, "旁聊的追问"),
    (Agent, "旁聊的回答二"),
  ])
  assert_eq(t.turns.map(turn => turn.start), [1, 3])
  // 去掉的轮次的附件没了，留下的跟着前移
  assert_eq(t.attachments(2).to_owned(), [])
  assert_eq(t.attachments(3).to_owned(), ["b.png"])
  assert_eq(t.attachments(1).to_owned(), [])
  // 之后按存下的用时结束回放出来的轮次：只有旁聊自己的两轮
  t.finish_replay([100.0, 200.0])
  assert_eq(t.turns.map(turn => turn.duration), [Some(100.0), Some(200.0)])
  // 答案还找得到
  assert_eq(t.answer(0), Some(2))
  assert_eq(t.answer(1), Some(4))
}

///|
test "旁聊回放：要去掉的轮数超过回放出来的轮数时全去掉，0 轮不动" {
  let t = Transcript::new()
  replayed_turn(t, "p1", "主线程", "回复")
  t.drop_turns(0)
  assert_eq(t.entries.length(), 2)
  t.drop_turns(5)
  assert_eq(t.entries.length(), 0)
  assert_eq(t.turns.length(), 0)
  // 没有轮次时什么都不做
  t.drop_turns(1)
  assert_eq(t.entries.length(), 0)
}

///|
test "分叉的线程复制聊天记录：改一边不影响另一边" {
  let t = Transcript::new()
  t.start_turn("问题", 1000.0)
  t.apply(
    parse(
      (
        #|{"sessionUpdate":"agent_message_chunk","content":{"type":"text","text":"回答"},"messageId":"m1"}
      ),
    ),
  )
  t.finish_turn(1500.0)
  t.attach(0, ["f.txt"])
  let copy = t.copy()
  assert_eq(copy.entries.map(e => (e.kind, e.text)), [
    (User, "问题"),
    (Agent, "回答"),
  ])
  assert_eq(
    copy.turns.map(turn => (turn.start, turn.started_at, turn.duration)),
    [(0, 1000.0, Some(500.0))],
  )
  assert_eq(copy.attachments(0).to_owned(), ["f.txt"])
  // 复制出来的接着聊：新的一轮和回复续写都只落在自己这份上
  copy.start_turn("追问", 2000.0)
  copy.apply(
    parse(
      (
        #|{"sessionUpdate":"agent_message_chunk","content":{"type":"text","text":"续"},"messageId":"m2"}
      ),
    ),
  )
  copy.entries[1].text = "改过的回答"
  copy.attach(0, ["g.txt"])
  assert_eq(t.entries.map(e => (e.kind, e.text)), [
    (User, "问题"),
    (Agent, "回答"),
  ])
  assert_eq(t.turns.length(), 1)
  assert_eq(t.attachments(0).to_owned(), ["f.txt"])
  assert_eq(copy.turns.length(), 2)
}

///|
test "worktree 共用：删掉一个线程后，还有别的线程在用同一个分支就不能删" {
  let a : String? = Some("agent-chat/a")
  let b : String? = Some("agent-chat/b")
  // 0 号和它分叉出来的 1、2 号用 a，3 号用 b，4 号没有 worktree
  let branches = [a, a, a, b, None]
  assert_eq(
    worktree_users_left(branches, [false, false, false, false, false], 0),
    2,
  )
  assert_eq(
    worktree_users_left(branches, [false, false, false, false, false], 1),
    2,
  )
  // 一起删掉的（旁聊）不算在用
  assert_eq(
    worktree_users_left(branches, [false, true, false, false, false], 0),
    1,
  )
  assert_eq(
    worktree_users_left(branches, [false, true, true, false, false], 0),
    0,
  )
  // 不同分支、没有 worktree 的线程互不相干
  assert_eq(
    worktree_users_left(branches, [false, false, false, false, false], 3),
    0,
  )
  assert_eq(
    worktree_users_left(branches, [false, false, false, false, false], 4),
    0,
  )
}

///|
test "加到对话：引用逐行加 `> `，空行变 `>`，隔一个空行接在已有的文字后面" {
  assert_eq(
    side_quote("这个函数干什么", "第一行\n\n第二行\n"),
    "> 旁聊「这个函数干什么」的回答：\n> 第一行\n>\n> 第二行\n\n",
  )
  assert_eq(append_block("", "块\n\n"), "块\n\n")
  assert_eq(append_block("先写的", "块\n\n"), "先写的\n\n块\n\n")
  assert_eq(append_block("先写的\n", "块\n\n"), "先写的\n\n块\n\n")
  assert_eq(append_block("先写的\n\n", "块\n\n"), "先写的\n\n块\n\n")
}

///|
test "旁聊不进侧栏：分组里不出现，按下标取的线程不受影响" {
  // 1 号是旁聊（藏起来），置顶、归档的旁聊也一样
  let infos = [
    info(),
    info(side=true),
    info(pinned=true, side=true),
    info(archived=true, side=true),
    info(),
  ]
  let sections = build_sections(infos, ByProject, 1)
  assert_eq(kinds(sections), [("项目 0", [0, 4])])
  let by_status = build_sections(infos, ByStatus, 1)
  assert_eq(kinds(by_status), [("其它", [0, 4])])
}
