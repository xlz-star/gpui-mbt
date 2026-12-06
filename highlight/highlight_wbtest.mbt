///|
test "语言表里的名字都是模式认识的" {
  for entry in language_extensions {
    assert_true(is_known(entry.0), msg="扩展名表: \{entry.0}")
  }
  for entry in fence_aliases {
    assert_true(is_known(entry.0), msg="别名表: \{entry.0}")
  }
  for entry in language_filenames {
    assert_true(is_known(entry.0), msg="文件名表: \{entry.0}")
  }
}
