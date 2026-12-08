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
/// 块级布局，照 Taffy 0.15.0 的 `compute/block.rs`（不含浮动、表格和行内排版）。
///
/// 子元素从上往下排。外边距按 CSS 2 §8.3.1 折叠：相邻兄弟之间的外边距、没有内边距
/// 和边框的父元素和它第一个（高度自适应时还有最后一个）子元素的外边距，都并成
/// 一个，正的取最大、负的取最小；高度为 0 的子元素可以被折叠穿过去。横向没有给
/// 宽度的子元素占满一行，自动外边距平分剩余的空间。`gap`、`align_items`、
/// `justify_content` 不起作用，`align_content` 把整叠子元素当作一个整体挪动。
///
/// 父节点给的已知尺寸优先；没给时宽度取内容宽度（布局根撑满可用宽度），高度取内容
/// 高度，再按最小最大尺寸夹取。百分比按父节点的尺寸算：`available_space` 确定的
/// 那一维就是基数，不确定时当作 auto。子元素从本节点继承块级格式化上下文
/// （`vertical_margins_are_collapsible` 为真）时，本节点不是格式化上下文的根，才能
/// 被折叠穿过去。求尺寸（`ComputeSize`）时同样把子元素排一遍，只是不放下绝对定位
/// 的子元素。
fn[C] compute_block_layout(
  view : ChicleView[C],
  node_id : NodeId,
  inputs : LayoutInput,
  is_layout_root : Bool,
) -> Unit raise ChicleError {
  let tree = view.tree
  let node = match tree.nodes.get(node_id) {
    Some(n) => n
    None => raise InvalidNodeId(node_id)
  }
  let style = node.style
  let run_mode = inputs.run_mode
  let aspect_ratio = style.aspect_ratio
  let collapsible = inputs.vertical_margins_are_collapsible
  let is_out_of_flow = style.position is PosAbsolute
  let is_scroll_container = bp_is_scroll_container(style.overflow)
  // 设了 `align_content` 或者会滚动的容器自己另起一个格式化上下文
  let establishes_new_bfc = is_scroll_container ||
    style.align_content is Some(_)
  let available = inputs.available_space
  let own_margin = @util.resolve_rect_width_basis(style.margin, available)
  // 布局根的可用空间不含它自己的外边距，宽度撑满这个空间
  let node_available = if is_layout_root {
    Size(
      width=bp_max0(
        bp_avail_sub(available.width, own_margin.left + own_margin.right),
      ),
      height=bp_max0(
        bp_avail_sub(available.height, own_margin.top + own_margin.bottom),
      ),
    )
  } else {
    available
  }
  // 块级父元素和 flex 父元素传下来的可用宽度都是父节点的内容宽度（不含本节点自己的
  // 横向外边距），百分比按它算
  let parent_width = bp_opt(available.width)
  let parent_height = bp_opt(available.height)
  let padding = @util.resolve_rect_width_basis(style.padding, available)
  let border = @util.resolve_rect_width_basis(style.border, available)
  let padding_border_size = Size(
    width=padding.left + padding.right + border.left + border.right,
    height=padding.top + padding.bottom + border.top + border.bottom,
  )
  let min_size = bp_size_apply_ar(
    Size(
      width=bp_resolve(style.min_size.width, parent_width),
      height=bp_resolve(style.min_size.height, parent_height),
    ),
    aspect_ratio,
  )
  let max_size = bp_size_apply_ar(
    Size(
      width=bp_resolve(style.max_size.width, parent_width),
      height=bp_resolve(style.max_size.height, parent_height),
    ),
    aspect_ratio,
  )
  let style_size = bp_size_apply_ar(
    Size(
      width=bp_resolve(style.size.width, parent_width),
      height=bp_resolve(style.size.height, parent_height),
    ),
    aspect_ratio,
  )
  // 自己的尺寸总是生效：Taffy 求内容尺寸（`ContentSize`）时由调用方把解析好的尺寸
  // 当已知尺寸传进来，flex 调用方传“未知”时也按自己的尺寸算
  let clamped_style_size = bp_size_clamp(style_size, min_size, max_size)
  // 最小最大同时给出且最大不大于最小时，尺寸就是最小
  let min_max_definite_size = Size(
    width=match (min_size.width, max_size.width) {
      (Some(lo), Some(hi)) => if hi <= lo { Some(lo) } else { None }
      _ => None
    },
    height=match (min_size.height, max_size.height) {
      (Some(lo), Some(hi)) => if hi <= lo { Some(lo) } else { None }
      _ => None
    },
  )
  let root_width = if is_layout_root {
    bp_opt(node_available.width)
  } else {
    None
  }
  let known_dimensions = bp_size_max(
    bp_size_or(
      inputs.known_dimensions,
      bp_size_or(
        min_max_definite_size,
        bp_size_or(clamped_style_size, Size(width=root_width, height=None)),
      ),
    ),
    padding_border_size,
  )

  let scrollbar_w = style.scrollbar_width
  // `overflow: scroll` 在边框盒里给滚动条留出位置：纵向滚动条占右侧，横向的占底部
  let scrollbar_gutter = Rect(
    top=0.0,
    left=0.0,
    right=if style.overflow.y is OverflowScroll { scrollbar_w } else { 0.0 },
    bottom=if style.overflow.x is OverflowScroll { scrollbar_w } else { 0.0 },
  )
  let content_box_inset = Rect(
    left=padding.left + border.left + scrollbar_gutter.left,
    right=padding.right + border.right + scrollbar_gutter.right,
    top=padding.top + border.top + scrollbar_gutter.top,
    bottom=padding.bottom + border.bottom + scrollbar_gutter.bottom,
  )
  // 已知尺寸只给了宽高之一时按宽高比补出另一维
  let derived = bp_size_clamp(
    bp_size_apply_ar(known_dimensions, aspect_ratio),
    min_size,
    max_size,
  )
  let known_dimensions = bp_size_or(known_dimensions, derived)
  // 已知高度算不算确定的尺寸（Taffy 的 `known_dimensions_are_definite`）：块级
  // 父节点和布局根给的、自己尺寸给出的都是；flex 父节点给的只有可用空间在这一维是
  // 确定值时才算。算确定的尺寸时，里面的百分比高度才能按它算
  let known_height_definite = known_dimensions.height is Some(_) &&
    (
      inputs.known_dimensions.height is None ||
      available.height is @geometry.AvailDefinite(_) ||
      style_size.height is Some(_)
    )
  let percentage_basis_dimensions = Size(
    width=known_dimensions.width,
    height=if known_height_definite { known_dimensions.height } else { None },
  )
  let container_content_box_size = Size(
    width=bp_maybe_sub(
      percentage_basis_dimensions.width,
      content_box_inset.left + content_box_inset.right,
    ),
    height=bp_maybe_sub(
      percentage_basis_dimensions.height,
      content_box_inset.top + content_box_inset.bottom,
    ),
  )
  let children_margins_adjoin_own_edges = Line(
    start=collapsible.start &&
      !establishes_new_bfc &&
      !is_out_of_flow &&
      padding.top == 0.0 &&
      border.top == 0.0,
    end=collapsible.end &&
      !establishes_new_bfc &&
      !is_out_of_flow &&
      padding.bottom == 0.0 &&
      border.bottom == 0.0,
  )
  let own_margins_collapse_with_children = Line(
    start=children_margins_adjoin_own_edges.start,
    end=children_margins_adjoin_own_edges.end && style_size.height is None,
  )
  // 没有继承上一层的格式化上下文（`start` 为假）时，本节点是格式化上下文的根
  let has_styles_preventing_being_collapsed_through = !collapsible.start ||
    establishes_new_bfc ||
    is_out_of_flow ||
    padding.top > 0.0 ||
    padding.bottom > 0.0 ||
    border.top > 0.0 ||
    border.bottom > 0.0

  // 宽高都已知、又只求尺寸时，不用排子元素
  if run_mode is ComputeSize {
    match (known_dimensions.width, known_dimensions.height) {
      (Some(w), Some(h)) =>
        return block_finish(
          tree,
          node_id,
          Size(width=w, height=h),
          (0.0, 0.0),
          (0.0, 0.0),
          false,
        )
      _ => ()
    }
  }

  let horiz_inset = content_box_inset.left + content_box_inset.right
  let container_outer_width = match known_dimensions.width {
    Some(w) => w
    None => {
      let available_width = bp_avail_sub(node_available.width, horiz_inset)
      let intrinsic_width = block_content_based_width(
          view, node_id, container_content_box_size, available_width,
        ) +
        horiz_inset
      @util.max_double(
        clamp_f(intrinsic_width, min_size.width, max_size.width),
        padding_border_size.width,
      )
    }
  }
  if run_mode is ComputeSize {
    match known_dimensions.height {
      Some(h) =>
        return block_finish(
          tree,
          node_id,
          Size(width=container_outer_width, height=h),
          (0.0, 0.0),
          (0.0, 0.0),
          false,
        )
      None => ()
    }
  }

  // 高度不确定时，求尺寸的这一遍不看自己的高度和最小高度，它们也就不能给子元素
  // 的百分比当基数
  let container_percentage_resolution_height = match
    percentage_basis_dimensions.height {
    Some(h) => Some(h)
    None =>
      if inputs.sizing_mode is InherentSize {
        bp_opt_max(style_size.height, min_size.height)
      } else {
        None
      }
  }
  let percentage_resolution_width = parent_width.unwrap_or(
    container_outer_width,
  )
  let resolved_padding = bp_resolve_rect(
    style.padding,
    Some(percentage_resolution_width),
  )
  let resolved_border = bp_resolve_rect(
    style.border,
    Some(percentage_resolution_width),
  )
  let resolved_content_box_inset = Rect(
    left=resolved_padding.left + resolved_border.left + scrollbar_gutter.left,
    right=resolved_padding.right +
      resolved_border.right +
      scrollbar_gutter.right,
    top=resolved_padding.top + resolved_border.top + scrollbar_gutter.top,
    bottom=resolved_padding.bottom +
      resolved_border.bottom +
      scrollbar_gutter.bottom,
  )
  let abs_nodes : Array[NodeId] = []
  let abs_static_y : Array[Double] = []
  let (
    intrinsic_outer_height,
    first_child_top_margin_set,
    last_child_bottom_margin_set,
    all_in_flow_can_collapse_through,
    first_baseline_of_children,
  ) = block_perform_final_layout(
    view, node_id, run_mode, container_outer_width, container_percentage_resolution_height,
    container_content_box_size, resolved_content_box_inset, own_margins_collapse_with_children,
    abs_nodes, abs_static_y,
  )
  let container_outer_height = @util.max_double(
    match known_dimensions.height {
      Some(h) => h
      None => clamp_f(intrinsic_outer_height, min_size.height, max_size.height)
    },
    padding_border_size.height,
  )
  // 最小高度撑起了整个高度时，最后一个子元素的底部外边距不再折叠到外面
  let height_constrained_by_min_height = match min_size.height {
    Some(h) => h > 0.0 && h >= container_outer_height
    None => false
  }
  let mut first_baseline = first_baseline_of_children
  let own_bottom_margin_collapses_with_children = own_margins_collapse_with_children.end &&
    !height_constrained_by_min_height

  match style.align_content {
    Some(align) => {
      let group_offset = block_align_content_offset(
        align,
        container_outer_height -
        resolved_content_box_inset.top -
        resolved_content_box_inset.bottom -
        (
          intrinsic_outer_height -
          resolved_content_box_inset.top -
          resolved_content_box_inset.bottom
        ),
      )
      if group_offset != 0.0 {
        for i in 0..<abs_static_y.length() {
          abs_static_y[i] = abs_static_y[i] + group_offset
        }
        first_baseline = first_baseline.map(b => b + group_offset)
        if run_mode is PerformLayout {
          for child_id in tree.children[node_id] {
            let child = tree.nodes[child_id]
            match (child.style.display, child.style.position) {
              (DisplayNone, _) | (_, PosAbsolute) => ()
              _ => offset_layout(tree, child_id, 0.0, group_offset)
            }
          }
        }
      } else {
        ()
      }
    }
    None => ()
  }

  let can_be_collapsed_through = !has_styles_preventing_being_collapsed_through &&
    container_outer_height == 0.0 &&
    all_in_flow_can_collapse_through
  tree.set_first_baselines(node_id, Point(x=first_baseline, y=None))
  block_set_margin_state(
    tree,
    node_id,
    if own_margins_collapse_with_children.start {
      first_child_top_margin_set
    } else {
      collapse_state_from(own_margin.top)
    },
    if own_bottom_margin_collapses_with_children {
      last_child_bottom_margin_set
    } else {
      collapse_state_from(own_margin.bottom)
    },
    can_be_collapsed_through,
  )
  tree.set_unrounded_layout(node_id, {
    ..Layout::zero(),
    size: Size(width=container_outer_width, height=container_outer_height),
  })
  if run_mode is ComputeSize {
    return
  }
  compute_block_absolute_children(
    view, node_id, abs_nodes, abs_static_y, container_outer_width, container_outer_height,
    resolved_border, scrollbar_gutter, resolved_content_box_inset,
  )
  for child_id in tree.children[node_id] {
    if tree.nodes[child_id].style.display is DisplayNone {
      compute_hidden_layout(tree, child_id)
    } else {
      ()
    }
  }
  if is_layout_root && (own_margin.left != 0.0 || own_margin.top != 0.0) {
    offset_layout(tree, node_id, own_margin.left, own_margin.top)
  } else {
    ()
  }
}

///|
fn[C] block_finish(
  tree : ChicleTree[C],
  node_id : NodeId,
  size : Size[Double],
  top : (Double, Double),
  bottom : (Double, Double),
  can_collapse_through : Bool,
) -> Unit {
  tree.set_first_baselines(node_id, Point(x=None, y=None))
  tree.set_unrounded_layout(node_id, { ..Layout::zero(), size, })
  block_set_margin_state(tree, node_id, top, bottom, can_collapse_through)
}

///|
/// 宽度没定时按子元素求内容宽度（Taffy 的 `determine_content_based_container_width`）：
/// 在文档流里的子元素各求一次宽度，取最大的边框盒加横向外边距。子元素的尺寸给了
/// 就直接用，没给就按“可用宽度减去外边距”量一次；可用宽度不确定时量出来的就是
/// 子元素自己的内容宽度。
fn[C] block_content_based_width(
  view : ChicleView[C],
  node_id : NodeId,
  node_inner_size : Size[Double?],
  available_width : AvailableSpace,
) -> Double raise ChicleError {
  let tree = view.tree
  let mut max_child_width = 0.0
  for child_id in tree.children[node_id] {
    let child = tree.nodes[child_id]
    match (child.style.display, child.style.position) {
      (DisplayNone, _) | (_, PosAbsolute) => ()
      _ => {
        let item = block_item_style(child.style, node_inner_size)
        let known_dimensions = bp_size_clamp(
          item.size,
          item.min_size,
          item.max_size,
        )
        let item_margin = @util.resolve_rect_width_basis(
          child.style.margin,
          Size(width=available_width, height=@geometry.AvailMinContent),
        )
        let item_x_margin_sum = item_margin.left + item_margin.right
        let width = match known_dimensions.width {
          Some(w) => w
          None =>
            view.measure_child_size(
              child_id,
              known_dimensions,
              Size(width=None, height=None),
              Size(
                width=bp_avail_sub(available_width, item_x_margin_sum),
                height=@geometry.AvailMinContent,
              ),
              InherentSize,
              Horizontal,
              // 和最终排版时传给子元素的一样（结果带缓存）
              if block_item_is_in_same_bfc(child) {
                Line(start=true, end=true)
              } else {
                Line(start=false, end=false)
              },
            )
        }
        let outer_width = @util.max_double(width, item.padding_border_sum.width) +
          item_x_margin_sum
        if outer_width > max_child_width {
          max_child_width = outer_width
        } else {
          ()
        }
      }
    }
  }
  max_child_width
}

///|
/// 逐个排文档流里的子元素（Taffy 的 `perform_final_layout_on_in_flow_children`，
/// 不含浮动）。横向自动宽度的子元素占满“容器内容宽度减去自己的横向外边距”，
/// 纵向按外边距折叠的规则从上往下排。绝对定位的子元素只记下它该在的纵向位置
/// （`abs_static_y`），等容器的大小定了再排。
///
/// 返回内容高度、可以和顶部外边距折叠的那组外边距、最后一组底部外边距、文档流里
/// 的子元素是不是都能被折叠穿过去，以及第一行基线（第一个有基线的流内子元素的，
/// 都没有时是 `None`）。
fn[C] block_perform_final_layout(
  view : ChicleView[C],
  node_id : NodeId,
  run_mode : RunMode,
  container_outer_width : Double,
  container_percentage_resolution_height : Double?,
  container_content_box_size : Size[Double?],
  resolved_content_box_inset : Rect[Double],
  own_margins_collapse_with_children : Line[Bool],
  abs_nodes : Array[NodeId],
  abs_static_y : Array[Double],
) -> (Double, (Double, Double), (Double, Double), Bool, Double?) raise ChicleError {
  let tree = view.tree
  let container_inner_width = @util.max_double(
    container_outer_width -
    resolved_content_box_inset.left -
    resolved_content_box_inset.right,
    0.0,
  )
  let inset_height_basis = bp_maybe_sub(
    container_percentage_resolution_height,
    resolved_content_box_inset.top + resolved_content_box_inset.bottom,
  )
  // 已经提交的纵向位置：上一个不能折叠穿过去的子元素的边框盒底部
  let mut committed_y_offset = resolved_content_box_inset.top
  let mut y_offset_for_absolute = resolved_content_box_inset.top
  let mut first_child_top_margin_set : (Double, Double) = (0.0, 0.0)
  let mut active_collapsible_margin_set : (Double, Double) = (0.0, 0.0)
  let mut is_collapsing_with_first_margin_set = true
  let mut first_baseline : Double? = None
  let mut all_in_flow_can_collapse_through = true
  let collapsible_child = Line(start=true, end=true)
  let uncollapsible_child = Line(start=false, end=false)
  for child_id in tree.children[node_id] {
    let child = tree.nodes[child_id]
    match (child.style.display, child.style.position) {
      (DisplayNone, _) => ()
      (_, PosAbsolute) => {
        abs_nodes.push(child_id)
        abs_static_y.push(y_offset_for_absolute)
      }
      _ => {
        let is_in_same_bfc = block_item_is_in_same_bfc(child)
        let margin_style = child.style.margin
        // `None` 是自动外边距
        let item_margin = Rect(
          left=bp_resolve(margin_style.left, Some(container_inner_width)),
          right=bp_resolve(margin_style.right, Some(container_inner_width)),
          top=bp_resolve(margin_style.top, Some(container_inner_width)),
          bottom=bp_resolve(margin_style.bottom, Some(container_inner_width)),
        )
        let item_non_auto_margin_top = item_margin.top.unwrap_or(0.0)
        let stretch_width = @util.max_double(
          container_inner_width -
          item_margin.left.unwrap_or(0.0) -
          item_margin.right.unwrap_or(0.0),
          0.0,
        )
        let mut y_margin_offset = 0.0
        if !is_in_same_bfc &&
          (
            !is_collapsing_with_first_margin_set ||
            !own_margins_collapse_with_children.start
          ) {
          y_margin_offset = collapse_state_value(
            collapse_state_add(
              active_collapsible_margin_set, item_non_auto_margin_top,
            ),
          )
        } else {
          ()
        }
        // 自动宽度占满一行，再按自己的最小最大尺寸夹取
        let item = block_item_style(child.style, container_content_box_size)
        let known_dimensions = bp_size_clamp(
          Size(
            width=match item.size.width {
              Some(w) => Some(w)
              None => Some(stretch_width)
            },
            height=item.size.height,
          ),
          item.min_size,
          item.max_size,
        )
        // 块级子元素拿到的可用宽度是容器的内容宽度，测量叶子是内容宽度减去自己的
        // 横向外边距（和 taffy 给它们的可用空间相同）。块级子元素和测量叶子拿到的
        // 可用高度是容器确定的内容高度：它们的百分比和 `position: relative` 的偏移
        // 按它算（taffy 的 parent_size）。flex、grid 子元素的见下面。
        let height_basis = match inset_height_basis {
          Some(h) => @geometry.AvailDefinite(h)
          None => @geometry.AvailMaxContent
        }
        let is_block_container = child.style.display is DisplayBlock &&
          tree.children[child_id].length() > 0
        let child_available = if is_block_container {
          Size(
            width=@geometry.AvailDefinite(container_inner_width),
            height=height_basis,
          )
        } else if tree.children[child_id].length() == 0 {
          Size(
            width=@geometry.AvailDefinite(stretch_width),
            height=height_basis,
          )
        } else {
          // flex、grid 子元素：已知的高度给成确定的可用空间，chicle 的 flex 据此认为
          // 高度是确定的尺寸，里面的百分比高度才按它算（taffy 用
          // `known_dimensions_are_definite` 表达这一点）；高度不确定时是最大内容高度，
          // 不会因此撑满容器
          Size(
            width=@geometry.AvailDefinite(stretch_width),
            height=match known_dimensions.height {
              Some(h) => @geometry.AvailDefinite(h)
              None => @geometry.AvailMaxContent
            },
          )
        }
        let child_inputs : LayoutInput = {
          run_mode,
          sizing_mode: InherentSize,
          axis: RequestedBoth,
          known_dimensions,
          parent_size: known_dimensions,
          available_space: child_available,
          vertical_margins_are_collapsible: if is_in_same_bfc {
            collapsible_child
          } else {
            uncollapsible_child
          },
        }
        // 同一个格式化上下文里的子元素，先按“自己的顶部外边距并进前面的那组外边距”
        // 估一个位置；它的子元素里还有能一起折叠的外边距时，排完再挪
        let estimated_y = if is_in_same_bfc {
          committed_y_offset +
          collapse_state_value(
            collapse_state_add(
              active_collapsible_margin_set, item_non_auto_margin_top,
            ),
          )
        } else {
          committed_y_offset + y_margin_offset
        }
        view.place_child(
          child_id,
          child_inputs,
          Point(
            x=resolved_content_box_inset.left + item_margin.left.unwrap_or(0.0),
            y=estimated_y,
          ),
          false,
        )
        let final_size = tree.nodes[child_id].unrounded_layout.size
        let top_margin_set = block_item_margin_set(
          block_item_reported_top(tree, child_id),
          item_margin.top,
        )
        let bottom_margin_set = block_item_margin_set(
          block_item_reported_bottom(tree, child_id),
          item_margin.bottom,
        )
        // 横向的自动外边距平分剩余空间（纵向上的自动外边距当作 0）
        let free_x_space = @util.max_double(
          stretch_width - final_size.width,
          0.0,
        )
        let auto_margin_count = (if item_margin.left is None { 1 } else { 0 }) +
          (if item_margin.right is None { 1 } else { 0 })
        let x_axis_auto_margin_size = if auto_margin_count > 0 {
          free_x_space / auto_margin_count.to_double()
        } else {
          0.0
        }
        let auto_margin_left = item_margin.left.unwrap_or(
          x_axis_auto_margin_size,
        )
        if is_in_same_bfc &&
          (
            !is_collapsing_with_first_margin_set ||
            !own_margins_collapse_with_children.start
          ) {
          y_margin_offset = collapse_state_value(
            collapse_state_merge(active_collapsible_margin_set, top_margin_set),
          )
        } else {
          ()
        }
        let location_y = committed_y_offset + y_margin_offset
        // `position: relative` 的偏移在子节点自己的布局里已经按它拿到的可用空间算过。
        // taffy 按容器的内容盒算，flex、grid 子元素拿到的可用空间不是它，这里补上
        // 差的那一点（测量叶子和块级子元素的可用空间就是它，差为 0）
        let inset = child.style.inset
        let inset_dx = relative_inset_offset(
          inset.left,
          inset.right,
          Some(container_inner_width),
          child_available.width,
        )
        let inset_dy = relative_inset_offset(
          inset.top,
          inset.bottom,
          inset_height_basis,
          child_available.height,
        )
        let dx = (if item_margin.left is None { auto_margin_left } else { 0.0 }) +
          inset_dx
        let dy = location_y - estimated_y + inset_dy
        if dx != 0.0 || dy != 0.0 {
          offset_layout(tree, child_id, dx, dy)
        } else {
          ()
        }
        if first_baseline is None {
          let baseline = block_child_first_baseline(tree, child_id)
          match baseline {
            Some(b) => first_baseline = Some(location_y + inset_dy + b)
            None => ()
          }
        } else {
          ()
        }
        let can_be_collapsed_through = block_item_can_collapse_through(
          tree, child_id,
        )
        all_in_flow_can_collapse_through = all_in_flow_can_collapse_through &&
          can_be_collapsed_through
        if is_collapsing_with_first_margin_set {
          if can_be_collapsed_through {
            first_child_top_margin_set = collapse_state_merge(
              collapse_state_merge(first_child_top_margin_set, top_margin_set),
              bottom_margin_set,
            )
          } else {
            first_child_top_margin_set = collapse_state_merge(
              first_child_top_margin_set, top_margin_set,
            )
            is_collapsing_with_first_margin_set = false
          }
        } else {
          ()
        }
        if can_be_collapsed_through {
          active_collapsible_margin_set = collapse_state_merge(
            collapse_state_merge(active_collapsible_margin_set, top_margin_set),
            bottom_margin_set,
          )
          y_offset_for_absolute = committed_y_offset +
            final_size.height +
            y_margin_offset
        } else {
          committed_y_offset = location_y + final_size.height
          active_collapsible_margin_set = bottom_margin_set
          y_offset_for_absolute = committed_y_offset +
            collapse_state_value(active_collapsible_margin_set)
        }
      }
    }
  }
  let bottom_y_margin_offset = if own_margins_collapse_with_children.end {
    0.0
  } else {
    collapse_state_value(active_collapsible_margin_set)
  }
  committed_y_offset = committed_y_offset +
    resolved_content_box_inset.bottom +
    bottom_y_margin_offset
  (
    @util.max_double(committed_y_offset, 0.0),
    first_child_top_margin_set,
    active_collapsible_margin_set,
    all_in_flow_can_collapse_through,
    first_baseline,
  )
}

///|
/// `position: relative` 的偏移在一根轴上还差多少：子节点自己的布局已经按它拿到的
/// 可用空间 `applied_basis` 挪过，taffy 是按基数 `basis`（容器的内容盒）算的，
/// 返回两者之差。先给的那边优先，否则是另一边的相反数。
fn relative_inset_offset(
  start : Dimension,
  end : Dimension,
  basis : Double?,
  applied_basis : AvailableSpace,
) -> Double {
  let taffy = match bp_resolve(start, basis) {
    Some(v) => v
    None =>
      match bp_resolve(end, basis) {
        Some(v) => -v
        None => 0.0
      }
  }
  let applied = match @util.resolve_optional_dimension(start, applied_basis) {
    Some(v) => v
    None =>
      match @util.resolve_optional_dimension(end, applied_basis) {
        Some(v) => -v
        None => 0.0
      }
  }
  taffy - applied
}

///|
/// 流内子元素报上来的第一行基线（Taffy `perform_final_layout_on_in_flow_children`
/// 里的 `child_baseline`）：块级和 grid 容器记着它们自己的；flex 容器第一行里有按
/// 基线对齐的子项时才有；测量叶子没有。滚动容器总有一行基线：没有就取边框盒的
/// 高度，再夹到边框盒里。
fn[C] block_child_first_baseline(
  tree : ChicleTree[C],
  child_id : NodeId,
) -> Double? raise ChicleError {
  let child = tree.nodes[child_id]
  if tree.children[child_id].length() == 0 {
    return None
  }
  let baseline = match child.style.display {
    DisplayBlock | DisplayGrid => child.first_baselines.x
    _ =>
      if flex_first_line_has_baseline_item(tree, child_id) {
        Some(baseline_offset_y(tree, child_id))
      } else {
        None
      }
  }
  match child.style.overflow.y {
    OverflowHidden | OverflowScroll => {
      let height = child.unrounded_layout.size.height
      Some(
        @util.max_double(
          @util.min_double(baseline.unwrap_or(height), height),
          0.0,
        ),
      )
    }
    _ => baseline
  }
}

///|
/// flex 容器的第一行里有没有按基线对齐的流内子项。换行容器里后面的行不提供基线。
fn[C] flex_first_line_has_baseline_item(
  tree : ChicleTree[C],
  node_id : NodeId,
) -> Bool {
  let container = tree.nodes[node_id]
  let default_align = container.style.align_items.unwrap_or(ItemsStretch)
  let mut first_line_top : Double? = None
  for child_id in tree.children[node_id] {
    let child = tree.nodes[child_id]
    match (child.style.display, child.style.position) {
      (DisplayNone, _) | (_, PosAbsolute) => ()
      _ => {
        let top = child.unrounded_layout.location.y
        first_line_top = match first_line_top {
          Some(t) => Some(@util.min_double(t, top))
          None => Some(top)
        }
      }
    }
  }
  match first_line_top {
    None => false
    Some(line_top) => {
      for child_id in tree.children[node_id] {
        let child = tree.nodes[child_id]
        match (child.style.display, child.style.position) {
          (DisplayNone, _) | (_, PosAbsolute) => ()
          _ => {
            let align = child.style.align_self.unwrap_or(default_align)
            if align is ItemsBaseline &&
              @util.abs_double(child.unrounded_layout.location.y - line_top) <
              0.0001 {
              return true
            } else {
              ()
            }
          }
        }
      }
      false
    }
  }
}
