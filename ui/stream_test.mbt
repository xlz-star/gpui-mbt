///|
/// `background.c` 的测试消息流：另起一个线程，每隔 `delay_ms` 毫秒推送
/// "msg i"，共 `count` 条，最后以 `count` 为结束码结束。
extern "C" fn test_stream(
  count : Int32,
  delay_ms : Int32,
) -> @background.Stream = "gpui_bg_test_stream_new"

///|
test "App::listen：按顺序交付消息，结束时调用 on_finished，之后不再收听" {
  let app = @ui.App::new()
  let stream = test_stream(5, 0)
  let log = []
  app.listen(stream, (bytes, _) => log.push(@utf8.decode_lossy(bytes)), on_finished=(
    code,
    _,
  ) => log.push("end \{code}"))
  while log.last() != Some("end 5") {
    stream.wait_ready()
    app.poll_background() |> ignore
  }
  assert_eq(log, ["msg 0", "msg 1", "msg 2", "msg 3", "msg 4", "end 5"])
  assert_eq(app.poll_background(), 0)
}

///|
priv struct Inbox {
  mut count : Int32
}

///|
test "Context::listen：在实体的更新中交付，实体释放后丢弃消息" {
  let app = @ui.App::new()
  let seen = Ref(0)
  let inbox = app.new_entity(_ => Inbox::{ count: 0, })
  let stream = test_stream(4, 30)
  inbox.update(app, (_, cx) => {
    cx.listen(stream, (this, _, _) => {
      this.count += 1
      seen.val = this.count
    })
  })
  stream.wait_ready()
  app.poll_background() |> ignore
  assert_true(seen.val >= 1)
  let before_release = seen.val
  app.release(inbox)
  for _ in 0..<10 {
    stream.wait_ready()
    app.poll_background() |> ignore
  }
  assert_eq(seen.val, before_release)
  assert_eq(stream.try_recv(), Some(Finished(4)))
}
