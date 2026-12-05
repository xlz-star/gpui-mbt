///|
/// macOS 系统 UI 字体（拉丁文字）。
let mac_ui_font : String = "/System/Library/Fonts/SFNS.ttf"

///|
/// 苹方随系统作为可下载资源安装，路径里带哈希，需要在这个目录下搜索。
let mac_asset_root : String = "/System/Library/AssetsV2"

///|
/// 找不到苹方时用的中文字体。
let mac_cjk_fallbacks : Array[String] = [
  "/System/Library/Fonts/Hiragino Sans GB.ttc", "/System/Library/Fonts/STHeiti Medium.ttc",
]

///|
/// macOS 的彩色 emoji 字体（sbix 位图）。
let mac_emoji_font : String = "/System/Library/Fonts/Apple Color Emoji.ttc"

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
fn TextSystem::load_font_file(self : TextSystem, path : String) -> Bool {
  let data = @fs.read_file_to_bytes(path) catch { _ => return false }
  self.load_font(data)
  true
}

///|
/// 加载 macOS 系统字体：SF（拉丁文字）和苹方（中文），苹方缺失时退回
/// 冬青黑体或华文黑体。加载到 SF 时把它设为默认字体。返回成功加载的文件数。
/// 彩色 emoji 字体只记下路径，文本里第一次出现 emoji 时再加载（不计入返回值）。
pub fn TextSystem::load_system_fonts(self : TextSystem) -> Int32 {
  let mut loaded = 0
  let sf = Some(@fs.read_file_to_bytes(mac_ui_font)) catch { _ => None }
  if sf is Some(data) {
    self.load_font(data)
    loaded += 1
    self.default_family = Name(".SF NS")
    self.tracking = Tracking::parse(data)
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
  if @fs.path_exists(mac_emoji_font) {
    self.emoji_font = Some(mac_emoji_font)
  }
  loaded
}
