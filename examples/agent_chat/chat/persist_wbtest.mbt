///|
test "state.json：项目、线程、worktree 和每轮的用时、快照原样读回" {
  let state : SavedState = {
    projects: [("/a", false), ("/b", true)],
    threads: [
      {
        id: "t1",
        project: "/a",
        cwd: "/wt/sub",
        session: "s1",
        agent: "claude",
        title: "改一下",
        worktree: Some(("/wt", "agent-chat/t1", "abc123")),
        turns: [
          { duration: 1500.0, before: Some("x"), after: Some("y"), },
          { duration: 0.0, before: Some("y"), after: None, },
        ],
        custom_title: Some("登录页"),
        pinned: true,
        archived: false,
        last_active: 1780000000000.0,
        unread: true,
        side: None,
      },
      {
        id: "t2",
        project: "/b",
        cwd: "/b",
        session: "s2",
        agent: "codex",
        title: "新线程",
        worktree: None,
        turns: [{ duration: 20.0, before: None, after: None, }],
        custom_title: None,
        pinned: false,
        archived: true,
        last_active: 0.0,
        unread: false,
        side: Some(("t1", 2)),
      },
    ],
    active: Some("t2"),
    group: ByStatus,
    archive_open: true,
    agent: Some("codex"),
  }
  let back = parse_state(parse(state.to_json().stringify()))
  assert_eq(back.projects, [("/a", false), ("/b", true)])
  assert_eq(back.active, Some("t2"))
  assert_eq(back.threads.map(t => t.id), ["t1", "t2"])
  let t1 = back.threads[0]
  assert_eq(t1.cwd, "/wt/sub")
  assert_eq(t1.worktree, Some(("/wt", "agent-chat/t1", "abc123")))
  assert_eq(t1.turns.map(t => t.duration), [1500.0, 0.0])
  assert_eq(t1.turns.map(t => (t.before, t.after)), [
    (Some("x"), Some("y")),
    (Some("y"), None),
  ])
  assert_eq(back.threads[1].worktree, None)
  assert_eq(back.group.name(), "status")
  assert_eq(back.archive_open, true)
  assert_eq(back.agent, Some("codex"))
  assert_eq(t1.agent, "claude")
  assert_eq(back.threads[1].agent, "codex")
  assert_eq(t1.custom_title, Some("登录页"))
  assert_eq((t1.pinned, t1.archived, t1.unread), (true, false, true))
  assert_eq(t1.last_active, 1780000000000.0)
  let t2 = back.threads[1]
  assert_eq(t2.custom_title, None)
  assert_eq((t2.pinned, t2.archived, t2.unread), (false, true, false))
  assert_eq(t2.last_active, 0.0)
  // 旁聊的来历：主线程编号和分出来时主线程的轮数
  assert_eq(t1.side, None)
  assert_eq(t2.side, Some(("t1", 2)))
}

///|
test "state.json：缺了必需字段的线程和项目跳过，可选字段取默认值" {
  let state = parse_state(
    parse(
      (
        #|{"projects":[{"path":"/a"},{"collapsed":true}],
        #| "threads":[{"id":"t1","project":"/a","cwd":"/a"},
        #|            {"id":"t2","project":"/a","cwd":"/a","session":"s2",
        #|             "worktree":{"root":"/wt"},"turns":[{"before":"x"}]}]}
      ),
    ),
  )
  assert_eq(state.projects, [("/a", false)])
  assert_eq(state.active, None)
  assert_eq(state.threads.map(t => t.id), ["t2"])
  let thread = state.threads[0]
  assert_eq(thread.title, "新线程")
  assert_eq(thread.worktree, None)
  assert_eq(thread.turns.map(t => (t.duration, t.before, t.after)), [
    (0.0, Some("x"), None),
  ])
}

///|
test "state.json：没有侧栏字段的旧文件读出来取默认值，再存也不多写字段" {
  let old =
    #|{"version":1,"projects":[{"path":"/a","collapsed":true}],
    #| "threads":[{"id":"t1","project":"/a","cwd":"/a","session":"s1","title":"旧线程",
    #|             "turns":[{"duration":5}]}],
    #| "active":"t1"}
  let state = parse_state(parse(old))
  assert_eq(state.group.name(), "project")
  assert_eq(state.archive_open, false)
  // 没有 agent 字段的旧文件：线程按 omp，默认 agent 没有记录
  assert_eq(state.agent, None)
  let thread = state.threads[0]
  assert_eq(thread.agent, "omp")
  assert_eq(thread.custom_title, None)
  assert_eq(
    (thread.pinned, thread.archived, thread.unread),
    (false, false, false),
  )
  assert_eq(thread.last_active, 0.0)
  // 默认值不写进文件
  let json = thread.to_json().stringify()
  assert_false(json.contains("pinned"))
  assert_false(json.contains("custom_title"))
  assert_false(json.contains("last_active"))
  assert_eq(thread.side, None)
  assert_false(json.contains("side"))
}

///|
test "state.json：旁聊字段缺一半当作不是旁聊" {
  let state = parse_state(
    parse(
      (
        #|{"threads":[{"id":"a","project":"/a","cwd":"/a","session":"s","side":{"parent":"t1"}},
        #|            {"id":"b","project":"/a","cwd":"/a","session":"s","side":{"parent":"t1","skip":0}}]}
      ),
    ),
  )
  assert_eq(state.threads.map(t => t.side), [None, Some(("t1", 0))])
}

///|
test "state.json：不认识的分组方式按项目分组" {
  assert_eq(GroupMode::parse(Some("status")).name(), "status")
  assert_eq(GroupMode::parse(Some("whatever")).name(), "project")
  assert_eq(GroupMode::parse(None).name(), "project")
}

///|
test "state.json：最后选的 agent 存了才有，读回来原样" {
  let empty : SavedState = {
    projects: [],
    threads: [],
    active: None,
    group: ByProject,
    archive_open: false,
    agent: None,
  }
  assert_false(empty.to_json().stringify().contains("\"agent\""))
  let chosen = { ..empty, agent: Some("opencode"), }
  assert_eq(
    parse_state(parse(chosen.to_json().stringify())).agent,
    Some("opencode"),
  )
}
