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
  // 自己的百分比按父节点的尺寸解析（Taffy 的 `parent_size`），可用空间只是排进去的约束。
  // 外边距、内边距、边框的四边都按父节点的宽度，不确定时按 0
  let parent_size = inputs.parent_size
  let basis_width = parent_width_basis(parent_size)
  let own_margin = node.margin_memo.resolve(style.margin, basis_width)
  // 块级父元素和 flex 父元素传下来的可用宽度都是父节点的内容宽度（不含本节点自己的
  // 横向外边距），百分比按它算
  let parent_width = parent_size.width
  let padding = node.padding_memo.resolve(style.padding, basis_width)
  let border = node.border_memo.resolve(style.border, basis_width)
  let padding_border_width = padding.left +
    padding.right +
    border.left +
    border.right
  let padding_border_height = padding.top +
    padding.bottom +
    border.top +
    border.bottom
  // 尺寸和上下限按父节点的尺寸解析，只给了宽高之一时按宽高比补出另一维
  // （`bp_size_apply_ar`，两个方向分开算）
  let min_width = bp_resolve_width_ar(style.min_size, parent_size, aspect_ratio)
  let min_height = bp_resolve_height_ar(
    style.min_size,
    parent_size,
    aspect_ratio,
  )
  let max_width = bp_resolve_width_ar(style.max_size, parent_size, aspect_ratio)
  let max_height = bp_resolve_height_ar(
    style.max_size,
    parent_size,
    aspect_ratio,
  )
  let style_width = bp_resolve_width_ar(style.size, parent_size, aspect_ratio)
  let style_height = bp_resolve_height_ar(style.size, parent_size, aspect_ratio)
  // 求内容尺寸（`ContentSize`）时不看自己的尺寸，只有已知尺寸算数（Taffy 的
  // `compute_block_layout`）：flex 子项的基准尺寸和自动最小尺寸才会按内容量
  let content_sizing = inputs.sizing_mode is ContentSize
  let known_width = bp_known_dimension(
    inputs.known_dimensions.width,
    min_width,
    max_width,
    if content_sizing {
      None
    } else {
      bp_opt_clamp(style_width, min_width, max_width)
    },
    padding_border_width,
  )
  let known_height = bp_known_dimension(
    inputs.known_dimensions.height,
    min_height,
    max_height,
    if content_sizing {
      None
    } else {
      bp_opt_clamp(style_height, min_height, max_height)
    },
    padding_border_height,
  )

  let scrollbar_w = style.scrollbar_width
  // `overflow: scroll` 在边框盒里给滚动条留出位置：纵向滚动条占右侧，横向的占底部
  let scrollbar_gutter_left = 0.0
  let scrollbar_gutter_top = 0.0
  let scrollbar_gutter_right = if style.overflow.y is OverflowScroll {
    scrollbar_w
  } else {
    0.0
  }
  let scrollbar_gutter_bottom = if style.overflow.x is OverflowScroll {
    scrollbar_w
  } else {
    0.0
  }
  let inset_left = padding.left + border.left + scrollbar_gutter_left
  let inset_right = padding.right + border.right + scrollbar_gutter_right
  let inset_top = padding.top + border.top + scrollbar_gutter_top
  let inset_bottom = padding.bottom + border.bottom + scrollbar_gutter_bottom
  // 已知尺寸只给了宽高之一时按宽高比补出另一维，再按上下限夹取
  // （`bp_size_or(known, bp_size_clamp(bp_size_apply_ar(known)))`）
  let known_dimensions_width = match known_width {
    Some(_) => known_width
    None =>
      match (aspect_ratio, known_height) {
        (Some(r), Some(h)) => Some(clamp_f(h * r, min_width, max_width))
        _ => None
      }
  }
  let known_dimensions_height = match known_height {
    Some(_) => known_height
    None =>
      match (aspect_ratio, known_width) {
        (Some(r), Some(w)) => Some(clamp_f(w / r, min_height, max_height))
        _ => None
      }
  }
  // 已知高度算不算确定的尺寸（Taffy 的 `known_dimensions_are_definite`）：块级
  // 父节点和布局根给的、自己尺寸给出的都是；flex 父节点给的只有可用空间在这一维是
  // 确定值时才算。算确定的尺寸时，里面的百分比高度才能按它算
  let known_height_definite = inputs.known_dimensions_are_definite.height ||
    inputs.known_dimensions.height is None
  let percentage_basis_height = if known_height_definite {
    known_dimensions_height
  } else {
    None
  }
  let container_content_box_size = Size(
    width=bp_maybe_sub(known_dimensions_width, inset_left + inset_right),
    height=bp_maybe_sub(percentage_basis_height, inset_top + inset_bottom),
  )
  let children_margins_adjoin_start = collapsible.start &&
    !establishes_new_bfc &&
    !is_out_of_flow &&
    padding.top == 0.0 &&
    border.top == 0.0
  let children_margins_adjoin_end = collapsible.end &&
    !establishes_new_bfc &&
    !is_out_of_flow &&
    padding.bottom == 0.0 &&
    border.bottom == 0.0
  let own_margins_collapse_start = children_margins_adjoin_start
  let own_margins_collapse_end = children_margins_adjoin_end &&
    style_height is None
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
    match (known_dimensions_width, known_dimensions_height) {
      (Some(w), Some(h)) => {
        block_finish(node, w, h)
        return
      }
      _ => ()
    }
  }

  let horiz_inset = inset_left + inset_right
  let container_outer_width = match known_dimensions_width {
    Some(w) => w
    None => {
      let available_width = bp_avail_sub(available.width, horiz_inset)
      let intrinsic_width = block_content_based_width(
          view, node_id, container_content_box_size, available_width,
        ) +
        horiz_inset
      @util.max_double(
        clamp_f(intrinsic_width, min_width, max_width),
        padding_border_width,
      )
    }
  }
  if run_mode is ComputeSize {
    match known_dimensions_height {
      Some(h) => {
        block_finish(node, container_outer_width, h)
        return
      }
      None => ()
    }
  }

  // 高度不确定时，求尺寸的这一遍不看自己的高度和最小高度，它们也就不能给子元素
  // 的百分比当基数
  let container_percentage_resolution_height = match percentage_basis_height {
    Some(_) => percentage_basis_height
    None =>
      if inputs.sizing_mode is InherentSize {
        bp_opt_max(style_height, min_height)
      } else {
        None
      }
  }
  let percentage_resolution_width = parent_width.unwrap_or(
    container_outer_width,
  )
  let resolved_padding = rect_width_basis_reusing(
    style.padding,
    percentage_resolution_width,
    padding,
  )
  let resolved_border = rect_width_basis_reusing(
    style.border,
    percentage_resolution_width,
    border,
  )
  let resolved_content_box_inset = Rect(
    left=resolved_padding.left + resolved_border.left + scrollbar_gutter_left,
    right=resolved_padding.right +
      resolved_border.right +
      scrollbar_gutter_right,
    top=resolved_padding.top + resolved_border.top + scrollbar_gutter_top,
    bottom=resolved_padding.bottom +
      resolved_border.bottom +
      scrollbar_gutter_bottom,
  )
  let abs_nodes : Array[NodeId] = []
  let abs_static_y : Array[Double] = []
  let flow = block_perform_final_layout(
    view, node_id, run_mode, container_outer_width, container_percentage_resolution_height,
    container_content_box_size, resolved_content_box_inset, own_margins_collapse_start,
    own_margins_collapse_end, abs_nodes, abs_static_y,
  )
  let intrinsic_outer_height = flow.content_height
  let container_outer_height = @util.max_double(
    match known_dimensions_height {
      Some(h) => h
      None => clamp_f(intrinsic_outer_height, min_height, max_height)
    },
    padding_border_height,
  )
  // 最小高度撑起了整个高度时，最后一个子元素的底部外边距不再折叠到外面
  let height_constrained_by_min_height = match min_height {
    Some(h) => h > 0.0 && h >= container_outer_height
    None => false
  }
  let mut first_baseline = flow.first_baseline
  let own_bottom_margin_collapses_with_children = own_margins_collapse_end &&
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
    flow.all_in_flow_can_collapse_through
  // 第一条基线记在竖直方向上（Taffy 的 `Baselines::from_first`），flex 父节点从这里读
  node.first_baselines = if first_baseline is None {
    no_first_baselines
  } else {
    Point(x=None, y=first_baseline)
  }
  // 和子元素折叠时报子元素的那一组外边距，否则报只含自己外边距的一组（Taffy 的
  // `CollapsibleMarginSet::from_margin`）
  block_set_margin_state(
    node,
    if own_margins_collapse_start {
      flow.first_top_max_pos
    } else {
      collapse_pos_add(0.0, own_margin.top)
    },
    if own_margins_collapse_start {
      flow.first_top_min_neg
    } else {
      collapse_neg_add(0.0, own_margin.top)
    },
    if own_bottom_margin_collapses_with_children {
      flow.last_bottom_max_pos
    } else {
      collapse_pos_add(0.0, own_margin.bottom)
    },
    if own_bottom_margin_collapses_with_children {
      flow.last_bottom_min_neg
    } else {
      collapse_neg_add(0.0, own_margin.bottom)
    },
    can_be_collapsed_through,
  )
  node.store_own_layout(
    container_outer_width, container_outer_height, 0.0, 0.0, 0.0, 0.0, zero_rect,
    zero_rect,
  )
  if run_mode is ComputeSize {
    return
  }
  // 没有绝对定位的子元素时 `compute_block_absolute_children` 什么都不做
  if abs_nodes.length() > 0 {
    compute_block_absolute_children(
      view,
      node_id,
      abs_nodes,
      abs_static_y,
      container_outer_width,
      container_outer_height,
      resolved_border,
      Rect(
        top=scrollbar_gutter_top,
        left=scrollbar_gutter_left,
        right=scrollbar_gutter_right,
        bottom=scrollbar_gutter_bottom,
      ),
      resolved_content_box_inset,
    )
  }
  for child_id in tree.children[node_id] {
    if tree.nodes[child_id].style.display is DisplayNone {
      compute_hidden_layout(tree, child_id)
    } else {
      ()
    }
  }
}

///|
/// 宽高都知道、只求尺寸时直接定下尺寸：没有基线，外边距都报 0，不能被折叠穿过去
fn block_finish(node : NodeData, width : Double, height : Double) -> Unit {
  node.first_baselines = no_first_baselines
  node.store_own_layout(width, height, 0.0, 0.0, 0.0, 0.0, zero_rect, zero_rect)
  block_set_margin_state(node, 0.0, 0.0, 0.0, 0.0, false)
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
  // 子元素的内边距、边框按容器内容盒的宽度算，外边距按可用宽度算，不确定时都按 0
  let inner_basis = parent_width_basis(node_inner_size)
  let margin_basis = match available_width {
    @geometry.AvailDefinite(v) => v
    _ => 0.0
  }
  let mut max_child_width = 0.0
  for child_id in tree.children[node_id] {
    let child = tree.nodes[child_id]
    match (child.style.display, child.style.position) {
      (DisplayNone, _) | (_, PosAbsolute) => ()
      _ => {
        let child_style = child.style
        let ratio = child_style.aspect_ratio
        // 子元素的尺寸按容器的内容盒解析，再按上下限夹取（Taffy 的 `generate_item_list`）
        let known_width = bp_opt_clamp(
          bp_resolve_width_ar(child_style.size, node_inner_size, ratio),
          bp_resolve_width_ar(child_style.min_size, node_inner_size, ratio),
          bp_resolve_width_ar(child_style.max_size, node_inner_size, ratio),
        )
        let margin = child_style.margin
        let item_x_margin_sum = @util.resolve_dimension_width_basis(
            margin.left,
            margin_basis,
          ) +
          @util.resolve_dimension_width_basis(margin.right, margin_basis)
        let width = match known_width {
          Some(w) => w
          None => {
            let known_height = bp_opt_clamp(
              bp_resolve_height_ar(child_style.size, node_inner_size, ratio),
              bp_resolve_height_ar(child_style.min_size, node_inner_size, ratio),
              bp_resolve_height_ar(child_style.max_size, node_inner_size, ratio),
            )
            view.measure_child_size(
              child_id,
              if known_height is None {
                no_known_dimensions
              } else {
                Size(width=None, height=known_height)
              },
              no_known_dimensions,
              Size(
                width=bp_avail_sub(available_width, item_x_margin_sum),
                height=@geometry.AvailMinContent,
              ),
              InherentSize,
              Horizontal,
              // 和最终排版时传给子元素的一样（结果带缓存）
              if block_item_is_in_same_bfc(child) {
                collapsible_margins
              } else {
                no_collapse_margins
              },
            )
          }
        }
        let padding = child.padding_memo.resolve(
          child_style.padding,
          inner_basis,
        )
        let border = child.border_memo.resolve(child_style.border, inner_basis)
        let padding_border_width = padding.left +
          padding.right +
          border.left +
          border.right
        let outer_width = @util.max_double(width, padding_border_width) +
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
/// 文档流里的子元素排完以后报给容器的结果（`block_perform_final_layout` 的返回值）
priv struct BlockFlowResult {
  /// 内容高度（含上下的内边距、边框和滚动条槽）
  content_height : Double
  /// 可以和容器顶部外边距折叠的那组外边距（最大正值、最小负值）
  first_top_max_pos : Double
  first_top_min_neg : Double
  /// 最后一组底部外边距
  last_bottom_max_pos : Double
  last_bottom_min_neg : Double
  /// 文档流里的子元素是不是都能被折叠穿过去
  all_in_flow_can_collapse_through : Bool
  /// 第一行基线：第一个有基线的流内子元素的，都没有时是 `None`
  first_baseline : Double?
}

///|
/// 逐个排文档流里的子元素（Taffy 的 `perform_final_layout_on_in_flow_children`，
/// 不含浮动）。横向自动宽度的子元素占满“容器内容宽度减去自己的横向外边距”，
/// 纵向按外边距折叠的规则从上往下排。绝对定位的子元素只记下它该在的纵向位置
/// （`abs_static_y`），等容器的大小定了再排。
///
/// 可以折叠的一组外边距用（最大正值，最小负值）两个数表示（Taffy 的
/// `CollapsibleMarginSet`），见 `collapse_pos_add`、`collapse_merge_pos`。
fn[C] block_perform_final_layout(
  view : ChicleView[C],
  node_id : NodeId,
  run_mode : RunMode,
  container_outer_width : Double,
  container_percentage_resolution_height : Double?,
  container_content_box_size : Size[Double?],
  resolved_content_box_inset : Rect[Double],
  own_margins_collapse_start : Bool,
  own_margins_collapse_end : Bool,
  abs_nodes : Array[NodeId],
  abs_static_y : Array[Double],
) -> BlockFlowResult raise ChicleError {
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
  // 子元素的百分比和 `position: relative` 的偏移按容器的内容盒算，每个子元素都一样
  let child_parent_size = Size(
    width=Some(container_inner_width),
    height=inset_height_basis,
  )
  // 已经提交的纵向位置：上一个不能折叠穿过去的子元素的边框盒底部
  let mut committed_y_offset = resolved_content_box_inset.top
  let mut y_offset_for_absolute = resolved_content_box_inset.top
  let mut first_top_max_pos = 0.0
  let mut first_top_min_neg = 0.0
  let mut active_max_pos = 0.0
  let mut active_min_neg = 0.0
  let mut is_collapsing_with_first_margin_set = true
  let mut first_baseline : Double? = None
  let mut all_in_flow_can_collapse_through = true
  for child_id in tree.children[node_id] {
    let child = tree.nodes[child_id]
    match (child.style.display, child.style.position) {
      (DisplayNone, _) => ()
      (_, PosAbsolute) => {
        abs_nodes.push(child_id)
        abs_static_y.push(y_offset_for_absolute)
      }
      _ => {
        let child_style = child.style
        let is_in_same_bfc = block_item_is_in_same_bfc(child)
        // 外边距按容器的内容宽度解析；auto（`bp_resolve` 为 `None`）的当作 0，横向
        // 的 auto 外边距之后平分剩余空间
        let margin_style = child_style.margin
        let margin_left_auto = !bp_resolves(margin_style.left)
        let margin_right_auto = !bp_resolves(margin_style.right)
        let margin_left = bp_resolved_or_zero(
          margin_style.left,
          container_inner_width,
        )
        let margin_right = bp_resolved_or_zero(
          margin_style.right,
          container_inner_width,
        )
        let margin_top = bp_resolved_or_zero(
          margin_style.top,
          container_inner_width,
        )
        let margin_bottom = bp_resolved_or_zero(
          margin_style.bottom,
          container_inner_width,
        )
        let stretch_width = @util.max_double(
          container_inner_width - margin_left - margin_right,
          0.0,
        )
        let mut y_margin_offset = 0.0
        if !is_in_same_bfc &&
          (!is_collapsing_with_first_margin_set || !own_margins_collapse_start) {
          y_margin_offset = collapse_pos_add(active_max_pos, margin_top) +
            collapse_neg_add(active_min_neg, margin_top)
        } else {
          ()
        }
        // 自动宽度占满一行，再按自己的最小最大尺寸夹取。尺寸按容器的内容盒解析
        // （Taffy 的 `generate_item_list`）
        let ratio = child_style.aspect_ratio
        let known_dimensions = Size(
          width=Some(
            clamp_f(
              bp_resolve_width_ar(
                child_style.size,
                container_content_box_size,
                ratio,
              ).unwrap_or(stretch_width),
              bp_resolve_width_ar(
                child_style.min_size,
                container_content_box_size,
                ratio,
              ),
              bp_resolve_width_ar(
                child_style.max_size,
                container_content_box_size,
                ratio,
              ),
            ),
          ),
          height=bp_opt_clamp(
            bp_resolve_height_ar(
              child_style.size,
              container_content_box_size,
              ratio,
            ),
            bp_resolve_height_ar(
              child_style.min_size,
              container_content_box_size,
              ratio,
            ),
            bp_resolve_height_ar(
              child_style.max_size,
              container_content_box_size,
              ratio,
            ),
          ),
        )
        // 子元素拿到的可用宽度是去掉自己横向外边距的容器内容宽度；可用高度在块级流里
        // 总是不定的（最大内容），和 Taffy `block.rs` 相同。百分比和
        // `position: relative` 的偏移按 `parent_size`（容器确定的内容高度）算
        let child_inputs : LayoutInput = {
          run_mode,
          sizing_mode: InherentSize,
          axis: RequestedBoth,
          known_dimensions,
          parent_size: child_parent_size,
          known_dimensions_are_definite: all_definite,
          available_space: Size(
            width=@geometry.AvailDefinite(stretch_width),
            height=@geometry.AvailMaxContent,
          ),
          vertical_margins_are_collapsible: if is_in_same_bfc {
            collapsible_margins
          } else {
            no_collapse_margins
          },
        }
        // 同一个格式化上下文里的子元素，先按“自己的顶部外边距并进前面的那组外边距”
        // 估一个位置；它的子元素里还有能一起折叠的外边距时，排完再挪
        let estimated_y = if is_in_same_bfc {
          committed_y_offset +
          (
            collapse_pos_add(active_max_pos, margin_top) +
            collapse_neg_add(active_min_neg, margin_top)
          )
        } else {
          committed_y_offset + y_margin_offset
        }
        view.place_child(
          child_id,
          child_inputs,
          Point(x=resolved_content_box_inset.left + margin_left, y=estimated_y),
          false,
        )
        let final_size = child.unrounded_layout.size
        // 子元素报上来的外边距：块级容器报它和子元素折叠后的结果，其余节点报 0，
        // 再并上它自己的
        let reports_margins = child_style.display is DisplayBlock &&
          tree.children[child_id].length() > 0
        let top_max_pos = collapse_pos_add(
          if reports_margins {
            child.effective_margin_top_max_pos
          } else {
            0.0
          },
          margin_top,
        )
        let top_min_neg = collapse_neg_add(
          if reports_margins {
            child.effective_margin_top_min_neg
          } else {
            0.0
          },
          margin_top,
        )
        let bottom_max_pos = collapse_pos_add(
          if reports_margins {
            child.effective_margin_bottom_max_pos
          } else {
            0.0
          },
          margin_bottom,
        )
        let bottom_min_neg = collapse_neg_add(
          if reports_margins {
            child.effective_margin_bottom_min_neg
          } else {
            0.0
          },
          margin_bottom,
        )
        // 横向的自动外边距平分剩余空间（纵向上的自动外边距当作 0）
        let free_x_space = @util.max_double(
          stretch_width - final_size.width,
          0.0,
        )
        let auto_margin_count = (if margin_left_auto { 1 } else { 0 }) +
          (if margin_right_auto { 1 } else { 0 })
        let x_axis_auto_margin_size = if auto_margin_count > 0 {
          free_x_space / auto_margin_count.to_double()
        } else {
          0.0
        }
        if is_in_same_bfc &&
          (!is_collapsing_with_first_margin_set || !own_margins_collapse_start) {
          y_margin_offset = collapse_merge_pos(active_max_pos, top_max_pos) +
            collapse_merge_neg(active_min_neg, top_min_neg)
        } else {
          ()
        }
        let location_y = committed_y_offset + y_margin_offset
        // `position: relative` 的偏移在子节点自己的布局里已经按 `parent_size`（容器的
        // 内容盒）加上了，和 Taffy 的基准相同，这里只挪横向自动外边距和折叠后的位置
        let dx = if margin_left_auto { x_axis_auto_margin_size } else { 0.0 }
        let dy = location_y - estimated_y
        if dx != 0.0 || dy != 0.0 {
          offset_layout(tree, child_id, dx, dy)
        } else {
          ()
        }
        if first_baseline is None {
          let baseline = block_child_first_baseline(tree, child_id)
          match baseline {
            Some(b) => {
              // Taffy 的子元素位置含 `position: relative` 的偏移，基线跟着挪
              let relative_dy = if child_style.position is PosRelative {
                match bp_resolve(child_style.inset.top, inset_height_basis) {
                  Some(v) => v
                  None =>
                    match
                      bp_resolve(child_style.inset.bottom, inset_height_basis) {
                      Some(v) => -v
                      None => 0.0
                    }
                }
              } else {
                0.0
              }
              first_baseline = Some(location_y + relative_dy + b)
            }
            None => ()
          }
        } else {
          ()
        }
        let can_be_collapsed_through = child.margins_can_collapse_through
        all_in_flow_can_collapse_through = all_in_flow_can_collapse_through &&
          can_be_collapsed_through
        if is_collapsing_with_first_margin_set {
          if can_be_collapsed_through {
            first_top_max_pos = collapse_merge_pos(
              collapse_merge_pos(first_top_max_pos, top_max_pos),
              bottom_max_pos,
            )
            first_top_min_neg = collapse_merge_neg(
              collapse_merge_neg(first_top_min_neg, top_min_neg),
              bottom_min_neg,
            )
          } else {
            first_top_max_pos = collapse_merge_pos(
              first_top_max_pos, top_max_pos,
            )
            first_top_min_neg = collapse_merge_neg(
              first_top_min_neg, top_min_neg,
            )
            is_collapsing_with_first_margin_set = false
          }
        } else {
          ()
        }
        if can_be_collapsed_through {
          active_max_pos = collapse_merge_pos(
            collapse_merge_pos(active_max_pos, top_max_pos),
            bottom_max_pos,
          )
          active_min_neg = collapse_merge_neg(
            collapse_merge_neg(active_min_neg, top_min_neg),
            bottom_min_neg,
          )
          y_offset_for_absolute = committed_y_offset +
            final_size.height +
            y_margin_offset
        } else {
          committed_y_offset = location_y + final_size.height
          active_max_pos = bottom_max_pos
          active_min_neg = bottom_min_neg
          y_offset_for_absolute = committed_y_offset +
            (active_max_pos + active_min_neg)
        }
      }
    }
  }
  let bottom_y_margin_offset = if own_margins_collapse_end {
    0.0
  } else {
    active_max_pos + active_min_neg
  }
  committed_y_offset = committed_y_offset +
    resolved_content_box_inset.bottom +
    bottom_y_margin_offset
  {
    content_height: @util.max_double(committed_y_offset, 0.0),
    first_top_max_pos,
    first_top_min_neg,
    last_bottom_max_pos: active_max_pos,
    last_bottom_min_neg: active_min_neg,
    all_in_flow_can_collapse_through,
    first_baseline,
  }
}

///|
/// 流内子元素报上来的第一行基线（Taffy `perform_final_layout_on_in_flow_children`
/// 里的 `child_baseline`，即子元素布局结果的 `baselines.first`）：容器（块级、flex、
/// grid）报它们排完记下的那一个，flex 容器只要第一行有子项就有；叶子没有。滚动
/// 容器总有一行基线：没有就取边框盒的高度，再夹到边框盒里。
fn[C] block_child_first_baseline(
  tree : ChicleTree[C],
  child_id : NodeId,
) -> Double? {
  let child = tree.nodes[child_id]
  if tree.children[child_id].length() == 0 {
    return None
  }
  let baseline = child.first_baselines.y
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
