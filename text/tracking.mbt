// AAT `trak` 表：按字号给出的字距调整（Apple 字体用它让小字号更松、大字号更紧）。
// CoreText 会自动应用，这里读出“正常”轨道（track = 0）的数值，按字号线性插值，
// 换算成 em 后作为字间距交给塑形。

///|
/// 一张字距表：各字号（pt）对应的字距（字体单位），字号升序。
priv struct Tracking {
  units_per_em : Double
  sizes : Array[Double]
  values : Array[Double]
}

///|
/// 字体数据越界、缺表或格式不认识。
priv suberror TrackingError

///|
fn read_u16(data : Bytes, at : Int32) -> Int32 raise TrackingError {
  if at < 0 || at + 2 > data.length() {
    raise TrackingError
  }
  (data[at].to_int() << 8) | data[at + 1].to_int()
}

///|
fn read_i16(data : Bytes, at : Int32) -> Int32 raise TrackingError {
  let v = read_u16(data, at)
  if v >= 0x8000 {
    v - 0x10000
  } else {
    v
  }
}

///|
fn read_u32(data : Bytes, at : Int32) -> UInt32 raise TrackingError {
  let hi = read_u16(data, at).reinterpret_as_uint()
  let lo = read_u16(data, at + 2).reinterpret_as_uint()
  (hi << 16) | lo
}

///|
/// 16.16 定点数。
fn read_fixed(data : Bytes, at : Int32) -> Double raise TrackingError {
  read_u32(data, at).reinterpret_as_int().to_double() / 65536.0
}

///|
/// 在 sfnt 表目录里找表 `tag`，返回表的偏移。只处理单个字体文件（不是 TTC）。
fn find_table(data : Bytes, tag : UInt32) -> Int32 raise TrackingError {
  let count = read_u16(data, 4)
  for i in 0..<count {
    let record = 12 + i * 16
    if read_u32(data, record) == tag {
      return read_u32(data, record + 8).reinterpret_as_int()
    }
  }
  raise TrackingError
}

///|
/// 读出字体的 `trak` 表；没有该表或格式不认识时返回 `None`。
fn Tracking::parse(data : Bytes) -> Tracking? {
  parse_tracking(data) catch {
    TrackingError => None
  }
}

///|
fn parse_tracking(data : Bytes) -> Tracking? raise TrackingError {
  let head = find_table(data, 0x68656164U) // "head"
  let units_per_em = read_u16(data, head + 18).to_double()
  let trak = find_table(data, 0x7472616BU) // "trak"
  let horizontal = read_u16(data, trak + 6)
  guard horizontal != 0 else { return None }
  let track_data = trak + horizontal
  let track_count = read_u16(data, track_data)
  let size_count = read_u16(data, track_data + 2)
  let size_table = trak + read_u32(data, track_data + 4).reinterpret_as_int()
  let sizes = []
  for i in 0..<size_count {
    sizes.push(read_fixed(data, size_table + i * 4))
  }
  for i in 0..<track_count {
    let entry = track_data + 8 + i * 8
    if read_fixed(data, entry) == 0.0 {
      let values_at = trak + read_u16(data, entry + 6)
      let values = []
      for j in 0..<size_count {
        values.push(read_i16(data, values_at + j * 2).to_double())
      }
      return Some({ units_per_em, sizes, values, })
    }
  }
  None
}

///|
/// 字号 `size`（pt）下的字距，单位 em。超出表的范围时取两端的值。
fn Tracking::em_at(self : Tracking, size : Double) -> Double {
  let n = self.sizes.length()
  guard n > 0 else { return 0.0 }
  let units = if size <= self.sizes[0] {
    self.values[0]
  } else if size >= self.sizes[n - 1] {
    self.values[n - 1]
  } else {
    let mut v = self.values[n - 1]
    for i in 1..<n {
      if size <= self.sizes[i] {
        let a = self.sizes[i - 1]
        let t = (size - a) / (self.sizes[i] - a)
        v = self.values[i - 1] + t * (self.values[i] - self.values[i - 1])
        break
      }
    }
    v
  }
  units / self.units_per_em
}
