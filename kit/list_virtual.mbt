// 纵向虚拟列表，对应 gpui-kit `virtual_list.rs` 的 `v_virtual_list`（Apache-2.0）：
// 每一项有自己的高度，只构建滚到可见范围里的项。做法同 `uniform_list`：前面
// 跳过的项用上内边距占位，后面的用下内边距占位，总高度撑出滚动范围。不同的是
// 项高不必相同：`sizes` 是每一项的估计高度，构建出来的项在预绘制时量到真实
// 高度，回写后下一帧占位就准了。同类的项一般一样高，所以估计几乎总是对的，
// 容器的 `max_h` 也就能按内容定高（弹出列表）。

///|
/// 滚到某一项时放在哪里。
pub(all) enum ListScrollStrategy {
  /// 滚进可视区域：已经在里面不动；在上面就贴着顶边，在下面就贴着底边
  Top
  /// 居中
  Center
}

///|
/// 虚拟列表的滚动状态，由调用方持有并跨帧保留，交给 `v_virtual_list`。
pub struct VirtualListHandle {
  priv scroll : @ui.ScrollHandle
  /// 上一帧可视区域的高度
  priv mut viewport : Float
  /// 下一帧要滚到的项
  priv mut pending : (Int32, ListScrollStrategy)?
  /// 上一帧构建了哪些项 [start, end)
  priv mut built : (Int32, Int32)
  /// 各项顶边的累计位置（长度比项数多 1）：`sizes` 没变时不重算
  priv mut offsets : Array[Float]
  /// `offsets` 是按哪个 `sizes` 数组、它的第几版算出来的
  priv mut offsets_source : Array[Float]?
  priv mut offsets_version : Int32
  /// `sizes` 被改过几次（量到了不同的高度）
  priv mut sizes_version : Int32
}

///|
pub fn VirtualListHandle::new() -> VirtualListHandle {
  {
    scroll: @ui.ScrollHandle::new(),
    viewport: 0.0,
    pending: None,
    built: (0, 0),
    offsets: [],
    offsets_source: None,
    offsets_version: 0,
    sizes_version: 0,
  }
}

///|
/// 内容向上滚过的距离。
pub fn VirtualListHandle::offset(self : VirtualListHandle) -> Float {
  self.scroll.offset()
}

///|
/// 上一帧布局得到的最大滚动距离。
pub fn VirtualListHandle::max_offset(self : VirtualListHandle) -> Float {
  self.scroll.max_offset()
}

///|
/// 直接滚到 `offset`，下一帧起生效。
pub fn VirtualListHandle::scroll_to(
  self : VirtualListHandle,
  offset : Float,
) -> Unit {
  self.pending = None
  self.scroll.scroll_to(offset)
}

///|
/// 上一帧可视区域的高度，还没画过时为 0。
pub fn VirtualListHandle::viewport_height(self : VirtualListHandle) -> Float {
  self.viewport
}

///|
/// 上一帧构建了哪些项 [start, end)。
pub fn VirtualListHandle::built_range(
  self : VirtualListHandle,
) -> (Int32, Int32) {
  self.built
}

///|
/// 下一帧滚到第 `index` 项。
pub fn VirtualListHandle::scroll_to_item(
  self : VirtualListHandle,
  index : Int32,
  strategy : ListScrollStrategy,
) -> Unit {
  self.pending = Some((index, strategy))
}

///|
priv struct VirtualList {
  container : @ui.Div
  handle : VirtualListHandle
  sizes : Array[Float]
  render : (Int32, Int32) -> Array[@ui.AnyElement]
  on_measure : (Int32, Array[Float]) -> Bool
  mut start : Int32
  mut wrappers : Array[@ui.AnyElement]
}

///|
/// `offsets` 是各项顶边的累计位置（长度比项数多 1），第一个底边在 `top` 之后
/// 的项。高度为 0 的项（还没量过的分区头）只要不在 `top` 上面就算看得见，否则
/// 它们永远不会被构建、也就永远量不到真实高度。
fn first_visible(offsets : Array[Float], top : Float) -> Int32 {
  let count = offsets.length() - 1
  let mut low = 0
  let mut high = count
  while low < high {
    let mid = (low + high) / 2
    if offsets[mid + 1] > top || offsets[mid] >= top {
      high = mid
    } else {
      low = mid + 1
    }
  }
  low
}

///|
/// 按 `strategy` 算出要滚到的位置（内容向上滚过的距离）。`item_top`、
/// `item_bottom` 是项在内容里的位置（含容器的上内边距）。
fn scroll_target(
  strategy : ListScrollStrategy,
  current : Float,
  viewport : Float,
  item_top : Float,
  item_bottom : Float,
) -> Float {
  match strategy {
    Center => (item_top + item_bottom) / 2.0 - viewport / 2.0
    Top =>
      if item_top < current {
        item_top
      } else if item_bottom > current + viewport {
        item_bottom - viewport
      } else {
        current
      }
  }
}

///|
impl @ui.Element for VirtualList with fn request_layout(self, window) {
  let style = self.container.style()
  let pad_top = style.border_widths.top + style.padding.top
  let pad_bottom = style.border_widths.bottom + style.padding.bottom
  let count = self.sizes.length()
  let handle = self.handle
  let fresh = match handle.offsets_source {
    Some(source) =>
      physical_equal(source, self.sizes) &&
      handle.offsets_version == handle.sizes_version
    None => false
  }
  if !fresh {
    let offsets = Array::make(count + 1, Float::from_int(0))
    for i in 0..<count {
      offsets[i + 1] = offsets[i] + self.sizes[i]
    }
    handle.offsets = offsets
    handle.offsets_source = Some(self.sizes)
    handle.offsets_version = handle.sizes_version
  }
  let offsets = handle.offsets
  let total = offsets[count]
  let (_, window_height) = window.viewport_size()
  // 要滚到的项：用上一帧的可视高度；没画过时按容器的最大高度或窗口高度
  if self.handle.pending is Some((index, strategy)) {
    self.handle.pending = None
    if index >= 0 && index < count {
      let viewport = if self.handle.viewport > 0.0 {
        self.handle.viewport
      } else if style.max_height is Px(max) {
        max
      } else {
        window_height
      }
      let item_top = pad_top + offsets[index]
      let item_bottom = item_top + self.sizes[index]
      // 滚到第一项时把上内边距一起露出来，最后一项把下内边距一起露出来
      let item_top : Float = if index == 0 { 0.0 } else { item_top }
      let item_bottom = if index == count - 1 {
        item_bottom + pad_bottom
      } else {
        item_bottom
      }
      let target = scroll_target(
        strategy,
        self.handle.scroll.offset(),
        viewport,
        item_top,
        item_bottom,
      )
      self.handle.scroll.scroll_to(target)
    }
  }
  // 可视区域不会比窗口高：按窗口高度构建，窗口变大时也不缺项
  let top = (self.handle.scroll.offset() - pad_top).max(0.0)
  let start = first_visible(offsets, top)
  let mut end = start
  while end < count && offsets[end] < top + window_height {
    end += 1
  }
  self.start = start
  self.handle.built = (start, end)
  self.wrappers = []
  if start < end {
    let rows = @ui.div().flex_none().pt(offsets[start]).pb(total - offsets[end])
    for row in (self.render)(start, end) {
      let wrapper = @ui.div().flex_none().child(row).into_any()
      self.wrappers.push(wrapper)
      rows.child(wrapper) |> ignore
    }
    self.container.child(rows) |> ignore
  }
  @ui.Element::request_layout(self.container, window)
}

///|
impl @ui.Element for VirtualList with fn prepaint(self, bounds, window) {
  @ui.Element::prepaint(self.container, bounds, window)
  self.handle.viewport = bounds.height
  let mut changed = false
  let heights : Array[Float] = []
  for k, wrapper in self.wrappers {
    let index = self.start + k
    let height = wrapper.bounds().height
    heights.push(height)
    if (height - self.sizes[index]).abs() > 0.01 {
      self.sizes[index] = height
      self.handle.sizes_version += 1
      changed = true
    }
  }
  if !heights.is_empty() && (self.on_measure)(self.start, heights) {
    changed = true
  }
  // 量到的高度和估计的不同：占位按新的高度重画一帧
  if changed {
    window.refresh()
  }
}

///|
impl @ui.Element for VirtualList with fn paint(self, bounds, window) {
  @ui.Element::paint(self.container, bounds, window)
}

///|
/// 把 `container` 变成纵向滚动的虚拟列表：一共 `sizes.length()` 项，`sizes[i]`
/// 是第 `i` 项的估计高度（构建过的项会被回写成量到的高度），每帧只调用
/// `render(start, end)` 构建滚到可见范围里的项 [start, end)。`on_measure(start, heights)`
/// 在量到构建出来的各项的真实高度（从第 `start` 项起依次排列）时调用，返回
/// `true` 表示它影响了别的项的估计，需要重画。
///
/// 项接在 `container` 已有的子元素后面，不留间距（需要的话写在项里）。
/// `container` 的内边距、边框、`max_h` 照常生效：高度不够一屏时容器按内容定高，
/// 超过 `max_h` 后滚动。
pub fn v_virtual_list(
  container : @ui.Div,
  handle : VirtualListHandle,
  sizes : Array[Float],
  render : (Int32, Int32) -> Array[@ui.AnyElement],
  on_measure~ : (Int32, Array[Float]) -> Bool = (_, _) => false,
) -> @ui.AnyElement {
  @ui.AnyElement::new(VirtualList::{
    container: container.flex().flex_col().overflow_y_scroll(handle.scroll),
    handle,
    sizes,
    render,
    on_measure,
    start: 0,
    wrappers: [],
  })
}
