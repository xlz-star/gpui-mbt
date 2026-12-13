///|
/// 原生只读缓冲区：C / Swift 持有的不可变字节块，MoonBit 里是个不透明句柄，
/// 持有原生缓冲区的一份引用，句柄释放时放掉。
///
/// 只有 `from_bytes`、`read_bytes`、`to_bytes` 会复制内容；长度、切片、
/// 传给原生代码都不复制。原生缓冲区带原子引用计数，可以交给工作线程；句柄本身是
/// MoonBit 对象，只能在运行 MoonBit 的线程上使用（C 一侧见 `GPUIBufferMoonBit.h`）。
/// 长度和偏移用 `Int64`，因为缓冲区可能是超过 2 GiB 的文件映射。
type Buffer

///|
#borrow(buffer)
extern "C" fn length_ffi(buffer : Buffer) -> Int64 = "gpui_buffer_mbt_length"

///|
#borrow(buffer)
extern "C" fn read_bytes_ffi(
  buffer : Buffer,
  offset : Int64,
  length : Int32,
) -> Bytes = "gpui_buffer_mbt_read_bytes"

///|
#borrow(buffer)
extern "C" fn slice_ffi(
  buffer : Buffer,
  offset : Int64,
  length : Int64,
) -> Buffer = "gpui_buffer_mbt_slice"

///|
#borrow(bytes)
extern "C" fn from_bytes_ffi(bytes : Bytes) -> Buffer = "gpui_buffer_mbt_from_bytes"

///|
extern "C" fn empty_ffi() -> Buffer = "gpui_buffer_mbt_empty"

///|
/// `[offset, offset + length)` 是否落在长度为 `total` 的缓冲区内（不会溢出）。
fn range_ok(total : Int64, offset : Int64, length : Int64) -> Bool {
  offset >= 0L && length >= 0L && offset <= total && length <= total - offset
}

///|
pub fn Buffer::empty() -> Buffer {
  empty_ffi()
}

///|
/// 把 `bytes` 复制进原生内存，之后可以交给其他线程或 Swift。
pub fn Buffer::from_bytes(bytes : Bytes) -> Buffer {
  from_bytes_ffi(bytes)
}

///|
pub fn Buffer::length(self : Buffer) -> Int64 {
  length_ffi(self)
}

///|
pub fn Buffer::is_empty(self : Buffer) -> Bool {
  length_ffi(self) == 0L
}

///|
/// 显式局部复制 `[offset, offset + length)`；越界或 `length` 为负返回 `None`。
pub fn Buffer::read_bytes(
  self : Buffer,
  offset : Int64,
  length : Int32,
) -> Bytes? {
  if range_ok(length_ffi(self), offset, length.to_int64()) {
    Some(read_bytes_ffi(self, offset, length))
  } else {
    None
  }
}

///|
/// 显式整体复制。长度超过 `Bytes` 的上限（约 2 GiB）时返回 `None`，大缓冲区请用
/// `slice` / `read_bytes` 按需取一小段。
pub fn Buffer::to_bytes(self : Buffer) -> Bytes? {
  let total = length_ffi(self)
  if total > 2147483647L {
    None
  } else {
    Some(read_bytes_ffi(self, 0L, total.to_int()))
  }
}

///|
/// 零拷贝子视图，持有原缓冲区的引用：原句柄释放后内容仍保留到最后一个切片释放。
/// 范围越界返回 `None`。
pub fn Buffer::slice(self : Buffer, offset : Int64, length : Int64) -> Buffer? {
  if range_ok(length_ffi(self), offset, length) {
    Some(slice_ffi(self, offset, length))
  } else {
    None
  }
}
