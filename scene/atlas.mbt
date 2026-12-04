///|
/// 图集中的一块区域，单位是纹素。
#derive(Eq, Debug)
pub(all) struct AtlasTile {
  /// 所在页的下标。
  page : Int32
  x : Int32
  y : Int32
  width : Int32
  height : Int32
}

///|
/// 一行“货架”：高度固定，从左往右依次放入不高于它的图块。
priv struct Shelf {
  y : Int32
  height : Int32
  mut next_x : Int32
}

///|
priv struct AtlasPage {
  /// 单通道（覆盖率）像素，逐行紧密排列。
  pixels : FixedArray[Byte]
  shelves : Array[Shelf]
  mut next_y : Int32
  /// 每次写入像素后加一，渲染器据此判断是否需要重新上传。
  mut version : Int32
}

///|
/// 单通道纹理图集，用来缓存字形等小图块。
///
/// 每页是 `page_size` x `page_size` 的正方形，用货架算法分配；一页放满后新开一页。
/// 图块之间留 1 纹素空隙，防止采样时串色。图集只在 CPU 侧保存像素，
/// GPU 纹理由渲染器按页版本号同步。
struct Atlas {
  page_size : Int32
  pages : Array[AtlasPage]
}

///|
/// 图块之间的空隙（纹素）。
const TILE_GAP : Int32 = 1

///|
pub fn Atlas::new(page_size~ : Int32 = 1024) -> Atlas {
  { page_size, pages: [], }
}

///|
pub fn Atlas::page_size(self : Atlas) -> Int32 {
  self.page_size
}

///|
pub fn Atlas::page_count(self : Atlas) -> Int32 {
  self.pages.length()
}

///|
/// 第 `page` 页的版本号；内容每变化一次就加一。
pub fn Atlas::page_version(self : Atlas, page : Int32) -> Int32 {
  self.pages[page].version
}

///|
/// 第 `page` 页像素的拷贝。
pub fn Atlas::page_pixels(self : Atlas, page : Int32) -> Bytes {
  Bytes::from_array(self.pages[page].pixels[:])
}

///|
fn AtlasPage::new(size : Int32) -> AtlasPage {
  {
    pixels: FixedArray::make(size * size, b'\x00'),
    shelves: [],
    next_y: 0,
    version: 0,
  }
}

///|
/// 在本页里找位置：优先放进高度相近（不超过 1.5 倍）的已有货架，否则开新货架。
fn AtlasPage::allocate(
  self : AtlasPage,
  page_size : Int32,
  width : Int32,
  height : Int32,
) -> (Int32, Int32)? {
  let w = width + TILE_GAP
  let h = height + TILE_GAP
  for shelf in self.shelves {
    if h <= shelf.height &&
      h * 3 >= shelf.height * 2 &&
      shelf.next_x + w <= page_size {
      let x = shelf.next_x
      shelf.next_x = x + w
      return Some((x, shelf.y))
    }
  }
  if self.next_y + h > page_size || w > page_size {
    return None
  }
  let y = self.next_y
  self.shelves.push({ y, height: h, next_x: w, })
  self.next_y = y + h
  Some((0, y))
}

///|
/// 放入 `width` x `height` 的覆盖率图像（`data` 逐行紧密排列）。
/// 图块比整页还大时返回 `None`。
pub fn Atlas::insert(
  self : Atlas,
  width : Int32,
  height : Int32,
  data : BytesView,
) -> AtlasTile? {
  if width <= 0 ||
    height <= 0 ||
    width + TILE_GAP > self.page_size ||
    height + TILE_GAP > self.page_size {
    return None
  }
  let mut found : (Int32, Int32, Int32)? = None
  for i, page in self.pages {
    if page.allocate(self.page_size, width, height) is Some((x, y)) {
      found = Some((i, x, y))
      break
    }
  }
  let (index, x, y) = match found {
    Some(slot) => slot
    None => {
      let page = AtlasPage::new(self.page_size)
      self.pages.push(page)
      // 新页一定放得下：尺寸已在开头检查过
      guard page.allocate(self.page_size, width, height) is Some((x, y)) else {
        return None
      }
      (self.pages.length() - 1, x, y)
    }
  }
  let page = self.pages[index]
  for row in 0..<height {
    let dst = (y + row) * self.page_size + x
    let src = row * width
    for col in 0..<width {
      page.pixels[dst + col] = data[src + col]
    }
  }
  page.version += 1
  Some({ page: index, x, y, width, height, })
}
