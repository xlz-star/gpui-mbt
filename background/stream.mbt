///|
/// 消息流：C 代码在其他线程上不断送出消息（例如子进程的一行行输出），在主线程
/// 上按顺序取走。由创建它的包交给 MoonBit（`background.h` 的
/// `gpui_bg_stream_create`），例如 `@process.Child::stdout`。
///
/// 每推送一条消息都会唤醒主线程的事件循环；窗口程序里用 `App::listen` 在事件
/// 循环空闲前交付。流被释放后，之后推送的消息直接丢弃。
type Stream

///|
/// 从流里取到的一项。
#derive(Eq, Debug)
pub(all) enum StreamEvent {
  /// 一条消息
  Message(Bytes)
  /// 生产者已结束，消息也取完了，带上生产者给的结束码；之后一直返回它
  Finished(Int32)
}

///|
#borrow(stream)
extern "C" fn stream_state(stream : Stream, block : Bool) -> Int32 = "gpui_bg_stream_state"

///|
#borrow(stream)
extern "C" fn stream_pop(stream : Stream) -> Bytes = "gpui_bg_stream_pop"

///|
#borrow(stream)
extern "C" fn stream_code(stream : Stream) -> Int32 = "gpui_bg_stream_code"

///|
/// 取下一项，暂时没有时返回 `None`，不等待。
pub fn Stream::try_recv(self : Stream) -> StreamEvent? {
  self.recv(false)
}

///|
/// 取下一项，暂时没有就等待。会阻塞调用线程：测试和离屏程序用，窗口程序里用
/// `App::listen`。
pub fn Stream::wait_recv(self : Stream) -> StreamEvent {
  match self.recv(true) {
    Some(event) => event
    None => abort("消息流等待后没有取到任何东西")
  }
}

///|
/// 等到有消息可取、或者流已结束，不取走任何东西。会阻塞调用线程。
pub fn Stream::wait_ready(self : Stream) -> Unit {
  stream_state(self, true) |> ignore
}

///|
fn Stream::recv(self : Stream, block : Bool) -> StreamEvent? {
  match stream_state(self, block) {
    1 => Some(Message(stream_pop(self)))
    2 => Some(Finished(stream_code(self)))
    _ => None
  }
}
