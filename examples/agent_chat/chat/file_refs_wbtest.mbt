///|
test "回答里的文件名：行号后缀的几种写法；不是行号的冒号保留在路径里" {
  assert_eq(split_line_suffix("src/a.mbt:12"), ("src/a.mbt", Some(12)))
  assert_eq(split_line_suffix("src/a.mbt:12:3"), ("src/a.mbt", Some(12)))
  assert_eq(split_line_suffix("docs/说明.md#L7"), ("docs/说明.md", Some(7)))
  assert_eq(split_line_suffix("src/a.mbt"), ("src/a.mbt", None))
  assert_eq(split_line_suffix("a:b.txt"), ("a:b.txt", None))
  assert_eq(split_line_suffix("a.mbt:0"), ("a.mbt:0", None))
  if @host.WINDOWS {
    assert_true(looks_like_path("C:\\src\\a.mbt:12:3"))
    assert_eq(
      split_line_suffix("C:\\src\\a.mbt:12:3"),
      ("C:\\src\\a.mbt", Some(12)),
    )
    assert_eq(split_line_suffix("C:/a.mbt"), ("C:/a.mbt", None))
    assert_eq(dirname("C:/a.mbt"), "C:/")
    assert_eq(@host.absolute_path("D:/work", "C:\\src\\a.mbt"), "C:/src/a.mbt")
  }
}

///|
test "回答里的文件名：先按样子筛，标识符、函数调用、带空格的不算" {
  assert_true(looks_like_path("src/main.mbt"))
  assert_true(looks_like_path("README.md"))
  assert_true(looks_like_path("docs/设计.md:3"))
  assert_false(looks_like_path("println"))
  assert_false(looks_like_path("foo(bar).baz"))
  assert_false(looks_like_path("a b.md"))
  assert_false(looks_like_path(""))
}

///|
test "回答里的文件名：只有工作目录里存在的文件才算，目录不算" {
  let app = @ui.App::new()
  let chat = test_chat(app).read(app)
  let root = @host.slashes(@env.current_dir().unwrap())
  let dir = "\{root}/agent chat refs \{@env.now()}"
  @fs.create_dir(dir)
  @fs.write_string_to_file("\{dir}/a.txt", "hi")
  chat.cwd = dir
  assert_eq(chat.file_ref("a.txt:2"), Some(("\{dir}/a.txt", Some(2))))
  assert_eq(chat.file_ref("./a.txt"), Some(("\{dir}/a.txt", None)))
  assert_eq(chat.file_ref("\{dir}/a.txt"), Some(("\{dir}/a.txt", None)))
  assert_eq(chat.file_ref("b.txt"), None)
  assert_eq(chat.file_ref("../test-file-refs"), None)
  @fs.remove_file("\{dir}/a.txt")
  @fs.remove_dir(dir)
}
