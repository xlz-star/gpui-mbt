///|
/// 图片来源。
pub(all) enum ImageSource {
  /// 图片文件的路径。
  File(String)
  /// 内存里的编码数据（PNG、JPEG 等）。`key` 标识这份数据：同一窗口里 key
  /// 相同的图片只解码一次。
  Data(key~ : String, bytes~ : Bytes)
}

///|
/// 解码缓存的键。
pub fn ImageSource::cache_key(self : ImageSource) -> String {
  match self {
    File(path) => "file:" + path
    Data(key~, ..) => "data:" + key
  }
}

///|
/// 登记进图集的图片：编号和第 0 层的像素尺寸。
priv struct LoadedImage {
  id : Int32
  width : Int32
  height : Int32
}

///|
/// 取图片，第一次用到时同步解码并登记进图集（1920x1280 的 JPEG 在 release 下
/// 约 80 ms），之后直接复用。解不出来时记下原因，不再重试。
fn Window::loaded_image(self : Window, source : ImageSource) -> LoadedImage? {
  let key = source.cache_key()
  let result = match self.images.get(key) {
    Some(cached) => cached
    None => {
      let decoded : Result[@scene.ImageData, String] = match source {
        File(path) =>
          Ok(@image.decode(@fs.read_file_to_bytes(path)[:])) catch {
            @image.ImageError(reason~) => Err(reason)
            e => Err(e.to_string())
          }
        Data(bytes~, ..) =>
          Ok(@image.decode(bytes[:])) catch {
            @image.ImageError(reason~) => Err(reason)
          }
      }
      let loaded = decoded.map(data => {
        id: self.atlas.insert_image(data),
        width: data.width,
        height: data.height,
      })
      self.images.set(key, loaded)
      loaded
    }
  }
  result.to_option()
}

///|
/// 图片的像素尺寸（第一次调用时解码）。解不出来时返回 `None`，原因见
/// `image_error`。
pub fn Window::image_size(
  self : Window,
  source : ImageSource,
) -> (Int32, Int32)? {
  self.loaded_image(source).map(image => (image.width, image.height))
}

///|
/// 图片解码失败的原因；还没加载过或加载成功时返回 `None`。
pub fn Window::image_error(self : Window, source : ImageSource) -> String? {
  match self.images.get(source.cache_key()) {
    Some(Err(reason)) => Some(reason)
    _ => None
  }
}

///|
/// 把整张图片缩放到 `bounds`（逻辑像素）画出来，受当前裁剪区域限制。
pub fn Window::paint_image(
  self : Window,
  source : ImageSource,
  bounds : @scene.Bounds,
) -> Unit {
  guard self.loaded_image(source) is Some(image) else { return }
  self.scene.insert_image({
    bounds: self.device(bounds),
    content_mask: self.device_mask(),
    image: image.id,
  })
}

///|
/// 释放图片占用的内存和 GPU 纹理；之后再用到时重新解码。解码结果默认在窗口
/// 存活期间一直保留，不再显示的大图可以用它释放。
pub fn Window::release_image(self : Window, source : ImageSource) -> Unit {
  let key = source.cache_key()
  if self.images.get(key) is Some(Ok(image)) {
    self.atlas.remove_image(image.id)
  }
  self.images.remove(key)
}

///|
/// 图片在元素里的摆放方式（同 CSS `object-fit`）。
#derive(Eq, Debug)
pub(all) enum ObjectFit {
  /// 拉伸到元素大小，不保持宽高比。
  Fill
  /// 保持宽高比，整张图放进元素里，居中。
  Contain
  /// 保持宽高比，铺满元素，超出的部分裁掉，居中。
  Cover
  /// 和 `Contain` 一样，但不放大。
  ScaleDown
  /// 原尺寸，居中，超出的部分裁掉。
  None
}

///|
/// 图片按 `fit` 摆进 `bounds` 后的位置和大小。
pub fn ObjectFit::fit(
  self : ObjectFit,
  bounds : @scene.Bounds,
  width : Int32,
  height : Int32,
) -> @scene.Bounds {
  let iw = Float::from_int(width)
  let ih = Float::from_int(height)
  guard iw > 0.0 && ih > 0.0 else { return bounds }
  let contain = (bounds.width / iw).min(bounds.height / ih)
  let scale : Float = match self {
    Fill => return bounds
    Contain => contain
    Cover => (bounds.width / iw).max(bounds.height / ih)
    ScaleDown => contain.min(1.0)
    None => 1.0
  }
  let w = iw * scale
  let h = ih * scale
  @scene.Bounds::new(
    bounds.x + (bounds.width - w) / 2.0,
    bounds.y + (bounds.height - h) / 2.0,
    w,
    h,
  )
}

///|
/// 图片元素。没给尺寸时取图片的像素尺寸（按逻辑像素），只给宽或高时按宽高比
/// 算出另一边；摆放方式见 `ObjectFit`，默认 `Contain`（与 GPUI 一致）。
/// 解不出来的图片什么也不画（原因见 `Window::image_error`）。
struct Img {
  source : ImageSource
  style : Style
  mut fit : ObjectFit
  mut size : (Int32, Int32)?
}

///|
pub fn img(source : ImageSource) -> Img {
  { source, style: Style::new(), fit: Contain, size: None, }
}

///|
pub fn Img::size(self : Img, size : Float) -> Img {
  self.style.width = Px(size)
  self.style.height = Px(size)
  self
}

///|
pub fn Img::w(self : Img, width : Float) -> Img {
  self.style.width = Px(width)
  self
}

///|
pub fn Img::h(self : Img, height : Float) -> Img {
  self.style.height = Px(height)
  self
}

///|
/// 宽度占满父元素。
pub fn Img::w_full(self : Img) -> Img {
  self.style.width = Fraction(1.0)
  self
}

///|
/// 不随 flex 容器伸缩。
pub fn Img::flex_none(self : Img) -> Img {
  self.style.flex_grow = 0.0
  self.style.flex_shrink = 0.0
  self
}

///|
/// 圆角：图片（包括 `Cover` 超出元素的部分）裁剪到元素的圆角矩形以内。
pub fn Img::rounded(self : Img, radius : Float) -> Img {
  self.style.corner_radii = @scene.Corners::all(radius)
  self
}

///|
pub fn Img::object_fit(self : Img, fit : ObjectFit) -> Img {
  self.fit = fit
  self
}

///|
pub impl IntoElement for Img with fn into_any(self) {
  AnyElement::new(self)
}

///|
pub extend Img with IntoElement::{into_any}

///|
pub impl Element for Img with fn request_layout(self, window) {
  let size = window.image_size(self.source)
  self.size = size
  window.request_measured_layout(
    self.style,
    (known_width, known_height, _, _) => {
      match size {
        None => (known_width.unwrap_or(0.0), known_height.unwrap_or(0.0))
        Some((iw, ih)) => {
          let w = Float::from_int(iw)
          let h = Float::from_int(ih)
          match (known_width, known_height) {
            (Some(kw), Some(kh)) => (kw, kh)
            (Some(kw), None) => (kw, kw * h / w)
            (None, Some(kh)) => (kh * w / h, kh)
            (None, None) => (w, h)
          }
        }
      }
    },
    key="img\u{1}" + self.source.cache_key(),
  )
}

///|
pub impl Element for Img with fn prepaint(_, _, _) {

}

///|
pub impl Element for Img with fn paint(self, bounds, window) {
  guard self.size is Some((width, height)) else { return }
  window.with_content_mask(
    bounds,
    () => window.paint_image(self.source, self.fit.fit(bounds, width, height)),
    corner_radii=self.style.corner_radii,
  )
}
