///|
/// macOS 系统 UI 字体（拉丁文字）。
let mac_ui_font : String = "/System/Library/Fonts/SFNS.ttf"

///|
/// 等宽字体（`TextStyle` 的 `family` 为 `monospace` 时用）。
let mac_mono_font : String = "/System/Library/Fonts/SFNSMono.ttf"

///|
/// 斜体，第一次排斜体文字时才加载。
let mac_italic_fonts : Array[String] = [
  "/System/Library/Fonts/SFNSItalic.ttf", "/System/Library/Fonts/SFNSMonoItalic.ttf",
]

///|
/// 苹方随系统作为可下载资源安装，路径里带哈希，需要在这个目录下搜索。
let mac_asset_root : String = "/System/Library/AssetsV2"

///|
/// 找不到苹方时用的中文字体。
let mac_cjk_fallbacks : Array[String] = [
  "/System/Library/Fonts/Hiragino Sans GB.ttc", "/System/Library/Fonts/STHeiti Medium.ttc",
]

///|
/// 按需加载的回退字体：文本里出现 `covers` 认可、而已加载的字体里又没有字形的
/// 字符时才加载。
priv struct PendingFont {
  path : String
  covers : (Int32) -> Bool
}

///|
/// macOS 的回退字体，都在文本里第一次用到时才加载。彩色 emoji 字体（sbix
/// 位图）约 190 MB；希伯来文和阿拉伯文 SF 不包含，没有它们会画成方块。
/// “✓”“★”这类符号也在 emoji 的范围里，但 SF 和苹方有它们的字形，不会因此
/// 加载 emoji 字体；带 U+FE0F（要求按 emoji 显示）时才加载。
let mac_pending_fonts : Array[PendingFont] = [
  { path: "/System/Library/Fonts/Apple Color Emoji.ttc", covers: is_emoji, },
  { path: "/System/Library/Fonts/SFHebrew.ttf", covers: is_hebrew, },
  { path: "/System/Library/Fonts/SFArabic.ttf", covers: is_arabic, },
]

///|
/// 通常按 emoji 显示的字符（表情、符号、旗帜、肤色、ZWJ 序列等）。
fn is_emoji(code : Int32) -> Bool {
  (code >= 0x1F000 && code <= 0x1FAFF) ||
  (code >= 0x2600 && code <= 0x27BF) ||
  (code >= 0x2B00 && code <= 0x2BFF) ||
  (code >= 0x2300 && code <= 0x23FF) ||
  code == 0xFE0F
}

///|
fn is_hebrew(code : Int32) -> Bool {
  (code >= 0x0590 && code <= 0x05FF) || (code >= 0xFB1D && code <= 0xFB4F)
}

///|
fn is_arabic(code : Int32) -> Bool {
  (code >= 0x0600 && code <= 0x06FF) ||
  (code >= 0x0750 && code <= 0x077F) ||
  (code >= 0x08A0 && code <= 0x08FF) ||
  (code >= 0xFB50 && code <= 0xFDFF) ||
  (code >= 0xFE70 && code <= 0xFEFF)
}

///|
/// 在 `AssetsV2/com_apple_MobileAsset_Font*/<哈希>.asset/AssetData/` 下找苹方。
fn find_pingfang() -> String? {
  let roots = @fs.read_dir(mac_asset_root) catch { _ => return None }
  for root in roots {
    if !root.has_prefix("com_apple_MobileAsset_Font") {
      continue
    }
    let root_path = mac_asset_root + "/" + root
    let assets = @fs.read_dir(root_path) catch { _ => continue }
    for asset in assets {
      let path = root_path + "/" + asset + "/AssetData/PingFang.ttc"
      if @fs.path_exists(path) {
        return Some(path)
      }
    }
  }
  None
}

///|
#borrow(path)
extern "C" fn map_file_ffi(path : Bytes) -> Bytes = "gpui_text_map_file"

///|
/// 读字体文件：优先只读映射进内存（见 `map_file.c`），映射失败时整份读进来。
fn read_font_file(path : String) -> Bytes? {
  let c_path = Buffer()
  c_path.write_bytesview(@utf8.encode(path))
  c_path.write_byte(b'\x00')
  let mapped = map_file_ffi(c_path.to_bytes())
  if mapped.length() > 0 {
    return Some(mapped)
  }
  Some(@fs.read_file_to_bytes(path)) catch {
    _ => None
  }
}

///|
fn TextSystem::load_font_file(self : TextSystem, path : String) -> Bool {
  guard read_font_file(path) is Some(data) else { return false }
  self.load_font(data)
  true
}

///|
/// 加载 macOS 系统字体：SF（拉丁文字）、SF Mono（等宽）和苹方（中文），苹方
/// 缺失时退回冬青黑体或华文黑体。加载到 SF 时把它设为默认字体。返回成功
/// 加载的文件数。斜体、emoji、希伯来文和阿拉伯文字体只记下路径，第一次用到
/// 时再加载（不计入返回值）。字体文件都是映射进来的，只有读到的部分占内存。
pub fn TextSystem::load_system_fonts(self : TextSystem) -> Int32 {
  let mut loaded = 0
  if read_font_file(mac_ui_font) is Some(data) {
    self.load_font(data)
    loaded += 1
    self.default_family = Name(".SF NS")
    self.tracking = Tracking::parse(data)
  }
  if self.load_font_file(mac_mono_font) {
    loaded += 1
  }
  let cjk = match find_pingfang() {
    Some(path) => [path]
    None => mac_cjk_fallbacks
  }
  for path in cjk {
    if self.load_font_file(path) {
      loaded += 1
      break
    }
  }
  for font in mac_pending_fonts {
    if @fs.path_exists(font.path) {
      self.pending_fonts.push(font)
    }
  }
  for path in mac_italic_fonts {
    if @fs.path_exists(path) {
      self.pending_italic.push(path)
    }
  }
  loaded
}
