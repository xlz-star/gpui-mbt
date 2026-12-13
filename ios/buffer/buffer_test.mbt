///|
const MAX64 : Int64 = 9223372036854775807L

///|
const MIN64 : Int64 = -9223372036854775807L - 1L

///|
const MAX32 : Int32 = 2147483647

///|
/// 外部内存缓冲区的第 `i` 个字节（见 testkit.c 的 `pattern`）。
fn pattern(i : Int32, seed : Int32) -> Int32 {
  (seed + i * 7) & 0xFF
}

///|
fn pattern_range(start : Int32, length : Int32, seed : Int32) -> Bytes {
  let out = FixedArray::make(length, b'\x00')
  for i in 0..<length {
    out[i] = pattern(start + i, seed).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn pattern_sum(length : Int32, seed : Int32) -> Int64 {
  let mut sum = 0L
  for i in 0..<length {
    sum += pattern(i, seed).to_int64()
  }
  sum
}

///|
test "empty buffer" {
  let empty = @buffer.Buffer::empty()
  assert_eq(empty.length(), 0L)
  assert_true(empty.is_empty())
  assert_eq(empty.read_bytes(0L, 0), Some(b""))
  assert_eq(empty.read_bytes(0L, 1), None)
  assert_eq(empty.read_bytes(1L, 0), None)
  assert_eq(empty.to_bytes(), Some(b""))
  assert_true(empty.slice(0L, 0L) is Some(_))
  assert_true(empty.slice(0L, 1L) is None)
  assert_true(empty.slice(1L, 0L) is None)
  let from_empty = @buffer.Buffer::from_bytes(b"")
  assert_true(from_empty.is_empty())
  assert_eq(from_empty.to_bytes(), Some(b""))
}

///|
test "from_bytes copies into native memory" {
  let source = b"hello, buffer"
  let buffer = @buffer.Buffer::from_bytes(source)
  assert_eq(buffer.length(), 13L)
  assert_false(buffer.is_empty())
  assert_eq(buffer.to_bytes(), Some(source))
  assert_eq(buffer.read_bytes(7L, 6), Some(b"buffer"))
  assert_eq(@testkit.sum(buffer), 1242L)
}

///|
test "read_bytes bounds" {
  let buffer = @testkit.external(16, 3)
  assert_eq(buffer.read_bytes(0L, 16), Some(pattern_range(0, 16, 3)))
  assert_eq(buffer.read_bytes(16L, 0), Some(b""))
  assert_eq(buffer.read_bytes(17L, 0), None)
  assert_eq(buffer.read_bytes(15L, 1), Some(pattern_range(15, 1, 3)))
  assert_eq(buffer.read_bytes(15L, 2), None)
  assert_eq(buffer.read_bytes(0L, 17), None)
  assert_eq(buffer.read_bytes(-1L, 1), None)
  assert_eq(buffer.read_bytes(0L, -1), None)
  assert_eq(buffer.read_bytes(4L, MAX32), None)
  assert_eq(buffer.read_bytes(MAX64, 1), None)
  assert_eq(buffer.read_bytes(MAX64, 0), None)
  assert_eq(buffer.read_bytes(MIN64, 1), None)
  assert_eq(buffer.read_bytes(4L, 8), Some(pattern_range(4, 8, 3)))
}

///|
test "slice is a zero-copy view with bounds" {
  let buffer = @testkit.external(32, 5)
  let base = @testkit.address(buffer)
  let view = buffer.slice(8L, 16L).unwrap()
  assert_eq(view.length(), 16L)
  assert_eq(@testkit.address(view), base + 8L)
  assert_eq(view.to_bytes(), Some(pattern_range(8, 16, 5)))
  // 对切片再切片
  let inner = view.slice(4L, 4L).unwrap()
  assert_eq(@testkit.address(inner), base + 12L)
  assert_eq(inner.to_bytes(), Some(pattern_range(12, 4, 5)))
  assert_true(view.slice(4L, 13L) is None)
  assert_true(view.slice(17L, 0L) is None)
  assert_true(view.slice(16L, 0L) is Some(_))
  // 范围非法
  assert_true(buffer.slice(-1L, 1L) is None)
  assert_true(buffer.slice(0L, -1L) is None)
  assert_true(buffer.slice(33L, 0L) is None)
  assert_true(buffer.slice(0L, 33L) is None)
  assert_true(buffer.slice(MAX64, 1L) is None)
  assert_true(buffer.slice(1L, MAX64) is None)
  assert_true(buffer.slice(MIN64, 1L) is None)
  let end = buffer.slice(32L, 0L).unwrap()
  assert_true(end.is_empty())
  assert_eq(end.to_bytes(), Some(b""))
}

///|
fn slice_of_dropped_parent() -> @buffer.Buffer {
  let parent = @testkit.external(64, 3)
  parent.slice(10L, 20L).unwrap()
}

///|
fn finish(buffer : @buffer.Buffer) -> Int64 {
  buffer.length()
}

///|
test "slice keeps the parent memory alive until the last slice is released" {
  let before = @testkit.released()
  let view = slice_of_dropped_parent() // 原句柄已经释放
  assert_eq(@testkit.released() - before, 0)
  assert_eq(view.to_bytes(), Some(pattern_range(10, 20, 3)))
  let again = view.slice(5L, 5L).unwrap()
  assert_eq(finish(view), 20L)
  assert_eq(@testkit.released() - before, 0) // `again` 仍引用同一份内存
  assert_eq(again.to_bytes(), Some(pattern_range(15, 5, 3)))
  assert_eq(finish(again), 5L)
  assert_eq(@testkit.released() - before, 1)
}

///|
test "external release callback runs exactly once, on the releasing thread" {
  let before = @testkit.released()
  let elsewhere = @testkit.released_elsewhere()
  assert_eq(finish(@testkit.external(128, 0)), 128L)
  assert_eq(@testkit.released() - before, 1)
  assert_eq(finish(@testkit.external(1, 0)), 1L)
  assert_eq(@testkit.released() - before, 2)
  assert_eq(@testkit.released_elsewhere() - elsewhere, 0)
}

///|
fn second_handle() -> @buffer.Buffer {
  let first = @testkit.external(64, 9)
  @testkit.share(first) // `first` 在这里释放，`share` 的句柄仍然引用同一块内存
}

///|
test "handles share one native buffer; memory is freed after the last handle" {
  let before = @testkit.released()
  let second = second_handle()
  assert_eq(@testkit.address(second), @testkit.last_address())
  assert_eq(@testkit.released() - before, 0)
  assert_eq(second.to_bytes(), Some(pattern_range(0, 64, 9)))
  assert_eq(finish(second), 64L)
  assert_eq(@testkit.released() - before, 1)
}

///|
test "native round trip through app FFI does not copy" {
  let buffer = @testkit.external(64, 9)
  assert_eq(@testkit.last_address(), @testkit.address(buffer))
  let back = @testkit.pass_through(buffer) // `#owned` 转手
  assert_eq(@testkit.address(back), @testkit.last_address())
  assert_eq(@testkit.sum(back), pattern_sum(64, 9))
  let produced = @testkit.produce() // C 里新建，直接作为 `@buffer.Buffer` 返回
  assert_eq(produced.to_bytes(), Some(b"abc"))
  assert_eq(@testkit.sum(produced), 294L)
}

///|
fn start_reader_and_drop() -> Int64 {
  let buffer = @testkit.external(4096, 2)
  @testkit.reader_start(buffer)
}

///|
test "worker thread keeps the buffer alive after MoonBit drops every handle" {
  let before = @testkit.released()
  let elsewhere = @testkit.released_elsewhere()
  let token = start_reader_and_drop()
  assert_eq(@testkit.released() - before, 0)
  assert_eq(@testkit.reader_finish(token), pattern_sum(4096, 2))
  assert_eq(@testkit.released() - before, 1)
  // 最后一份引用在工作线程释放，释放回调也在工作线程运行
  assert_eq(@testkit.released_elsewhere() - elsewhere, 1)
}

///|
test "worker thread produces a buffer that MoonBit consumes" {
  let buffer = @testkit.produce_in_thread(10000)
  assert_eq(buffer.length(), 10000L)
  assert_eq(buffer.to_bytes(), Some(pattern_range(0, 10000, 1)))
  assert_eq(@testkit.produce_in_thread(0).length(), 0L)
}

///|
test "concurrent retain release and slicing balance the reference count" {
  let before = @testkit.released()
  let buffer = @testkit.external(256, 1)
  assert_eq(@testkit.stress(buffer, 8, 20000), 0)
  assert_eq(@testkit.released() - before, 0) // 并发期间没有被提前释放
  assert_eq(finish(buffer), 256L)
  assert_eq(@testkit.released() - before, 1) // 且恰好释放一次
}

///|
fn huge_scope(length : Int64, marker : Int64) -> Unit raise {
  let buffer = @testkit.huge(length, marker)
  assert_eq(buffer.length(), length)
  assert_eq(
    buffer.read_bytes(marker, 8),
    Some(b"\x01\x02\x03\x04\x05\x06\x07\x08"),
  )
  assert_eq(buffer.read_bytes(length - 4L, 4), Some(b"\x00\x00\x00\x00"))
  assert_eq(buffer.read_bytes(length - 4L, 5), None)
  assert_eq(buffer.read_bytes(length, 0), Some(b""))
  assert_eq(buffer.read_bytes(length + 1L, 0), None)
  // 超过 Bytes 的上限：整体复制被拒绝，局部读取和切片照常工作
  assert_eq(buffer.to_bytes(), None)
  let view = buffer.slice(marker - 2L, 16L).unwrap()
  assert_eq(view.read_bytes(2L, 8), Some(b"\x01\x02\x03\x04\x05\x06\x07\x08"))
  assert_eq(@testkit.address(view), @testkit.address(buffer) + marker - 2L)
}

///|
test "buffers larger than 2 GiB use 64-bit offsets" {
  let before = @testkit.released()
  let gib = 1024L * 1024L * 1024L
  huge_scope(3L * gib, 2L * gib + 100L)
  assert_eq(@testkit.released() - before, 1) // 解除映射的回调执行了
}

///|
fn static_scope() -> Unit raise {
  let buffer = @testkit.static_data()
  assert_eq(buffer.to_bytes(), Some(b"\x0A\x14\x1E\x28\x32\x3C"))
  let view = buffer.slice(2L, 2L).unwrap()
  assert_eq(view.to_bytes(), Some(b"\x1E\x28"))
}

///|
test "static data without release callback" {
  let before = @testkit.released()
  static_scope()
  assert_eq(@testkit.released() - before, 0)
}

///|
fn empty_external_scope() -> Unit raise {
  let buffer = @testkit.external_empty()
  assert_true(buffer.is_empty())
  assert_eq(buffer.to_bytes(), Some(b""))
  assert_eq(buffer.read_bytes(0L, 1), None)
}

///|
test "empty external memory with NULL bytes" {
  let before = @testkit.released()
  empty_external_scope()
  assert_eq(@testkit.released() - before, 1)
}

///|
test "C level boundaries" {
  assert_eq(@testkit.c_boundaries(), 0)
}
