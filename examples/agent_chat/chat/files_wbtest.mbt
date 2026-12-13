///|
fn row_names(rows : Array[TreeRow]) -> Array[String] {
  rows.map(row => {
    "\{"  ".repeat(row.depth)}\{row.name}\{if row.is_dir { "/" } else { "" }}"
  })
}

///|
test "文件树：文件夹在前、名字不分大小写排序，重复的路径只算一个" {
  let root = build_tree([
    "src/b.mbt", "src/a/y.mbt", "README.md", "src/a/x.mbt", "docs/z.md", "README.md",
    "a.txt", "B.txt", "src/Util.mbt",
  ])
  assert_eq(row_names(flatten_tree(root, Map([]))), [
    "docs/", "src/", "a.txt", "B.txt", "README.md",
  ])
  let expanded : Map[String, Bool] = Map([])
  expanded.set("src/", true)
  assert_eq(row_names(flatten_tree(root, expanded)), [
    "docs/", "src/", "  a/", "  b.mbt", "  Util.mbt", "a.txt", "B.txt", "README.md",
  ])
  expanded.set("src/a/", true)
  expanded.set("docs/", true)
  assert_eq(row_names(flatten_tree(root, expanded)), [
    "docs/", "  z.md", "src/", "  a/", "    x.mbt", "    y.mbt", "  b.mbt", "  Util.mbt",
    "a.txt", "B.txt", "README.md",
  ])
}

///|
test "文件树：行带路径和展开状态，点目录用的路径带结尾的斜杠" {
  let root = build_tree(["src/ui/div.mbt"])
  let expanded : Map[String, Bool] = Map([])
  expanded.set("src/", true)
  let rows = flatten_tree(root, expanded)
  assert_eq(rows.map(r => (r.path, r.depth, r.is_dir, r.open)), [
    ("src/", 0, true, true),
    ("src/ui/", 1, true, false),
  ])
  // 没展开的目录，里面的东西不出现，哪怕里面层级更深的目录标了展开
  expanded.set("src/", false)
  expanded.set("src/ui/", true)
  assert_eq(flatten_tree(root, expanded).length(), 1)
}

///|
test "文件树：空列表和只有根目录文件" {
  assert_eq(flatten_tree(build_tree([]), Map([])).length(), 0)
  assert_eq(row_names(flatten_tree(build_tree(["a", "", "b"]), Map([]))), [
    "a", "b",
  ])
}

///|
test "git status：状态字母、特殊路径和各级有改动的目录" {
  let marks = parse_file_marks([
    " M src/a.mbt", "?? new.txt", "A  added.txt", "AM both.txt", " D gone.txt", "D  staged-gone.txt",
    "MM src/ui/both.mbt", "UU conflict.txt", "?? \"a b/c.txt\"", "", "x", "?? ",
  ])
  assert_eq(marks.get("src/a.mbt").map(m => m.letter()), Some("M"))
  assert_eq(marks.get("new.txt").map(m => m.letter()), Some("A"))
  assert_eq(marks.get("added.txt").map(m => m.letter()), Some("A"))
  assert_eq(marks.get("both.txt").map(m => m.letter()), Some("A"))
  assert_eq(marks.get("gone.txt").map(m => m.letter()), Some("D"))
  assert_eq(marks.get("staged-gone.txt").map(m => m.letter()), Some("D"))
  assert_eq(marks.get("src/ui/both.mbt").map(m => m.letter()), Some("M"))
  assert_eq(marks.get("conflict.txt").map(m => m.letter()), Some("M"))
  assert_eq(marks.get("a b/c.txt").map(m => m.letter()), Some("A"))
  assert_eq(marks.length(), 9)
  let dirs = dirty_dirs_of(marks)
  assert_eq(dirs.contains("src/"), true)
  assert_eq(dirs.contains("src/ui/"), true)
  assert_eq(dirs.contains("a b/"), true)
  assert_eq(dirs.contains("docs/"), false)
}

///|
test "系统目录枚举：保留中文与空格，排除构建产物，@ 引用不列隐藏文件" {
  let dir = @host.absolute_path(
    @env.current_dir().unwrap(),
    "list files \{@env.now()}",
  )
  @fs.create_dir(dir)
  @fs.create_dir("\{dir}/src")
  @fs.create_dir("\{dir}/_build")
  let names = ["src/说明 1.md", ".hidden", "_build/out"]
  for name in names {
    @fs.write_string_to_file("\{dir}/\{name}", "test")
  }
  let listed = (mentions : Bool) => {
    let (program, args) = list_directory_command(mentions~)
    let child = @process.spawn(program, args, cwd=dir) catch {
      @process.ProcessError(message) =>
        abort("启动目录枚举失败：\{message}")
    }
    child.close_stdin()
    let index = FileIndex::new()
    let stream = child.stdout()
    while true {
      match stream.wait_recv() {
        Message(bytes) => index.add(@utf8.decode_lossy(bytes))
        Finished(0) => break
        Finished(code) => abort("目录枚举失败：\{code}")
      }
    }
    index
  }
  let tree = listed(false)
  let mentions = listed(true)
  for name in names {
    @fs.remove_file("\{dir}/\{name}")
  }
  @fs.remove_dir("\{dir}/src")
  @fs.remove_dir("\{dir}/_build")
  @fs.remove_dir(dir)
  assert_true(tree.known.contains("src/说明 1.md"))
  assert_true(tree.known.contains(".hidden"))
  assert_false(tree.known.contains("_build/out"))
  assert_eq(mentions.paths, ["src/", "src/说明 1.md"])
}

///|
test "文件树状态：载入时去掉 ./ 和行尾的回车，过滤按模糊匹配列出文件" {
  let tree = FileTree::new("/p")
  tree.set_files(
    [
      "./src/main.mbt\r", "./src/mentions.mbt", "docs/main.md", "docs/readme.md",
      "",
    ],
    false,
  )
  assert_eq(tree.index.paths.length(), 4)
  assert_eq(row_names(tree.visible_rows("")), ["docs/", "src/"])
  let rows = tree.visible_rows("main")
  assert_eq(rows.map(r => r.path).length(), 2)
  assert_true(rows.map(r => r.path).contains("src/main.mbt"))
  assert_true(rows.map(r => r.path).contains("docs/main.md"))
  assert_eq(rows.map(r => r.depth), [0, 0])
  assert_eq(tree.visible_rows("zzz").length(), 0)
  // 展开折叠后，行重新摊开
  tree.toggle("docs/")
  assert_eq(row_names(tree.visible_rows("")), [
    "docs/", "  main.md", "  readme.md", "src/",
  ])
  tree.toggle("docs/")
  assert_eq(row_names(tree.visible_rows("")), ["docs/", "src/"])
}

///|
test "文件树状态：超过上限只留前面的并标出" {
  let tree = FileTree::new("/p")
  let lines = Array::makei(max_files + 5, i => "f\{i}")
  tree.set_files(lines, false)
  assert_eq(tree.index.paths.length(), max_files)
  assert_true(tree.truncated)
}

///|
test "文件查看：制表符对齐到 4 列，去掉回车，长行截短" {
  assert_eq(display_line("\tx"), "    x")
  assert_eq(display_line("ab\tc"), "ab  c")
  assert_eq(display_line("abcd\te"), "abcd    e")
  assert_eq(display_line("a\r"), "a")
  let long = "x".repeat(max_line_chars + 50)
  let shown = display_line(long)
  assert_eq(shown.length(), max_line_chars + 1)
  assert_true(shown.has_suffix("…"))
  // 刚好一行的上限，不加省略号
  assert_eq(
    display_line("y".repeat(max_line_chars)),
    "y".repeat(max_line_chars),
  )
}

///|
test "文件查看：以换行结尾不多出空行，空文件是一个空行" {
  assert_eq(text_lines("a\nb\n"), ["a", "b"])
  assert_eq(text_lines("a\n\nb"), ["a", "", "b"])
  assert_eq(text_lines("a\r\nb\r\n"), ["a", "b"])
  assert_eq(text_lines(""), [""])
  assert_eq(text_lines("\n"), [""])
}

///|
test "文件查看：图片只认 PNG 和 JPEG 的扩展名，大小的显示" {
  assert_true(is_image_name("logo.png"))
  assert_true(is_image_name("a.jpeg"))
  assert_true(is_image_name("a.jpg"))
  assert_false(is_image_name("logo.svg"))
  assert_false(is_image_name("png"))
  assert_eq(size_text(512L), "512 字节")
  assert_eq(size_text(1536L), "1.5 KB")
  assert_eq(size_text(3145728L), "3.0 MB")
}
