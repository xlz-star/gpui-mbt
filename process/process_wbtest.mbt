///|
test "POSIX PATH 按目录顺序查找，跳过空目录，带斜杠时直接查路径" {
  let present = ["/usr/bin/git", "/opt/bin/claude", "/opt/bin/git", "/x/run"]
  let exists = (p : String) => present.contains(p)
  assert_eq(
    find_program("claude", "/usr/bin::/opt/bin", exists),
    Some("/opt/bin/claude"),
  )
  assert_eq(find_program("codex", "/usr/bin:/opt/bin", exists), None)
  assert_eq(
    find_program("git", "/opt/bin:/usr/bin", exists),
    Some("/opt/bin/git"),
  )
  assert_eq(find_program("/x/run", "", exists), Some("/x/run"))
  assert_eq(find_program("/x/none", "/x", exists), None)
  assert_eq(find_program("git", "", exists), None)
}
