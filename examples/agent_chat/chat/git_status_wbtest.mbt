///|
test "numstat：文件数、增删行数；二进制文件只算文件数；改名一行" {
  let stats = parse_numstat(
    [
      "3\t1\tsrc/a.mbt", "-\t-\timage.png", "0\t5\told.txt", "10\t0\t{a => b}/moved.txt",
      "garbage",
    ][:],
  )
  assert_eq((stats.files, stats.added, stats.removed), (4, 13, 6))
  let none = parse_numstat([][:])
  assert_eq((none.files, none.added, none.removed), (0, 0, 0))
}

///|
test "领先落后：rev-list 的输出用制表符隔开；格式不对时没有" {
  assert_eq(parse_ahead_behind("2\t1"), Some((2, 1)))
  assert_eq(parse_ahead_behind("  0 \t 12 "), Some((0, 12)))
  assert_eq(parse_ahead_behind(""), None)
  assert_eq(parse_ahead_behind("3"), None)
  assert_eq(parse_ahead_behind("a\t1"), None)
  assert_eq(parse_ahead_behind("-1\t2"), None)
}

///|
test "主分支识别：origin/HEAD 优先，没有时 main、master、再看远程跟踪分支" {
  assert_eq(
    detect_main_branch(Some("origin/develop"), ["main", "master"]),
    Some("origin/develop"),
  )
  assert_eq(detect_main_branch(None, ["master", "main"]), Some("main"))
  assert_eq(
    detect_main_branch(None, ["origin/master", "master"]),
    Some("master"),
  )
  assert_eq(detect_main_branch(None, ["origin/main"]), Some("origin/main"))
  assert_eq(
    detect_main_branch(None, ["origin/master", "origin/main"]),
    Some("origin/main"),
  )
  assert_eq(detect_main_branch(None, []), None)
  assert_eq(detect_main_branch(Some(""), ["master"]), Some("master"))
}

///|
test "当前分支就是主分支：本地的或者远程上的同名分支都算" {
  assert_eq(is_same_branch("main", "main", ["origin"]), true)
  assert_eq(is_same_branch("origin/main", "main", ["origin"]), true)
  assert_eq(is_same_branch("origin/main", "feature", ["origin"]), false)
  // 分支名里有斜杠：agent-chat/xxx 不是远程名下的分支
  assert_eq(is_same_branch("origin/main", "agent-chat/abc", ["origin"]), false)
  assert_eq(is_same_branch("main", "", []), false)
}

///|
test "git 状态：分支、上游、领先落后、远程、主分支候选、未提交的改动量" {
  let status = parse_status(
    [
      "branch feature/x", "upstream origin/feature/x", "counts 2\t1", "remote origin",
      "remote backup", "origin-head origin/main", "ref main", "ref origin/main",
      "tree 0123abc", "---numstat", "4\t2\ta.txt", "-\t-\tb.bin",
    ][:],
  )
  guard status is Some(status) else { fail("解析失败") }
  assert_eq(status.branch, "feature/x")
  assert_eq(status.upstream, Some("origin/feature/x"))
  assert_eq((status.ahead, status.behind), (2, 1))
  assert_eq(status.remotes, ["origin", "backup"])
  assert_eq(status.origin_head, Some("origin/main"))
  assert_eq(status.refs, ["main", "origin/main"])
  assert_eq(status.tree, "0123abc")
  assert_eq(
    (
      status.uncommitted.files,
      status.uncommitted.added,
      status.uncommitted.removed,
    ),
    (2, 4, 2),
  )
  assert_eq(status.push_remote(), Some("origin"))
  assert_eq(status.pushed(), false)
  assert_eq(status.on_main(), false)
}

///|
test "git 状态：没有上游、没有 origin 时取第一个远程；分离的 HEAD；缺 tree 时解析失败" {
  let detached = parse_status(
    ["branch ", "remote upstream", "tree abc", "---numstat"][:],
  )
  guard detached is Some(detached) else { fail("解析失败") }
  assert_eq(detached.branch, "")
  assert_eq(detached.upstream, None)
  assert_eq(detached.push_remote(), Some("upstream"))
  assert_eq(detached.pushed(), false)
  assert_eq(detached.uncommitted.files, 0)
  assert_eq(parse_status(["branch main"][:]) is None, true)
  // 在主分支上，已推送
  let on_main = parse_status(
    [
      "branch main", "upstream origin/main", "counts 0\t0", "remote origin", "ref main",
      "tree t",
    ][:],
  )
  guard on_main is Some(on_main) else { fail("解析失败") }
  assert_eq(on_main.on_main(), true)
  assert_eq(on_main.pushed(), true)
}

///|
test "相对主分支：merge-base 和它到快照的改动量" {
  let parsed = parse_main_stats(
    ["base 9f8e7d6", "---numstat", "1\t0\tx", "2\t3\ty"][:],
  )
  guard parsed is Some((base, stats)) else { fail("解析失败") }
  assert_eq(base, "9f8e7d6")
  assert_eq((stats.files, stats.added, stats.removed), (2, 3, 3))
  assert_eq(parse_main_stats([][:]) is None, true)
  assert_eq(parse_main_stats(["base "][:]) is None, true)
}

///|
fn result(
  code : Int32,
  out : Array[String],
  err : Array[String],
) -> CommandResult {
  { code, out, err, truncated: false, }
}

///|
test "gh pr view：有 PR、没有 PR、没装 gh、没登录、其它错误" {
  let found = parse_pr_view(
    result(
      0,
      [
        "{\"number\":12,\"state\":\"OPEN\",\"url\":\"https://github.com/a/b/pull/12\"}",
      ],
      [],
    ),
  )
  assert_eq(
    found is PrFound("https://github.com/a/b/pull/12", 12, "OPEN"),
    true,
  )
  assert_eq(
    parse_pr_view(
      result(1, [], ["no pull requests found for branch \"feature\""]),
    )
    is PrNone,
    true,
  )
  assert_eq(
    parse_pr_view(result(127, [], ["sh: line 3: exec: gh: not found"]))
    is GhMissing,
    true,
  )
  assert_eq(
    parse_pr_view(
      result(4, [], [
        "To get started with GitHub CLI, please run:  gh auth login",
      ]),
    )
    is GhLoggedOut,
    true,
  )
  assert_eq(
    parse_pr_view(result(1, [], ["error connecting to api.github.com"]))
    is PrError,
    true,
  )
  // 输出不是 JSON、缺字段
  assert_eq(parse_pr_view(result(0, ["oops"], [])) is PrError, true)
  assert_eq(parse_pr_view(result(0, ["{\"number\":3}"], [])) is PrError, true)
}

///|
test "gh pr create：取输出里最后一个链接和末尾的编号" {
  let out = [
    "Creating pull request for feature into main in a/b", "", "https://github.com/a/b/pull/34",
  ]
  assert_eq(pr_url_from_output(out[:]), Some("https://github.com/a/b/pull/34"))
  assert_eq(pr_url_from_output(["no link here"][:]), None)
  assert_eq(pr_number_from_url("https://github.com/a/b/pull/34"), Some(34))
  assert_eq(pr_number_from_url("https://github.com/a/b/pull/"), None)
}

///|
test "失败说明：标准错误最后几行，没有时用标准输出，都没有时用退出状态" {
  assert_eq(result(1, [], ["a", "", "b", "c", "d"]).tail(2), "c\nd")
  assert_eq(result(1, ["only out"], ["", "  "]).tail(3), "only out")
  assert_eq(result(7, [], []).tail(3), "退出状态 7")
  assert_eq(result(1, [], ["x  "]).tail(5), "x")
}
