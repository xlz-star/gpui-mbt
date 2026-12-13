///|
test "附件：按扩展名认出图片；非图片和不收图片的 agent 发 resource_link，地址按 UTF-8 转义" {
  assert_eq(image_mime("/a/截图.PNG"), Some("image/png"))
  assert_eq(image_mime("/a/b.jpeg"), Some("image/jpeg"))
  assert_eq(image_mime("/a/b.txt"), None)
  assert_eq(path_uri("/a b/文件.txt"), "file:///a%20b/%E6%96%87%E4%BB%B6.txt")
  if @host.WINDOWS {
    assert_eq(
      path_uri("C:\\work dir\\a#b.txt"),
      "file:///C:/work%20dir/a%23b.txt",
    )
    assert_eq(
      path_uri("\\\\server\\share\\a b.txt"),
      "file://server/share/a%20b.txt",
    )
    assert_eq(
      file_uri("D:\\项目\\", "src/a.mbt"),
      "file:///D:/%E9%A1%B9%E7%9B%AE/src/a.mbt",
    )
    assert_eq(Attachment::new("C:\\work\\说明.md").name(), "说明.md")
  } else {
    assert_eq(path_uri("/tmp/a\\b"), "file:///tmp/a%5Cb")
  }
  let doc = Attachment::new("/a b/说明.md")
  assert_eq(
    doc.content(true).stringify(),
    "{\"type\":\"resource_link\",\"uri\":\"file:///a%20b/%E8%AF%B4%E6%98%8E.md\",\"name\":\"说明.md\"}",
  )
  // 图片读不到时也退回链接
  let missing = Attachment::new("/没有这个文件.png")
  assert_true(missing.content(true).stringify().contains("resource_link"))
}

///|
test "回放：用户消息里的图片和文件链接记成附件，正文里 @ 引用过的不重复" {
  let t = Transcript::new()
  let replay = (json : String) => {
    t.replay(
      @json.parse(json) catch {
        e => abort("测试数据不是合法 JSON：\{e}")
      },
    )
  }
  replay(
    (
      #|{"sessionUpdate":"user_message_chunk","messageId":"u1","content":{"type":"text","text":"看看 @src/a.mbt 和截图"}}
    ),
  )
  replay(
    (
      #|{"sessionUpdate":"user_message_chunk","messageId":"u1","content":{"type":"resource_link","uri":"file:///p/src/a.mbt","name":"src/a.mbt"}}
    ),
  )
  replay(
    (
      #|{"sessionUpdate":"user_message_chunk","messageId":"u1","content":{"type":"image","mimeType":"image/png","data":"AAAA"}}
    ),
  )
  replay(
    (
      #|{"sessionUpdate":"user_message_chunk","messageId":"u1","content":{"type":"resource_link","uri":"file:///p/notes.md","name":"notes.md"}}
    ),
  )
  assert_eq(t.attachments(0).to_owned(), ["图片", "notes.md"])
}
