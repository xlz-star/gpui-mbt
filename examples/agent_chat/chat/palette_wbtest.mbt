///|
fn candidate(
  title : String,
  thread~ : Bool = true,
  subtitle~ : String = "",
  recency~ : Double = 0.0,
) -> Candidate {
  { thread, title, subtitle, recency, }
}

///|
test "命令面板排序：查询为空时先列最近活动的线程，再按原顺序列命令" {
  let items = [
    candidate("旧线程", recency=1.0),
    candidate("新近的线程", recency=9.0),
    candidate("新线程", thread=false),
    candidate("切换侧栏", thread=false),
    candidate("中间的线程", recency=5.0),
  ]
  assert_eq(rank_candidates(items, "", 50), [1, 4, 0, 2, 3])
  // 线程最多列 palette_recent_threads 个
  let many = Array::makei(palette_recent_threads + 3, i => {
    candidate("线程 \{i}", recency=i.to_double())
  })
  many.push(candidate("命令", thread=false))
  let ranked = rank_candidates(many, "", 100)
  assert_eq(ranked.length(), palette_recent_threads + 1)
  assert_eq(ranked[0], palette_recent_threads + 2)
  assert_eq(ranked[ranked.length() - 1], many.length() - 1)
}

///|
test "命令面板排序：模糊匹配标题，不匹配的不列，标题匹配比只匹配项目名靠前" {
  let items = [
    candidate("整理文档", subtitle="docs"),
    candidate("docs 笔记", subtitle="x"),
    candidate("无关的线程", subtitle="x"),
    candidate("切换侧栏", thread=false),
  ]
  assert_eq(rank_candidates(items, "docs", 50), [1, 0])
  assert_eq(rank_candidates(items, "侧栏", 50), [3])
  assert_eq(rank_candidates(items, "zzz", 50), [])
  // 子序列也算：d、o、c 依次出现
  assert_eq(rank_candidates(items, "dc", 50), [1, 0])
}

///|
test "命令面板排序：得分相同时线程在命令前，再按最近活动，limit 截断" {
  let items = [
    candidate("新线程", thread=false),
    candidate("新线程", recency=1.0),
    candidate("新线程", recency=7.0),
  ]
  assert_eq(rank_candidates(items, "新线程", 50), [2, 1, 0])
  assert_eq(rank_candidates(items, "新线程", 2), [2, 1])
}

///|
test "命令面板排序：不分大小写，英文标题里按词首匹配靠前" {
  let items = [
    candidate("Refactor the Parser", recency=1.0),
    candidate("fix parser bug", recency=2.0),
    candidate("plan a resourceful rollout", recency=3.0),
  ]
  let ranked = rank_candidates(items, "PARSER", 50)
  assert_eq(ranked.length(), 3)
  // 连续包含 parser 的两个排在只是子序列匹配的前面
  assert_eq(ranked[2], 2)
}
