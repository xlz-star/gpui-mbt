///|
/// 当前运行的操作系统。字体文件在哪里、默认字体是什么、拿什么当回退字体都因
/// 系统而异；平台常量由 `build.js` 生成（见 `internal/host`）。
priv enum HostOs {
  Apple
  Win32
  Linux
}

///|
let current_os : HostOs = if @host.MACOS {
  Apple
} else if @host.WINDOWS {
  Win32
} else {
  Linux
}

///|
/// moon_cosmic 回退字体时按系统挑候选族名（见它的 `FallbackProfile`）。
fn host_fallback_profile() -> @cosmic.FallbackProfile {
  match current_os {
    Apple => MacOS
    Win32 => Windows
    Linux => Unix
  }
}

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
/// 向 fontconfig 查询字体（Linux）。
priv struct FontQuery {
  /// 族名或 `sans-serif`、`monospace`、`emoji` 这样的通用族；空串不限
  family : String
  /// `zh-cn` 这样的语言标签；空串不限
  lang : String
  /// CSS 字重，600 起算粗体
  weight : Int32
  italic : Bool
  /// 要求字体里有这个码点的字形，按 fontconfig 的偏好顺序取第一个；0 表示不要求
  code : Int32
}

///|
fn FontQuery::new(
  family : String,
  lang~ : String = "",
  weight~ : Int32 = 400,
  italic~ : Bool = false,
  code~ : Int32 = 0,
) -> FontQuery {
  { family, lang, weight, italic, code, }
}

///|
/// 以 0 结尾的 UTF-8，给原生层用。
fn c_string(text : String) -> Bytes {
  let buffer = Buffer()
  buffer.write_bytesview(@utf8.encode(text))
  buffer.write_byte(b'\x00')
  buffer.to_bytes()
}

///|
#borrow(family, lang)
extern "C" fn find_font_ffi(
  family : Bytes,
  lang : Bytes,
  weight : Int32,
  italic : Int32,
  code : Int32,
) -> Bytes = "gpui_text_find_font"

///|
/// fontconfig 给出的字体文件路径；找不到、不是能加载的字体格式时为 `None`。
fn FontQuery::resolve(self : FontQuery) -> String? {
  let found = find_font_ffi(
    c_string(self.family),
    c_string(self.lang),
    self.weight,
    if self.italic {
      1
    } else {
      0
    },
    self.code,
  )
  if found.length() == 0 {
    return None
  }
  Some(@utf8.decode_lossy(found))
}

///|
/// 一份字体文件在哪里。
priv enum FontSource {
  /// 候选路径，取第一个存在的
  Files(Array[String])
  /// 加载时才向 fontconfig 查询（Linux），启动时不为用不到的字体付出查询的代价
  Query(FontQuery)
}

///|
fn FontSource::resolve(self : FontSource) -> String? {
  match self {
    Files(paths) => {
      for path in paths {
        if @fs.path_exists(path) {
          return Some(path)
        }
      }
      None
    }
    Query(query) => query.resolve()
  }
}

///|
/// 按需加载的回退字体：文本里出现 `covers` 认可、而已加载的字体里又没有字形的
/// 字符时才加载。
priv struct PendingFont {
  source : FontSource
  covers : (Int32) -> Bool
  /// 为真时 `covers` 认可的字符一出现就加载，不看已加载的字体有没有它们的
  /// 字形。系统的符号字体里有这些字符的单色字形，不这样做就画不出彩色 emoji
  force : Bool
}

///|
/// macOS 的回退字体，都在文本里第一次用到时才加载。彩色 emoji 字体（sbix
/// 位图）约 190 MB；希伯来文和阿拉伯文 SF 不包含，没有它们会画成方块。
/// “✓”“★”这类符号也在 emoji 的范围里，但 SF 和苹方有它们的字形，不会因此
/// 加载 emoji 字体；带 U+FE0F（要求按 emoji 显示）时才加载。
let mac_pending_fonts : Array[PendingFont] = [
  {
    source: Files(["/System/Library/Fonts/Apple Color Emoji.ttc"]),
    covers: is_emoji,
    force: false,
  },
  {
    source: Files(["/System/Library/Fonts/SFHebrew.ttf"]),
    covers: is_hebrew,
    force: false,
  },
  {
    source: Files(["/System/Library/Fonts/SFArabic.ttf"]),
    covers: is_arabic,
    force: false,
  },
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
/// 一定按彩色 emoji 显示的字符：补充平面里的表情、符号、旗帜和肤色
/// （U+1F000–U+1FAFF），基本平面里默认按 emoji 呈现的那些（✅ ⭐ ❌ ⚡ 等），
/// 以及要求 emoji 呈现的 U+FE0F。“✓”“★”“⚠”这类默认按文字呈现的符号不在内，
/// 由符号字体负责。
fn is_color_emoji(code : Int32) -> Bool {
  if code >= 0x1F000 {
    return code <= 0x1FAFF
  }
  match code {
    0xFE0F
    | 0x231A..<=0x231B
    | 0x23E9..<=0x23EC
    | 0x23F0
    | 0x23F3
    | 0x25FD..<=0x25FE
    | 0x2614..<=0x2615
    | 0x2648..<=0x2653
    | 0x267F
    | 0x2693
    | 0x26A1
    | 0x26AA..<=0x26AB
    | 0x26BD..<=0x26BE
    | 0x26C4..<=0x26C5
    | 0x26CE
    | 0x26D4
    | 0x26EA
    | 0x26F2..<=0x26F3
    | 0x26F5
    | 0x26FA
    | 0x26FD
    | 0x2705
    | 0x270A..<=0x270B
    | 0x2728
    | 0x274C
    | 0x274E
    | 0x2753..<=0x2755
    | 0x2757
    | 0x2795..<=0x2797
    | 0x27B0
    | 0x27BF
    | 0x2B1B..<=0x2B1C
    | 0x2B50
    | 0x2B55 => true
    _ => false
  }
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
fn is_hangul(code : Int32) -> Bool {
  (code >= 0x1100 && code <= 0x11FF) ||
  (code >= 0x3130 && code <= 0x318F) ||
  (code >= 0xA960 && code <= 0xA97F) ||
  (code >= 0xAC00 && code <= 0xD7FF) ||
  (code >= 0xFFA0 && code <= 0xFFDC)
}

///|
fn is_thai(code : Int32) -> Bool {
  code >= 0x0E00 && code <= 0x0E7F
}

///|
/// 天城文、孟加拉文、泰米尔文、泰卢固文等印度系文字（U+0900–U+0DFF）。
fn is_indic(code : Int32) -> Bool {
  code >= 0x0900 && code <= 0x0DFF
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
/// Windows 上同一族字体的各个字体文件名（在字体目录下），空串表示这一族没有
/// 这个样式。Windows 的字体不是可变字体，粗体、斜体各是一个文件。
priv struct WindowsFamily {
  regular : String
  bold : String
  italic : String
  bold_italic : String
}

///|
fn WindowsFamily::new(
  regular : String,
  bold~ : String = "",
  italic~ : String = "",
  bold_italic~ : String = "",
) -> WindowsFamily {
  { regular, bold, italic, bold_italic, }
}

///|
/// Windows 的系统 UI 字体（拉丁文字、希腊文、西里尔文、希伯来文、阿拉伯文）：
/// Segoe UI，缺失时用 Arial。第一个找得到常规体的族生效。
let windows_ui_families : Array[WindowsFamily] = [
  WindowsFamily::new(
    "segoeui.ttf",
    bold="segoeuib.ttf",
    italic="segoeuii.ttf",
    bold_italic="segoeuiz.ttf",
  ),
  WindowsFamily::new(
    "arial.ttf",
    bold="arialbd.ttf",
    italic="ariali.ttf",
    bold_italic="arialbi.ttf",
  ),
]

///|
/// 等宽字体（`TextStyle` 的 `family` 为 `monospace` 时用）：Consolas，缺失时依次
/// 用 Courier New、Lucida Console。
let windows_mono_families : Array[WindowsFamily] = [
  WindowsFamily::new(
    "consola.ttf",
    bold="consolab.ttf",
    italic="consolai.ttf",
    bold_italic="consolaz.ttf",
  ),
  WindowsFamily::new(
    "cour.ttf",
    bold="courbd.ttf",
    italic="couri.ttf",
    bold_italic="courbi.ttf",
  ),
  WindowsFamily::new("lucon.ttf"),
]

///|
/// 中文字体：微软雅黑，缺失时依次用等线、宋体、黑体、微软正黑体，再不行用
/// 日文、韩文字体（汉字至少画得出来）。
let windows_cjk_families : Array[WindowsFamily] = [
  WindowsFamily::new("msyh.ttc", bold="msyhbd.ttc"),
  WindowsFamily::new("msyh.ttf", bold="msyhbd.ttf"),
  WindowsFamily::new("Deng.ttf", bold="Dengb.ttf"),
  WindowsFamily::new("simsun.ttc"),
  WindowsFamily::new("simhei.ttf"),
  WindowsFamily::new("msjh.ttc", bold="msjhbd.ttc"),
  WindowsFamily::new("YuGothR.ttc", bold="YuGothB.ttc"),
  WindowsFamily::new("meiryo.ttc", bold="meiryob.ttc"),
  WindowsFamily::new("malgun.ttf", bold="malgunbd.ttf"),
]

///|
extern "C" fn windows_font_dir_ffi(user : Int32) -> Bytes = "gpui_text_windows_font_dir"

///|
/// Windows 的字体目录：系统目录，然后是当前用户安装字体的目录。
fn windows_font_dirs() -> Array[String] {
  let dirs = []
  for user in 0..<2 {
    let bytes = windows_font_dir_ffi(user)
    if bytes.length() > 0 {
      dirs.push(@utf8.decode_lossy(bytes))
    }
  }
  dirs
}

///|
/// 在各个字体目录下找 `names` 里的文件：按文件名的顺序，同名的先找系统目录。
fn windows_source(dirs : Array[String], names : Array[String]) -> FontSource {
  let paths = []
  for name in names {
    for dir in dirs {
      paths.push(dir + "\\" + name)
    }
  }
  Files(paths)
}

///|
/// Windows 的回退字体，文本里第一次用到时才加载。Segoe UI 已经有拉丁、希腊、
/// 西里尔、希伯来和阿拉伯文字，其余文字和彩色 emoji 要靠这些字体。
fn windows_pending_fonts(dirs : Array[String]) -> Array[PendingFont] {
  [
    {
      source: windows_source(dirs, ["seguiemj.ttf"]),
      covers: is_color_emoji,
      force: true,
    },
    {
      source: windows_source(dirs, ["malgun.ttf"]),
      covers: is_hangul,
      force: false,
    },
    {
      source: windows_source(dirs, ["LeelawUI.ttf", "leelawad.ttf"]),
      covers: is_thai,
      force: false,
    },
    {
      source: windows_source(dirs, ["Nirmala.ttf", "Nirmala.ttc"]),
      covers: is_indic,
      force: false,
    },
  ]
}

///|
#borrow(path)
extern "C" fn map_file_ffi(path : Bytes) -> Bytes = "gpui_text_map_file"

///|
/// 读字体文件：优先只读映射进内存（见 `map_file.c`），映射失败时整份读进来。
fn read_font_file(path : String) -> Bytes? {
  let mapped = map_file_ffi(c_string(path))
  if mapped.length() > 0 {
    return Some(mapped)
  }
  Some(@fs.read_file_to_bytes(path)) catch {
    _ => None
  }
}

///|
/// 加载一份字体文件。同一个文件只加载一次，已经加载过时返回 `false`。
fn TextSystem::load_font_file(self : TextSystem, path : String) -> Bool {
  if self.loaded_files.get(path) is Some(_) {
    return false
  }
  guard read_font_file(path) is Some(data) else { return false }
  self.load_font(data)
  self.loaded_files.set(path, true)
  true
}

///|
/// 加载 `source` 指的字体。成功时返回新增的第一个字体的族名；没找到、已经加载过
/// 或者读不出字体时返回 `None`。
fn TextSystem::load_source(self : TextSystem, source : FontSource) -> String? {
  guard source.resolve() is Some(path) else { return None }
  let before = self.font_count()
  guard self.load_font_file(path) && self.font_count() > before else {
    return None
  }
  Some(self.font_system.fonts()[before].family_name())
}

///|
/// 加载系统字体，返回成功加载的文件数。
///
/// - macOS：SF（拉丁文字）、SF Mono（等宽）和苹方（中文），苹方缺失时退回冬青
///   黑体或华文黑体。
/// - Windows：Segoe UI（拉丁文字）、Consolas（等宽）、微软雅黑（中文）和 Segoe
///   UI Symbol（符号），各自的粗体一并加载。
/// - Linux：fontconfig 里的 `sans-serif`（拉丁文字）、`monospace`（等宽）和中文
///   字体，各自的粗体一并加载；默认字体已经有汉字时不再另加中文字体。
///
/// 加到 UI 字体时把它设为默认字体。斜体和 emoji 等回退字体只记下来源，第一次
/// 用到时再加载（不计入返回值）：macOS 还有希伯来文和阿拉伯文，Windows 还有
/// 韩文、泰文和印度系文字，Linux 上其他文字的字体在文本里出现已加载字体没有
/// 的字符时问 fontconfig 要。macOS 的字体文件都是映射进来的，只有读到的部分
/// 才占内存。
pub fn TextSystem::load_system_fonts(self : TextSystem) -> Int32 {
  match current_os {
    Apple => self.load_mac_fonts()
    Win32 => self.load_windows_fonts()
    Linux => self.load_linux_fonts()
  }
}

///|
fn TextSystem::load_mac_fonts(self : TextSystem) -> Int32 {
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
    if font.source.resolve() is Some(_) {
      self.pending_fonts.push(font)
    }
  }
  for path in mac_italic_fonts {
    if @fs.path_exists(path) {
      self.pending_italic.push(Files([path]))
    }
  }
  loaded
}

///|
/// 在 `dirs` 里找第一个有常规体的字体族，加载它的常规体和粗体，斜体记入待加载。
/// 返回加载的文件数和常规体的族名；一个族都找不到时是 `(0, None)`。
fn TextSystem::load_windows_family(
  self : TextSystem,
  dirs : Array[String],
  families : Array[WindowsFamily],
) -> (Int32, String?) {
  for family in families {
    let regular = windows_source(dirs, [family.regular])
    guard self.load_source(regular) is Some(name) else { continue }
    let mut loaded = 1
    if !family.bold.is_empty() &&
      self.load_source(windows_source(dirs, [family.bold])) is Some(_) {
      loaded += 1
    }
    for italic in [family.italic, family.bold_italic] {
      if italic.is_empty() {
        continue
      }
      let source = windows_source(dirs, [italic])
      if source.resolve() is Some(_) {
        self.pending_italic.push(source)
      }
    }
    return (loaded, Some(name))
  }
  (0, None)
}

///|
fn TextSystem::load_windows_fonts(self : TextSystem) -> Int32 {
  let dirs = windows_font_dirs()
  let (ui_loaded, ui) = self.load_windows_family(dirs, windows_ui_families)
  let (mono_loaded, _) = self.load_windows_family(dirs, windows_mono_families)
  let (cjk_loaded, _) = self.load_windows_family(dirs, windows_cjk_families)
  let mut loaded = ui_loaded + mono_loaded + cjk_loaded
  if ui is Some(name) {
    self.default_family = Name(name)
  }
  // 符号字体（✓ ★ ⚠ 等）：Segoe UI 和微软雅黑没有这些字符
  if self.load_source(windows_source(dirs, ["seguisym.ttf"])) is Some(_) {
    loaded += 1
  }
  for font in windows_pending_fonts(dirs) {
    if font.source.resolve() is Some(_) {
      self.pending_fonts.push(font)
    }
  }
  loaded
}

///|
/// 汉字“中”：默认字体里有它，就不必再加中文字体。
let han_probe : Int32 = 0x4E2D

///|
fn TextSystem::load_linux_fonts(self : TextSystem) -> Int32 {
  self.fallback_probed = Some(@hashmap.HashMap([]))
  let mut loaded = 0
  let sans = FontQuery::new("sans-serif")
  if self.load_source(Query(sans)) is Some(family) {
    loaded += 1
    self.default_family = Name(family)
  }
  if self.load_source(Query({ ..sans, weight: 700, })) is Some(_) {
    loaded += 1
  }
  let mono = FontQuery::new("monospace")
  if self.load_source(Query(mono)) is Some(_) {
    loaded += 1
  }
  if self.load_source(Query({ ..mono, weight: 700, })) is Some(_) {
    loaded += 1
  }
  if !self.has_glyph(han_probe) {
    let cjk = FontQuery::new("sans-serif", lang="zh-cn", code=han_probe)
    if self.load_source(Query(cjk)) is Some(_) {
      loaded += 1
    }
    if self.load_source(Query({ ..cjk, weight: 700, })) is Some(_) {
      loaded += 1
    }
  }
  self.pending_italic.push(Query({ ..sans, italic: true, }))
  self.pending_italic.push(Query({ ..sans, italic: true, weight: 700, }))
  self.pending_italic.push(Query({ ..mono, italic: true, }))
  self.pending_fonts.push({
    source: Query(FontQuery::new("emoji", code=0x1F600)),
    covers: is_color_emoji,
    force: true,
  })
  loaded
}

///|
/// 文本里的这个字符需不需要找回退字体：控制字符、零宽字符、方向标记、变体选择符
/// 和私用区没有字形可找。
fn needs_fallback_font(code : Int32) -> Bool {
  match code {
    0..<=0x9F
    | 0x200B..<=0x200F
    | 0x2028..<=0x202E
    | 0x2060..<=0x206F
    | 0xE000..<=0xF8FF
    | 0xFE00..<=0xFE0F
    | 0xFEFF => false
    _ => true
  }
}

///|
/// 回退字体的查询单位：同一个单位里的字符只问一次回退字体。一般按 128 个码点
/// 划分，一个字体通常能覆盖整段文字；中日韩文字按 4096 个码点划分，不然汉字
/// 在没有中文字体的系统上每一段都要查一遍。
fn fallback_block(code : Int32) -> Int32 {
  if code >= 0x2E80 && code < 0xD800 {
    -(code >> 12) - 1
  } else {
    code >> 7
  }
}

///|
/// Linux：文本里有已加载的字体都没有字形的字符时，问 fontconfig 要一份有它的字体
/// （按 fontconfig 的偏好顺序）。同一个查询单位（见 `fallback_block`）只问一次，
/// 不管有没有找到；`start` 之前都是 ASCII。
fn TextSystem::load_fallback_fonts(
  self : TextSystem,
  text : String,
  start : Int32,
  probed : @hashmap.HashMap[Int32, Bool],
) -> Unit {
  for c in text[start:].iter() {
    let code = c.to_int()
    if !needs_fallback_font(code) {
      continue
    }
    let block = fallback_block(code)
    if probed.contains(block) || self.has_glyph(code) {
      continue
    }
    probed.set(block, true)
    self.load_source(Query(FontQuery::new("sans-serif", code~))) |> ignore
  }
}
