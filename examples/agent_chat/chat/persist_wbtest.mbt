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
        title: "改一下",
        worktree: Some(("/wt", "agent-chat/t1", "abc123")),
        turns: [
          { duration: 1500.0, before: Some("x"), after: Some("y"), },
          { duration: 0.0, before: Some("y"), after: None, },
        ],
      },
      {
        id: "t2",
        project: "/b",
        cwd: "/b",
        session: "s2",
        title: "新线程",
        worktree: None,
        turns: [{ duration: 20.0, before: None, after: None, }],
      },
    ],
    active: Some("t2"),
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
