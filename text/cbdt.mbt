///|
/// moon_skrifa 0.2.0 把 CBLC 的 additionalOffsetToIndexSubtable 当成表内绝对
/// 偏移，读不到 Noto Color Emoji 的 PNG。仅在常规光栅化失败时处理这类字形。
fn TextSystem::cbdt_tile(
  self : TextSystem,
  atlas : @scene.Atlas,
  key : @cosmic.CacheKey,
) -> GlyphTile? {
  guard self.font_system.get_font(key.font_id) is Some(font) else {
    return None
  }
  guard font.table_data(0x43424C43U) is Some(loc) else { return None }
  guard font.table_data(0x43424454U) is Some(data) else { return None }
  let size = Float::reinterpret_from_uint(key.font_size_bits).to_double()
  decode_cbdt(loc, data, key.glyph_id, size, atlas) catch {
    _ => None
  }
}

///|
/// CBLC 索引格式 1，CBDT 图像格式 17（小型字形度量和 PNG）。
fn decode_cbdt(
  loc : BytesView,
  data : BytesView,
  gid : Int32,
  size : Double,
  atlas : @scene.Atlas,
) -> GlyphTile? raise @raster.Refused {
  let index = @wire.Cursor::new(loc)
  index.skip(4)
  let count = index.u32_be()
  let mut best = 0
  let mut ppem = 0
  // 优先取不小于目标字号的最小位图，否则取最大的。
  for _ in 0..<count {
    let at = index.at()
    index.skip(40)
    let first = index.u16_be()
    let last = index.u16_be()
    index.skip(1)
    let pixels = index.u8()
    index.skip(2)
    if gid >= first &&
      gid <= last &&
      pixels > 0 &&
      (
        ppem == 0 ||
        (ppem.to_double() < size && pixels > ppem) ||
        (pixels.to_double() >= size && pixels < ppem)
      ) {
      best = at
      ppem = pixels
    }
  }
  guard ppem > 0 else { return None }
  index.seek(best)
  let base = index.u32_be()
  let length = index.u32_be()
  let tables = index.u32_be()
  index.seek(base)
  let entries = @wire.Cursor::new(index.bytes(length))
  for _ in 0..<tables {
    let first = entries.u16_be()
    let last = entries.u16_be()
    let offset = entries.u32_be()
    if gid < first || gid > last {
      continue
    }
    // offset 相对于本字号的索引数组起点。
    entries.seek(offset)
    guard entries.u16_be() == 1 && entries.u16_be() == 17 else { return None }
    let start = entries.u32_be()
    entries.skip((gid - first) * 4)
    let lo = entries.u32_be()
    let hi = entries.u32_be()
    guard hi > lo else { return None }
    let images = @wire.Cursor::new(data)
    images.seek(start)
    images.skip(lo)
    let glyph = @wire.Cursor::new(images.bytes(hi - lo))
    let h = glyph.u8()
    let w = glyph.u8()
    let x = glyph.u8() << 24 >> 24
    let y = glyph.u8() << 24 >> 24
    glyph.skip(1)
    let png = glyph.bytes(glyph.u32_be())
    let scale = size / ppem.to_double()
    let width = (w.to_double() * scale).round().to_int()
    let height = (h.to_double() * scale).round().to_int()
    guard width > 0 &&
      height > 0 &&
      width <= atlas.page_size() &&
      height <= atlas.page_size() else {
      return None
    }
    let image = @png.decode(png, limits={
      ..@raster.Limits::strict(),
      width: w,
      height: h,
    })
    guard image.width == w && image.height == h else { return None }
    let rgba = image.convert(Rgba8).scale(width, height, sampling=Bilinear)
    return atlas
      .insert_color(width, height, rgba.pixels[:])
      .map(tile => {
        tile,
        left: (x.to_double() * scale).round().to_int(),
        top: (y.to_double() * scale).round().to_int(),
        color: true,
      })
  }
  None
}
