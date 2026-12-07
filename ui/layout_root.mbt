// 单独布局的子树（与 GPUI 的 `AnyElement::layout_as_root` 相同）。
//
// 元素可以不进父元素的布局，在预绘制（或布局）阶段单独布局成一棵树，再用
// `AnyElement::prepaint_at` 放到任意位置：虚拟列表的行、缓存视图的内容、量
// 内容高度的元素都这样做。滚动这类只改位置的变化因此不碰任何布局样式，外层
// 的布局树保持不变。
//
// 布局树跨帧保留（见 `layout_nodes.mbt`），所以单独布局的每棵树要有跨帧稳定的
// 身份：`LayoutRoot`。它由元素的持久状态持有（列表状态、滚动句柄、缓存视图的
// 录制），每帧交给同一个元素；元素树没变、可用空间也没变时，下一帧不做任何
// 布局计算。按键区分的一组根（列表的各项）用 `LayoutRoots`。

///|
/// 单独布局的一棵树，跨帧保留，见 `AnyElement::layout_as_root`。
struct LayoutRoot {
  state : LayoutState
  /// 最近一次布局得到的根的尺寸：`prepaint_at` 时作为元素的父元素范围
  mut width : Float
  mut height : Float
}

///|
pub fn LayoutRoot::new() -> LayoutRoot {
  { state: LayoutState::new(), width: 0.0, height: 0.0, }
}

///|
/// 单独布局时包着元素的根：块级容器，确定的方向取给定的尺寸，其余按内容。
let root_style : Style = Style::new()

///|
fn root_length(space : AvailableSpace) -> Length {
  match space {
    Definite(v) => Px(v)
    MinContent | MaxContent => Auto
  }
}

///|
/// 把元素当作一棵单独的布局树，在 `width` x `height` 的可用空间里布局（与 GPUI
/// 的 `AnyElement::layout_as_root` 相同），之后用 `prepaint_at` 放到任意位置。
/// 预绘制阶段和布局阶段都可以调用，单独布局的元素里面还可以再单独布局。
///
/// 元素放在一个块级的根容器里布局，效果和放在这样的父元素里一样：`Definite`
/// 的方向尺寸就是给定值（`w_full`、`h_full` 按它算，块级元素撑满宽度），
/// `MinContent` / `MaxContent` 的方向按内容。返回根容器的尺寸：确定的方向是
/// 给定值，按内容的方向是元素连同外边距占的尺寸。继承的文字样式和元素编号
/// 路径取调用时的（预绘制阶段与在原位置布局时相同）。
///
/// 布局树保留在 `root` 里，每帧把同一个元素交给同一个 `root`（由列表状态等
/// 持有）：元素树和可用空间都没变时不做任何布局计算，只有变了的部分重新计算。
/// 一个 `root` 每帧只给一个元素用。
pub fn AnyElement::layout_as_root(
  self : AnyElement,
  root : LayoutRoot,
  width : AvailableSpace,
  height : AvailableSpace,
  window : Window,
) -> (Float, Float) {
  let outer = window.layout_state
  window.layout_state = root.state
  window.begin_layout_frame()
  // 元素的父元素是根容器，没有边框，见 `Window::parent_borders`
  window.parent_borders.push(@scene.Edges::all(0.0))
  let id = self.request_layout(window)
  window.parent_borders.pop() |> ignore
  let wrapper = window.request_layout(
    { ..root_style, width: root_length(width), height: root_length(height), },
    [id],
  )
  window.commit_layout()
  window.compute_layout(wrapper, width, height)
  let size = window.layout(wrapper)
  window.layout_state = outer
  root.width = size.width
  root.height = size.height
  self.root = Some(root)
  (size.width, size.height)
}

///|
/// 按键区分的一组 `LayoutRoot`（列表的各项、表格的各行），由列表等元素的持久
/// 状态持有，在预绘制时用 `root` 取出各项的根。
///
/// 某一帧取用时，上一次取用的那一帧之后没再用到的根被丢弃：滚出可视范围的
/// 项不会一直占着布局树。没有取用的帧（元素不在树里，或者在沿用录制的缓存
/// 视图里）不算，根照样保留，下次取用时直接沿用。
struct LayoutRoots[K] {
  /// 最近一次取用的那一帧用到的根
  mut used : @hashmap.HashMap[K, LayoutRoot]
  /// 再前一次取用的那一帧用到、最近这一帧还没用到的根
  mut previous : @hashmap.HashMap[K, LayoutRoot]
  /// 最近一次取用时的（窗口编号，帧数）
  mut frame : (Int32, Int32)
}

///|
pub fn[K : Hash + Eq] LayoutRoots::new() -> LayoutRoots[K] {
  {
    used: @hashmap.HashMap([]),
    previous: @hashmap.HashMap([]),
    frame: (-1, -1),
  }
}

///|
/// 键 `key` 的根，没有时新建。每帧第一次取用时丢掉上一次取用的那一帧之后
/// 没再用到的根。
pub fn[K : Hash + Eq] LayoutRoots::root(
  self : LayoutRoots[K],
  key : K,
  window : Window,
) -> LayoutRoot {
  let frame = (window.id, window.frame_count)
  if frame != self.frame {
    self.frame = frame
    let stale = self.previous
    stale.clear()
    self.previous = self.used
    self.used = stale
  }
  match self.used.get(key) {
    Some(root) => root
    None => {
      let root = match self.previous.get(key) {
        Some(root) => {
          self.previous.remove(key)
          root
        }
        None => LayoutRoot::new()
      }
      self.used.set(key, root)
      root
    }
  }
}

///|
/// 丢掉键 `key` 的根（这一项不存在了）。
pub fn[K : Hash + Eq] LayoutRoots::remove(
  self : LayoutRoots[K],
  key : K,
) -> Unit {
  self.used.remove(key)
  self.previous.remove(key)
}

///|
/// 丢掉全部的根（内容整个换了）。
pub fn[K] LayoutRoots::clear(self : LayoutRoots[K]) -> Unit {
  self.used.clear()
  self.previous.clear()
}
