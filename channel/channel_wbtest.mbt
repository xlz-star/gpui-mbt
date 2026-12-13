///|
test "通道先移除已完成请求，丢弃重复回复及取消后到达的结果" {
  let replies : Array[Bytes] = []
  let add = fn(result : Result[Bytes, ChannelError]) {
    if result is Ok(bytes) {
      replies.push(bytes)
    }
  }
  let first = register(Once(add))
  let second = register(Once(add))
  let third = register(Once(add))
  second.cancel()
  second.cancel()
  deliver(0, third.id, "", "", b"three")
  deliver(0, second.id, "", "", b"cancelled")
  deliver(0, first.id, "", "", b"one")
  deliver(0, first.id, "", "", b"duplicate")
  assert_eq(replies, [b"three", b"one"])
  assert_false(first.is_pending())
  assert_false(second.is_pending())
}

///|
test "事件可在回调内取消，结束与错误只通知一次" {
  let calls : Array[String] = []
  let on_end = () => calls.push("end")
  let subscription : Ref[ChannelTask?] = Ref(None)
  let on_event = fn(result : Result[Value, ChannelError]) {
    match result {
      Ok(String(text)) => {
        calls.push(text)
        if text == "stop" {
          subscription.val.unwrap().cancel()
        }
      }
      Err(err) => calls.push(err.code)
      _ => abort("unexpected value")
    }
  }
  let first = register(Stream(on_event, on_end))
  subscription.val = Some(first)
  deliver(2, first.id, "", "", encode_value(String("start")))
  deliver(2, first.id, "", "", encode_value(String("stop")))
  deliver(3, first.id, "", "", b"")
  let second = register(Stream(on_event, on_end))
  deliver(3, second.id, "", "", b"")
  deliver(3, second.id, "", "", b"")
  let third = register(Stream(on_event, on_end))
  deliver(2, third.id, "", "", b"")
  deliver(2, third.id, "", "", encode_value(String("late")))
  let fourth = register(Stream(on_event, on_end))
  deliver(1, fourth.id, "denied", "", b"")
  deliver(3, fourth.id, "", "", b"")
  assert_eq(calls, ["start", "stop", "end", "invalid_message", "denied"])
  assert_false(third.is_pending())
}

///|
test "原生主动请求可传二进制，注销或传入损坏消息返回明确错误" {
  let channel = MessageChannel("blob")
  channel.set_handler(
    Some(value => {
      guard value is Bytes(bytes) else {
        return Err({ code: "invalid_type", message: "", })
      }
      Ok(Int(bytes.length().to_int64()))
    }),
  )
  let bytes = encode_value(Bytes(b"a\x00b"))
  let reply = incoming("blob", bytes).unwrap()
  assert_true(decode_value(reply) is Int(3L))
  assert_eq(incoming("blob", b"").unwrap_err().code, "invalid_message")
  assert_eq(
    incoming("blob", encode_value(Null)).unwrap_err().code,
    "invalid_type",
  )
  channel.set_handler(None)
  assert_eq(incoming("blob", bytes).unwrap_err().code, "not_implemented")
}
