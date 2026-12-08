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
  mut container_size : Size[Double]
  mut inner_container_size : Size[Double]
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
  mut hypothetical_inner_size : Size[Double]
  mut hypothetical_outer_size : Size[Double]
  /// 目标尺寸：伸缩以后子项的内容盒、边框盒
  mut target_size : Size[Double]
  mut outer_target_size : Size[Double]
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
  let parent_available = fx_parent_available(parent_size)
  let padding = @util.resolve_rect_width_basis(style.padding, parent_available)
  let border = @util.resolve_rect_width_basis(style.border, parent_available)
  // 报给块级父节点的外边距：flex 容器自己的上下外边距不折叠，照样式解析
  let resolved_margin = @util.resolve_rect_width_basis(
    style.margin,
    parent_available,
  )
  set_effective_margin_states(
    tree,
    node_id,
    margin_collapse_state_from(resolved_margin.top),
    margin_collapse_state_from(resolved_margin.bottom),
  )
  let padding_border_sum = fx_rect_sum_axes(fx_rect_add(padding, border))
  let box_sizing_adjustment = if style.box_sizing is ContentBox {
    padding_border_sum
  } else {
    Size::zero()
  }
  let min_size = fx_opt_size_add(
    fx_opt_size_apply_aspect(
      fx_resolve_size(style.min_size, parent_size),
      aspect_ratio,
    ),
    fx_size_opts(box_sizing_adjustment),
  )
  let max_size = fx_opt_size_add(
    fx_opt_size_apply_aspect(
      fx_resolve_size(style.max_size, parent_size),
      aspect_ratio,
    ),
    fx_size_opts(box_sizing_adjustment),
  )
  let clamped_style_size = if inputs.sizing_mode is InherentSize {
    fx_opt_size_clamp(
      fx_opt_size_add(
        fx_opt_size_apply_aspect(
          fx_resolve_size(style.size, parent_size),
          aspect_ratio,
        ),
        fx_size_opts(box_sizing_adjustment),
      ),
      min_size,
      max_size,
    )
  } else {
    fx_opt_size_none()
  }
  // 两边都给了、上限又不大于下限的方向，尺寸就定为下限
  let min_max_definite_size = fx_min_max_definite(min_size, max_size)
  // 按样式定出的尺寸至少是内边距加边框；父节点给的已知尺寸照用，不再托底（Taffy
  // `known_dimensions.or(min_max_definite_size.or(clamped_style_size).maybe_max(padding_border_sum))`）
  let styled_based_known_dimensions = fx_opt_size_or(
    inputs.known_dimensions,
    fx_opt_size_max(
      fx_opt_size_or(min_max_definite_size, clamped_style_size),
      fx_size_opts(padding_border_sum),
    ),
  )
  let scrollbar_gutter = Point(
    x=if style.overflow.y is OverflowScroll {
      style.scrollbar_width
    } else {
      0.0
    },
    y=if style.overflow.x is OverflowScroll {
      style.scrollbar_width
    } else {
      0.0
    },
  )
  if inputs.run_mode is ComputeSize {
    match
      (
        styled_based_known_dimensions.width,
        styled_based_known_dimensions.height,
      ) {
      (Some(w), Some(h)) => {
        fx_set_container_layout(
          tree,
          node_id,
          Size(width=w, height=h),
          padding,
          border,
          scrollbar_gutter,
        )
        return
      }
      _ =>
        if inputs.axis is RequestedHorizontal {
          match styled_based_known_dimensions.width {
            Some(w) => {
              fx_set_container_layout(
                tree,
                node_id,
                Size(width=w, height=0.0),
                padding,
                border,
                scrollbar_gutter,
              )
              return
            }
            None => ()
          }
        }
    }
  }

  // 已知尺寸里，调用方给的那些才算得上“不确定”；样式解析出来的总是确定的
  let known_dimensions_are_definite = Size(
    width=inputs.known_dimensions_are_definite.width ||
      inputs.known_dimensions.width is None,
    height=inputs.known_dimensions_are_definite.height ||
      inputs.known_dimensions.height is None,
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
/// 把容器自己的布局记下来：尺寸，加上内边距、边框和滚动条槽。位置由父节点给
/// （根由 `compute_in_flow_root_layout` 给）。
fn[C] fx_set_container_layout(
  tree : ChicleTree[C],
  node_id : NodeId,
  size : Size[Double],
  padding : Rect[Double],
  border : Rect[Double],
  scrollbar_gutter : Point[Double],
) -> Unit {
  tree.set_unrounded_layout(node_id, {
    ..Layout::zero(),
    location: Point::zero(),
    size,
    scrollbar_size: Size(width=scrollbar_gutter.x, height=scrollbar_gutter.y),
    border,
    padding,
  })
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
  let scrollbar_gutter = Point(
    x=if style.overflow.y is OverflowScroll {
      style.scrollbar_width
    } else {
      0.0
    },
    y=if style.overflow.x is OverflowScroll {
      style.scrollbar_width
    } else {
      0.0
    },
  )
  let content_box_inset = Rect(
    left=padding.left + border.left,
    right=padding.right + border.right + scrollbar_gutter.x,
    top=padding.top + border.top,
    bottom=padding.bottom + border.bottom + scrollbar_gutter.y,
  )
  let node_outer_size = known_dimensions
  let node_inner_size = fx_opt_size_sub(
    node_outer_size,
    fx_size_opts(fx_rect_sum_axes(content_box_inset)),
  )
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
  let gap_basis = fx_opt_size_or(node_inner_size, fx_size_opts(Size::zero()))
  let gap = Size(
    width=@util.resolve_optional_dimension(
      style.gap.width,
      fx_opt_available(gap_basis.width),
    ).unwrap_or(0.0),
    height=@util.resolve_optional_dimension(
      style.gap.height,
      fx_opt_available(gap_basis.height),
    ).unwrap_or(0.0),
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
    gap,
    align_items,
    align_content,
    justify_content,
    node_outer_size,
    node_inner_size,
    known_main_size_is_definite,
    has_definite_main_size,
    has_definite_cross_size,
    cross_axis_available_space_is_definite,
    container_size: Size::zero(),
    inner_container_size: Size::zero(),
  }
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
      constants.inner_container_size = fx_size_with_main(
        constants.inner_container_size,
        dir,
        inner_main_size,
      )
      constants.container_size = fx_size_with_main(
        constants.container_size,
        dir,
        outer_main_size,
      )
    }
    None => {
      fx_determine_container_main_size(
        view, available_space, flex_lines, constants,
      )
      constants.node_inner_size = fx_size_with_main(
        constants.node_inner_size,
        dir,
        Some(fx_size_main(constants.inner_container_size, dir)),
      )
      constants.node_outer_size = fx_size_with_main(
        constants.node_outer_size,
        dir,
        Some(fx_size_main(constants.container_size, dir)),
      )
      let gap_dimension = if dir.is_row {
        tree.nodes[node_id].style.gap.width
      } else {
        tree.nodes[node_id].style.gap.height
      }
      let new_gap = @util.resolve_optional_dimension(
        gap_dimension,
        fx_opt_available(
          Some(fx_size_main(constants.inner_container_size, dir)),
        ),
      ).unwrap_or(0.0)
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
      fx_set_container_layout(
        tree,
        node_id,
        fx_size_with_main(
          Size::zero(),
          dir,
          fx_size_main(constants.container_size, dir),
        ),
        constants.padding,
        constants.border,
        constants.scrollbar_gutter,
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
      constants.container_size,
      constants.padding,
      constants.border,
      constants.scrollbar_gutter,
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
  tree.set_first_baselines(node_id, Point(x=None, y=first_vertical_baseline))
  fx_set_container_layout(
    tree,
    node_id,
    constants.container_size,
    constants.padding,
    constants.border,
    constants.scrollbar_gutter,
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
  let container_available = fx_parent_available(constants.node_inner_size)
  let items : Array[FlexItem] = []
  let children = tree.children[node_id]
  for index in 0..<children.length() {
    let child = children[index]
    let child_style = tree.nodes[child].style
    if child_style.position is PosAbsolute || child_style.display is DisplayNone {
      continue
    }
    let aspect_ratio = child_style.aspect_ratio
    let padding = @util.resolve_rect_width_basis(
      child_style.padding,
      container_available,
    )
    let border = @util.resolve_rect_width_basis(
      child_style.border,
      container_available,
    )
    let pb_sum = fx_rect_sum_axes(fx_rect_add(padding, border))
    let box_sizing_adjustment = if child_style.box_sizing is ContentBox {
      pb_sum
    } else {
      Size::zero()
    }
    let relative_inset = if child_style.position is PosRelative {
      let inset = fx_resolve_rect_opts(
        child_style.inset,
        constants.node_inner_size,
      )
      fx_resolve_relative_inset(inset, dir)
    } else {
      Size::zero()
    }
    let margin = @util.resolve_rect_width_basis(
      child_style.margin,
      container_available,
    )
    let align_self = match child_style.align_self {
      Some(v) => v
      None => constants.align_items
    }
    items.push({
      node: child,
      order: index,
      size: fx_opt_size_add(
        fx_opt_size_apply_aspect(
          fx_resolve_size(child_style.size, percent_resolution_size),
          aspect_ratio,
        ),
        fx_size_opts(box_sizing_adjustment),
      ),
      size_style: child_style.size,
      min_size: fx_opt_size_add(
        fx_resolve_size(child_style.min_size, percent_resolution_size),
        fx_size_opts(box_sizing_adjustment),
      ),
      max_size: fx_opt_size_add(
        fx_resolve_size(child_style.max_size, percent_resolution_size),
        fx_size_opts(box_sizing_adjustment),
      ),
      aspect_ratio,
      align_self,
      overflow: child_style.overflow,
      scrollbar_width: child_style.scrollbar_width,
      flex_shrink: child_style.flex_shrink,
      flex_grow: child_style.flex_grow,
      flex_basis_is_definite: false,
      resolved_minimum_main_size: 0.0,
      relative_inset,
      margin,
      margin_is_auto: Rect(
        left=child_style.margin.left is DimAuto,
        right=child_style.margin.right is DimAuto,
        top=child_style.margin.top is DimAuto,
        bottom=child_style.margin.bottom is DimAuto,
      ),
      padding,
      border,
      flex_basis: 0.0,
      inner_flex_basis: 0.0,
      violation: 0.0,
      frozen: false,
      content_flex_fraction: 0.0,
      hypothetical_inner_size: Size::zero(),
      hypothetical_outer_size: Size::zero(),
      target_size: Size::zero(),
      outer_target_size: Size::zero(),
      baseline: 0.0,
      offset_main: 0.0,
      offset_cross: 0.0,
    })
  }
  items
}

///|
/// `position: relative` 的四边定位折成主轴、交叉轴上的两个偏移：起点那一边给了就是它，
/// 否则取终点那一边的相反数，都没给是 0
fn fx_resolve_relative_inset(
  inset : Rect[Double?],
  dir : FlexDir,
) -> Size[Double] {
  let main = match
    (fx_rect_main_start(inset, dir), fx_rect_main_end(inset, dir)) {
    (Some(start), _) => start
    (None, Some(end)) => -end
    _ => 0.0
  }
  let cross = match
    (fx_rect_cross_start(inset, dir), fx_rect_cross_end(inset, dir)) {
    (Some(start), _) => start
    (None, Some(end)) => -end
    _ => 0.0
  }
  Size(
    width=if dir.is_row { main } else { cross },
    height=if dir.is_row { cross } else { main },
  )
}

///|
/// 子项可用的空间（Taffy 的 `determine_available_space`）：容器这一方向的尺寸定了就是
/// 内容盒，没定就用调用方给的空间扣掉内边距、边框和滚动条槽，最小是 0
fn fx_determine_available_space(
  known_dimensions : Size[Double?],
  outer_available_space : Size[AvailableSpace],
  constants : FlexConstants,
) -> Size[AvailableSpace] {
  let inset_sum = fx_rect_sum_axes(constants.content_box_inset)
  fx_avail_size_max(
    Size(
      width=match known_dimensions.width {
        Some(w) => @geometry.AvailDefinite(w - inset_sum.width)
        None => fx_avail_subf(outer_available_space.width, inset_sum.width)
      },
      height=match known_dimensions.height {
        Some(h) => @geometry.AvailDefinite(h - inset_sum.height)
        None => fx_avail_subf(outer_available_space.height, inset_sum.height)
      },
    ),
    Size::zero(),
  )
}

///|
/// 定每个子项的基准尺寸和假定的主轴尺寸（Taffy 的 `determine_flex_base_size`）。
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
  let no_collapse = Line(start=false, end=false)
  for child in flex_items {
    let child_style = tree.nodes[child.node].style

    // 交给子项的父节点尺寸：只有交叉轴上的那一个分量
    let cross_axis_parent_size = fx_size_cross(constants.node_inner_size, dir)
    let child_parent_size = fx_opt_size_from_cross(dir, cross_axis_parent_size)

    // 经宽高比换算到另一条轴上的上下限
    let transferred_min_size = fx_opt_size_apply_aspect(
      child.min_size,
      child.aspect_ratio,
    )
    let transferred_max_size = fx_opt_size_apply_aspect(
      child.max_size,
      child.aspect_ratio,
    )
    let child_min_cross = fx_size_cross(transferred_min_size, dir)
    let child_max_cross = fx_size_cross(transferred_max_size, dir)

    // 交叉轴上的可用空间，扣掉子项的外边距，再按上下限夹取
    let cross_axis_available_space = match fx_size_cross(available_space, dir) {
      @geometry.AvailDefinite(val) =>
        @geometry.AvailDefinite(
          fx_clamp(
            fx_max(
              (match cross_axis_parent_size {
                Some(v) => v
                None => val
              }) -
              fx_rect_cross_sum(child.margin, dir),
              Some(0.0),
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
    // stretch` 而且交叉轴上没有 auto 的外边距时，拉伸到交叉轴上的可用空间
    let mut child_cross_size_is_definite = fx_size_cross(child.size, dir)
      is Some(_)
    let mut child_known_dimensions = fx_opt_size_with_main(
      child.size,
      dir,
      None,
    )
    child_known_dimensions = fx_opt_size_with_cross(
      child_known_dimensions,
      dir,
      fx_opt_clamp(
        fx_size_cross(child_known_dimensions, dir),
        child_min_cross,
        child_max_cross,
      ),
    )
    if child.align_self is ItemsStretch &&
      !fx_rect_cross_start(child.margin_is_auto, dir) &&
      !fx_rect_cross_end(child.margin_is_auto, dir) &&
      fx_size_cross(child_known_dimensions, dir) is None {
      child_known_dimensions = fx_opt_size_with_cross(
        child_known_dimensions,
        dir,
        fx_avail_into_opt(cross_axis_available_space),
      )
      // 拉伸出来的交叉轴尺寸，只有不折行、容器的交叉轴尺寸确定时才算确定的
      child_cross_size_is_definite = !constants.is_wrap &&
        constants.has_definite_cross_size &&
        cross_axis_parent_size is Some(_)
    }

    // `box-sizing: content-box` 的尺寸要加上内边距和边框（主轴上的）
    let box_sizing_adjustment_main = if child_style.box_sizing is ContentBox {
      let padding = @util.resolve_rect_width_basis(
        child_style.padding,
        fx_parent_available(constants.node_inner_size),
      )
      let border = @util.resolve_rect_width_basis(
        child_style.border,
        fx_parent_available(constants.node_inner_size),
      )
      fx_rect_main_sum(fx_rect_add(padding, border), dir)
    } else {
      0.0
    }
    // 百分比的 flex-basis 按容器的内容盒主轴尺寸解析，尺寸不确定时解析不了
    let percent_resolution_main_size = if constants.known_main_size_is_definite {
      fx_size_main(constants.node_inner_size, dir)
    } else {
      None
    }
    let flex_basis_style = child_style.flex_basis
    let flex_basis = fx_opt_add(
      @util.resolve_optional_dimension(
        flex_basis_style,
        fx_opt_available(percent_resolution_main_size),
      ),
      Some(box_sizing_adjustment_main),
    )
    let main_size = fx_size_main(child.size, dir)

    // A. flex-basis 是确定的值（`auto` 时看主轴上的尺寸样式）：它就是基准尺寸
    let mut flex_basis_value : Double? = match flex_basis {
      Some(v) => Some(v)
      None => if flex_basis_style is DimAuto { main_size } else { None }
    }
    match flex_basis_value {
      Some(_) => child.flex_basis_is_definite = true
      None => ()
    }
    // B. 有宽高比、flex-basis 是内容、交叉轴尺寸确定：基准尺寸由交叉轴尺寸换算，
    // 也是确定的
    if flex_basis_value is None && child_cross_size_is_definite {
      match (child.aspect_ratio, fx_size_cross(child_known_dimensions, dir)) {
        (Some(ratio), Some(cross)) => {
          child.flex_basis_is_definite = true
          flex_basis_value = Some(
            if dir.is_row {
              cross * ratio
            } else {
              cross / ratio
            },
          )
        }
        _ => ()
      }
    }
    // E. 其余：按最大内容宽度（调用方要最小内容宽度时按最小内容宽度）量主轴尺寸。
    // 求内容尺寸时不看子项自己的尺寸样式
    if flex_basis_value is None {
      let child_available_space = fx_size_with_cross(
        fx_size_with_main(
          Size(
            width=@geometry.AvailMaxContent,
            height=@geometry.AvailMaxContent,
          ),
          dir,
          if fx_size_main(available_space, dir) is @geometry.AvailMinContent {
            @geometry.AvailMinContent
          } else {
            @geometry.AvailMaxContent
          },
        ),
        dir,
        cross_axis_available_space,
      )
      flex_basis_value = Some(
        view.measure_child_size(
          child.node,
          child_known_dimensions,
          child_parent_size,
          child_available_space,
          ContentSize,
          main_axis,
          no_collapse,
        ),
      )
    }

    // 基准尺寸至少是主轴上的内边距加边框
    let padding_border_sum = fx_rect_main_sum(
      fx_rect_add(child.padding, child.border),
      dir,
    )
    child.flex_basis = fx_max(
      flex_basis_value.unwrap(),
      Some(padding_border_sum),
    )
    child.inner_flex_basis = child.flex_basis -
      fx_rect_main_sum(child.padding, dir) -
      fx_rect_main_sum(child.border, dir)

    let padding_border_axes_sums = fx_rect_sum_axes(
      fx_rect_add(child.padding, child.border),
    )

    // 主轴的下限：样式给了就是它；主轴那一维是滚动容器（`hidden`、`scroll`）时是 0；
    // 其余是自动下限，由内容定。只看主轴那一维的 overflow（Taffy 的
    // `overflow.map(maybe_into_automatic_min_size).main(dir)`）
    let main_overflow = if dir.is_row {
      child.overflow.x
    } else {
      child.overflow.y
    }
    let style_min_main_size = match fx_size_main(child.min_size, dir) {
      Some(v) => Some(v)
      None =>
        if fx_is_scroll_container(main_overflow) {
          Some(0.0)
        } else {
          None
        }
    }
    child.resolved_minimum_main_size = match style_min_main_size {
      Some(v) => v
      None => {
        // 按最小内容宽度量一次主轴尺寸
        let child_available_space = fx_size_with_cross(
          Size(
            width=@geometry.AvailMinContent,
            height=@geometry.AvailMinContent,
          ),
          dir,
          cross_axis_available_space,
        )
        let min_content_main_size = view.measure_child_size(
          child.node,
          child_known_dimensions,
          child_parent_size,
          child_available_space,
          ContentSize,
          main_axis,
          no_collapse,
        )
        // 不超过子项自己的主轴尺寸和经宽高比换算的上限，至少是内边距加边框
        let padding_border_main : Double = fx_size_main(
          padding_border_axes_sums, dir,
        )
        fx_opt_max(
          fx_opt_min(
            fx_opt_min(Some(min_content_main_size), main_size),
            fx_size_main(transferred_max_size, dir),
          ),
          Some(padding_border_main),
        ).unwrap()
      }
    }

    // 假定的主轴尺寸：基准尺寸按上下限夹取。经宽高比换算的下限只参与这里的夹取
    let padding_border_main : Double = fx_size_main(
      padding_border_axes_sums, dir,
    )
    let hypothetical_inner_min_main = fx_max(
      fx_max(
        child.resolved_minimum_main_size,
        fx_size_main(transferred_min_size, dir),
      ),
      Some(padding_border_main),
    )
    let hypothetical_inner_size = fx_clamp(
      child.flex_basis,
      Some(hypothetical_inner_min_main),
      fx_size_main(transferred_max_size, dir),
    )
    let hypothetical_outer_size = hypothetical_inner_size +
      fx_rect_main_sum(child.margin, dir)
    child.hypothetical_inner_size = fx_size_with_main(
      child.hypothetical_inner_size,
      dir,
      hypothetical_inner_size,
    )
    child.hypothetical_outer_size = fx_size_with_main(
      child.hypothetical_outer_size,
      dir,
      hypothetical_outer_size,
    )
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
            fx_size_main(flex_items[idx].hypothetical_outer_size, dir) +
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
