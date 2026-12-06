///|
/// 以 0 结尾的 UTF-8，传给 C。
fn c_string(text : String) -> Bytes {
  let out = Buffer()
  out.write_bytesview(@utf8.encode(text))
  out.write_byte(b'\x00')
  out.to_bytes()
}

///|
extern "C" fn macos_clipboard_png() -> Bytes = "gpui_mbt_macos_clipboard_png"

///|
extern "C" fn macos_clipboard_files() -> Bytes = "gpui_mbt_macos_clipboard_files"

///|
extern "C" fn macos_preferred_language() -> Bytes = "gpui_mbt_macos_preferred_language"

///|
#borrow(title, body)
extern "C" fn macos_notify(title : Bytes, body : Bytes) = "gpui_mbt_macos_notify"

///|
#borrow(text)
extern "C" fn macos_set_dock_badge(text : Bytes) = "gpui_mbt_macos_set_dock_badge"

///|
extern "C" fn macos_request_attention(critical : Int32) = "gpui_mbt_macos_request_attention"

///|
/// 系统剪贴板里的图片，统一成 PNG 字节：截图、浏览器里“复制图片”得到的
/// TIFF、JPEG 等会转成 PNG，大图要花几十毫秒，只在用户粘贴时调用。没有图片
/// 时返回 `None`。必须在主线程调用。
pub fn clipboard_image() -> Bytes? {
  let png = macos_clipboard_png()
  if png.length() == 0 {
    None
  } else {
    Some(png)
  }
}

///|
/// 系统剪贴板里的文件路径（在访达里复制的文件、文件夹），没有时返回空数组。
/// 必须在主线程调用。
pub fn clipboard_files() -> Array[String] {
  let raw = macos_clipboard_files()
  let paths = []
  let mut start = 0
  for i in 0..<raw.length() {
    if raw[i] == b'\x00' {
      if i > start {
        paths.push(@utf8.decode(raw[start:i]) catch { _ => "" })
      }
      start = i + 1
    }
  }
  paths.retain(path => !path.is_empty())
  paths
}

///|
/// 系统最优先的语言（`ar-EG`、`zh-Hans-CN` 这样的标签），读不到时为空字符串。
pub fn preferred_language() -> String {
  @utf8.decode(macos_preferred_language()) catch {
    _ => ""
  }
}

///|
/// 发一条系统通知。没有打包成 .app（没有 bundle id）的进程通过
/// `osascript` 发，通知显示在“脚本编辑器”名下；发送失败（找不到 `osascript`）
/// 时只在日志里留一行，不影响程序。必须在主线程调用。
pub fn notify(title : String, body : String) -> Unit {
  macos_notify(c_string(title), c_string(body))
}

///|
/// 设置 Dock 图标的角标文字（例如未读数）；空串清除角标。必须在主线程调用。
pub fn set_dock_badge(text : String) -> Unit {
  macos_set_dock_badge(c_string(text))
}

///|
/// 让 Dock 图标跳动以提醒用户；应用在前台时系统忽略。`critical` 为 `false`
/// 时跳一下，为 `true` 时一直跳到用户切回应用。必须在主线程调用。
pub fn request_user_attention(critical~ : Bool = false) -> Unit {
  macos_request_attention(if critical { 1 } else { 0 })
}
