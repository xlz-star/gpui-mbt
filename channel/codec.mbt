///|
// 动态 MethodChannel / EventChannel 使用的二进制值编码，与
// ios/swift/Codec.swift、android/host/dev/gpui/GPUICodec.java 和 ohos/host/GPUICodec.ets 互操作。
//
// 一条消息恰好是一个值，没有头部、校验和或填充，所有多字节整数均为小端：
//
//   value  := tag payload
//   0x00   null   （无负载）
//   0x01   false  （无负载）
//   0x02   true   （无负载）
//   0x03   int    8 字节二进制补码，Int64
//   0x04   double 8 字节 IEEE-754 位模式（NaN 的位原样保留）
//   0x05   string len + UTF-8 字节（严格校验，拒绝孤立代理、过长编码、> U+10FFFF）
//   0x06   bytes  len + 原始字节
//   0x07   list   count + count 个 value
//   0x08   map    count + count 组 (key: len + UTF-8 字节, value)
//
//   len / count := 无符号 LEB128，最多 5 字节，值 ≤ 0x7FFFFFFF，且必须是最短编码
//                  （0x80 0x00 之类的冗余编码会被拒绝）。
//
// 解码是严格的：未知 tag、截断、非最短长度、非法 UTF-8、重复 key、嵌套超过
// MAX_DEPTH 层、消息末尾多余字节都会报错，绝不越界读取。声明的 count / len
// 在分配之前先与剩余字节数核对（list 每项至少 1 字节，map 每项至少 2 字节），
// 因此恶意的超大长度不会触发大块分配。
//
// map 的键顺序不属于格式：MoonBit 一侧按插入顺序写出，Swift 字典无序；
// 解码方不能依赖顺序。因此只有键数不超过 1 的 map 才有唯一的字节表示。

///|
/// 容器（list / map）最大嵌套层数。编码端同样遵守，保证写出的消息一定可解码，
/// 也让自引用的 list / map 以错误而非栈溢出收场。原生端必须使用同一个值。
const MAX_DEPTH : Int32 = 128

///|
/// 单个字符串编码前的 UTF-16 长度上限：每个 UTF-16 单元最多 3 字节 UTF-8，
/// 0x2AAAAAAA * 3 仍不超过 Int 的最大值，因此统计 UTF-8 长度时不会溢出。
const MAX_STRING_UNITS : Int32 = 0x2AAAAAAA

///|
const TAG_NULL : Byte = b'\x00'

///|
const TAG_FALSE : Byte = b'\x01'

///|
const TAG_TRUE : Byte = b'\x02'

///|
const TAG_INT : Byte = b'\x03'

///|
const TAG_DOUBLE : Byte = b'\x04'

///|
const TAG_STRING : Byte = b'\x05'

///|
const TAG_BYTES : Byte = b'\x06'

///|
const TAG_LIST : Byte = b'\x07'

///|
const TAG_MAP : Byte = b'\x08'

///|
/// 通道上传输的动态值。
#derive(Eq, Debug)
pub(all) enum Value {
  Null
  Bool(Bool)
  Int(Int64)
  Double(Double)
  String(String)
  Bytes(Bytes)
  List(Array[Value])
  Map(Map[String, Value])
}

///|
/// 编解码错误。携带的 Int 是出错位置（相对消息起点的字节偏移）：
/// - Truncated(offset)：在 offset 处还需要更多字节；
/// - UnknownTag(offset, tag)：offset 处的 tag 不认识；
/// - BadLength(offset)：offset 处的 len / count 不是合法的最短 LEB128 或超过 0x7FFFFFFF；
/// - BadUtf8(offset)：从 offset 开始的字符串负载不是合法 UTF-8；
/// - DuplicateKey(key)：同一个 map 中出现重复的 key；
/// - TooDeep：容器嵌套超过 MAX_DEPTH（编码、解码均可能出现）；
/// - TrailingBytes(offset)：一个完整的值之后还有多余字节；
/// - LoneSurrogate：编码时字符串含孤立的 UTF-16 代理，无法转成 UTF-8；
/// - TooLarge：编码时字符串过长，UTF-8 长度会超出 0x7FFFFFFF。
#derive(Debug)
priv suberror CodecError {
  Truncated(Int32)
  UnknownTag(Int32, Int32)
  BadLength(Int32)
  BadUtf8(Int32)
  DuplicateKey(String)
  TooDeep
  TrailingBytes(Int32)
  LoneSurrogate
  TooLarge
}

///|
/// 把值编码成一条消息。含孤立代理的字符串、过深的嵌套（包括自引用）会报错。
fn encode_value(value : Value) -> Bytes raise {
  let buf = @core_buffer.Buffer(capacity=64)
  write_value(buf, value, 0)
  buf.to_bytes()
}

///|
/// 写 len / count（n 必须 >= 0）。小于 0x80 的常见情形只写一个字节。
fn write_len(buf : @core_buffer.Buffer, n : Int32) -> Unit {
  if n < 0x80 {
    buf.write_byte(n.to_byte())
  } else {
    buf.write_leb128(n.reinterpret_as_uint())
  }
}

///|
/// 写 len + UTF-8。第一遍只做校验并统计 UTF-8 长度，通过后第二遍直接把
/// 字符写进缓冲区，不产生中间 Bytes。
fn write_string(buf : @core_buffer.Buffer, s : String) -> Unit raise {
  let n = s.length()
  guard n <= MAX_STRING_UNITS else { raise TooLarge }
  let mut utf8 = 0
  let mut i = 0
  while i < n {
    let unit = s.at(i)
    let code = unit.to_int()
    if code < 0x80 {
      utf8 += 1
      i += 1
    } else if code < 0x800 {
      utf8 += 2
      i += 1
    } else if unit.is_leading_surrogate() {
      guard i + 1 < n && s.at(i + 1).is_trailing_surrogate() else {
        raise LoneSurrogate
      }
      utf8 += 4
      i += 2
    } else if unit.is_trailing_surrogate() {
      raise LoneSurrogate
    } else {
      utf8 += 3
      i += 1
    }
  }
  write_len(buf, utf8)
  buf.write_string_utf8(s)
}

///|
fn write_value(
  buf : @core_buffer.Buffer,
  value : Value,
  depth : Int32,
) -> Unit raise {
  match value {
    Null => buf.write_byte(TAG_NULL)
    Bool(false) => buf.write_byte(TAG_FALSE)
    Bool(true) => buf.write_byte(TAG_TRUE)
    Int(n) => {
      buf.write_byte(TAG_INT)
      buf.write_int64_le(n)
    }
    Double(d) => {
      buf.write_byte(TAG_DOUBLE)
      buf.write_double_le(d)
    }
    String(s) => {
      buf.write_byte(TAG_STRING)
      write_string(buf, s)
    }
    Bytes(b) => {
      buf.write_byte(TAG_BYTES)
      write_len(buf, b.length())
      buf.write_bytesview(b)
    }
    List(items) => {
      guard depth < MAX_DEPTH else { raise TooDeep }
      buf.write_byte(TAG_LIST)
      write_len(buf, items.length())
      for item in items {
        write_value(buf, item, depth + 1)
      }
    }
    Map(entries) => {
      guard depth < MAX_DEPTH else { raise TooDeep }
      buf.write_byte(TAG_MAP)
      write_len(buf, entries.length())
      for key, item in entries {
        write_string(buf, key)
        write_value(buf, item, depth + 1)
      }
    }
  }
}

///|
/// 从一条完整的消息解出值；消息必须恰好是一个值，不允许多余字节。
fn decode_value(bytes : Bytes) -> Value raise {
  let reader : Reader = { bytes, pos: 0, }
  let value = read_value(reader, 0)
  guard reader.pos == bytes.length() else { raise TrailingBytes(reader.pos) }
  value
}

///|
priv struct Reader {
  bytes : Bytes
  mut pos : Int32
}

///|
/// 确认还剩至少 n 个字节（n 不会为负）。写成减法是为了不让 pos + n 溢出。
fn Reader::need(self : Reader, n : Int32) -> Unit raise {
  guard n <= self.bytes.length() - self.pos else { raise Truncated(self.pos) }
}

///|
fn Reader::read_byte(self : Reader) -> Byte raise {
  self.need(1)
  let b = self.bytes[self.pos]
  self.pos += 1
  b
}

///|
fn Reader::read_u64(self : Reader) -> UInt64 raise {
  self.need(8)
  let bytes = self.bytes
  let p = self.pos
  self.pos = p + 8
  bytes[p].to_uint64() |
  (bytes[p + 1].to_uint64() << 8) |
  (bytes[p + 2].to_uint64() << 16) |
  (bytes[p + 3].to_uint64() << 24) |
  (bytes[p + 4].to_uint64() << 32) |
  (bytes[p + 5].to_uint64() << 40) |
  (bytes[p + 6].to_uint64() << 48) |
  (bytes[p + 7].to_uint64() << 56)
}

///|
/// 读 len / count：最短编码的无符号 LEB128，至多 5 字节，结果 <= 0x7FFFFFFF。
fn Reader::read_len(self : Reader) -> Int32 raise {
  let start = self.pos
  let mut result = 0
  for i in 0..<5 {
    let b = self.read_byte().to_int()
    if i == 4 && b > 0x07 {
      // 第 5 个字节只能带 bit 28..30，且不能再有后续字节。
      raise BadLength(start)
    }
    result = result | ((b & 0x7F) << (i * 7))
    if b < 0x80 {
      // 多字节编码的最后一个字节为 0 说明本可以更短。
      guard i == 0 || b != 0 else { raise BadLength(start) }
      return result
    }
  }
  // 上面的循环在 i == 4 时必然返回或报错。
  raise BadLength(start)
}

///|
fn Reader::read_string(self : Reader) -> String raise {
  let n = self.read_len()
  self.need(n)
  let start = self.pos
  let s = @utf8.decode(self.bytes[start:start + n]) catch {
    _ => raise BadUtf8(start)
  }
  self.pos = start + n
  s
}

///|
fn read_value(reader : Reader, depth : Int32) -> Value raise {
  let tag = reader.read_byte()
  match tag {
    TAG_NULL => Null
    TAG_FALSE => Bool(false)
    TAG_TRUE => Bool(true)
    TAG_INT => Int(reader.read_u64().reinterpret_as_int64())
    TAG_DOUBLE => Double(reader.read_u64().reinterpret_as_double())
    TAG_STRING => String(reader.read_string())
    TAG_BYTES => {
      let n = reader.read_len()
      reader.need(n)
      let start = reader.pos
      reader.pos = start + n
      Bytes(reader.bytes[start:start + n].to_owned())
    }
    TAG_LIST => {
      guard depth < MAX_DEPTH else { raise TooDeep }
      let count = reader.read_len()
      // 每个元素至少占 1 字节，先核对再按 count 预留容量。
      reader.need(count)
      let items : Array[Value] = Array(capacity=count)
      for _ in 0..<count {
        items.push(read_value(reader, depth + 1))
      }
      List(items)
    }
    TAG_MAP => {
      guard depth < MAX_DEPTH else { raise TooDeep }
      let count = reader.read_len()
      // 每组 key + value 至少占 2 字节（len 1 字节 + value tag 1 字节）。
      guard count <= (reader.bytes.length() - reader.pos) / 2 else {
        raise Truncated(reader.pos)
      }
      let entries : Map[String, Value] = Map([], capacity=count)
      for _ in 0..<count {
        let key = reader.read_string()
        let item = read_value(reader, depth + 1)
        // 只做一次哈希：长度没变说明 key 已存在。
        let before = entries.length()
        entries.set(key, item)
        guard entries.length() > before else { raise DuplicateKey(key) }
      }
      Map(entries)
    }
    _ => raise UnknownTag(reader.pos - 1, tag.to_int())
  }
}
