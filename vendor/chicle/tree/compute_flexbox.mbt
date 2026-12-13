// Copyright 2025 International Digital Economy Academy
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

///|
/// flex 容器在算法里反复用到的量（Taffy 0.15.0 `compute/flexbox.rs` 的 `AlgoConstants`）。
priv struct FlexConstants {
  dir : FlexDir
  /// 折行（`flex-wrap` 不是 `nowrap`）
  is_wrap : Bool
  is_wrap_reverse : Bool
  min_size : Size[Double?]
  max_size : Size[Double?]
  border : Rect[Double]
  padding : Rect[Double]
  /// 内容盒到边框盒之间的部分：内边距、边框、滚动条槽
  content_box_inset : Rect[Double]
  scrollbar_gutter : Point[Double]
  mut gap : Size[Double]
  /// `align_items`，`normal` 已经当成 `stretch`
  align_items : AlignItems
  /// `align_content`，`normal` 已经当成 `stretch`
  align_content : AlignContent
  /// `justify_content`，`normal` 已经当成 `flex-start`
  justify_content : AlignContent
  /// 容器的边框盒尺寸和内容盒尺寸，还没定的方向是 `None`
  mut node_outer_size : Size[Double?]
  mut node_inner_size : Size[Double?]
  /// 容器已知的主轴尺寸算不算确定的尺寸。父节点按内容分下来的尺寸不算确定：子项的
  /// 百分比不按它算，也不按它折行
  known_main_size_is_definite : Bool
  has_definite_main_size : Bool
  has_definite_cross_size : Bool
  cross_axis_available_space_is_definite : Bool
  /// 虚拟的装子项的容器的尺寸（边框盒、内容盒）
  mut container_w : Double
  mut container_h : Double
  mut inner_container_w : Double
  mut inner_container_h : Double
}

///|
/// 一个子项在算法中间的结果（Taffy 的 `FlexItem`）。`size`、`min_size`、`max_size` 是
/// 按样式解析以后的值，`*_target_size` 是算出来的目标尺寸（内容盒、边框盒）。
priv struct FlexItem {
  node : NodeId
  order : Int32
  /// 尺寸样式解析以后的值
  size : Size[Double?]
  /// 原样的尺寸样式（看交叉轴上的尺寸是不是 auto）
  size_style : Size[Dimension]
  min_size : Size[Double?]
  max_size : Size[Double?]
  aspect_ratio : Double?
  /// 已经解析好的 `align_self`（`normal` 当成 `stretch`）
  align_self : AlignItems
  overflow : Point[Overflow]
  scrollbar_width : Double
  flex_shrink : Double
  flex_grow : Double
  /// 用的 flex-basis 是不是一个确定的值
  mut flex_basis_is_definite : Bool
  /// 子项的主轴下限：样式给了就是它，没给就是内容定的自动下限
  mut resolved_minimum_main_size : Double
  /// 确定自动最小宽度时已取得的固有尺寸。仅在这次布局内交给最终定位。
  mut intrinsic : Size[Double]?
  /// `position: relative` 的偏移（容器坐标里的宽、高）
  relative_inset : Size[Double]
  mut margin : Rect[Double]
  margin_is_auto : Rect[Bool]
  padding : Rect[Double]
  border : Rect[Double]
  /// 基准尺寸（边框盒）
  mut flex_basis : Double
  /// 基准尺寸减去主轴上的内边距和边框
  mut inner_flex_basis : Double
  mut violation : Double
  mut frozen : Bool
  mut content_flex_fraction : Double
  /// 假定的尺寸：不伸缩时子项的内容盒、边框盒
  mut hyp_inner_w : Double
  mut hyp_inner_h : Double
  mut hyp_outer_w : Double
  mut hyp_outer_h : Double
  /// 目标尺寸：伸缩以后子项的内容盒、边框盒
  mut target_w : Double
  mut target_h : Double
  mut outer_target_w : Double
  mut outer_target_h : Double
  /// 子项底边到基线的距离，相对容器的内容盒
  mut baseline : Double
  mut offset_main : Double
  mut offset_cross : Double
}

///|
/// 一行子项，以及这一行在交叉轴上的尺寸和偏移
priv struct FlexLine {
  items : Array[FlexItem]
  mut cross_size : Double
  mut offset_cross : Double
}

///|
/// 子项是不是滚动容器
fn fx_item_is_scroll_container(item : FlexItem) -> Bool {
  fx_point_is_scroll_container(item.overflow)
}

///|
/// 子项参不参加基线对齐：`align-self: baseline`，而且交叉轴两边的具体外边距都不是 auto
fn fx_item_participates_in_baseline(item : FlexItem, dir : FlexDir) -> Bool {
  item.align_self is ItemsBaseline &&
  !fx_rect_cross_start(item.margin_is_auto, dir) &&
  !fx_rect_cross_end(item.margin_is_auto, dir)
}

///|
/// flex 容器的布局：Taffy 0.15.0 `compute/flexbox.rs` 的 `compute_flexbox_layout`。
///
/// 只求尺寸（`RunMode::ComputeSize`）、而容器的两个方向都由样式定下来时直接返回；
/// 只求了主轴的尺寸、主轴又已经定下来时也直接返回。求内容尺寸
/// （`SizingMode::ContentSize`）时不看容器自己的尺寸样式，只有已知尺寸算数。
fn[C] compute_flexbox_layout(
  view : ChicleView[C],
  node_id : NodeId,
  inputs : LayoutInput,
) -> Unit raise ChicleError {
  let tree = view.tree
  let node = match tree.nodes.get(node_id) {
    Some(n) => n
    None => raise InvalidNodeId(node_id)
  }
  let style = node.style
  let aspect_ratio = style.aspect_ratio
  let parent_size = inputs.parent_size
  let basis_width = parent_width_basis(parent_size)
  let padding = node.padding_memo.resolve(style.padding, basis_width)
  let border = node.border_memo.resolve(style.border, basis_width)
  // 报给块级父节点的外边距：flex 容器自己的上下外边距不折叠，照样式解析
  let margin = node.margin_memo.resolve(style.margin, basis_width)
  node.set_own_margin_states(margin.top, margin.bottom)
  // `fx_rect_sum_axes(fx_rect_add(padding, border))`
  let padding_border_width = padding.left +
    border.left +
    (padding.right + border.right)
  let padding_border_height = padding.top +
    border.top +
    (padding.bottom + border.bottom)
  let content_box = style.box_sizing is ContentBox
  let box_sizing_width = if content_box { padding_border_width } else { 0.0 }
  let box_sizing_height = if content_box { padding_border_height } else { 0.0 }
  let min_size = resolve_size_style(
    style.min_size,
    parent_size,
    aspect_ratio,
    box_sizing_width,
    box_sizing_height,
  )
  let max_size = resolve_size_style(
    style.max_size,
    parent_size,
    aspect_ratio,
    box_sizing_width,
    box_sizing_height,
  )
  // 求内容尺寸时不看自己的尺寸样式
  let style_size = if inputs.sizing_mode is InherentSize {
    resolve_size_style(
      style.size,
      parent_size,
      aspect_ratio,
      box_sizing_width,
      box_sizing_height,
    )
  } else {
    no_known_dimensions
  }
  // 按样式定出的尺寸至少是内边距加边框；父节点给的已知尺寸照用，不再托底（Taffy
  // `known_dimensions.or(min_max_definite_size.or(clamped_style_size).maybe_max(padding_border_sum))`）
  let known = inputs.known_dimensions
  let styled_width = styled_known_dimension(
    known.width,
    style_size.width,
    min_size.width,
    max_size.width,
    padding_border_width,
  )
  let styled_height = styled_known_dimension(
    known.height,
    style_size.height,
    min_size.height,
    max_size.height,
    padding_border_height,
  )
  let styled_based_known_dimensions = if physical_equal(
      styled_width,
      known.width,
    ) &&
    physical_equal(styled_height, known.height) {
    known
  } else {
    Size(width=styled_width, height=styled_height)
  }
  let scrollbar_gutter_x = if style.overflow.y is OverflowScroll {
    style.scrollbar_width
  } else {
    0.0
  }
  let scrollbar_gutter_y = if style.overflow.x is OverflowScroll {
    style.scrollbar_width
  } else {
    0.0
  }
  if inputs.run_mode is ComputeSize {
    match (styled_width, styled_height) {
      (Some(w), Some(h)) => {
        node.store_own_layout(
          w, h, 0.0, 0.0, scrollbar_gutter_x, scrollbar_gutter_y, border, padding,
        )
        return
      }
      _ =>
        if inputs.axis is RequestedHorizontal {
          match styled_width {
            Some(w) => {
              node.store_own_layout(
                w, 0.0, 0.0, 0.0, scrollbar_gutter_x, scrollbar_gutter_y, border,
                padding,
              )
              return
            }
            None => ()
          }
        }
    }
  }

  // 已知尺寸里，调用方给的那些才算得上“不确定”；样式解析出来的总是确定的
  let known_dimensions_are_definite = bool_size(
    inputs.known_dimensions_are_definite.width || known.width is None,
    inputs.known_dimensions_are_definite.height || known.height is None,
  )
  let constants = fx_compute_constants(
    tree,
    node_id,
    styled_based_known_dimensions,
    known_dimensions_are_definite,
    inputs.available_space,
    min_size,
    max_size,
    padding,
    border,
  )
  fx_compute_preliminary(
    view, node_id, inputs, styled_based_known_dimensions, constants,
  )
}

///|
/// 尺寸样式按父节点的尺寸解析，按宽高比补另一维，再加上 `content-box` 的内边距和
/// 边框：同 `fx_opt_size_add(fx_opt_size_apply_aspect(fx_resolve_size(size, parent), ratio), fx_size_opts(adjust))`，
/// 只建一个 `Size`
fn resolve_size_style(
  size : Size[Dimension],
  parent : Size[Double?],
  ratio : Double?,
  adjust_width : Double,
  adjust_height : Double,
) -> Size[Double?] {
  if size.width is DimAuto && size.height is DimAuto {
    return no_known_dimensions
  }
  let mut width = resolve_dimension_opt(size.width, parent.width)
  let mut height = resolve_dimension_opt(size.height, parent.height)
  match ratio {
    Some(r) =>
      match (width, height) {
        (Some(w), None) => height = Some(w / r)
        (None, Some(h)) => width = Some(h * r)
        _ => ()
      }
    None => ()
  }
  let width = opt_add_f(width, adjust_width)
  let height = opt_add_f(height, adjust_height)
  // 两个方向都没定（尺寸样式是 auto、百分比又解析不了）的占多数，共用同一个
  if width is None && height is None {
    no_known_dimensions
  } else {
    Size(width~, height~)
  }
}

///|
/// 一个方向上容器按样式定出的尺寸：父节点给的已知尺寸优先；其次是上下限把它定死的
/// 下限（`fx_min_max_definite`），再其次是按上下限夹过的尺寸样式，都至少是内边距加
/// 边框（Taffy `compute_flexbox_layout` 的 `styled_based_known_dimensions`）
fn styled_known_dimension(
  known : Double?,
  style_size : Double?,
  min : Double?,
  max : Double?,
  padding_border : Double,
) -> Double? {
  match known {
    Some(_) => known
    None => {
      let min_max_definite = match (min, max) {
        (Some(lo), Some(hi)) => if hi <= lo { min } else { None }
        _ => None
      }
      let base = match min_max_definite {
        Some(_) => min_max_definite
        None => fx_opt_clamp(style_size, min, max)
      }
      match base {
        Some(v) => Some(if v > padding_border { v } else { padding_border })
        None => None
      }
    }
  }
}

///|
/// 把容器自己的布局记下来：尺寸，加上内边距、边框和滚动条槽。位置由父节点给
/// （根由 `compute_in_flow_root_layout` 给）。
fn[C] fx_set_container_layout(
  tree : ChicleTree[C],
  node_id : NodeId,
  width : Double,
  height : Double,
  constants : FlexConstants,
) -> Unit {
  tree.nodes[node_id].store_own_layout(
    width,
    height,
    0.0,
    0.0,
    constants.scrollbar_gutter.x,
    constants.scrollbar_gutter.y,
    constants.border,
    constants.padding,
  )
}

///|
/// 算出算法里反复用到的量（Taffy 的 `compute_constants`）。`min_size`、`max_size`、
/// `padding`、`border` 是调用方按父节点的尺寸解析好的。
fn[C] fx_compute_constants(
  tree : ChicleTree[C],
  node_id : NodeId,
  known_dimensions : Size[Double?],
  known_dimensions_are_definite : Size[Bool],
  available_space : Size[AvailableSpace],
  min_size : Size[Double?],
  max_size : Size[Double?],
  padding : Rect[Double],
  border : Rect[Double],
) -> FlexConstants {
  let style = tree.nodes[node_id].style
  let dir = fx_dir(style.flex_direction)
  let is_wrap = !(style.flex_wrap is FlexNoWrap)
  let is_wrap_reverse = style.flex_wrap is FlexWrapReverse
  // `normal` 对子项是 `stretch`；对容器的 `align-content` 是 `stretch`，
  // `justify-content` 是 `flex-start`
  let align_items = match style.align_items {
    Some(v) => v
    None => ItemsStretch
  }
  let align_content = match style.align_content {
    Some(v) => v
    None => AlignStretch
  }
  let justify_content = match style.justify_content {
    Some(v) => v
    None => AlignFlexStart
  }

  // 滚动条槽：纵向滚动占横向的空间（右边），横向滚动占纵向的空间（下边）
  let scrollbar_gutter_x = if style.overflow.y is OverflowScroll {
    style.scrollbar_width
  } else {
    0.0
  }
  let scrollbar_gutter_y = if style.overflow.x is OverflowScroll {
    style.scrollbar_width
  } else {
    0.0
  }
  let scrollbar_gutter = if same_bits(scrollbar_gutter_x, 0.0) &&
    same_bits(scrollbar_gutter_y, 0.0) {
    zero_point
  } else {
    Point(x=scrollbar_gutter_x, y=scrollbar_gutter_y)
  }
  let inset_left = padding.left + border.left
  let inset_right = padding.right + border.right + scrollbar_gutter_x
  let inset_top = padding.top + border.top
  let inset_bottom = padding.bottom + border.bottom + scrollbar_gutter_y
  // 没有内边距、边框和滚动条槽（多数容器）时共用同一个全零的 `Rect`
  let content_box_inset = if same_bits(inset_left, 0.0) &&
    same_bits(inset_right, 0.0) &&
    same_bits(inset_top, 0.0) &&
    same_bits(inset_bottom, 0.0) {
    zero_rect
  } else {
    Rect(left=inset_left, right=inset_right, top=inset_top, bottom=inset_bottom)
  }
  let node_outer_size = known_dimensions
  // `fx_opt_size_sub(node_outer_size, fx_size_opts(fx_rect_sum_axes(content_box_inset)))`；
  // 减去的是 `+0.0` 时数值一位不差，沿用原来的对象
  let inset_width = content_box_inset.left + content_box_inset.right
  let inset_height = content_box_inset.top + content_box_inset.bottom
  let inner_width = match node_outer_size.width {
    Some(w) =>
      if same_bits(inset_width, 0.0) {
        node_outer_size.width
      } else {
        Some(w - inset_width)
      }
    None => None
  }
  let inner_height = match node_outer_size.height {
    Some(h) =>
      if same_bits(inset_height, 0.0) {
        node_outer_size.height
      } else {
        Some(h - inset_height)
      }
    None => None
  }
  let node_inner_size = if physical_equal(inner_width, node_outer_size.width) &&
    physical_equal(inner_height, node_outer_size.height) {
    node_outer_size
  } else {
    Size(width=inner_width, height=inner_height)
  }
  let known_main_size_is_definite = fx_size_main(
    known_dimensions_are_definite, dir,
  )
  let has_definite_main_size = known_main_size_is_definite &&
    fx_size_main(known_dimensions, dir) is Some(_)
  let has_definite_cross_size = fx_size_cross(
      known_dimensions_are_definite, dir,
    ) &&
    fx_size_cross(known_dimensions, dir) is Some(_)
  let cross_axis_available_space_is_definite = has_definite_cross_size ||
    fx_size_cross(available_space, dir) is @geometry.AvailDefinite(_)
  // 百分比的间距按容器自己的内容盒尺寸算，没定时当作 0
  let gap_width = @util.resolve_dimension_width_basis(
    style.gap.width,
    inner_width.unwrap_or(0.0),
  )
  let gap_height = @util.resolve_dimension_width_basis(
    style.gap.height,
    inner_height.unwrap_or(0.0),
  )
  {
    dir,
    is_wrap,
    is_wrap_reverse,
    min_size,
    max_size,
    border,
    padding,
    content_box_inset,
    scrollbar_gutter,
    gap: size_reusing(gap_width, gap_height, zero_size),
    align_items,
    align_content,
    justify_content,
    node_outer_size,
    node_inner_size,
    known_main_size_is_definite,
    has_definite_main_size,
    has_definite_cross_size,
    cross_axis_available_space_is_definite,
    container_w: 0.0,
    container_h: 0.0,
    inner_container_w: 0.0,
    inner_container_h: 0.0,
  }
}

///|
/// 只接受无额外样式约束、最小和最大内容宽度相同的测量叶子。
fn[C] fx_intrinsic_leaf(
  view : ChicleView[C],
  node_id : NodeId,
) -> Size[Double]? {
  let tree = view.tree
  let children = tree.children[node_id]
  guard children.length() == 1 && view.intrinsic is Some(intrinsic) else {
    return None
  }
  let id = children[0]
  let style = tree.nodes[id].style
  guard tree.node_context_data[id] is Some(context) &&
    tree.children[id].is_empty() &&
    !(style.display is DisplayNone) &&
    has_default_flex_item_style(style) else {
    return None
  }
  intrinsic(context)
}

///|
/// 横向 flex 子项只有一个固有尺寸的叶子时，若盒子本身不增加或限制宽度，
/// 最小内容宽度就是叶子的宽度。保留完整尺寸，最终定位时不必再次测量。
fn[C] fx_intrinsic_content_size(
  view : ChicleView[C],
  id : NodeId,
  style : Style,
) -> Size[Double]? {
  guard view.intrinsic is Some(_) &&
    style.display is DisplayFlex &&
    style.flex_direction is FlexRow &&
    style.flex_wrap is FlexNoWrap &&
    style.align_items is Some(align) &&
    !(align is ItemsStretch || align is ItemsBaseline) &&
    style.aspect_ratio is None &&
    style.min_size.width is DimAuto &&
    style.max_size.width is DimAuto &&
    !(style.overflow.y is OverflowScroll) &&
    rect_is_zero(style.padding) &&
    rect_is_zero(style.border) else {
    return None
  }
  fx_intrinsic_leaf(view, id)
}

///|
/// 纵向 flex 求子项的最小内容高度。单行的交叉尺寸由最高的子项决定，
/// 高度都确定且不参加基线对齐时，与横向伸缩和文字测量无关。
fn[C] fx_fixed_content_height(
  tree : ChicleTree[C],
  id : NodeId,
  style : Style,
) -> Double? {
  let children = tree.children[id]
  guard !children.is_empty() &&
    style.display is DisplayFlex &&
    (style.flex_direction is FlexRow || style.flex_direction is FlexRowReverse) &&
    style.flex_wrap is FlexNoWrap &&
    style.aspect_ratio is None &&
    style.max_size.height is DimAuto &&
    style.min_size.height is DimAuto &&
    !(style.overflow.x is OverflowScroll) &&
    dimension_is_length_zero(style.padding.top) &&
    dimension_is_length_zero(style.padding.bottom) &&
    dimension_is_length_zero(style.border.top) &&
    dimension_is_length_zero(style.border.bottom) else {
    return None
  }
  let mut height = 0.0
  for child in children {
    let s = tree.nodes[child].style
    if s.position is PosAbsolute || s.display is DisplayNone {
      continue
    }
    guard s.size.height is DimLength(h) &&
      s.aspect_ratio is None &&
      s.min_size.height is DimAuto &&
      s.max_size.height is DimAuto &&
      !(s.align_self.unwrap_or(style.align_items.unwrap_or(ItemsStretch))
      is ItemsBaseline) &&
      dimension_is_length_zero(s.padding.top) &&
      dimension_is_length_zero(s.padding.bottom) &&
      dimension_is_length_zero(s.border.top) &&
      dimension_is_length_zero(s.border.bottom) &&
      s.margin.top is DimLength(top) &&
      s.margin.bottom is DimLength(bottom) else {
      return None
    }
    height = fx_maxf(height, fx_maxf(h, 0.0) + (top + bottom))
  }
  Some(height)
}

///|
/// 单个不伸缩的叶子在横向 flex 内容盒里的位置。负的剩余空间也要参与对齐。
fn fx_intrinsic_position(
  child : NodeData,
  size : Size[Double],
  left : Double,
  top : Double,
  inner_width : Double,
  inner_height : Double,
  align : AlignItems,
  justify : AlignContent,
  reverse : Bool,
) -> Point[Double] {
  let remaining = inner_width - size.width
  let mode = fx_apply_alignment_fallback(remaining, 1, justify)
  let x = left +
    fx_compute_alignment_offset(remaining, 1, 0.0, mode, reverse, true)
  let free = inner_height - size.height
  let offset = match align {
    ItemsEnd | ItemsFlexEnd => free
    ItemsCenter => free / 2.0
    _ => 0.0
  }
  point_reusing(x, top + offset, child.unrounded_layout.location)
}

///|
fn fx_store_intrinsic_leaf(
  child : NodeData,
  size : Size[Double],
  location : Point[Double],
) -> Unit {
  child.first_baselines = no_first_baselines
  child.cached_baseline = None
  child.set_own_margin_states(0.0, 0.0)
  child.margins_can_collapse_through = size.height == 0.0 &&
    child.style.display is DisplayBlock
  child.unrounded_layout = {
    order: 0,
    location,
    size,
    content_size: size,
    scrollbar_size: zero_size,
    border: zero_rect,
    padding: zero_rect,
  }
}

///|
/// 单个固有尺寸的叶子（例如标签）在横向 flex 中的基准宽度和自动最小宽度
/// 相同，又不能伸长，因此分配后宽度一定不变。不拉伸时高度也已知，可以省去
/// 构造弹性项、分行、重复测量和解伸缩。位置仍由通用对齐规则和最终取整决定。
fn[C] fx_intrinsic_child(
  view : ChicleView[C],
  node_id : NodeId,
  inputs : LayoutInput,
  c : FlexConstants,
) -> Bool {
  let tree = view.tree
  let children = tree.children[node_id]
  guard c.dir.is_row &&
    !c.is_wrap &&
    !(c.align_items is ItemsStretch || c.align_items is ItemsBaseline) &&
    c.min_size.height is None &&
    c.max_size.height is None &&
    c.scrollbar_gutter.y == 0.0 &&
    fx_intrinsic_leaf(view, node_id) is Some(size) else {
    return false
  }
  let id = children[0]
  let child = tree.nodes[id]
  let inset = c.content_box_inset
  let px = inset.left + inset.right
  let py = inset.top + inset.bottom
  let width = match c.node_inner_size.width {
    Some(inner) => inner + px
    None =>
      fx_maxf(
        fx_clamp(size.width + px, c.min_size.width, c.max_size.width),
        px - c.scrollbar_gutter.x,
      )
  }
  let height = match c.node_outer_size.height {
    Some(h) => fx_maxf(h, py)
    None => size.height + py
  }
  // 尺寸请求也留下子项的测量结果，父节点还要从它读基线和内容范围。
  let mut location = zero_point
  if inputs.run_mode is PerformLayout {
    location = fx_intrinsic_position(
      child,
      size,
      inset.left,
      inset.top,
      c.node_inner_size.width.unwrap_or(fx_maxf(width - px, 0.0)),
      match c.node_outer_size.height {
        Some(h) => fx_maxf(h - py, 0.0)
        None => size.height
      },
      c.align_items,
      c.justify_content,
      c.dir.is_reverse,
    )
    tree.set_first_baselines(
      node_id,
      Point(x=None, y=Some(location.y + size.height)),
    )
  }
  fx_store_intrinsic_leaf(child, size, location)
  let only_width = inputs.run_mode is ComputeSize &&
    inputs.axis is RequestedHorizontal
  fx_set_container_layout(
    tree,
    node_id,
    width,
    if only_width {
      0.0
    } else {
      height
    },
    c,
  )
  true
}

///|
/// flex 布局的主体（Taffy 的 `compute_preliminary`）：定基准尺寸、分行、解伸缩、定
/// 交叉轴尺寸、对齐，最后把每个子项排一遍，再排绝对定位的子项。只求尺寸时排到
/// 知道容器尺寸为止。
fn[C] fx_compute_preliminary(
  view : ChicleView[C],
  node_id : NodeId,
  inputs : LayoutInput,
  known_dimensions : Size[Double?],
  constants : FlexConstants,
) -> Unit raise ChicleError {
  let tree = view.tree
  let dir = constants.dir
  let run_mode = inputs.run_mode
  if fx_intrinsic_child(view, node_id, inputs, constants) {
    return
  }

  // 9.1 Initial Setup
  let flex_items = fx_generate_items(tree, node_id, constants)

  // 9.2 Line Length Determination
  let available_space = fx_determine_available_space(
    known_dimensions,
    inputs.available_space,
    constants,
  )
  fx_determine_flex_base_size(view, constants, available_space, flex_items)

  // 9.3 Main Size Determination：分行
  let flex_lines = fx_collect_flex_lines(constants, available_space, flex_items)

  // 容器的主轴尺寸没定，就从子项定，然后按定下来的尺寸重新解析百分比的间距
  match fx_size_main(constants.node_inner_size, dir) {
    Some(inner_main_size) => {
      let outer_main_size = inner_main_size +
        fx_rect_main_sum(constants.content_box_inset, dir)
      constants.set_inner_container_main(dir, inner_main_size)
      constants.set_container_main(dir, outer_main_size)
    }
    None => {
      fx_determine_container_main_size(
        view, available_space, flex_lines, constants,
      )
      constants.node_inner_size = fx_size_with_main(
        constants.node_inner_size,
        dir,
        Some(constants.inner_container_main(dir)),
      )
      constants.node_outer_size = fx_size_with_main(
        constants.node_outer_size,
        dir,
        Some(constants.container_main(dir)),
      )
      let gap_dimension = if dir.is_row {
        tree.nodes[node_id].style.gap.width
      } else {
        tree.nodes[node_id].style.gap.height
      }
      let new_gap = @util.resolve_dimension_width_basis(
        gap_dimension,
        constants.inner_container_main(dir),
      )
      constants.gap = fx_size_with_main(constants.gap, dir, new_gap)
    }
  }

  // 只求了主轴的尺寸就够了：后面的步骤不改主轴尺寸
  if run_mode is ComputeSize {
    let main_axis_is_requested_axis = match inputs.axis {
      RequestedHorizontal => dir.is_row
      RequestedVertical => !dir.is_row
      RequestedBoth => false
    }
    if main_axis_is_requested_axis {
      let main_size = constants.container_main(dir)
      fx_set_container_layout(
        tree,
        node_id,
        if dir.is_row {
          main_size
        } else {
          0.0
        },
        if dir.is_row {
          0.0
        } else {
          main_size
        },
        constants,
      )
      return
    }
  }

  // 9.3 6. 解伸缩，定每个子项的主轴尺寸
  for line in flex_lines {
    fx_resolve_flexible_lengths(line, constants)
  }

  // 9.4 Cross Size Determination
  for line in flex_lines {
    fx_determine_hypothetical_cross_size(view, line, constants, available_space)
  }
  fx_calculate_children_base_lines(
    view, known_dimensions, available_space, flex_lines, constants,
  )
  fx_calculate_cross_size(flex_lines, known_dimensions, constants)
  fx_handle_align_content_stretch(flex_lines, known_dimensions, constants)
  fx_determine_used_cross_size(view.tree, flex_lines, constants)

  // 9.5 Main-Axis Alignment
  fx_distribute_remaining_free_space(flex_lines, constants)

  // 9.6 Cross-Axis Alignment
  fx_resolve_cross_axis_auto_margins(flex_lines, constants)
  let total_line_cross_size = fx_determine_container_cross_size(
    flex_lines, known_dimensions, constants,
  )
  // 容器的尺寸知道了；只求尺寸的话到这里为止
  if run_mode is ComputeSize {
    fx_set_container_layout(
      tree,
      node_id,
      constants.container_w,
      constants.container_h,
      constants,
    )
    return
  }

  // 16. 按-align-content 摆各行
  fx_align_flex_lines_per_align_content(
    flex_lines, constants, total_line_cross_size,
  )
  fx_final_layout_pass(view, flex_lines, constants)
  fx_layout_absolute_and_hidden_children(view, node_id, constants)

  // 8.5. Flex Container Baselines：从容器的第一行算基线。`wrap-reverse` 时交叉轴是
  // 反的，第一行是最后排的那一行。横向容器取这一行里第一个参加基线对齐的子项，没有
  // 就是第一个子项；纵向容器取最靠主轴起点的那个子项。
  let line_count = flex_lines.length()
  let first_line : FlexLine? = if line_count == 0 {
    None
  } else if constants.is_wrap_reverse {
    Some(flex_lines[line_count - 1])
  } else {
    Some(flex_lines[0])
  }
  let first_vertical_baseline : Double? = match first_line {
    None => None
    Some(line) =>
      if line.items.length() == 0 {
        None
      } else if !dir.is_row {
        Some(
          (if dir.is_reverse {
            line.items[line.items.length() - 1]
          } else {
            line.items[0]
          }).baseline,
        )
      } else {
        let mut chosen : FlexItem? = None
        for item in line.items {
          if chosen is None &&
            fx_item_participates_in_baseline(item, constants.dir) {
            chosen = Some(item)
          }
        }
        Some(
          (match chosen {
            Some(item) => item
            None => line.items[0]
          }).baseline,
        )
      }
  }
  tree.set_first_baselines(
    node_id,
    if first_vertical_baseline is None {
      no_first_baselines
    } else {
      Point(x=None, y=first_vertical_baseline)
    },
  )
  fx_set_container_layout(
    tree,
    node_id,
    constants.container_w,
    constants.container_h,
    constants,
  )
}

///|
/// 生成子项（Taffy 的 `generate_anonymous_flex_items`）：在文档流里、没有隐藏的子节点，
/// 各自把样式按容器的尺寸解析好。
///
/// 子项的百分比尺寸按容器的内容盒尺寸解析，但主轴那一维只有在容器的主轴尺寸确定时
/// 才算：父节点按内容分下来的尺寸不算确定。
fn[C] fx_generate_items(
  tree : ChicleTree[C],
  node_id : NodeId,
  constants : FlexConstants,
) -> Array[FlexItem] {
  let dir = constants.dir
  let percent_resolution_size = if constants.known_main_size_is_definite {
    constants.node_inner_size
  } else {
    fx_size_with_main(constants.node_inner_size, dir, None)
  }
  // 内边距、边框、外边距的百分比都按容器的宽度算
  let basis_width = parent_width_basis(constants.node_inner_size)
  let children = tree.children[node_id]
  let items : Array[FlexItem] = Array(capacity=children.length())
  for index in 0..<children.length() {
    let child = children[index]
    let child_node = tree.nodes[child]
    let child_style = child_node.style
    if child_style.position is PosAbsolute || child_style.display is DisplayNone {
      continue
    }
    let aspect_ratio = child_style.aspect_ratio
    let padding = child_node.padding_memo.resolve(
      child_style.padding,
      basis_width,
    )
    let border = child_node.border_memo.resolve(child_style.border, basis_width)
    // `content-box` 时加上 `fx_rect_sum_axes(fx_rect_add(padding, border))`
    let content_box = child_style.box_sizing is ContentBox
    let box_sizing_width = if content_box {
      padding.left + border.left + (padding.right + border.right)
    } else {
      0.0
    }
    let box_sizing_height = if content_box {
      padding.top + border.top + (padding.bottom + border.bottom)
    } else {
      0.0
    }
    let relative_inset = if child_style.position is PosRelative {
      fx_resolve_relative_inset(child_style.inset, constants.node_inner_size)
    } else {
      zero_size
    }
    let margin_style = child_style.margin
    let margin = child_node.margin_memo.resolve(margin_style, basis_width)
    let align_self = match child_style.align_self {
      Some(v) => v
      None => constants.align_items
    }
    let margin_is_auto = if margin_style.left is DimAuto ||
      margin_style.right is DimAuto ||
      margin_style.top is DimAuto ||
      margin_style.bottom is DimAuto {
      Rect(
        left=margin_style.left is DimAuto,
        right=margin_style.right is DimAuto,
        top=margin_style.top is DimAuto,
        bottom=margin_style.bottom is DimAuto,
      )
    } else {
      no_auto_margins
    }
    items.push({
      node: child,
      order: index,
      size: resolve_size_style(
        child_style.size,
        percent_resolution_size,
        aspect_ratio,
        box_sizing_width,
        box_sizing_height,
      ),
      size_style: child_style.size,
      // 上下限不按宽高比补另一维
      min_size: resolve_size_style(
        child_style.min_size,
        percent_resolution_size,
        None,
        box_sizing_width,
        box_sizing_height,
      ),
      max_size: resolve_size_style(
        child_style.max_size,
        percent_resolution_size,
        None,
        box_sizing_width,
        box_sizing_height,
      ),
      aspect_ratio,
      align_self,
      overflow: child_style.overflow,
      scrollbar_width: child_style.scrollbar_width,
      flex_shrink: child_style.flex_shrink,
      flex_grow: child_style.flex_grow,
      flex_basis_is_definite: false,
      resolved_minimum_main_size: 0.0,
      intrinsic: None,
      relative_inset,
      margin,
      margin_is_auto,
      padding,
      border,
      flex_basis: 0.0,
      inner_flex_basis: 0.0,
      violation: 0.0,
      frozen: false,
      content_flex_fraction: 0.0,
      hyp_inner_w: 0.0,
      hyp_inner_h: 0.0,
      hyp_outer_w: 0.0,
      hyp_outer_h: 0.0,
      target_w: 0.0,
      target_h: 0.0,
      outer_target_w: 0.0,
      outer_target_h: 0.0,
      baseline: 0.0,
      offset_main: 0.0,
      offset_cross: 0.0,
    })
  }
  items
}

///|
/// 四边都不是 auto 的外边距
let no_auto_margins : Rect[Bool] = Rect(
  left=false,
  right=false,
  top=false,
  bottom=false,
)

///|
/// `position: relative` 的四边定位折成横向、纵向两个偏移（Taffy 的
/// `inset.maybe_resolve(...)` 之后取起点那一边，没给取终点那一边的相反数，都没给是
/// 0）。左右按 `basis` 的宽度解析，上下按高度。
fn fx_resolve_relative_inset(
  inset : Rect[Dimension],
  basis : Size[Double?],
) -> Size[Double] {
  if inset.left is DimAuto &&
    inset.right is DimAuto &&
    inset.top is DimAuto &&
    inset.bottom is DimAuto {
    return zero_size
  }
  let x = match resolve_dimension_opt(inset.left, basis.width) {
    Some(start) => start
    None =>
      match resolve_dimension_opt(inset.right, basis.width) {
        Some(end) => -end
        None => 0.0
      }
  }
  let y = match resolve_dimension_opt(inset.top, basis.height) {
    Some(start) => start
    None =>
      match resolve_dimension_opt(inset.bottom, basis.height) {
        Some(end) => -end
        None => 0.0
      }
  }
  size_reusing(x, y, zero_size)
}

///|
/// 子项可用的空间（Taffy 的 `determine_available_space`）：容器这一方向的尺寸定了就是
/// 内容盒，没定就用调用方给的空间扣掉内边距、边框和滚动条槽，最小是 0
fn fx_determine_available_space(
  known_dimensions : Size[Double?],
  outer_available_space : Size[AvailableSpace],
  constants : FlexConstants,
) -> Size[AvailableSpace] {
  // `fx_avail_size_max(..., Size::zero())`：确定的值至少是 0。算出来的值和调用方给的
  // 每一位都相同（没有内边距和边框、值不是负的）时沿用调用方给的对象
  let inset = constants.content_box_inset
  let inset_width = inset.left + inset.right
  let inset_height = inset.top + inset.bottom
  let width = match known_dimensions.width {
    Some(w) => @geometry.AvailDefinite(fx_maxf(w - inset_width, 0.0))
    None =>
      match outer_available_space.width {
        @geometry.AvailDefinite(v) => {
          let inner = fx_maxf(v - inset_width, 0.0)
          if same_bits(inner, v) {
            outer_available_space.width
          } else {
            @geometry.AvailDefinite(inner)
          }
        }
        space => space
      }
  }
  let height = match known_dimensions.height {
    Some(h) => @geometry.AvailDefinite(fx_maxf(h - inset_height, 0.0))
    None =>
      match outer_available_space.height {
        @geometry.AvailDefinite(v) => {
          let inner = fx_maxf(v - inset_height, 0.0)
          if same_bits(inner, v) {
            outer_available_space.height
          } else {
            @geometry.AvailDefinite(inner)
          }
        }
        space => space
      }
  }
  if physical_equal(width, outer_available_space.width) &&
    physical_equal(height, outer_available_space.height) {
    outer_available_space
  } else {
    Size(width~, height~)
  }
}

///|
/// 子项主轴上的内边距加边框（`fx_rect_main_sum(fx_rect_add(padding, border), dir)`）
fn fx_item_padding_border_main(item : FlexItem, dir : FlexDir) -> Double {
  if dir.is_row {
    item.padding.left +
    item.border.left +
    (item.padding.right + item.border.right)
  } else {
    item.padding.top +
    item.border.top +
    (item.padding.bottom + item.border.bottom)
  }
}

///|
/// 子项交叉轴上的内边距加边框（`fx_rect_cross_sum(fx_rect_add(padding, border), dir)`）
fn fx_item_padding_border_cross(item : FlexItem, dir : FlexDir) -> Double {
  if dir.is_row {
    item.padding.top +
    item.border.top +
    (item.padding.bottom + item.border.bottom)
  } else {
    item.padding.left +
    item.border.left +
    (item.padding.right + item.border.right)
  }
}

///|
/// 定每个子项的基准尺寸和假定的主轴尺寸（Taffy 的 `determine_flex_base_size`）。
///
/// 每个子项的中间量直接算成数值，只在交给子项的地方建 `Size`；各步的算式和 Taffy
/// 的 `maybe_*` 运算逐项相同。
fn[C] fx_determine_flex_base_size(
  view : ChicleView[C],
  constants : FlexConstants,
  available_space : Size[AvailableSpace],
  flex_items : Array[FlexItem],
) -> Unit raise ChicleError {
  let tree = view.tree
  let dir = constants.dir
  let main_axis = if dir.is_row {
    AbsoluteAxis::Horizontal
  } else {
    AbsoluteAxis::Vertical
  }
  // 交给子项的父节点尺寸：只有交叉轴上的那一个分量
  let cross_axis_parent_size = fx_size_cross(constants.node_inner_size, dir)
  let child_parent_size = fx_opt_size_from_cross(dir, cross_axis_parent_size)
  // 百分比的 flex-basis 按容器的内容盒主轴尺寸解析，尺寸不确定时解析不了
  let percent_resolution_main_size = if constants.known_main_size_is_definite {
    fx_size_main(constants.node_inner_size, dir)
  } else {
    None
  }
  let cross_available = fx_size_cross(available_space, dir)
  // 量基准尺寸时主轴上的可用空间：调用方要最小内容宽度时按最小内容宽度，否则按
  // 最大内容宽度
  let basis_main_space = if fx_size_main(available_space, dir)
    is @geometry.AvailMinContent {
    @geometry.AvailMinContent
  } else {
    @geometry.AvailMaxContent
  }
  for child in flex_items {
    let child_style = tree.nodes[child.node].style

    // 经宽高比换算到另一条轴上的上下限
    let transferred_min_size = fx_opt_size_apply_aspect(
      child.min_size,
      child.aspect_ratio,
    )
    let transferred_max_size = fx_opt_size_apply_aspect(
      child.max_size,
      child.aspect_ratio,
    )
    let padding_border_main = fx_item_padding_border_main(child, dir)
    let main_size = fx_size_main(child.size, dir)
    let basis = match child_style.flex_basis {
      DimAuto => main_size
      dim =>
        opt_add_f(
          resolve_dimension_opt(dim, percent_resolution_main_size),
          if child_style.box_sizing is ContentBox {
            padding_border_main
          } else {
            0.0
          },
        )
    }
    if basis is Some(v) {
      child.flex_basis = v
      child.flex_basis_is_definite = true
    }

    // 自动下限只有在该方向不滚动、也不能从固有尺寸推出时才需要量。
    let mut measure_min = false
    let main_overflow = if dir.is_row {
      child.overflow.x
    } else {
      child.overflow.y
    }
    child.resolved_minimum_main_size = match fx_size_main(child.min_size, dir) {
      Some(v) => v
      None =>
        if fx_is_scroll_container(main_overflow) {
          0.0
        } else if dir.is_row &&
          fx_intrinsic_content_size(view, child.node, child_style) is Some(size) {
          if child_style.min_size.height is DimAuto &&
            child_style.max_size.height is DimAuto &&
            !fx_is_scroll_container(child.overflow.y) {
            child.intrinsic = Some(size)
          }
          fx_maxf(fx_min(size.width, main_size), padding_border_main)
        } else if !dir.is_row &&
          fx_fixed_content_height(tree, child.node, child_style) is Some(h) {
          fx_maxf(fx_min(h, main_size), padding_border_main)
        } else {
          measure_min = true
          0.0
        }
    }
    // 不限宽和最小内容宽度相同，未指定基准时直接用它。按内容得到的
    // 基准仍是不确定的，后代的百分比不能因这次复用而改用它解析。
    if basis is None && child.intrinsic is Some(size) {
      child.flex_basis = size.width
    } else if basis is None || measure_min {
      let child_min_cross = fx_size_cross(transferred_min_size, dir)
      let child_max_cross = fx_size_cross(transferred_max_size, dir)

      // 交叉轴上的可用空间，扣掉子项的外边距，再按上下限夹取
      let cross_axis_available_space = match cross_available {
        @geometry.AvailDefinite(val) =>
          @geometry.AvailDefinite(
            fx_clamp(
              fx_maxf(
                (match cross_axis_parent_size {
                  Some(v) => v
                  None => val
                }) -
                fx_rect_cross_sum(child.margin, dir),
                0.0,
              ),
              child_min_cross,
              child_max_cross,
            ),
          )
        @geometry.AvailMinContent =>
          match child_min_cross {
            Some(min) => @geometry.AvailDefinite(min)
            None => @geometry.AvailMinContent
          }
        @geometry.AvailMaxContent =>
          match child_max_cross {
            Some(max) => @geometry.AvailDefinite(max)
            None => @geometry.AvailMaxContent
          }
      }

      // 交给子项的已知尺寸：交叉轴上样式给了就是它（按上下限夹过）；`align-self:
      // stretch` 而且交叉轴上没有 auto 的外边距时，拉伸到交叉轴上的可用空间。主轴上
      // 没有已知尺寸
      let mut child_cross_size_is_definite = fx_size_cross(child.size, dir)
        is Some(_)
      let mut known_cross = fx_opt_clamp(
        fx_size_cross(child.size, dir),
        child_min_cross,
        child_max_cross,
      )
      if child.align_self is ItemsStretch &&
        !fx_rect_cross_start(child.margin_is_auto, dir) &&
        !fx_rect_cross_end(child.margin_is_auto, dir) &&
        known_cross is None {
        known_cross = fx_avail_into_opt(cross_axis_available_space)
        // 拉伸出来的交叉轴尺寸，只有不折行、容器的交叉轴尺寸确定时才算确定的
        child_cross_size_is_definite = !constants.is_wrap &&
          constants.has_definite_cross_size &&
          cross_axis_parent_size is Some(_)
      }
      let child_known_dimensions = if known_cross is None {
        no_known_dimensions
      } else {
        fx_opt_size_from_cross(dir, known_cross)
      }

      if basis is None {
        // 交叉轴尺寸确定且有宽高比时，换算出的基准尺寸也是确定的。
        child.flex_basis = match (child.aspect_ratio, known_cross) {
          (Some(ratio), Some(cross)) if child_cross_size_is_definite => {
            child.flex_basis_is_definite = true
            if dir.is_row {
              cross * ratio
            } else {
              cross / ratio
            }
          }
          // E. 其余：按最大内容宽度（调用方要最小内容宽度时按最小内容宽度）量
          // 主轴尺寸。求内容尺寸时不看子项自己的尺寸样式
          _ =>
            view.measure_child_size(
              child.node,
              child_known_dimensions,
              child_parent_size,
              if dir.is_row {
                Size(width=basis_main_space, height=cross_axis_available_space)
              } else {
                Size(width=cross_axis_available_space, height=basis_main_space)
              },
              ContentSize,
              main_axis,
              no_collapse_margins,
            )
        }
      }
      if measure_min {
        // 按最小内容宽度量一次主轴尺寸
        let min_content_main_size = view.measure_child_size(
          child.node,
          child_known_dimensions,
          child_parent_size,
          if dir.is_row {
            Size(
              width=@geometry.AvailMinContent,
              height=cross_axis_available_space,
            )
          } else {
            Size(
              width=cross_axis_available_space,
              height=@geometry.AvailMinContent,
            )
          },
          ContentSize,
          main_axis,
          no_collapse_margins,
        )
        // 不超过子项自己的主轴尺寸和经宽高比换算的上限，至少是内边距加边框
        child.resolved_minimum_main_size = fx_maxf(
          fx_min(
            fx_min(min_content_main_size, main_size),
            fx_size_main(transferred_max_size, dir),
          ),
          padding_border_main,
        )
      }
    }
    child.flex_basis = fx_maxf(child.flex_basis, padding_border_main)
    child.inner_flex_basis = child.flex_basis -
      fx_rect_main_sum(child.padding, dir) -
      fx_rect_main_sum(child.border, dir)

    // 假定的主轴尺寸：基准尺寸按上下限夹取。经宽高比换算的下限只参与这里的夹取
    let hypothetical_inner_min_main = fx_maxf(
      fx_max(
        child.resolved_minimum_main_size,
        fx_size_main(transferred_min_size, dir),
      ),
      padding_border_main,
    )
    let hypothetical_inner_size = fx_maxf(
      fx_min(child.flex_basis, fx_size_main(transferred_max_size, dir)),
      hypothetical_inner_min_main,
    )
    let hypothetical_outer_size = hypothetical_inner_size +
      fx_rect_main_sum(child.margin, dir)
    child.set_hyp_inner_main(dir, hypothetical_inner_size)
    child.set_hyp_outer_main(dir, hypothetical_outer_size)
  }
}

///|
/// 把子项收进行（Taffy 的 `collect_flex_lines`）。不折行，或者容器的主轴尺寸不是确定的
/// （来自内容），都只有一行；按最大内容宽度排时也不折行，按最小内容宽度排时每个子项
/// 一行；其余按主轴上的可用空间一行一行地放。
fn fx_collect_flex_lines(
  constants : FlexConstants,
  available_space : Size[AvailableSpace],
  flex_items : Array[FlexItem],
) -> Array[FlexLine] {
  let dir = constants.dir
  let lines : Array[FlexLine] = []
  let line_count = flex_items.length()
  if !constants.is_wrap || !constants.known_main_size_is_definite {
    lines.push({ items: flex_items, cross_size: 0.0, offset_cross: 0.0, })
    return lines
  }
  let main_axis_available_space = match fx_size_main(constants.max_size, dir) {
    Some(max_size) => {
      let available = match fx_size_main(available_space, dir) {
        @geometry.AvailDefinite(v) => v
        _ => max_size
      }
      // 容器的主轴尺寸没有定时它最多是最大尺寸，折行的上限是最大尺寸而不是可用空间
      let available = if constants.has_definite_main_size {
        available
      } else if available < max_size {
        available
      } else {
        max_size
      }
      @geometry.AvailDefinite(
        fx_max(available, fx_size_main(constants.min_size, dir)),
      )
    }
    None =>
      if !dir.is_row &&
        !constants.has_definite_main_size &&
        fx_size_main(available_space, dir) is @geometry.AvailDefinite(_) {
        // 纵向容器的主轴尺寸来自内容：祖先给的确定高度不决定在哪里折行
        @geometry.AvailMaxContent
      } else {
        fx_size_main(available_space, dir)
      }
  }
  match main_axis_available_space {
    @geometry.AvailMaxContent =>
      lines.push({ items: flex_items, cross_size: 0.0, offset_cross: 0.0, })
    @geometry.AvailMinContent =>
      for item in flex_items {
        let single : Array[FlexItem] = [item]
        lines.push({ items: single, cross_size: 0.0, offset_cross: 0.0, })
      }
    @geometry.AvailDefinite(main_axis_available_space) => {
      let main_axis_gap = fx_size_main(constants.gap, dir)
      let mut start = 0
      while start < line_count {
        // 找放不下的第一个子项
        let mut line_length = 0.0
        let mut index = line_count
        for idx in start..<line_count {
          let gap_contribution = if idx == start { 0.0 } else { main_axis_gap }
          line_length = line_length +
            flex_items[idx].hyp_outer_main(dir) +
            gap_contribution
          if line_length > main_axis_available_space && idx != start {
            index = idx
            break
          }
        }
        let line_items : Array[FlexItem] = []
        for k in start..<index {
          line_items.push(flex_items[k])
        }
        lines.push({ items: line_items, cross_size: 0.0, offset_cross: 0.0, })
        start = index
      }
    }
  }
  lines
}
