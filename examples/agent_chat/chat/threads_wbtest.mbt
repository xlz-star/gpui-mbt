///|
let now_ms : Double = 1796558400000.0 // 2026-12-06 12:00 UTC

///|
let minute : Double = 60000.0

///|
let hour : Double = 3600000.0

///|
let day : Double = 86400000.0

///|
test "相对时间：刚刚、分钟、小时、昨天、天，边界上差一毫秒也分得清" {
  let at = (ago : Double) => relative_time(now_ms, now_ms - ago)
  assert_eq(at(0.0), "刚刚")
  assert_eq(at(59999.0), "刚刚")
  assert_eq(at(minute), "1 分钟前")
  assert_eq(at(3.0 * minute + 5000.0), "3 分钟前")
  assert_eq(at(hour - 1.0), "59 分钟前")
  assert_eq(at(hour), "1 小时前")
  assert_eq(at(2.0 * hour + 40.0 * minute), "2 小时前")
  assert_eq(at(day - 1.0), "23 小时前")
  assert_eq(at(day), "昨天")
  assert_eq(at(2.0 * day - 1.0), "昨天")
  assert_eq(at(2.0 * day), "2 天前")
  assert_eq(at(7.0 * day - 1.0), "6 天前")
}

///|
test "相对时间：没有记录是空，时钟回拨（记录在未来）算刚刚" {
  assert_eq(relative_time(now_ms, 0.0), "")
  assert_eq(relative_time(now_ms, -5.0), "")
  assert_eq(relative_time(now_ms, now_ms + hour), "刚刚")
}

///|
test "相对时间：一周以上显示本地日期，不是今年的带上年份" {
  // 2026-11-20 20:00 UTC：东八区已经是 21 日凌晨
  let then = 1795204800000.0
  assert_eq(relative_time(now_ms, then), "11月20日")
  assert_eq(relative_time(now_ms, then, tz=8.0 * hour), "11月21日")
  assert_eq(relative_time(now_ms, 1767096000000.0), "2025年12月30日")
}

///|
test "公历日期：纪元、闰日和一个任意日子" {
  assert_eq(civil_from_days(0), (1970, 1, 1))
  assert_eq(civil_from_days(19782), (2024, 2, 29))
  assert_eq(civil_from_days(20000), (2024, 10, 4))
  assert_eq(civil_from_days(-1), (1969, 12, 31))
}

///|
test "时区偏移：解析 date +%z 的输出" {
  assert_eq(parse_tz_offset("+0800"), 28800000.0)
  assert_eq(parse_tz_offset("-0330\n"), -12600000.0)
  assert_eq(parse_tz_offset("+0000"), 0.0)
  assert_eq(parse_tz_offset(""), 0.0)
  assert_eq(parse_tz_offset("CST"), 0.0)
  assert_eq(parse_tz_offset("+9999"), 0.0)
}

///|
fn activity(
  finished~ : Int32 = 0,
  entries~ : Int32 = 0,
  busy~ : Bool = false,
  permission~ : Bool = false,
  replaying~ : Bool = false,
) -> Activity {
  { finished, entries, busy, permission, replaying, }
}

///|
test "未读：后台结束一轮或者来了审批请求才算，回复中的变化和回放不算" {
  let before = activity(finished=1, entries=4)
  assert_true(activity(finished=2, entries=8).needs_attention_since(before))
  assert_true(
    activity(finished=1, entries=4, permission=true).needs_attention_since(
      before,
    ),
  )
  // 回复中：开始了新的一轮、记录变多，但还没结束
  assert_false(
    activity(finished=1, entries=6, busy=true).needs_attention_since(before),
  )
  // 审批请求一直挂着，不重复算
  let waiting = activity(finished=1, entries=4, permission=true)
  assert_false(
    activity(finished=1, entries=5, permission=true).needs_attention_since(
      waiting,
    ),
  )
  // 恢复会话回放时轮数一下子变多，不是新活动
  assert_false(
    activity(finished=5, entries=20, replaying=true).needs_attention_since(
      activity(),
    ),
  )
  assert_false(
    activity(finished=5, entries=20).needs_attention_since(
      activity(replaying=true),
    ),
  )
}

///|
fn test_chat(app : @ui.App) -> @ui.Entity[Chat] {
  let saved : SavedThread = {
    id: "t1",
    project: "/p",
    cwd: "/p",
    session: "s1",
    agent: "omp",
    title: "标题",
    worktree: None,
    turns: [],
    custom_title: None,
    pinned: false,
    archived: false,
    last_active: 0.0,
    unread: false,
    side: None,
  }
  // 嵌在 `update` 里：创建输入框时的通知等聊天登记好之后才处理
  app.update(() => {
    app.new_entity(cx => {
      Chat::restore(
        cx,
        builtin_agents(["true"])[0],
        saved,
        Preferences::new(),
        idle_timeout=1000.0,
      )
    })
  })
}

///|
test "线程观察：后台线程结束一轮变成未读并更新活动时间，当前线程只更新时间" {
  let app = @ui.App::new()
  let chat = test_chat(app)
  let thread = Thread::new(0, chat, activity(), 100.0)
  // 没变化：什么都不记
  assert_false(thread.observe(activity(), 500.0, viewing=false))
  assert_eq(thread.last_active, 100.0)
  assert_false(thread.unread)
  // 回复中：更新时间，不算未读
  assert_true(
    thread.observe(activity(entries=1, busy=true), 200.0, viewing=false),
  )
  assert_eq(thread.last_active, 200.0)
  assert_false(thread.unread)
  // 后台结束了这一轮
  assert_true(
    thread.observe(activity(finished=1, entries=3), 300.0, viewing=false),
  )
  assert_eq(thread.last_active, 300.0)
  assert_true(thread.unread)
  // 正看着的线程结束一轮：不标未读
  let viewed = Thread::new(0, chat, activity(), 100.0)
  assert_true(
    viewed.observe(activity(finished=1, entries=3), 300.0, viewing=true),
  )
  assert_eq(viewed.last_active, 300.0)
  assert_false(viewed.unread)
}

///|
test "线程观察：回放恢复的聊天记录不更新活动时间，后台来审批请求算未读" {
  let app = @ui.App::new()
  let chat = test_chat(app)
  let thread = Thread::new(0, chat, activity(), 100.0)
  assert_true(thread.observe(activity(replaying=true), 200.0, viewing=false))
  assert_true(
    thread.observe(
      activity(finished=3, entries=12, replaying=true),
      300.0,
      viewing=false,
    ),
  )
  assert_true(
    thread.observe(activity(finished=3, entries=12), 400.0, viewing=false),
  )
  assert_eq(thread.last_active, 100.0)
  assert_false(thread.unread)
  assert_true(
    thread.observe(
      activity(finished=3, entries=13, permission=true),
      500.0,
      viewing=false,
    ),
  )
  assert_eq(thread.last_active, 500.0)
  assert_true(thread.unread)
}

///|
test "线程状态分组：审批和出错要处理，回复中算运行，有回复算完成" {
  let app = @ui.App::new()
  let chat = test_chat(app).read(app)
  // 恢复出来、还没开口
  assert_eq(chat.attention().label(), "其它")
  chat.transcript.push(Agent, "好的")
  assert_eq(chat.attention().label(), "已完成")
  chat.phase = Prompting
  assert_eq(chat.attention().label(), "运行中")
  chat.phase = Preparing
  assert_eq(chat.attention().label(), "运行中")
  chat.phase = Ready
  assert_eq(chat.attention().label(), "已完成")
  chat.phase = Failed
  assert_eq(chat.attention().label(), "需要你处理")
  chat.phase = Exited(0)
  assert_eq(chat.attention().label(), "其它")
  chat.phase = Exited(2)
  assert_eq(chat.attention().label(), "需要你处理")
  // 有审批请求时不管阶段
  chat.phase = Prompting
  chat.permission = Some({
    id: Json::number(1.0),
    title: "写文件",
    options: [],
    meta: ToolMeta::new(),
  })
  assert_eq(chat.attention().label(), "需要你处理")
  // 回复结束、最后在问用户
  chat.permission = None
  chat.phase = Ready
  chat.transcript.start_turn("改一下标题", 0.0)
  chat.transcript.push(Agent, "改好了。要不要我顺便补测试？")
  assert_eq(chat.attention().label(), "需要你处理")
  chat.transcript.push(Agent, "已经补上了。")
  assert_eq(chat.attention().label(), "已完成")
}

///|
fn info(
  project~ : Int32 = 0,
  pinned~ : Bool = false,
  archived~ : Bool = false,
  group~ : ThreadGroup = Other,
  last_active~ : Double = 0.0,
  side~ : Bool = false,
) -> ThreadInfo {
  { project, pinned, archived, group, last_active, side, }
}

///|
fn kinds(sections : Array[Section]) -> Array[(String, Array[Int32])] {
  sections.map(s => {
    let name = match s.kind {
      Pinned => "置顶"
      Project(p) => "项目 \{p}"
      Status(group) => group.label()
      Archived => "已归档"
    }
    (name, s.threads)
  })
}

///|
test "分组：按项目保持线程顺序，空项目也留着，置顶在最上、归档在最下" {
  let infos = [
    info(project=0, last_active=10.0),
    info(project=1, last_active=20.0),
    info(project=0, pinned=true, last_active=5.0),
    info(project=1, archived=true, last_active=1.0),
    info(project=0, last_active=30.0),
    info(project=1, pinned=true, last_active=50.0),
    info(project=0, archived=true, last_active=9.0),
  ]
  assert_eq(kinds(build_sections(infos, ByProject, 3)), [
    ("置顶", [5, 2]),
    ("项目 0", [0, 4]),
    ("项目 1", [1]),
    ("项目 2", []),
    ("已归档", [6, 3]),
  ])
}

///|
test "分组：按状态四组，空组不列，组内最近活动的在前，时间相同按原顺序" {
  let infos = [
    info(group=Done, last_active=10.0),
    info(group=Running, last_active=20.0),
    info(group=Done, last_active=30.0),
    info(group=Attention, last_active=1.0),
    info(group=Done, last_active=30.0),
    info(group=Other, pinned=true),
    info(group=Running, archived=true),
  ]
  assert_eq(kinds(build_sections(infos, ByStatus, 1)), [
    ("置顶", [5]),
    ("需要你处理", [3]),
    ("运行中", [1]),
    ("已完成", [2, 4, 0]),
    ("已归档", [6]),
  ])
  assert_eq(kinds(build_sections([], ByStatus, 2)), [])
  assert_eq(kinds(build_sections([], ByProject, 2)), [
    ("项目 0", []),
    ("项目 1", []),
  ])
}
