///|
/// 离屏渲染演示画面并写成 BMP，不需要窗口。
///
/// 用法：`moon run examples/snapshot --target native -- <输出路径> [缩放系数] [showcase | counter | todo]`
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
  // 第三个参数选择视图：showcase（默认）、counter 或 todo
  let name = if args.length() >= 4 { args[3] } else { "showcase" }
  let app = @ui.App::new()
  if app.text_system().load_system_fonts() == 0 {
    println("没有找到系统字体，文字不会显示")
  }
  let window = @ui.Window::new(app)
  let (logical_width, logical_height) = match name {
    "counter" => {
      @showcase.bind_counter_keys(app)
      window.set_root(app.new_entity(@showcase.Counter::new))
      (@showcase.counter_width, @showcase.counter_height)
    }
    "todo" => {
      @showcase.bind_todo_keys(app)
      window.set_root(app.new_entity(@showcase.Todo::new))
      (@showcase.todo_width, @showcase.todo_height)
    }
    _ => {
      window.set_root(app.new_entity(_ => @showcase.Showcase::new(app)))
      (@showcase.width, @showcase.height)
    }
  }
  window.render_root(logical_width, logical_height, scale) |> ignore
  if name == "todo" {
    // 走真实的输入路径：输入法提交文字、回车添加，最后留一段拼音预编辑
    let enter : @ui.KeyDownEvent = {
      keystroke: @ui.Keystroke::parse("enter"),
      is_held: false,
    }
    for
      text in [
        "买菜：西红柿、鸡蛋", "写 M5 文档", "Review chicle PR",
      ] {
      window.dispatch_ime_commit(text)
      window.dispatch_key_down(enter) |> ignore
      window.render_root(logical_width, logical_height, scale) |> ignore
    }
    window.dispatch_mouse_event(
      Down({
        button: Left,
        position: { x: 46.0, y: 152.0, },
        modifiers: @ui.Modifiers::none(),
      }),
    )
    window.dispatch_mouse_event(
      Up({
        button: Left,
        position: { x: 46.0, y: 152.0, },
        modifiers: @ui.Modifiers::none(),
      }),
    )
    window.dispatch_ime_commit("下午")
    window.dispatch_ime_preedit("kai hui", Some((7, 7)))
    window.render_root(logical_width, logical_height, scale) |> ignore
  }
  // 图片在后台线程解码：等解完，有变化时再画一帧
  app.wait_background()
  if window.is_dirty() {
    window.render_root(logical_width, logical_height, scale) |> ignore
  }
  let width = (logical_width * scale).to_int().reinterpret_as_uint()
  let height = (logical_height * scale).to_int().reinterpret_as_uint()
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
