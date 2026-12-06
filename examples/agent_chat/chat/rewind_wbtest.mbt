///|
test "回退说明：认得出回退到的轮次和改过的消息，普通消息不算" {
  let note = rewind_note(2, "把按钮改成蓝色\n再调一下间距")
  assert_true(note.has_prefix("（回退）"))
  assert_true(note.contains("第 3 轮"))
  assert_true(note.contains("以“把按钮改成蓝色”开头"))
  assert_eq(rewind_marker(note + "改成绿色"), Some((2, "改成绿色")))
  assert_eq(
    rewind_marker(rewind_note(11, "x") + "多行\n\n消息"),
    Some((11, "多行\n\n消息")),
  )
  assert_eq(rewind_marker("（回退）没有轮次"), None)
  assert_eq(rewind_marker("普通消息"), None)
}

///|
test "作废的轮次：回退到第 n 轮的那一轮把 n 到它前一轮作废，多次回退叠加" {
  let a = "第一轮"
  let b = "第二轮"
  // 第 3 轮回退到第 2 轮（下标 1）之前：第 2 轮作废
  let c = rewind_note(1, b) + "改过的第二轮"
  let d = "第四轮"
  // 第 5 轮回退到第 1 轮之前：第 1 到第 4 轮都作废
  let e = rewind_note(0, a) + "从头来"
  assert_eq(rewound_turns([a, b, c, d]), [1])
  assert_eq(rewound_turns([a, b, c, d, e]), [0, 1, 2, 3])
  assert_eq(rewound_turns([a, b]), [])
}
