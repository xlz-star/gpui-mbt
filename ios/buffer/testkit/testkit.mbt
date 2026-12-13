///|
/// ios/buffer 的测试辅助（C 实现见 testkit.c），模拟应用自己的 Direct.c、外部内存
/// 和工作线程。
///
/// 内容为 `(seed + i * 7) & 0xFF` 的外部内存缓冲区；释放时 `released()` 加一。
pub extern "C" fn external(length : Int32, seed : Int32) -> @buffer.Buffer = "gpui_buffer_test_external"

///|
/// 稀疏大缓冲区：匿名映射 `length` 字节，只在 `marker` 起的 8 字节写入 1 到 8。
pub extern "C" fn huge(length : Int64, marker : Int64) -> @buffer.Buffer = "gpui_buffer_test_huge"

///|
/// 没有释放回调的静态数据 `[10, 20, 30, 40, 50, 60]`。
pub extern "C" fn static_data() -> @buffer.Buffer = "gpui_buffer_test_static"

///|
/// 长度为 0、`bytes` 为 NULL 的外部缓冲区。
pub extern "C" fn external_empty() -> @buffer.Buffer = "gpui_buffer_test_external_empty"

///|
/// 外部内存的释放回调累计被调用的次数，以及其中不在创建线程上执行的次数。
pub extern "C" fn released() -> Int32 = "gpui_buffer_test_released"

///|
pub extern "C" fn released_elsewhere() -> Int32 = "gpui_buffer_test_released_elsewhere"

///|
/// 最近一次 `external` 分配的内存地址。
pub extern "C" fn last_address() -> Int64 = "gpui_buffer_test_last_address"

///|
/// C 一侧用 `gpui_buffer_bytes` 取得的内容起始地址。
#borrow(buffer)
pub extern "C" fn address(buffer : @buffer.Buffer) -> Int64 = "gpui_buffer_test_address"

///|
/// C 一侧读取全部字节求和。
#borrow(buffer)
pub extern "C" fn sum(buffer : @buffer.Buffer) -> Int64 = "gpui_buffer_test_sum"

///|
/// 再包出一个共享同一块原生缓冲区的对象（`unwrap_retain` + `wrap`）。
#borrow(buffer)
pub extern "C" fn share(buffer : @buffer.Buffer) -> @buffer.Buffer = "gpui_buffer_test_share"

///|
/// `#owned`：参数归 C 所有，原样转手返回。
#owned(buffer)
pub extern "C" fn pass_through(buffer : @buffer.Buffer) -> @buffer.Buffer = "gpui_buffer_test_pass_through"

///|
/// C 里新建缓冲区（内容 "abc"）并返回给 MoonBit。
pub extern "C" fn produce() -> @buffer.Buffer = "gpui_buffer_test_produce"

///|
/// 保留一份原生引用，`reader_finish` 在工作线程上读取、求和并释放它。
#borrow(buffer)
pub extern "C" fn reader_start(buffer : @buffer.Buffer) -> Int64 = "gpui_buffer_test_reader_start"

///|
pub extern "C" fn reader_finish(token : Int64) -> Int64 = "gpui_buffer_test_reader_finish"

///|
/// 工作线程写出内容 `(1 + i * 7) & 0xFF` 的缓冲区，主线程取回。
pub extern "C" fn produce_in_thread(length : Int32) -> @buffer.Buffer = "gpui_buffer_test_produce_in_thread"

///|
/// 多个线程并发 retain、切片、release，返回出错次数。
#borrow(buffer)
pub extern "C" fn stress(
  buffer : @buffer.Buffer,
  threads : Int32,
  iterations : Int32,
) -> Int32 = "gpui_buffer_test_stress"

///|
/// C 一侧的边界检查，0 表示全部通过，否则是第一个失败的检查编号。
pub extern "C" fn c_boundaries() -> Int32 = "gpui_buffer_test_c_boundaries"
