///|
test "等你回复：结尾几行里有以问号结束的句子才算，行尾的 Markdown 标记和引号去掉再看，代码块里的不算" {
  assert_true(asks_user("改好了。要不要我顺便补测试？"))
  assert_true(
    asks_user(
      "**你喜欢红色还是蓝色？**\n- A. 红色\n- B. 蓝色\n回复之后告诉你。",
    ),
  )
  assert_true(asks_user("Should I continue?\n\n"))
  assert_true(asks_user("可以吗（还是先别动）？”"))
  assert_false(
    asks_user(
      "为什么会这样？\n原因是缓存没清。\n已经修好。\n测试都过了。\n提交了。",
    ),
  )
  assert_false(asks_user("```\nif x? {\n```"))
  assert_false(asks_user("做完了。"))
}
