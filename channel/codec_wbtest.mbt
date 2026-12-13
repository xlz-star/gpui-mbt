///|
// 十六进制文本（忽略空白）转 Bytes，用于书写跨语言向量。
fn codec_hex(text : String) -> Bytes {
  let out = @core_buffer.Buffer(capacity=text.length() / 2)
  let mut high = -1
  for c in text {
    if c == ' ' || c == '\n' {
      continue
    }
    let digit = match c {
      '0'..<='9' => c.to_int() - '0'.to_int()
      'a'..<='f' => c.to_int() - 'a'.to_int() + 10
      'A'..<='F' => c.to_int() - 'A'.to_int() + 10
      _ => abort("非法十六进制字符")
    }
    if high < 0 {
      high = digit
    } else {
      out.write_byte((high * 16 + digit).to_byte())
      high = -1
    }
  }
  guard high < 0 else { abort("十六进制位数为奇数") }
  out.to_bytes()
}

///|
fn codec_double_of_bits(bits : UInt64) -> Double {
  bits.reinterpret_as_double()
}

///|
// 固定错误位置，便于定位两端对同一段数据的解析差异。
fn codec_describe(e : Error) -> String {
  match e {
    CodecError::Truncated(offset) => "Truncated(\{offset})"
    CodecError::UnknownTag(offset, tag) => "UnknownTag(\{offset},\{tag})"
    CodecError::BadLength(offset) => "BadLength(\{offset})"
    CodecError::BadUtf8(offset) => "BadUtf8(\{offset})"
    CodecError::DuplicateKey(key) => "DuplicateKey(\{key})"
    CodecError::TooDeep => "TooDeep"
    CodecError::TrailingBytes(offset) => "TrailingBytes(\{offset})"
    CodecError::LoneSurrogate => "LoneSurrogate"
    CodecError::TooLarge => "TooLarge"
    _ => "Other"
  }
}

///|
fn codec_decode_failure(bytes : Bytes) -> String {
  try decode_value(bytes) catch {
    e => codec_describe(e)
  } noraise {
    _ => "OK"
  }
}

///|
fn codec_encode_failure(value : Value) -> String {
  try encode_value(value) catch {
    e => codec_describe(e)
  } noraise {
    _ => "OK"
  }
}

///|
// n 层嵌套的 list：(n - 1) 个 [x]，最内层是空 list。
fn codec_nested_list_bytes(n : Int32) -> Bytes {
  let out = @core_buffer.Buffer()
  for _ in 0..<(n - 1) {
    out.write_byte(b'\x07')
    out.write_byte(b'\x01')
  }
  out.write_byte(b'\x07')
  out.write_byte(b'\x00')
  out.to_bytes()
}

///|
// n 层嵌套的 map：(n - 1) 个 {"k": x}，最内层是空 map。
fn codec_nested_map_bytes(n : Int32) -> Bytes {
  let out = @core_buffer.Buffer()
  for _ in 0..<(n - 1) {
    out.write_bytesview(codec_hex("08 01 01 6B"))
  }
  out.write_byte(b'\x08')
  out.write_byte(b'\x00')
  out.to_bytes()
}

///|
fn codec_nested_list_value(n : Int32) -> Value {
  let mut v = Value::List([])
  for _ in 0..<(n - 1) {
    v = Value::List([v])
  }
  v
}

///|
// 固定线上格式。多键 map 的编码顺序取决于遍历顺序。
fn codec_vectors() -> Array[(String, Value, String)] {
  [
    ("null", Null, "00"),
    ("false", Bool(false), "01"),
    ("true", Bool(true), "02"),
    ("int 0", Int(0L), "03 0000000000000000"),
    ("int 1", Int(1L), "03 0100000000000000"),
    ("int -1", Int(-1L), "03 FFFFFFFFFFFFFFFF"),
    ("int max", Int(9223372036854775807L), "03 FFFFFFFFFFFFFF7F"),
    ("int min", Int(-9223372036854775808L), "03 0000000000000080"),
    ("int 小端", Int(0x0102030405060708L), "03 0807060504030201"),
    ("double 1.5", Double(1.5), "04 000000000000F83F"),
    ("double -0.0", Double(-0.0), "04 0000000000000080"),
    ("double 0.0", Double(0.0), "04 0000000000000000"),
    (
      "double inf",
      Double(codec_double_of_bits(0x7FF0000000000000UL)),
      "04 000000000000F07F",
    ),
    (
      "double -inf",
      Double(codec_double_of_bits(0xFFF0000000000000UL)),
      "04 000000000000F0FF",
    ),
    ("double pi", Double(3.141592653589793), "04 182D4454FB210940"),
    (
      "double 最小次正规数",
      Double(4.9406564584124654e-324),
      "04 0100000000000000",
    ),
    ("double 最大值", Double(1.7976931348623157e308), "04 FFFFFFFFFFFFEF7F"),
    ("string 空", String(""), "05 00"),
    ("string abc", String("abc"), "05 03 616263"),
    ("string 中文", String("你好"), "05 06 E4BDA0E5A5BD"),
    ("string 增补平面", String("\u{1F600}"), "05 04 F09F9880"),
    ("string 含 NUL", String("a\u{0}b"), "05 03 610062"),
    ("string 首个字符是 BOM", String("\u{FEFF}x"), "05 04 EFBBBF78"),
    (
      "string 2 字节边界",
      String("\u{7F}\u{80}\u{7FF}\u{800}\u{FFFF}"),
      "05 0B 7F C280 DFBF E0A080 EFBFBF",
    ),
    ("string 最大码点", String("\u{10FFFF}"), "05 04 F48FBFBF"),
    ("bytes 空", Bytes(b""), "06 00"),
    ("bytes", Bytes(b"\x00\xFF\x7F"), "06 03 00FF7F"),
    ("list 空", List([]), "07 00"),
    (
      "list 混合",
      List([Int(1L), String("a"), Null]),
      "07 03 03 0100000000000000 05 01 61 00",
    ),
    ("list 嵌套", List([List([])]), "07 01 07 00"),
    ("map 空", Map({}), "08 00"),
    ("map 单键", Map({ "k": Bool(true) }), "08 01 01 6B 02"),
    (
      "map 中文键",
      Map({ "键": Int(1L) }),
      "08 01 03 E994AE 03 0100000000000000",
    ),
    ("map 空键", Map({ "": Null }), "08 01 00 00"),
    (
      "map 多键",
      Map({ "a": Null, "b": Bool(false) }),
      "08 02 01 61 00 01 62 01",
    ),
    (
      "综合",
      Map({
        "method": String("move"),
        "args": List([Double(0.5), Int(-2L), Bytes(b"\x01\x02")]),
        "meta": Map({ "ok": Bool(true) }),
      }),
      "08 03 06 6D6574686F64 05 04 6D6F7665 04 61726773 07 03 04 000000000000E03F 03 FEFFFFFFFFFFFFFF 06 02 0102 04 6D657461 08 01 02 6F6B 02",
    ),
  ]
}

///|
// 字符串、字节和列表的多字节 LEB128 长度。
fn codec_long_vectors() -> Array[(String, Value, String)] {
  let a127 = "a".repeat(127)
  let a128 = "a".repeat(128)
  let a300 = "b".repeat(300)
  let hex127 = "61".repeat(127)
  let hex128 = "61".repeat(128)
  let hex300 = "62".repeat(300)
  [
    ("string 127", String(a127), "05 7F " + hex127),
    ("string 128", String(a128), "05 8001 " + hex128),
    ("string 300", String(a300), "05 AC02 " + hex300),
    (
      "bytes 16384",
      Bytes(Bytes::make(16384, b'\x5A')),
      "06 808001 " + "5A".repeat(16384),
    ),
    (
      "list 200 个 null",
      List(Array::makei(200, _ => Null)),
      "07 C801 " + "00".repeat(200),
    ),
  ]
}

///|
test "跨语言向量：编码与解码逐字节一致" {
  for case in codec_vectors() + codec_long_vectors() {
    let (name, value, text) = case
    assert_eq(encode_value(value), codec_hex(text), msg=name)
    assert_eq(decode_value(codec_hex(text)), value, msg=name)
  }
}

///|
test "double 的位模式原样保留，包括 NaN 负载和 -0.0" {
  let patterns : Array[UInt64] = [
    0x7FF8000000000000UL, // 静默 NaN
     0xFFF8000000000000UL, // 负号 NaN
     0x7FF0000000000001UL, // 信号 NaN
     0x7FF123456789ABCDUL, // 带负载的 NaN
     0x8000000000000000UL, // -0.0
     0x0000000000000001UL, // 最小次正规数
     0x000FFFFFFFFFFFFFUL, // 最大次正规数
     0x7FEFFFFFFFFFFFFFUL, // 最大有限值
  ]
  for bits in patterns {
    let bytes = encode_value(Double(bits.reinterpret_as_double()))
    assert_eq(bytes.length(), 9)
    assert_eq(bytes[0], b'\x04')
    match decode_value(bytes) {
      Double(d) => assert_eq(d.reinterpret_as_uint64(), bits)
      _ => fail("应解出 Double")
    }
  }
  // NaN 的规范位模式在两种语言里一致：7FF8000000000000。
  assert_eq(
    encode_value(Double(codec_double_of_bits(0x7FF8000000000000UL))),
    codec_hex("04 000000000000F87F"),
  )
}

///|
test "错误向量：未知 tag、截断、长度、UTF-8 和重复键" {
  let cases : Array[(String, String)] = [
    ("", "Truncated(0)"),
    ("09", "UnknownTag(0,9)"),
    ("0A", "UnknownTag(0,10)"),
    ("FF", "UnknownTag(0,255)"),
    ("07 01 09", "UnknownTag(2,9)"),
    ("00 00", "TrailingBytes(1)"),
    ("02 FF", "TrailingBytes(1)"),
    ("07 00 00", "TrailingBytes(2)"),
    ("03", "Truncated(1)"),
    ("03 01 02 03 04 05 06 07", "Truncated(1)"),
    ("04 00 00 00 00 00 00", "Truncated(1)"),
    ("05", "Truncated(1)"),
    ("05 03 61 62", "Truncated(2)"),
    ("06 02 00", "Truncated(2)"),
    ("05 80", "Truncated(2)"),
    ("05 80 80 80 80", "Truncated(5)"),
    ("05 80 00", "BadLength(1)"),
    ("05 81 80 00", "BadLength(1)"),
    ("05 FF FF FF FF 0F", "BadLength(1)"),
    ("05 80 80 80 80 08", "BadLength(1)"),
    ("05 80 80 80 80 80 00", "BadLength(1)"),
    ("07 80 00", "BadLength(1)"),
    ("08 80 00", "BadLength(1)"),
    ("05 FF FF FF FF 07", "Truncated(6)"),
    ("06 FF FF FF FF 07", "Truncated(6)"),
    ("07 FF FF FF FF 07", "Truncated(6)"),
    ("08 FF FF FF FF 07", "Truncated(6)"),
    ("07 02 00", "Truncated(2)"),
    ("08 02 01 61 00", "Truncated(2)"),
    ("08 01 01 61", "Truncated(4)"),
    ("05 01 FF", "BadUtf8(2)"),
    ("05 01 80", "BadUtf8(2)"),
    ("05 02 C0 80", "BadUtf8(2)"),
    ("05 02 C1 BF", "BadUtf8(2)"),
    ("05 03 E0 80 80", "BadUtf8(2)"),
    ("05 03 ED A0 80", "BadUtf8(2)"),
    ("05 03 ED BF BF", "BadUtf8(2)"),
    ("05 04 F0 80 80 80", "BadUtf8(2)"),
    ("05 04 F4 90 80 80", "BadUtf8(2)"),
    ("05 04 F8 88 80 80", "BadUtf8(2)"),
    ("05 02 E2 82", "BadUtf8(2)"),
    ("05 02 61 80", "BadUtf8(2)"),
    ("08 01 01 FF 00", "BadUtf8(3)"),
    ("08 02 01 61 00 01 61 00", "DuplicateKey(a)"),
    ("08 02 00 00 00 00", "DuplicateKey()"),
    ("08 02 01 61 00 01 61 FF", "UnknownTag(7,255)"),
  ]
  for case in cases {
    let (text, expected) = case
    assert_eq(codec_decode_failure(codec_hex(text)), expected, msg=text)
  }
}

///|
test "嵌套深度：128 层通过，129 层在编码和解码两端都被拒绝" {
  assert_eq(codec_decode_failure(codec_nested_list_bytes(128)), "OK")
  assert_eq(codec_decode_failure(codec_nested_list_bytes(129)), "TooDeep")
  assert_eq(codec_decode_failure(codec_nested_map_bytes(128)), "OK")
  assert_eq(codec_decode_failure(codec_nested_map_bytes(129)), "TooDeep")
  assert_eq(codec_encode_failure(codec_nested_list_value(128)), "OK")
  assert_eq(codec_encode_failure(codec_nested_list_value(129)), "TooDeep")
  assert_eq(
    encode_value(codec_nested_list_value(128)),
    codec_nested_list_bytes(128),
  )
}

///|
test "自引用的容器以 TooDeep 报错而不是死循环" {
  let list : Array[Value] = []
  list.push(List(list))
  assert_eq(codec_encode_failure(List(list)), "TooDeep")
  let map : Map[String, Value] = Map([])
  map["self"] = Map(map)
  assert_eq(codec_encode_failure(Map(map)), "TooDeep")
}

///|
test "字符串编码：孤立代理报错，成对代理正常" {
  let high = Int32::unsafe_to_char(0xD800)
  let low = Int32::unsafe_to_char(0xDC00)
  assert_eq(
    codec_encode_failure(String(String::from_array([high]))),
    "LoneSurrogate",
  )
  assert_eq(
    codec_encode_failure(String(String::from_array([low]))),
    "LoneSurrogate",
  )
  assert_eq(
    codec_encode_failure(String(String::from_array(['a', low, high]))),
    "LoneSurrogate",
  )
  assert_eq(
    codec_encode_failure(String(String::from_array(['a', high, 'b']))),
    "LoneSurrogate",
  )
  assert_eq(
    codec_encode_failure(String(String::from_array(['你', high]))),
    "LoneSurrogate",
  )
  // 代理出现在 key 或深层元素里同样报错。
  let bad = String::from_array([high])
  assert_eq(
    codec_encode_failure(Value::Map(Map::from_array([(bad, Null)]))),
    "LoneSurrogate",
  )
  assert_eq(
    codec_encode_failure(List([List([Map({ "k": List([String(bad)]) })])])),
    "LoneSurrogate",
  )
  let pair = String("\u{1F600}a\u{1F600}")
  assert_eq(decode_value(encode_value(pair)), pair)
}

///|
test "长键、异构容器与缓冲区增长后的大载荷" {
  let big = Bytes::make(1048576, b'\xA5')
  let value = Value::Map(
    Map::from_array([
      ("b".repeat(300), Bytes(big)),
      ("list", List(Array::makei(100000, i => Int(i.to_int64())))),
      ("text", String("é".repeat(70000))),
    ]),
  )
  let encoded = encode_value(value)
  assert_eq(decode_value(encoded), value)
  assert_eq(encode_value(decode_value(encoded)), encoded)
}

///|
test "合法消息的每个真前缀都因截断被拒绝" {
  for case in codec_vectors() + codec_long_vectors() {
    let (name, _, text) = case
    let full = codec_hex(text)
    // 超长向量只抽查头尾，避免测试过慢。
    let step = if full.length() > 2000 { 997 } else { 1 }
    let mut len = 0
    while len < full.length() {
      let description = codec_decode_failure(full[0:len].to_owned())
      assert_true(
        description.has_prefix("Truncated("),
        msg="\{name} @\{len}: \{description}",
      )
      len += step
    }
    let last = codec_decode_failure(full[0:full.length() - 1].to_owned())
    assert_true(last.has_prefix("Truncated("), msg=name)
  }
}
