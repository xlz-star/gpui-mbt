///|
/// 测试消息流：另起一个线程，每隔 `delay_ms` 毫秒推送 "msg i"，共 `count` 条，
/// 最后以 `count` 为结束码结束（见 `background.c`）。
extern "C" fn test_stream(
  count : Int32,
  delay_ms : Int32,
) -> @background.Stream = "gpui_bg_test_stream_new"

///|
fn text(event : @background.StreamEvent) -> String {
  match event {
    Message(bytes) => @utf8.decode_lossy(bytes)
    Finished(code) => "finished \{code}"
  }
}

///|
test "消息流：按推送顺序交付，取完后交付结束码，之后一直返回结束" {
  let stream = test_stream(50, 0)
  let received = []
  while true {
    let event = stream.wait_recv()
    received.push(text(event))
    if event is Finished(_) {
      break
    }
  }
  assert_eq(received.length(), 51)
  assert_eq(received[0], "msg 0")
  assert_eq(received[49], "msg 49")
  assert_eq(received[50], "finished 50")
  assert_eq(stream.try_recv(), Some(Finished(50)))
}

///|
test "消息流：还没有消息时 try_recv 不等待，wait_ready 等到有消息但不取走" {
  let stream = test_stream(1, 200)
  assert_eq(stream.try_recv(), None)
  stream.wait_ready()
  assert_eq(stream.try_recv().map(text), Some("msg 0"))
  assert_eq(stream.wait_recv(), Finished(1))
}

///|
test "消息流：生产者还在推送时释放流，之后的消息被丢弃，不会出错" {
  for _ in 0..<20 {
    let stream = test_stream(100, 0)
    stream.wait_ready()
  }
  let last = test_stream(3, 0)
  assert_eq(text(last.wait_recv()), "msg 0")
}
