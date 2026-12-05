///|
fn tool_meta(json : String) -> ToolMeta {
  let meta = ToolMeta::new()
  meta.merge(parse(json))
  meta
}

///|
test "改动行数：按行比较，几处修改分别计数；新建文件按行数算，结尾换行不算一行" {
  assert_eq(diff_stats("a\nb\nc\nd\ne\n", "a\nB\nc\nd\ne\nf\n"), (2, 1))
  assert_eq(diff_stats("a\nb\n", "a\nb\n"), (0, 0))
  assert_eq(diff_stats("", "x\ny\n"), (2, 0))
  assert_eq(diff_stats("x\n", ""), (0, 1))
  assert_eq(line_count("x\ny"), 2)
  assert_eq(line_count("x\ny\n"), 2)
  assert_eq(line_count(""), 0)
  let diffs = parse_diffs([
    parse(
      (
        #|{"type":"diff","path":"/w/new.md","oldText":null,"newText":"a\nb\nc\n"}
      ),
    ),
    parse(
      (
        #|{"type":"content","content":{"type":"text","text":"ok"}}
      ),
    ),
    parse(
      (
        #|{"type":"diff","path":"/w/a.mbt","oldText":"1\n2\n","newText":"1\n3\n"}
      ),
    ),
  ])
  assert_eq(diffs.map(d => (d.path, d.added, d.removed, d.created)), [
    ("/w/new.md", 3, 0, true),
    ("/w/a.mbt", 1, 1, false),
  ])
}

///|
test "一轮的改动：同一文件加在一起，失败的和只读的不算，没给内容的编辑只记文件" {
  let edit = tool_meta(
    (
      #|{"kind":"edit","content":[{"type":"diff","path":"/w/a.mbt","oldText":"1\n2\n","newText":"1\n3\n"}]}
    ),
  )
  // 后来只报结果文字的更新不冲掉改动
  edit.merge(
    parse(
      (
        #|{"status":"completed","content":[{"type":"content","content":{"type":"text","text":"ok"}}]}
      ),
    ),
  )
  let tools : Map[String, ToolMeta] = Map([
    ("t1", edit),
    (
      "t2",
      tool_meta(
        (
          #|{"kind":"edit","content":[
          #|  {"type":"diff","path":"/w/a.mbt","oldText":"1\n3\n","newText":"1\n3\n4\n"},
          #|  {"type":"diff","path":"/w/new.md","oldText":null,"newText":"x\n"}]}
        ),
      ),
    ),
    (
      "t3",
      tool_meta(
        (
          #|{"kind":"edit","content":[{"type":"diff","path":"/w/b.mbt","oldText":"a","newText":"b"}]}
        ),
      ),
    ),
    (
      "t4",
      tool_meta(
        (
          #|{"kind":"delete","locations":[{"path":"/w/old.txt"}]}
        ),
      ),
    ),
    (
      "t5",
      tool_meta(
        (
          #|{"kind":"read","locations":[{"path":"/w/c.mbt"}]}
        ),
      ),
    ),
  ])
  let entries : Array[Entry] = [
    { kind: Tool, key: "t1", text: "", status: "completed", },
    { kind: Agent, key: "m1", text: "接着改", status: "", },
    { kind: Tool, key: "t2", text: "", status: "completed", },
    { kind: Tool, key: "t3", text: "", status: "failed", },
    { kind: Tool, key: "t4", text: "", status: "completed", },
    { kind: Tool, key: "t5", text: "", status: "completed", },
  ]
  let changes = collect_changes(entries[:], tools)
  assert_eq(
    changes.map(c => {
      (
        display_path("/w/", c.path),
        c.added,
        c.removed,
        c.created,
        c.deleted,
        c.counted,
      )
    }),
    [
      ("a.mbt", 2, 1, false, false, true),
      ("new.md", 1, 0, true, false, true),
      ("old.txt", 0, 0, false, true, false),
    ],
  )
  assert_eq(display_path("/w", "/x/y.mbt"), "/x/y.mbt")
}

///|
test "时长：不到一秒、秒、分秒、整分钟、小时" {
  assert_eq(duration_text(0.0), "不到 1 秒")
  assert_eq(duration_text(999.0), "不到 1 秒")
  assert_eq(duration_text(12400.0), "12 秒")
  assert_eq(duration_text(65000.0), "1 分 5 秒")
  assert_eq(duration_text(120000.0), "2 分钟")
  assert_eq(duration_text(3600000.0), "1 小时")
  assert_eq(duration_text(7380000.0), "2 小时 3 分")
}
