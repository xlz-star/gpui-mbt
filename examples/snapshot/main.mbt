///|
/// 离屏渲染演示画面并写成 BMP，不需要窗口。
///
/// 用法：`moon run examples/snapshot --target native -- <输出路径> [缩放系数]`
fn main {
  let args = @env.args()
  guard args.length() >= 2 else {
    println("用法: snapshot <输出路径.bmp> [缩放系数，默认 2]")
    return
  }
  let path = args[1]
  let scale : Float = if args.length() >= 3 {
    Float::from_double(@string.parse_double(args[2])) catch {
      _ => {
        println("缩放系数不是数字: \{args[2]}")
        return
      }
    }
  } else {
    2.0
  }
  let width = (@showcase.width * scale).to_int().reinterpret_as_uint()
  let height = (@showcase.height * scale).to_int().reinterpret_as_uint()
  let text = @text.TextSystem::new()
  if text.load_system_fonts() == 0 {
    println("没有找到系统字体，文字不会显示")
  }
  let window = @ui.Window::new(text)
  window.draw(
    @ui.view(@showcase.Showcase::new()),
    @showcase.width,
    @showcase.height,
    scale,
  )
  let rgba = @gpu.render_offscreen(
    window.scene(),
    window.atlas(),
    @showcase.background,
    width,
    height,
  ) catch {
    err => {
      println("离屏渲染失败: \{err}")
      return
    }
  }
  @fs.write_bytes_to_file(path, encode_bmp(rgba, width, height)) catch {
    IOError(message) => {
      println("写文件失败: \{message}")
      return
    }
  }
  println("已写入 \{path}（\{width}x\{height}）")
}

///|
fn write_u16_le(out : Buffer, value : Int32) -> Unit {
  out.write_byte((value & 0xFF).to_byte())
  out.write_byte(((value >> 8) & 0xFF).to_byte())
}

///|
fn write_u32_le(out : Buffer, value : Int32) -> Unit {
  write_u16_le(out, value & 0xFFFF)
  write_u16_le(out, (value >> 16) & 0xFFFF)
}

///|
/// 把逐行紧密排列的 RGBA 像素编码成 32 位自上而下的 BMP。
fn encode_bmp(rgba : Bytes, width : UInt32, height : UInt32) -> Bytes {
  let w = width.reinterpret_as_int()
  let h = height.reinterpret_as_int()
  let pixel_bytes = w * h * 4
  let header_size = 14 + 40
  let out = Buffer(capacity=header_size + pixel_bytes)
  // BITMAPFILEHEADER
  out.write_byte(b'B')
  out.write_byte(b'M')
  write_u32_le(out, header_size + pixel_bytes)
  write_u32_le(out, 0)
  write_u32_le(out, header_size)
  // BITMAPINFOHEADER；高度取负表示行从上到下
  write_u32_le(out, 40)
  write_u32_le(out, w)
  write_u32_le(out, -h)
  write_u16_le(out, 1)
  write_u16_le(out, 32)
  write_u32_le(out, 0)
  write_u32_le(out, pixel_bytes)
  write_u32_le(out, 2835)
  write_u32_le(out, 2835)
  write_u32_le(out, 0)
  write_u32_le(out, 0)
  // BMP 像素顺序是 BGRA
  for i = 0; i < pixel_bytes; i = i + 4 {
    out.write_byte(rgba[i + 2])
    out.write_byte(rgba[i + 1])
    out.write_byte(rgba[i])
    out.write_byte(rgba[i + 3])
  }
  out.to_bytes()
}
