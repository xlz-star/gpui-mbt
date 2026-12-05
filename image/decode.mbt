// 图片解码：moonimage 把文件解成 RGBA8，这里转成预乘 alpha 并生成 mipmap 链，
// 得到可以登记进图集的 `@scene.ImageData`。

///|
/// 图片解不出来：格式不认识、文件损坏，或尺寸超过解码限制。`reason` 是
/// moonimage 给出的说明。
#derive(Debug)
pub(all) suberror ImageError {
  ImageError(reason~ : String)
}

///|
/// 纹理一边的最大尺寸。更大的图片丢掉 mip 链开头过大的几层，从第一个不超过
/// 它的层开始用（WebGPU 默认限制是 8192，留出余量）。
pub const MAX_TEXTURE_SIZE : Int32 = 4096

///|
/// 解码 PNG、JPEG、GIF（第一帧）、WebP、BMP 等格式的图片。
pub fn decode(
  data : BytesView,
  max_size~ : Int32 = MAX_TEXTURE_SIZE,
) -> @scene.ImageData raise ImageError {
  let image = @moonimage.decode(data, format=Rgba8) catch {
    e => raise ImageError(reason=e.to_string())
  }
  from_rgba(image.width, image.height, tight_rows(image), max_size~)
}

///|
/// 由逐行紧密排列、非预乘的 RGBA8 像素构造（程序生成的图片等）。
pub fn from_rgba(
  width : Int32,
  height : Int32,
  pixels : Bytes,
  max_size~ : Int32 = MAX_TEXTURE_SIZE,
) -> @scene.ImageData raise ImageError {
  guard width > 0 && height > 0 && pixels.length() == width * height * 4 else {
    raise ImageError(reason="像素数据与尺寸不符：\{width}x\{height}")
  }
  let mut level = premultiply(pixels)
  let mut w = width
  let mut h = height
  while w > max_size || h > max_size {
    let (next, nw, nh) = downsample(level, w, h)
    level = next
    w = nw
    h = nh
  }
  let base_width = w
  let base_height = h
  let levels = [level]
  while w > 1 || h > 1 {
    let (next, nw, nh) = downsample(level, w, h)
    levels.push(next)
    level = next
    w = nw
    h = nh
  }
  { width: base_width, height: base_height, levels, }
}

///|
/// 去掉行尾填充，得到逐行紧密排列的像素。
fn tight_rows(image : @moonimage.Image) -> Bytes {
  let row = image.width * 4
  if image.stride == row {
    return image.pixels
  }
  Bytes::makei(row * image.height, i => {
    image.pixels[i / row * image.stride + i % row]
  })
}

///|
/// 非预乘转预乘：颜色乘以 alpha（四舍五入）。
fn premultiply(pixels : Bytes) -> Bytes {
  Bytes::makei(pixels.length(), i => {
    if i % 4 == 3 {
      pixels[i]
    } else {
      let a = pixels[i - i % 4 + 3].to_int()
      ((pixels[i].to_int() * a + 127) / 255).to_byte()
    }
  })
}

///|
/// 宽高各减半（向下取整，至少 1），每个目标像素取 2x2 源像素的平均（预乘
/// 空间里求平均，透明像素不会把颜色拉暗）。只剩一列或一行时沿另一个方向减半。
fn downsample(
  src : Bytes,
  width : Int32,
  height : Int32,
) -> (Bytes, Int32, Int32) {
  let w = (width / 2).max(1)
  let h = (height / 2).max(1)
  let dx = if width > 1 { 1 } else { 0 }
  let dy = if height > 1 { 1 } else { 0 }
  let out = Bytes::makei(w * h * 4, i => {
    let c = i % 4
    let p = i / 4
    let x = p % w * (dx + 1)
    let y = p / w * (dy + 1)
    let at = (xx : Int32, yy : Int32) => src[(yy * width + xx) * 4 + c].to_int()
    let sum = at(x, y) + at(x + dx, y) + at(x, y + dy) + at(x + dx, y + dy)
    ((sum + 2) / 4).to_byte()
  })
  (out, w, h)
}
