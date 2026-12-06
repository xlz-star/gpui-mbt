///|
fn sample_note(
  kind : LineKind,
  old_no : Int32,
  new_no : Int32,
  text : String,
  note : String,
) -> Annotation {
  {
    source: "uncommitted",
    path: "src/a.mbt",
    kind,
    old_no,
    new_no,
    text,
    note,
  }
}

///|
test "批注提示：每条写明文件、新文件行号、那一行的内容和批注；删除的行说明是旧文件的行号" {
  let notes = [
    sample_note(Added, 0, 12, "let x = foo()", "这里要处理错误"),
    sample_note(Removed, 7, 0, "old()", "为什么删掉？\n请说明原因  "),
    sample_note(Context, 3, 4, "    indented", "缩进多了"),
  ]
  assert_eq(
    annotation_prompt(notes[:], "未提交"),
    (
      #|我在 diff（未提交）上批注了 3 处，请逐条处理：
      #|
      #|1. src/a.mbt 第 12 行
      #|   这一行：let x = foo()
      #|   批注：这里要处理错误
      #|
      #|2. src/a.mbt 旧文件第 7 行（这一行被删除了）
      #|   这一行：old()
      #|   批注：为什么删掉？
      #|         请说明原因
      #|
      #|3. src/a.mbt 第 4 行
      #|   这一行：    indented
      #|   批注：缩进多了
    ),
  )
}

///|
fn sample_files() -> Array[DiffFile] {
  parse_diff(
    [
      "diff --git a/src/a.mbt b/src/a.mbt", "--- a/src/a.mbt", "+++ b/src/a.mbt",
      "@@ -1,3 +1,5 @@", " keep", "+let x = foo()", "+other", " tail", "-gone",
    ][:],
  )
}

///|
test "批注重新对齐：行号和内容都没变原地不动，行号变了找内容一样且最近的行，内容没了就丢掉" {
  let files = sample_files()
  let same = sample_note(Added, 0, 2, "let x = foo()", "n")
  assert_eq(
    reanchor_note(same, files[:]).map(n => (n.old_no, n.new_no)),
    Some((0, 2)),
  )
  // 原来在第 9 行，现在内容在第 2 行
  let moved = sample_note(Added, 0, 9, "let x = foo()", "n")
  assert_eq(
    reanchor_note(moved, files[:]).map(n => (n.old_no, n.new_no)),
    Some((0, 2)),
  )
  // 删除行按旧文件行号找
  let removed = sample_note(Removed, 8, 0, "gone", "n")
  assert_eq(
    reanchor_note(removed, files[:]).map(n => (n.old_no, n.new_no)),
    Some((3, 0)),
  )
  // 内容改了、种类不对、文件不在
  assert_eq(
    reanchor_note(sample_note(Added, 0, 2, "let x = bar()", "n"), files[:])
    is None,
    true,
  )
  assert_eq(
    reanchor_note(sample_note(Removed, 0, 2, "let x = foo()", "n"), files[:])
    is None,
    true,
  )
  let other_file = {
    ..sample_note(Added, 0, 2, "let x = foo()", "n"),
    path: "src/b.mbt",
  }
  assert_eq(reanchor_note(other_file, files[:]) is None, true)
}

///|
test "批注的键和 diff 行的键一致，批注才能挂到行下面" {
  let files = sample_files()
  let line = files[0].lines[2]
  let note = sample_note(line.kind, line.old_no, line.new_no, line.text, "n")
  assert_eq(note.key(), line_key("src/a.mbt", line))
}
