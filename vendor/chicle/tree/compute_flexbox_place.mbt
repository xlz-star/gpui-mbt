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

// flex 布局里对齐和摆放的几步：Taffy 0.15.0 `compute/flexbox.rs` 的
// `distribute_remaining_free_space` 到 `final_layout_pass`。

///|
/// 分主轴上剩下的空间（Taffy 的 `distribute_remaining_free_space`，CSS Flexbox §9.5）：
/// 剩余空间是正的、这一行又有主轴上的 auto 外边距时，平分给它们；否则按
/// `justify-content` 定每个子项相对它自然位置的主轴偏移。
fn fx_distribute_remaining_free_space(
  flex_lines : Array[FlexLine],
  constants : FlexConstants,
) -> Unit {
  let dir = constants.dir
  let gap = fx_size_main(constants.gap, dir)
  for line in flex_lines {
    let items = line.items
    let num_items = items.length()
    let total_main_axis_gap = fx_sum_axis_gaps(gap, num_items)
    let mut used_space = total_main_axis_gap
    let mut num_auto_margins = 0
    for child in items {
      used_space = used_space + child.outer_target_main(dir)
      if fx_rect_main_start(child.margin_is_auto, dir) {
        num_auto_margins = num_auto_margins + 1
      }
      if fx_rect_main_end(child.margin_is_auto, dir) {
        num_auto_margins = num_auto_margins + 1
      }
    }
    let mut free_space = constants.inner_container_main(dir) - used_space
    if free_space > 0.0 && num_auto_margins > 0 {
      let margin = free_space / num_auto_margins.to_double()
      for child in items {
        if fx_rect_main_start(child.margin_is_auto, dir) {
          if dir.is_row {
            child.margin = { ..child.margin, left: margin, }
          } else {
            child.margin = { ..child.margin, top: margin, }
          }
        }
        if fx_rect_main_end(child.margin_is_auto, dir) {
          if dir.is_row {
            child.margin = { ..child.margin, right: margin, }
          } else {
            child.margin = { ..child.margin, bottom: margin, }
          }
        }
      }
      // auto 外边距吃掉了全部剩余空间，`justify-content` 没有空间可分
      free_space = 0.0
    }

    let layout_reverse = dir.is_reverse
    let justify_content_mode = fx_apply_alignment_fallback(
      free_space,
      num_items,
      constants.justify_content,
    )
    for i in 0..<num_items {
      // 反向排布时，从主轴的终点起数
      let child = if layout_reverse {
        items[num_items - 1 - i]
      } else {
        items[i]
      }
      child.offset_main = fx_compute_alignment_offset(
        free_space,
        num_items,
        gap,
        justify_content_mode,
        layout_reverse,
        i == 0,
      )
    }
  }
}

///|
/// 解交叉轴上的 auto 外边距（Taffy 的 `resolve_cross_axis_auto_margins`，CSS Flexbox
/// §9.6）：子项的边框盒比行的交叉轴尺寸小时，差的部分给 auto 外边距（两边都 auto 时
/// 平分，可以是负的）；没有 auto 外边距的子项按 `align-self` 取交叉轴偏移。
fn fx_resolve_cross_axis_auto_margins(
  flex_lines : Array[FlexLine],
  constants : FlexConstants,
) -> Unit {
  let dir = constants.dir
  for line in flex_lines {
    let line_cross_size = line.cross_size
    let mut max_baseline = 0.0
    let mut max_baseline_to_bottom_distance = 0.0
    for child in line.items {
      max_baseline = fx_maxf(max_baseline, child.baseline)
      if fx_item_participates_in_baseline(child, dir) {
        max_baseline_to_bottom_distance = fx_maxf(
          max_baseline_to_bottom_distance,
          child.outer_target_cross(dir) - child.baseline,
        )
      }
    }
    for child in line.items {
      let free_space = line_cross_size - child.outer_target_cross(dir)
      let start_auto = fx_rect_cross_start(child.margin_is_auto, dir)
      let end_auto = fx_rect_cross_end(child.margin_is_auto, dir)
      if start_auto && end_auto {
        if dir.is_row {
          child.margin = {
            ..child.margin,
            top: free_space / 2.0,
            bottom: free_space / 2.0,
          }
        } else {
          child.margin = {
            ..child.margin,
            left: free_space / 2.0,
            right: free_space / 2.0,
          }
        }
      } else if start_auto {
        if dir.is_row {
          child.margin = { ..child.margin, top: free_space, }
        } else {
          child.margin = { ..child.margin, left: free_space, }
        }
      } else if end_auto {
        if dir.is_row {
          child.margin = { ..child.margin, bottom: free_space, }
        } else {
          child.margin = { ..child.margin, right: free_space, }
        }
      } else {
        child.offset_cross = fx_align_flex_items_along_cross_axis(
          child, constants, free_space, max_baseline, max_baseline_to_bottom_distance,
        )
      }
    }
  }
}

///|
/// 子项按 `align-self` 在行的交叉轴上的偏移（Taffy 的
/// `align_flex_items_along_cross_axis`）。基线对齐：横向容器里让各子项的基线对齐，
/// `wrap-reverse` 时基线那一边贴着行的交叉轴起点。
fn fx_align_flex_items_along_cross_axis(
  child : FlexItem,
  constants : FlexConstants,
  free_space : Double,
  max_baseline : Double,
  max_baseline_to_bottom_distance : Double,
) -> Double {
  match child.align_self {
    ItemsStart => 0.0
    ItemsFlexStart => if constants.is_wrap_reverse { free_space } else { 0.0 }
    ItemsEnd => free_space
    ItemsFlexEnd => if constants.is_wrap_reverse { 0.0 } else { free_space }
    ItemsCenter => free_space / 2.0
    ItemsBaseline =>
      if constants.dir.is_row {
        if constants.is_wrap_reverse {
          let line_cross_size = free_space +
            child.outer_target_cross(constants.dir)
          line_cross_size - max_baseline_to_bottom_distance - child.baseline
        } else {
          max_baseline - child.baseline
        }
      } else if constants.is_wrap_reverse {
        // 纵向容器里基线对齐当作 `flex-start`
        free_space
      } else {
        0.0
      }
    ItemsStretch => if constants.is_wrap_reverse { free_space } else { 0.0 }
  }
}

///|
/// 定容器用着的交叉轴尺寸（Taffy 的 `determine_container_cross_size`，CSS Flexbox §9.6 的
/// 第 15 步）：样式给了就是它，否则是各行交叉轴尺寸加间距的和；都按容器的上下限夹取。
/// 返回各行交叉轴尺寸（不含间距）的和。
fn fx_determine_container_cross_size(
  flex_lines : Array[FlexLine],
  node_size : Size[Double?],
  constants : FlexConstants,
) -> Double {
  let dir = constants.dir
  let total_cross_axis_gap = fx_sum_axis_gaps(
    fx_size_cross(constants.gap, dir),
    flex_lines.length(),
  )
  let mut total_line_cross_size = 0.0
  for line in flex_lines {
    total_line_cross_size = total_line_cross_size + line.cross_size
  }
  let padding_border_sum = fx_rect_cross_sum(constants.content_box_inset, dir)
  let cross_scrollbar_gutter = fx_point_cross(constants.scrollbar_gutter, dir)
  let outer_container_size = match fx_size_cross(node_size, dir) {
    Some(v) => v
    None => total_line_cross_size + total_cross_axis_gap + padding_border_sum
  }
  let outer_container_size = fx_clamp(
    outer_container_size,
    fx_size_cross(constants.min_size, dir),
    fx_size_cross(constants.max_size, dir),
  )
  let outer_container_size = fx_maxf(
    outer_container_size,
    padding_border_sum - cross_scrollbar_gutter,
  )
  let inner_container_size = fx_maxf(
    outer_container_size - padding_border_sum,
    0.0,
  )
  constants.set_container_cross(dir, outer_container_size)
  constants.set_inner_container_cross(dir, inner_container_size)
  total_line_cross_size
}

///|
/// 按 `align-content` 定每行在交叉轴上的偏移（Taffy 的
/// `align_flex_lines_per_align_content`，CSS Flexbox §9.6 的第 16 步）
fn fx_align_flex_lines_per_align_content(
  flex_lines : Array[FlexLine],
  constants : FlexConstants,
  total_cross_size : Double,
) -> Unit {
  let dir = constants.dir
  let num_lines = flex_lines.length()
  let gap = fx_size_cross(constants.gap, dir)
  let total_cross_axis_gap = fx_sum_axis_gaps(gap, num_lines)
  let free_space = constants.inner_container_cross(dir) -
    total_cross_size -
    total_cross_axis_gap
  let align_content_mode = fx_apply_alignment_fallback(
    free_space,
    num_lines,
    constants.align_content,
  )
  for i in 0..<num_lines {
    // `wrap-reverse` 时交叉轴是反的，从交叉轴的终点起数
    let line = if constants.is_wrap_reverse {
      flex_lines[num_lines - 1 - i]
    } else {
      flex_lines[i]
    }
    line.offset_cross = fx_compute_alignment_offset(
      free_space,
      num_lines,
      gap,
      align_content_mode,
      constants.is_wrap_reverse,
      i == 0,
    )
  }
}

///|
/// 排一行（Taffy 的 `calculate_layout_line`）：从主轴的起点（内容盒的边）起，依次排
/// 每个子项，反向排布时从终点往回排。返回这一行之后的交叉轴偏移。
fn[C] fx_calculate_layout_line(
  view : ChicleView[C],
  line : FlexLine,
  total_offset_cross : Double,
  constants : FlexConstants,
) -> Double raise ChicleError {
  let dir = constants.dir
  let mut total_offset_main = fx_rect_main_start(
    constants.content_box_inset,
    dir,
  )
  let line_offset_cross = line.offset_cross
  let num_items = line.items.length()
  for i in 0..<num_items {
    let item = if dir.is_reverse {
      line.items[num_items - 1 - i]
    } else {
      line.items[i]
    }
    total_offset_main = fx_calculate_flex_item(
      view, item, total_offset_main, total_offset_cross, line_offset_cross, constants,
    )
  }
  total_offset_cross + line_offset_cross + line.cross_size
}

///|
/// 最后按样式排一遍每个子项，定它们的位置（Taffy 的 `final_layout_pass`）。从内容盒的
/// 交叉轴起点起，依次排每一行，`wrap-reverse` 时从交叉轴的终点往回排。
fn[C] fx_final_layout_pass(
  view : ChicleView[C],
  flex_lines : Array[FlexLine],
  constants : FlexConstants,
) -> Unit raise ChicleError {
  let mut total_offset_cross = fx_rect_cross_start(
    constants.content_box_inset,
    constants.dir,
  )
  let num_lines = flex_lines.length()
  for i in 0..<num_lines {
    let line = if constants.is_wrap_reverse {
      flex_lines[num_lines - 1 - i]
    } else {
      flex_lines[i]
    }
    total_offset_cross = fx_calculate_layout_line(
      view, line, total_offset_cross, constants,
    )
  }
}

///|
/// 已知两轴目标尺寸、没有内边距、边框、滚动条或额外高度约束的单叶容器。
/// 子项只需对齐，内容溢出仍按通用规则计算。位置由父级给出，不能再加一次相对偏移。
fn[C] fx_place_intrinsic_item(
  tree : ChicleTree[C],
  item : FlexItem,
  size : Size[Double],
  location : Point[Double],
  parent_size : Size[Double?],
) -> Double {
  let node = tree.nodes[item.node]
  let style = node.style
  let child = tree.nodes[tree.children[item.node][0]]
  let height = fx_maxf(item.target_h, 0.0)
  let pos = fx_intrinsic_position(
    child,
    size,
    0.0,
    0.0,
    item.target_w,
    height,
    style.align_items.unwrap(),
    style.justify_content.unwrap_or(AlignFlexStart),
    false,
  )
  fx_store_intrinsic_leaf(child, size, pos)
  // 直接放置改写了子树，旧的完整布局条目不能再恢复。
  node.cache.final_layout_entry = None
  let baseline = pos.y + size.height
  node.cached_baseline = Some(baseline)
  node.first_baselines = Point(x=None, y=node.cached_baseline)
  node.margins_can_collapse_through = false
  let margin = node.margin_memo.resolve(
    style.margin,
    parent_width_basis(parent_size),
  )
  node.set_own_margin_states(margin.top, margin.bottom)
  let outer = size_reusing(item.target_w, height, node.unrounded_layout.size)
  node.unrounded_layout = {
    order: item.order,
    location,
    size: outer,
    content_size: outer,
    scrollbar_size: zero_size,
    padding: item.padding,
    border: item.border,
  }
  finalize_layout_metadata(tree, item.node, style, parent_size)
  baseline
}

///|
/// 排一个子项（Taffy 的 `calculate_flex_item`）：把主轴、交叉轴上的目标尺寸作为已知尺寸
/// 交给子项，按样式排一遍，再按主轴偏移、外边距、`position: relative` 的偏移定它的位置。
/// 返回排完这个子项以后的主轴偏移。
fn[C] fx_calculate_flex_item(
  view : ChicleView[C],
  item : FlexItem,
  total_offset_main : Double,
  total_offset_cross : Double,
  line_offset_cross : Double,
  constants : FlexConstants,
) -> Double raise ChicleError {
  let tree = view.tree
  let dir = constants.dir
  let main_relative_inset = fx_size_main(item.relative_inset, dir)
  let cross_relative_inset = fx_size_cross(item.relative_inset, dir)

  let offset_main = total_offset_main +
    item.offset_main +
    fx_rect_main_start(item.margin, dir) +
    main_relative_inset
  let offset_cross = total_offset_cross +
    item.offset_cross +
    line_offset_cross +
    fx_rect_cross_start(item.margin, dir) +
    cross_relative_inset
  let previous_location = tree.nodes[item.node].unrounded_layout.location
  let location = if dir.is_row {
    point_reusing(offset_main, offset_cross, previous_location)
  } else {
    point_reusing(offset_cross, offset_main, previous_location)
  }
  if item.intrinsic is Some(size) {
    let baseline = fx_place_intrinsic_item(
      tree,
      item,
      size,
      location,
      constants.node_inner_size,
    )
    item.baseline = total_offset_cross +
      item.offset_cross +
      line_offset_cross +
      item.margin.top +
      baseline
    return total_offset_main +
      item.offset_main +
      (item.margin.left + item.margin.right) +
      tree.nodes[item.node].unrounded_layout.size.width
  }

  // 交给子项的可用空间：容器的边框盒减去子项的外边距，至少是 0
  // （`fx_avail_size_max(fx_avail_size_sub(container, fx_rect_sum_axes(margin)), Size::zero())`）
  let margin = item.margin
  let layout_output = view.compute_child_layout(
    item.node,
    fx_layout_input(
      PerformLayout,
      ContentSize,
      RequestedBoth,
      Size(width=Some(item.target_w), height=Some(item.target_h)),
      fx_item_known_dimension_definiteness(constants, item),
      constants.node_inner_size,
      Size(
        width=@geometry.AvailDefinite(
          fx_maxf(constants.container_w - (margin.left + margin.right), 0.0),
        ),
        height=@geometry.AvailDefinite(
          fx_maxf(constants.container_h - (margin.top + margin.bottom), 0.0),
        ),
      ),
    ),
    false,
  )
  let size = layout_output.size

  // 子项的基线：内容盒的交叉轴起点到子项基线的距离
  let inner_baseline = if dir.is_row && fx_is_scroll_container(item.overflow.y) {
    // 滚动容器的基线按没滚动时的内容算，而且不出它的边框盒
    fx_clamp(
      layout_output.first_baselines.y.unwrap_or(size.height),
      Some(0.0),
      Some(size.height),
    )
  } else {
    layout_output.first_baselines.y.unwrap_or(size.height)
  }
  if dir.is_row {
    item.baseline = total_offset_cross +
      item.offset_cross +
      line_offset_cross +
      fx_rect_cross_start(item.margin, dir) +
      inner_baseline
  } else {
    item.baseline = total_offset_main +
      item.offset_main +
      fx_rect_main_start(item.margin, dir) +
      inner_baseline
  }

  // 内容尺寸是子项自己（或者它的算法）算的，这里只换位置、尺寸、内边距和边框
  let node = tree.nodes[item.node]
  let previous = node.unrounded_layout
  node.unrounded_layout = {
    order: item.order,
    location,
    size,
    content_size: previous.content_size,
    scrollbar_size: size_reusing(
      if item.overflow.y is OverflowScroll {
        item.scrollbar_width
      } else {
        0.0
      },
      if item.overflow.x is OverflowScroll {
        item.scrollbar_width
      } else {
        0.0
      },
      previous.scrollbar_size,
    ),
    border: item.border,
    padding: item.padding,
  }
  total_offset_main +
  item.offset_main +
  fx_rect_main_sum(item.margin, dir) +
  fx_size_main(size, dir)
}
