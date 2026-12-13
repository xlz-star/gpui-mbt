///|
/// 原生错误。code 供应用匹配，message 为诊断文本。
#derive(Eq, Debug)
pub(all) struct ChannelError {
  code : String
  message : String
}

///|
/// 原生宿主中的一次请求或持续订阅。调用 cancel 后不会再交付结果。
struct ChannelTask {
  id : Int64
}

///|
priv enum Pending {
  Once((Result[Bytes, ChannelError]) -> Unit)
  Stream((Result[Value, ChannelError]) -> Unit, () -> Unit)
}

///|
let next_request : Ref[Int64] = Ref(0L)

///|
let pending : Map[Int64, Pending] = Map([])

///|
let handlers : Map[String, (Bytes) -> Result[Bytes, ChannelError]] = Map([])

///|
// 与 GPUI.h、GPUIMessenger.java 约定的请求类型。结果延后到主线程交付。
#borrow(name, action, data)
extern "C" fn send_native(
  kind : Int32,
  id : Int64,
  name : String,
  action : String,
  data : Bytes,
) -> Bool = "gpui_mobile_send"

///|
fn send(
  kind : Int32,
  id : Int64,
  name : String,
  action : String,
  data : Bytes,
) -> Bool {
  (@host.IOS || @host.ANDROID || @host.OHOS) &&
  send_native(kind, id, name, action, data)
}

///|
pub fn ChannelTask::cancel(self : ChannelTask) -> Unit {
  if pending.contains(self.id) {
    pending.remove(self.id)
    send(3, self.id, "", "", b"") |> ignore
  }
}

///|
pub fn ChannelTask::is_pending(self : ChannelTask) -> Bool {
  pending.contains(self.id)
}

///|
fn register(call : Pending) -> ChannelTask {
  next_request.val += 1L
  let id = next_request.val
  pending[id] = call
  { id, }
}

///|
fn codec_error() -> ChannelError {
  { code: "invalid_message", message: "无法编码或解码通道参数", }
}

///|
fn pack(value : Value) -> Result[Bytes, ChannelError] {
  let bytes = encode_value(value) catch { _ => return Err(codec_error()) }
  Ok(bytes)
}

///|
fn unpack(bytes : Bytes) -> Result[Value, ChannelError] {
  let value = decode_value(bytes) catch { _ => return Err(codec_error()) }
  Ok(value)
}

///|
fn request(
  kind : Int32,
  name : String,
  action : String,
  payload : Result[Bytes, ChannelError],
  callback : Pending,
) -> ChannelTask {
  let task = register(callback)
  let error : ChannelError = match payload {
    Ok(bytes) => {
      if send(kind, task.id, name, action, bytes) {
        return task
      }
      { code: "unavailable", message: "未连接原生宿主", }
    }
    Err(error) => error
  }
  // 本地编码错误也不能重入调用方正在更新的实体。
  @mobile.defer_reply(() => deliver(1, task.id, error.code, error.message, b""))
  task
}

///|
/// 原始二进制请求。大块原生资源可改用 Buffer 句柄。
pub fn send_binary(
  name : String,
  data : Bytes,
  reply : (Result[Bytes, ChannelError]) -> Unit,
) -> ChannelTask {
  request(0, name, "", Ok(data), Once(reply))
}

///|
/// 处理从原生端发来的二进制消息，传 None 注销。处理函数在主线程执行。
pub fn set_binary_handler(
  name : String,
  handler : ((Bytes) -> Result[Bytes, ChannelError])?,
) -> Unit {
  match handler {
    None => handlers.remove(name)
    Some(f) => handlers[name] = f
  }
}

///|
/// 按名称调用原生端注册的方法。
pub(all) struct MethodChannel(String)

///|
pub fn MethodChannel::invoke(
  self : MethodChannel,
  action : String,
  arguments~ : Value = Null,
  reply : (Result[Value, ChannelError]) -> Unit,
) -> ChannelTask {
  request(
    1,
    self.0,
    action,
    pack(arguments),
    Once(result => reply(result.bind(unpack))),
  )
}

///|
/// 结构化双向消息。每个名称对应一个二进制处理函数。
pub(all) struct MessageChannel(String)

///|
pub fn MessageChannel::send(
  self : MessageChannel,
  value : Value,
  reply : (Result[Value, ChannelError]) -> Unit,
) -> ChannelTask {
  request(
    0,
    self.0,
    "",
    pack(value),
    Once(result => reply(result.bind(unpack))),
  )
}

///|
pub fn MessageChannel::set_handler(
  self : MessageChannel,
  handler : ((Value) -> Result[Value, ChannelError])?,
) -> Unit {
  match handler {
    None => set_binary_handler(self.0, None)
    Some(f) =>
      set_binary_handler(self.0, Some(data => unpack(data).bind(f).bind(pack)))
  }
}

///|
/// 订阅原生事件源。发生错误、正常结束或取消时释放订阅。
pub(all) struct EventChannel(String)

///|
pub fn EventChannel::listen(
  self : EventChannel,
  arguments~ : Value = Null,
  on_end~ : () -> Unit = () => (),
  on_event : (Result[Value, ChannelError]) -> Unit,
) -> ChannelTask {
  request(2, self.0, "", pack(arguments), Stream(on_event, on_end))
}

///|
fn incoming(name : String, payload : Bytes) -> Result[Bytes, ChannelError] {
  match handlers.get(name) {
    Some(f) => f(payload)
    None => Err({ code: "not_implemented", message: name, })
  }
}

///|
// GPUI.h 中的 GPUIDelivery。先移除已完成的请求，再调用用户代码。
#doc(hidden)
pub fn deliver(
  kind : Int32,
  id : Int64,
  name : String,
  message : String,
  payload : Bytes,
) -> Unit {
  if kind == 4 {
    match incoming(name, payload) {
      Ok(data) => send(4, id, "", "", data) |> ignore
      Err(error) => send(5, id, error.code, error.message, b"") |> ignore
    }
    return
  }
  guard pending.get(id) is Some(call) else { return }
  match call {
    Once(reply) => {
      pending.remove(id)
      if kind == 0 {
        reply(Ok(payload))
      } else {
        reply(Err({ code: name, message, }))
      }
    }
    Stream(on_event, on_end) =>
      if kind == 2 {
        let event = unpack(payload)
        if event is Err(_) {
          let task : ChannelTask = { id, }
          task.cancel()
        }
        on_event(event)
      } else {
        pending.remove(id)
        if kind == 3 {
          on_end()
        } else {
          on_event(Err({ code: name, message, }))
        }
      }
  }
}
