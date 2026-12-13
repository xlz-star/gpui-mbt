// 图片：`![alt](地址)` 和 HTML 块里的 `<img>`。图片单独占行，宽度不超过容器、
// 保持宽高比；地址认不出来、加载中、解码失败时显示成 alt 文字的链接。

///|
/// 一张要单独显示的图片。
priv struct Picture {
  source : @ui.ImageSource
  /// 点击时交给 `on_link` 的地址：图片外面有链接时是链接的地址，否则是图片
  /// 自己的
  dest : String
  /// 替代文字：加载中、解码失败时显示成链接
  alt : Array[@moonmd.Inline]
}

///|
/// 一段行内元素按图片切开后的一段。
priv enum Segment {
  Texts(Array[@moonmd.Inline])
  /// 连在一起的几张图片（徽章一行排开）
  Pictures(Array[Picture])
}

///|
/// 图片的地址换成图片来源：调用方给的 `resolve_image` 优先，其次是本地路径
/// （绝对路径、`file://`，或 `base_dir` 下的相对路径）；都不行时是 `None`。
fn resolve_image(cx : Context, dest : String) -> @ui.ImageSource? {
  if cx.resolve_image is Some(resolve) && resolve(dest) is Some(source) {
    return Some(source)
  }
  match local_image_path(dest, cx.base_dir) {
    Some(path) => Some(@ui.ImageSource::File(path))
    None => None
  }
}

///|
/// `scheme:` 开头（`https:`、`data:`、`mailto:`）。
fn has_scheme(text : String) -> Bool {
  let n = text.length()
  for i in 0..<n {
    let c = text[i]
    if c == ':' {
      return i >= 2
    }
    let alpha = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
    let other = (c >= '0' && c <= '9') || c == '+' || c == '-' || c == '.'
    if !(alpha || (i > 0 && other)) {
      return false
    }
  }
  false
}

///|
fn hex_value(c : UInt16) -> Int32? {
  if c >= '0' && c <= '9' {
    Some(c.to_int() - 48)
  } else if c >= 'a' && c <= 'f' {
    Some(c.to_int() - 87)
  } else if c >= 'A' && c <= 'F' {
    Some(c.to_int() - 55)
  } else {
    None
  }
}

///|
/// 去掉 `%XX` 转义（UTF-8 字节）；转义不完整或解出来不是合法的 UTF-8 时原样
/// 返回。
fn percent_decode(text : String) -> String {
  guard text.contains("%") else { return text }
  let bytes : Array[Byte] = []
  let n = text.length()
  let mut i = 0
  while i < n {
    let c = text[i]
    if c == '%' &&
      i + 2 < n &&
      hex_value(text[i + 1]) is Some(high) &&
      hex_value(text[i + 2]) is Some(low) {
      bytes.push((high * 16 + low).to_byte())
      i += 3
    } else {
      // 非转义的部分按 UTF-8 编码；代理对要成对取
      let width = if c.is_leading_surrogate() && i + 1 < n { 2 } else { 1 }
      for b in @utf8.encode(text.clamped_view(start=i, end=i + width)) {
        bytes.push(b)
      }
      i += width
    }
  }
  @utf8.decode(Bytes::from_array(bytes)) catch {
    _ => text
  }
}

///|
/// 去掉 `.`、空段和 `..`（词法上的，不看符号链接）。
fn normalize_path(path : String) -> String {
  // 盘符不参与 `..` 回退。UNC 基准目录下也不能越过服务器和共享名。
  let drive = @host.drive_rooted(path)
  let unc = @host.WINDOWS && path.has_prefix("//")
  let floor = if drive { 1 } else if unc { 2 } else { 0 }
  let parts : Array[String] = []
  for part in path.split("/") {
    match part {
      "" | "." => ()
      ".." => if parts.length() > floor { parts.pop() |> ignore }
      _ => parts.push(part.to_owned())
    }
  }
  let joined = parts.join("/")
  if unc {
    "//" + joined
  } else if drive && parts.length() == 1 {
    joined + "/"
  } else if path.has_prefix("/") {
    "/" + joined
  } else {
    joined
  }
}

///|
/// 图片地址对应的本地文件路径：`file://` 地址和绝对路径直接用，相对路径从
/// `base_dir` 算起（没给基准目录时不认）；有别的协议头（`https:`、`data:`）
/// 的不是本地文件。地址里的 `?查询` 和 `#片段` 去掉，`%XX` 转义还原。
fn local_image_path(dest : String, base_dir : String?) -> String? {
  let dest = dest.trim().to_owned()
  guard !dest.is_empty() else { return None }
  let mut path = dest
  if has_scheme(dest) {
    guard dest.to_lower().has_prefix("file://") else { return None }
    path = dest.clamped_view(start=7).to_owned()
    if path.has_prefix("localhost/") {
      path = path.clamped_view(start=9).to_owned()
    }
    guard path.has_prefix("/") else { return None }
  } else if dest.has_prefix("//") {
    return None
  }
  for i in 0..<path.length() {
    if path[i] == '?' || path[i] == '#' {
      path = path.clamped_view(end=i).to_owned()
      break
    }
  }
  guard !path.is_empty() else { return None }
  path = @host.slashes(percent_decode(path))
  // 只接受本机文件地址，避免把远程图片地址解释成 Windows 网络共享。
  if @host.WINDOWS && path.has_prefix("//") {
    return None
  }
  if path.has_prefix("/") && @host.drive_rooted(path.clamped_view(start=1)) {
    path = path.clamped_view(start=1).to_owned()
  }
  if path.has_prefix("/") || @host.drive_rooted(path) {
    Some(normalize_path(path))
  } else {
    match base_dir {
      Some(base) => Some(normalize_path(@host.absolute_path(base, path)))
      None => None
    }
  }
}

///|
/// 空白文字和换行：图片两边的这些不单独成一段。
fn is_blank(inline : @moonmd.Inline) -> Bool {
  match inline {
    Text(text) => text.trim().is_empty()
    Break(_) => true
    _ => false
  }
}

///|
/// 一个行内元素是不是要单独显示的图片：图片本身，或者只含一张图片的链接
/// （`[![alt](图)](链接)`，点击走链接的地址）。
fn picture_of(cx : Context, inline : @moonmd.Inline) -> Picture? {
  match inline {
    Image(image) =>
      match resolve_image(cx, image.dest) {
        Some(source) => Some({ source, dest: image.dest, alt: image.content, })
        None => None
      }
    Link(link) => {
      let items = link.content.filter(item => !is_blank(item))
      guard items.length() == 1 else { return None }
      match items[0] {
        Image(image) =>
          match resolve_image(cx, image.dest) {
            Some(source) =>
              Some({ source, dest: link.dest, alt: image.content, })
            None => None
          }
        _ => None
      }
    }
    _ => None
  }
}

///|
/// 去掉两头的空白文字和换行；全是空白时返回空数组。
fn trim_blank(items : Array[@moonmd.Inline]) -> Array[@moonmd.Inline] {
  let mut start = 0
  let mut end = items.length()
  while start < end && is_blank(items[start]) {
    start += 1
  }
  while end > start && is_blank(items[end - 1]) {
    end -= 1
  }
  items[start:end].to_owned()
}

///|
fn push_texts(segments : Array[Segment], items : Array[@moonmd.Inline]) -> Unit {
  let items = trim_blank(items)
  if !items.is_empty() {
    segments.push(Texts(items))
  }
}

///|
/// 按最外层的图片把一串行内元素切成几段：文字、图片、文字……图片之间只隔
/// 着空白时连成一组。没有能显示的图片时返回 `None`。
///
/// 只认最外层的图片（和只含一张图片的链接）：夹在粗体、斜体里的图片显示成
/// 替代文字的链接。
fn split_pictures(
  cx : Context,
  inlines : Array[@moonmd.Inline],
) -> Array[Segment]? {
  let found = inlines.map(inline => picture_of(cx, inline))
  guard found.iter().any(picture => picture is Some(_)) else { return None }
  let segments = []
  let mut texts = []
  let mut pictures = []
  for i, inline in inlines {
    match found[i] {
      Some(picture) => {
        push_texts(segments, texts)
        texts = []
        pictures.push(picture)
      }
      None =>
        // 图片后面紧跟的空白不另起一段文字
        if pictures.is_empty() || !is_blank(inline) {
          if !pictures.is_empty() {
            segments.push(Pictures(pictures))
            pictures = []
          }
          texts.push(inline)
        }
    }
  }
  push_texts(segments, texts)
  if !pictures.is_empty() {
    segments.push(Pictures(pictures))
  }
  Some(segments)
}

///|
/// 连在一起的几张图片：一张时单独成块，几张时一行排开、放不下换行。
fn pictures_view(
  cx : Context,
  pictures : Array[Picture],
  id : String,
) -> @ui.AnyElement {
  if pictures.length() == 1 {
    return picture_view(cx, pictures[0], id)
  }
  let row = @ui.div().flex_row().flex_wrap().gap(6.0)
  for i, picture in pictures {
    row.child(picture_view(cx, picture, "\{id}.\{i}")) |> ignore
  }
  row.into_any()
}

///|
/// 一张图片：宽度不超过容器，保持宽高比，不放大。加载超过 200 ms 时显示
/// “图片加载中…”，解码失败时显示替代文字的链接。给了 `on_link` 时点击图片
/// （和替代文字）调用它。
fn picture_view(cx : Context, picture : Picture, id : String) -> @ui.AnyElement {
  let style = cx.style
  let image = @ui.img(picture.source)
    .shrink_to_fit()
    .loading(
      @ui.div()
      .text_color(style.muted)
      .text_size(12.0)
      .child("图片加载中…"),
    )
    .fallback(alt_link(cx, picture, id))
  match cx.on_link {
    Some(on_link) =>
      @ui.div()
      .id(id)
      .flex_col()
      .cursor_pointer()
      .on_click((_, window, app) => on_link(picture.dest, window, app))
      .child(image)
      .into_any()
    None => image.into_any()
  }
}

///|
/// 图片显示不出来时的替代文字，链接样式；没有替代文字时显示地址。点击由
/// 外面的 `picture_view` 处理。
fn alt_link(cx : Context, picture : Picture, id : String) -> @ui.StyledText {
  let built = new_inlines(cx)
  built.walk(picture.alt, { ..plain, link: true, })
  if built.length == 0 {
    built.push(picture.dest, { ..plain, link: true, })
  }
  built.text(cx, "\{id}-alt", clickable=false)
}

// ---- HTML 里的图片 ----

///|
fn is_space(c : UInt16) -> Bool {
  c == ' ' || c == '\n' || c == '\r' || c == '\t'
}

///|
/// 标签（`<` 和 `>` 之间的部分）里属性 `name` 的值，属性名不分大小写，值可以
/// 带引号。
fn attribute(tag : String, name : String) -> String? {
  let lower = tag.to_lower()
  let pattern = name + "="
  let n = tag.length()
  let mut from = 0
  while from < n {
    guard lower.clamped_view(start=from).find(pattern) is Some(k) else {
      return None
    }
    let at = from + k
    if at > 0 && is_space(tag[at - 1]) {
      let mut p = at + pattern.length()
      guard p < n else { return Some("") }
      let quote = tag[p]
      if quote == '"' || quote == '\'' {
        p += 1
        let mut q = p
        while q < n && tag[q] != quote {
          q += 1
        }
        return Some(tag.clamped_view(start=p, end=q).to_owned())
      }
      let mut q = p
      while q < n && !is_space(tag[q]) && tag[q] != '/' {
        q += 1
      }
      return Some(tag.clamped_view(start=p, end=q).to_owned())
    }
    from = at + 1
  }
  None
}

///|
/// 标签名，小写；闭合标签（`</p>`）带前面的 `/`。
fn tag_name(tag : String) -> String {
  let mut end = 0
  while end < tag.length() && !is_space(tag[end]) && tag[end] != '/' {
    end += 1
  }
  if tag.has_prefix("/") {
    end = 1
    while end < tag.length() && !is_space(tag[end]) {
      end += 1
    }
  }
  tag.clamped_view(end~).to_owned().to_lower()
}

///|
/// HTML 块里的 `<img>`：`(src, alt)`。块里只有标签和注释、至少有一个
/// `<img>` 时才返回（`<p align="center"><img src="logo.png"></p>`）；有标签
/// 以外的文字时返回 `None`，整块照原文显示。
fn html_images(html : String) -> Array[(String, String)]? {
  let images = []
  let n = html.length()
  let mut i = 0
  while i < n {
    let c = html[i]
    if c != '<' {
      guard is_space(c) else { return None }
      i += 1
      continue
    }
    if html.clamped_view(start=i).has_prefix("<!--") {
      guard html.clamped_view(start=i).find("-->") is Some(k) else {
        return None
      }
      i += k + 3
      continue
    }
    // 标签到下一个不在引号里的 `>`
    let mut j = i + 1
    let mut quote : UInt16 = 0
    while j < n {
      let d = html[j]
      if quote != 0 {
        if d == quote {
          quote = 0
        }
      } else if d == '"' || d == '\'' {
        quote = d
      } else if d == '>' {
        break
      }
      j += 1
    }
    guard j < n else { return None }
    let tag = html.clamped_view(start=i + 1, end=j).to_owned()
    if tag_name(tag) == "img" {
      images.push(
        (
          attribute(tag, "src").unwrap_or(""),
          attribute(tag, "alt").unwrap_or(""),
        ),
      )
    }
    i = j + 1
  }
  if images.is_empty() {
    None
  } else {
    Some(images)
  }
}
