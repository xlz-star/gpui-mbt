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
    Note(n) => "note \{n}"
    NewNote => "new note"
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

///|
/// 测试用：一行的种类、行号和内容。
fn diff_line(
  kind : LineKind,
  old_no : Int32,
  new_no : Int32,
  text : String,
) -> DiffLine {
  { kind, old_no, new_no, text, }
}

///|
test "词级 diff：只标出变化的片段，相邻的合并，下标按 UTF-16" {
  // 变量名和数字各自变了
  assert_eq(
    word_diff("let x = 1", "let y = 2"),
    Some(([(4, 5), (8, 9)], [(4, 5), (8, 9)])),
  )
  // 中间插入了几个词：旧行没有标记，新行标出插入的整段（含中间的空白）
  assert_eq(word_diff("call(a, d)", "call(a, b, c, d)"), Some(([], [(8, 14)])))
  // 点号隔开的名字按词比较
  assert_eq(word_diff("self.name", "self.title"), Some(([(5, 9)], [(5, 10)])))
  // emoji 占两个 UTF-16 单元，后面的下标跟着往后挪
  assert_eq(
    word_diff("😀 foo bar", "😀 foo baz"),
    Some(([(7, 10)], [(7, 10)])),
  )
}

///|
test "词级 diff：中文每个字一段，只标出不同的字" {
  assert_eq(
    word_diff("你好，世界！", "你好，宇宙！"),
    Some(([(3, 5)], [(3, 5)])),
  )
  // 中英混排：英文单词整体比较
  assert_eq(
    word_diff("读取 config 文件", "读取 settings 文件"),
    Some(([(3, 9)], [(3, 11)])),
  )
}

///|
test "词级 diff：空白的变化也标出来，只差空白但没有别的内容时不标" {
  // 两个空格变成一个
  assert_eq(word_diff("a  b", "a b"), Some(([(1, 3)], [(1, 2)])))
  // 缩进变了
  assert_eq(word_diff("    return x", "  return x"), Some(([(0, 4)], [(0, 2)])))
  // 内容相同
  assert_eq(word_diff("same", "same"), None)
  // 只有空白，没有可比较的文字
  assert_eq(word_diff("  ", "    "), None)
}

///|
test "词级 diff：两行几乎完全不同时不做词级标注" {
  assert_eq(word_diff("今天天气很好", "明日は雨"), None)
  assert_eq(word_diff("return value;", "import foo from \"bar\""), None)
  // 只在缩进上相同不算相似
  assert_eq(word_diff("        foo.bar()", "        let z = 5"), None)
  // 太长的行不比较
  let long = "a ".repeat(2000)
  assert_eq(word_diff(long, long + "b"), None)
}

///|
test "删除行和新增行配对：第 k 条配第 k 条，数量对不上的多余行没有配对" {
  let lines = [
    diff_line(Hunk, 0, 0, "@@ -1,5 +1,4 @@"),
    diff_line(Context, 1, 1, "head"),
    diff_line(Removed, 2, 0, "old a"),
    diff_line(Removed, 3, 0, "old b"),
    diff_line(Removed, 4, 0, "old c"),
    diff_line(Added, 0, 2, "new a"),
    diff_line(Added, 0, 3, "new b"),
    diff_line(Context, 5, 4, "tail"),
    diff_line(Added, 0, 5, "alone"),
  ]
  assert_eq(lines.mapi((i, _) => paired_line(lines, i)), [
    None,
    None,
    Some(5),
    Some(6),
    None,
    Some(2),
    Some(3),
    None,
    None,
  ])
}

///|
test "删除行和新增行配对：中间隔着“文件末尾没有换行”也配得上" {
  let lines = [
    diff_line(Removed, 1, 0, "keep"),
    diff_line(NoNewline, 0, 0, " No newline at end of file"),
    diff_line(Added, 0, 1, "keep!"),
  ]
  assert_eq(paired_line(lines, 0), Some(2))
  assert_eq(paired_line(lines, 2), Some(0))
}

///|
test "行的强调片段：成对的行取各自变化的部分，没有配对或差得太多的行没有" {
  let lines = [
    diff_line(Removed, 1, 0, "let x = 1"),
    diff_line(Removed, 2, 0, "完全不同的一行"),
    diff_line(Added, 0, 1, "let y = 1"),
    diff_line(Added, 0, 2, "zzz"),
    diff_line(Added, 0, 3, "多出来的"),
    diff_line(Context, 3, 4, "tail"),
  ]
  assert_eq(lines.mapi((i, _) => line_emphasis(lines, i)), [
    [(4, 5)],
    [],
    [(4, 5)],
    [],
    [],
    [],
  ])
}

///|
test "展开成行：批注排在所在行下面，输入框排在那一行的批注后面；上下文行以外的行不挂批注" {
  let files = parse_diff(fixture[:11])
  let key = (l : Int32) => line_key(files[0].path, files[0].lines[l])
  // 第 0 行是 @@，第 1 行是上下文行 "one"，第 2 行是删除行 "two"
  let rows = diff_rows(
    files[:],
    Map([]),
    notes=Map([(key(1), [0, 1]), (key(0), [2])]),
    draft=Some(key(2)),
  ).map(row_name)
  assert_eq(rows[:6].to_owned(), [
    "file 0", "line 0:0", "line 0:1", "note 0", "note 1", "line 0:2",
  ])
  assert_eq(rows[6:8].to_owned(), ["new note", "line 0:3"])
}
