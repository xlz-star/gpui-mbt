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
/// 内容对齐（`align-content`、`justify-content`）的回落（Taffy
/// `compute/common/alignment.rs`，https://www.w3.org/TR/css-align-3/）：
/// 只有一项、或者已经溢出容器时，`stretch`、`space-between` 退回起点对齐，
/// `space-around`、`space-evenly` 退回居中；退回来的对齐带着“安全”的语义，已经
/// 溢出容器时再退回起点对齐
fn grid_apply_alignment_fallback(
  free_space : Double,
  num_items : Int32,
  alignment : AlignContent,
) -> AlignContent {
  let (keyword, gained_safe_semantics) : (AlignContent, Bool) = if num_items <=
    1 ||
    free_space <= 0.0 {
    match alignment {
      AlignStretch | AlignSpaceBetween => (AlignFlexStart, true)
      AlignSpaceAround | AlignSpaceEvenly => (AlignCenter, true)
      other => (other, false)
    }
  } else {
    (alignment, false)
  }
  if free_space <= 0.0 && gained_safe_semantics {
    AlignStart
  } else {
    keyword
  }
}

///|
/// 内容对齐时第一项前面、相邻两项之间各留多少空（Taffy `compute_alignment_offset`）。
/// 网格的间距已经当作轨道算进去了，所以 `gap` 总是 0
fn grid_compute_alignment_offset(
  free_space : Double,
  num_items : Int32,
  gap : Double,
  alignment : AlignContent,
  is_first : Bool,
) -> Double {
  if is_first {
    match alignment {
      AlignStart | AlignFlexStart | AlignStretch | AlignSpaceBetween => 0.0
      AlignEnd | AlignFlexEnd => free_space
      AlignCenter => free_space / 2.0
      AlignSpaceAround =>
        if free_space >= 0.0 {
          free_space / num_items.to_double() / 2.0
        } else {
          free_space / 2.0
        }
      AlignSpaceEvenly =>
        if free_space >= 0.0 {
          free_space / (num_items + 1).to_double()
        } else {
          free_space / 2.0
        }
    }
  } else {
    let free_space = @util.max_double(free_space, 0.0)
    gap +
    (match alignment {
      AlignStart
      | AlignFlexStart
      | AlignEnd
      | AlignFlexEnd
      | AlignCenter
      | AlignStretch => 0.0
      AlignSpaceBetween => free_space / (num_items - 1).to_double()
      AlignSpaceAround => free_space / num_items.to_double()
      AlignSpaceEvenly => free_space / (num_items + 1).to_double()
    })
  }
}

///|
/// 把一个轴上的轨道（和间距）在网格容器的内容盒里对齐，算出每条轨道的起点
/// （Taffy `align_tracks`）。容器在这条轴上的尺寸和轨道之和不一样时才有作用。
/// `padding`、`border` 是这条轴上起点、终点两边的宽
fn grid_align_tracks(
  grid_container_content_box_size : Double,
  padding : Line[Double],
  border : Line[Double],
  tracks : Array[GridTrack],
  track_alignment_style : AlignContent,
) -> Unit {
  let mut used_size = 0.0
  for track in tracks {
    used_size += track.base_size
  }
  let free_space = grid_container_content_box_size - used_size
  let origin = padding.start + border.start
  // 不折叠的轨道数（间距不算）：奇数下标是轨道
  let mut num_tracks = 0
  let mut i = 1
  while i < tracks.length() {
    if !tracks[i].is_collapsed {
      num_tracks += 1
    }
    i += 2
  }
  // 间距已经当作轨道算进去了，对齐时不再算间距
  let track_alignment = grid_apply_alignment_fallback(
    free_space, num_tracks, track_alignment_style,
  )
  // 轨道全都折叠了的话没有轨道分到对齐的偏移，但网格的线还是要按对齐方式摆在
  // 容器里，这时把偏移加在起点上
  let empty_grid_offset = if num_tracks == 0 {
    grid_compute_alignment_offset(
      free_space, num_tracks, 0.0, track_alignment, true,
    )
  } else {
    0.0
  }
  let mut total_offset = origin + empty_grid_offset
  let mut seen_non_collapsed_track = false
  for index, track in tracks {
    // 偶数下标是间距
    let is_gutter = index % 2 == 0
    let is_non_collapsed_track = !is_gutter && !track.is_collapsed
    // 对齐的偏移只加在不折叠的轨道上
    let is_first = is_non_collapsed_track && !seen_non_collapsed_track
    let offset = if is_non_collapsed_track {
      grid_compute_alignment_offset(
        free_space, num_tracks, 0.0, track_alignment, is_first,
      )
    } else {
      0.0
    }
    track.offset = total_offset + offset
    total_offset = total_offset + offset + track.base_size
    if is_non_collapsed_track {
      seen_non_collapsed_track = true
    }
  }
}

///|
/// `value` 减去 `sub`，`sub` 是 auto（None）时不变
fn grid_num_sub_opt(value : Double, sub : Double?) -> Double {
  match sub {
    Some(sub) => value - sub
    None => value
  }
}

///|
/// 按网格区域把网格项对齐、定尺寸、放到最终的位置上（Taffy `align_and_position_item`）。
/// `grid_area` 是网格项占的那块区域（相对网格容器的边框盒）。位置是相对网格容器
/// 的，`position: relative` 的偏移由子节点自己加上
fn[C] grid_align_and_position_item(
  view : ChicleView[C],
  item : GridItem,
  grid_area : Rect[Double],
  container_justify_items : AlignItems?,
  container_align_items : AlignItems?,
  baseline_shim : Double,
) -> Unit raise ChicleError {
  let tree = view.tree
  let style = item.style
  // 内边距、边框、外边距、尺寸的百分比都按网格区域算（网格项的包含块是它的网格区域）
  let containing_block_size = Size(
    width=grid_area.right - grid_area.left,
    height=grid_area.bottom - grid_area.top,
  )
  let justify_self = match style.justify_self {
    Some(v) => Some(v)
    None => container_justify_items
  }
  let align_self = match style.align_self {
    Some(v) => Some(v)
    None => container_align_items
  }
  let padding = grid_resolve_rect_zero(
    style.padding,
    Some(containing_block_size.width),
  )
  let border = grid_resolve_rect_zero(
    style.border,
    Some(containing_block_size.width),
  )
  let padding_border_size = Size(
    width=padding.left + padding.right + border.left + border.right,
    height=padding.top + padding.bottom + border.top + border.bottom,
  )
  let box_sizing_adjustment = if style.box_sizing is ContentBox {
    padding_border_size
  } else {
    Size::zero()
  }
  let aspect_ratio = style.aspect_ratio
  let inherent_size = grid_size_apply_aspect_ratio(
    grid_size_add(
      grid_resolve_size(style.size, grid_size_some(containing_block_size)),
      box_sizing_adjustment,
    ),
    aspect_ratio,
  )
  // 尺寸的下限是它自己的内边距加边框
  let min_size = grid_size_apply_aspect_ratio(
    grid_size_max(
      grid_opt_or_size(
        grid_size_add(
          grid_resolve_size(
            style.min_size,
            grid_size_some(containing_block_size),
          ),
          box_sizing_adjustment,
        ),
        grid_size_some(padding_border_size),
      ),
      padding_border_size,
    ),
    aspect_ratio,
  )
  let max_size = grid_size_add(
    grid_size_apply_aspect_ratio(
      grid_resolve_size(style.max_size, grid_size_some(containing_block_size)),
      aspect_ratio,
    ),
    box_sizing_adjustment,
  )
  // `normal`（没写）的对齐方式：网格项在这条轴上写了尺寸就不拉伸，按起点对齐；
  // 不然是 stretch。有宽高比而两条轴都没写尺寸时，宽度拉伸、高度按宽高比算，
  // 所以高度方向按起点对齐
  // https://www.w3.org/TR/css-grid-1/#grid-item-sizing
  let alignment_horizontal : AlignItems? = match justify_self {
    None =>
      if inherent_size.width is Some(_) {
        Some(ItemsStart)
      } else {
        Some(ItemsStretch)
      }
    other => other
  }
  let alignment_vertical : AlignItems? = match align_self {
    None =>
      if inherent_size.height is Some(_) || aspect_ratio is Some(_) {
        Some(ItemsStart)
      } else {
        Some(ItemsStretch)
      }
    other => other
  }
  // 左右、上下的外边距都按网格区域的宽度算（CSS 的规定）
  let margin = Rect(
    left=grid_resolve_dim(style.margin.left, Some(containing_block_size.width)),
    right=grid_resolve_dim(
      style.margin.right,
      Some(containing_block_size.width),
    ),
    top=grid_resolve_dim(style.margin.top, Some(containing_block_size.width)),
    bottom=grid_resolve_dim(
      style.margin.bottom,
      Some(containing_block_size.width),
    ),
  )
  let grid_area_minus_item_margins_size = Size(
    width=@util.max_double(
      grid_num_sub_opt(
        grid_num_sub_opt(grid_area_size_width(grid_area), margin.left),
        margin.right,
      ),
      0.0,
    ),
    height=@util.max_double(
      grid_num_sub_opt(
        grid_num_sub_opt(grid_area_size_height(grid_area), margin.top),
        margin.bottom,
      ) -
      baseline_shim,
      0.0,
    ),
  )
  // 没写尺寸、对齐方式是 stretch、两边的自动外边距都没有时，拉伸到网格区域扣掉
  // 外边距
  let width = match inherent_size.width {
    Some(width) => Some(width)
    None =>
      if margin.left is Some(_) &&
        margin.right is Some(_) &&
        alignment_horizontal is Some(ItemsStretch) {
        Some(grid_area_minus_item_margins_size.width)
      } else {
        None
      }
  }
  // 拉伸以后再按宽高比算一次
  let size = grid_size_apply_aspect_ratio(
    Size(width~, height=inherent_size.height),
    aspect_ratio,
  )
  let height = match size.height {
    Some(height) => Some(height)
    None =>
      if margin.top is Some(_) &&
        margin.bottom is Some(_) &&
        alignment_vertical is Some(ItemsStretch) {
        Some(grid_area_minus_item_margins_size.height)
      } else {
        None
      }
  }
  let size = grid_size_apply_aspect_ratio(
    Size(width=size.width, height~),
    aspect_ratio,
  )
  // 按最小、最大尺寸夹一道
  let size = grid_size_clamp(size, min_size, max_size)
  // 布局网格项：已知尺寸是上面算的，包含块是网格区域，可用空间是网格区域扣掉外边距
  grid_perform_child_layout(
    view,
    item.node,
    size,
    grid_size_some(containing_block_size),
    Size(
      width=@geometry.AvailDefinite(grid_area_minus_item_margins_size.width),
      height=@geometry.AvailDefinite(grid_area_minus_item_margins_size.height),
    ),
  )
  let layout = tree.nodes[item.node].unrounded_layout
  // 没给尺寸的轴用子节点算出来的，再按最小、最大尺寸夹一道
  let final_size = grid_size_clamp_definite(
    Size(
      width=size.width.unwrap_or(layout.size.width),
      height=size.height.unwrap_or(layout.size.height),
    ),
    min_size,
    max_size,
  )
  let (x, _) = grid_align_item_within_area(
    Line(start=grid_area.left, end=grid_area.right),
    alignment_horizontal,
    final_size.width,
    Line(start=margin.left, end=margin.right),
    0.0,
  )
  let (y, _) = grid_align_item_within_area(
    Line(start=grid_area.top, end=grid_area.bottom),
    alignment_vertical,
    final_size.height,
    Line(start=margin.top, end=margin.bottom),
    baseline_shim,
  )
  // chicle 里 `position: relative` 的偏移是子节点自己加在位置上的（见
  // `apply_relative_inset_after_layout`），这里只放对齐出来的位置
  tree.set_unrounded_layout(item.node, {
    ..layout,
    location: Point(x=x + layout.location.x, y=y + layout.location.y),
    size: final_size,
  })
  item.y_position = y
  item.height = final_size.height
}

///|
fn grid_area_size_width(grid_area : Rect[Double]) -> Double {
  grid_area.right - grid_area.left
}

///|
fn grid_area_size_height(grid_area : Rect[Double]) -> Double {
  grid_area.bottom - grid_area.top
}

///|
/// 在网格区域的一条轴上给网格项定位（Taffy `align_item_within_area`）：返回相对网格
/// 容器的起点，和最后的外边距（自动外边距平分剩下的空间）。`margin` 是 auto 的
/// 那一头是 None。`position: relative` 的偏移不在这里加（见上面）
fn grid_align_item_within_area(
  grid_area : Line[Double],
  alignment_style : AlignItems?,
  resolved_size : Double,
  margin : Line[Double?],
  baseline_shim : Double,
) -> (Double, Line[Double]) {
  let non_auto_margin_start = margin.start.unwrap_or(0.0) + baseline_shim
  let non_auto_margin_end = margin.end.unwrap_or(0.0)
  let grid_area_size = @util.max_double(grid_area.end - grid_area.start, 0.0)
  let free_space = @util.max_double(
    grid_area_size - resolved_size - non_auto_margin_start - non_auto_margin_end,
    0.0,
  )
  // 自动外边距平分剩下的空间
  let auto_margin_count = (if margin.start is None { 1 } else { 0 }) +
    (if margin.end is None { 1 } else { 0 })
  let auto_margin_size = if auto_margin_count > 0 {
    free_space / auto_margin_count.to_double()
  } else {
    0.0
  }
  let resolved_margin = Line(
    start=margin.start.unwrap_or(auto_margin_size) + baseline_shim,
    end=margin.end.unwrap_or(auto_margin_size),
  )
  let alignment_based_offset = match alignment_style {
    // 基线对齐在最终定位时按起点对齐算，对齐靠的是尺寸里的垫片
    None
    | Some(ItemsStart)
    | Some(ItemsFlexStart)
    | Some(ItemsBaseline)
    | Some(ItemsStretch) => resolved_margin.start
    Some(ItemsEnd) | Some(ItemsFlexEnd) =>
      grid_area_size - resolved_size - resolved_margin.end
    Some(ItemsCenter) =>
      (
        grid_area_size -
        resolved_size +
        resolved_margin.start -
        resolved_margin.end
      ) /
      2.0
  }
  let start = grid_area.start + alignment_based_offset
  (start, resolved_margin)
}
