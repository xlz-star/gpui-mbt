///|
/// 真实的 `git -c core.quotePath=false diff -M` 输出（节选）。
let fixture : Array[String] = [
  "diff --git a/a.txt b/a.txt", "index f384549..02b5054 100644", "--- a/a.txt", "+++ b/a.txt",
  "@@ -1,4 +1,5 @@", " one", "-two", "+TWO", " three", " four", "+five", "diff --git a/bin.dat b/bin.dat",
  "index 8352675..c5793f9 100644", "Binary files a/bin.dat and b/bin.dat differ",
  "diff --git a/move_me.txt b/moved file.txt", "similarity index 75%", "rename from move_me.txt",
  "rename to moved file.txt", "index 04ec35a..a470291 100644", "--- a/move_me.txt",
  "+++ b/moved file.txt\t", "@@ -1,3 +1,4 @@", " x", " y", " z", "+w", "diff --git a/nonl.txt b/nonl.txt",
  "index c693f13..2fa992c 100644", "--- a/nonl.txt", "+++ b/nonl.txt", "@@ -1 +1 @@",
  "-keep", "\\ No newline at end of file", "+keep", "diff --git a/old.txt b/old.txt",
  "deleted file mode 100644", "index 286c5f5..0000000", "--- a/old.txt", "+++ /dev/null",
  "@@ -1 +0,0 @@", "-gone", "diff --git a/tabs.c b/tabs.c", "index 34d9afd..e3bf371 100644",
  "--- a/tabs.c", "+++ b/tabs.c", "@@ -1 +1,2 @@", " tab\tline", "+\tmore", "diff --git a/tool.sh b/tool.sh",
  "old mode 100644", "new mode 100755", "diff --git \"a/we\\tird\" \"b/we\\tird\"",
  "new file mode 100644", "index 0000000..bca70f3", "--- /dev/null", "+++ \"b/we\\tird\"",
  "@@ -0,0 +1 @@", "+q", "diff --git a/中文 名.md b/中文 名.md", "new file mode 100644",
  "index 0000000..856af18", "--- /dev/null", "+++ b/中文 名.md\t", "@@ -0,0 +1 @@",
  "+新",
]

///|
/// 测试里比较用的名字：状态、行的种类、面板里的行。
fn status_name(status : FileStatus) -> String {
  match status {
    Modified => "M"
    Added => "A"
    Deleted => "D"
    Renamed => "R"
  }
}

///|
fn kind_name(kind : LineKind) -> String {
  match kind {
    Hunk => "@@"
    Context => " "
    Added => "+"
    Removed => "-"
    NoNewline => "\\"
  }
}

///|
fn row_name(row : DiffRow) -> String {
  match row {
    FileHeader(f) => "file \{f}"
    Line(f, l) => "line \{f}:\{l}"
    NoContent(f) => "empty \{f}"
  }
}

///|
test "diff 解析：按文件拆开，状态、路径、增删行数；改名、删除、新建、二进制、只改权限" {
  let files = parse_diff(fixture[:])
  assert_eq(
    files.map(f => {
      (f.path, f.old_path, status_name(f.status), f.binary, f.added, f.removed)
    }),
    [
      ("a.txt", "a.txt", "M", false, 2, 1),
      ("bin.dat", "bin.dat", "M", true, 0, 0),
      ("moved file.txt", "move_me.txt", "R", false, 1, 0),
      ("nonl.txt", "nonl.txt", "M", false, 1, 1),
      ("old.txt", "old.txt", "D", false, 0, 1),
      ("tabs.c", "tabs.c", "M", false, 1, 0),
      ("tool.sh", "tool.sh", "M", false, 0, 0),
      ("we\tird", "we\tird", "A", false, 1, 0),
      ("中文 名.md", "中文 名.md", "A", false, 1, 0),
    ],
  )
  assert_eq(diff_totals(files[:]), (9, 7, 3))
}

///|
test "diff 解析：两边行号分别累加，制表符展开，“文件末尾没有换行”单独一行" {
  let files = parse_diff(fixture[:])
  let lines = (i : Int32) => {
    files[i].lines.map(l => (kind_name(l.kind), l.old_no, l.new_no, l.text))
  }
  assert_eq(lines(0), [
    ("@@", 0, 0, "@@ -1,4 +1,5 @@"),
    (" ", 1, 1, "one"),
    ("-", 2, 0, "two"),
    ("+", 0, 2, "TWO"),
    (" ", 3, 3, "three"),
    (" ", 4, 4, "four"),
    ("+", 0, 5, "five"),
  ])
  assert_eq(lines(3)[1:].to_owned(), [
    ("-", 1, 0, "keep"),
    ("\\", 0, 0, " No newline at end of file"),
    ("+", 0, 1, "keep"),
  ])
  assert_eq(lines(5)[1:].to_owned(), [
    (" ", 1, 1, "tab line"),
    ("+", 0, 2, "    more"),
  ])
  assert_eq(lines(4)[1:].to_owned(), [("-", 1, 0, "gone")])
}

///|
test "引号路径：C 转义和八进制 UTF-8 字节还原；/dev/null 没有路径" {
  assert_eq(
    unquote_path("\"\\344\\270\\255\\346\\226\\207 \\345\\220\\215.md\""),
    "中文 名.md",
  )
  assert_eq(unquote_path("\"a\\\"b\\\\c\\nd\""), "a\"b\\c\nd")
  assert_eq(unquote_path("plain"), "plain")
  assert_eq(header_path("/dev/null"), None)
  assert_eq(header_path("\"b/x y\"\t"), Some("x y"))
  // 只有 diff --git 行时：两边相同的路径从长度推出，路径里有 " b/" 也不会切错
  assert_eq(git_line_path("a/x b/y b/x b/y"), "x b/y")
  assert_eq(git_line_path("\"a/\\346\\226\\207\" \"b/\\346\\226\\207\""), "文")
  // 解析整段：quotePath 打开时的中文路径
  let files = parse_diff(
    [
      "diff --git \"a/\\344\\270\\255.md\" \"b/\\344\\270\\255.md\"", "new file mode 100644",
      "index 0000000..856af18", "Binary files /dev/null and \"b/\\344\\270\\255.md\" differ",
    ][:],
  )
  assert_eq(files.map(f => (f.path, status_name(f.status), f.binary)), [
    ("中.md", "A", true),
  ])
}

///|
test "展开成行：折叠的文件只剩标题，没有内容的文件有一行说明" {
  let files = parse_diff(fixture[:])
  let rows = diff_rows(files[:2], Map([])).map(row_name)
  assert_eq(rows.length(), 1 + 7 + 1 + 1)
  assert_eq(rows[1:3].to_owned(), ["line 0:0", "line 0:1"])
  assert_eq(rows[8:].to_owned(), ["file 1", "empty 1"])
  assert_eq(diff_rows(files[:2], Map([("a.txt", true)])).map(row_name), [
    "file 0", "file 1", "empty 1",
  ])
}
