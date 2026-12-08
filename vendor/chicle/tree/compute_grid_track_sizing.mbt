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
/// 量网格项的内容尺寸时要的一组参数（Taffy `IntrinsicSizeMeasurer`）：
/// 量的那条轴、容器的内容盒尺寸、另一条轴上轨道尺寸的估计方法
priv struct GridIntrinsicSizer[C] {
  view : ChicleView[C]
  axis : AbstractAxis
  inner_node_size : Size[Double?]
  get_track_size_estimate : (GridTrack, Double?) -> Double?
}

///|
/// 网格项的网格区域尺寸（缓存起来，一轮尺寸算法里不变）
fn[C] GridIntrinsicSizer::grid_area_size(
  self : GridIntrinsicSizer[C],
  item : GridItem,
  axis_tracks : Array[GridTrack],
  other_axis_tracks : Array[GridTrack],
) -> Size[Double?] {
  item.grid_area_size_cached(
    self.axis,
    axis_tracks,
    other_axis_tracks,
    self.inner_node_size,
    self.get_track_size_estimate,
  )
}

///|
fn[C] GridIntrinsicSizer::min_content_contribution(
  self : GridIntrinsicSizer[C],
  item : GridItem,
  axis_tracks : Array[GridTrack],
  other_axis_tracks : Array[GridTrack],
) -> Double raise ChicleError {
  let grid_area_size = self.grid_area_size(item, axis_tracks, other_axis_tracks)
  let margin_axis_sums = item.margins_axis_sums_with_baseline_shims(
    grid_area_size.width,
  )
  let contribution = item.min_content_contribution_cached(
    self.view,
    self.axis,
    grid_area_size,
  )
  contribution + grid_size_get_value(margin_axis_sums, self.axis)
}

///|
fn[C] GridIntrinsicSizer::max_content_contribution(
  self : GridIntrinsicSizer[C],
  item : GridItem,
  axis_tracks : Array[GridTrack],
  other_axis_tracks : Array[GridTrack],
) -> Double raise ChicleError {
  let grid_area_size = self.grid_area_size(item, axis_tracks, other_axis_tracks)
  let margin_axis_sums = item.margins_axis_sums_with_baseline_shims(
    grid_area_size.width,
  )
  let contribution = item.max_content_contribution_cached(
    self.view,
    self.axis,
    grid_area_size,
  )
  contribution + grid_size_get_value(margin_axis_sums, self.axis)
}

///|
fn[C] GridIntrinsicSizer::minimum_contribution(
  self : GridIntrinsicSizer[C],
  item : GridItem,
  axis_tracks : Array[GridTrack],
  other_axis_tracks : Array[GridTrack],
) -> Double raise ChicleError {
  let grid_area_size = self.grid_area_size(item, axis_tracks, other_axis_tracks)
  let margin_axis_sums = item.margins_axis_sums_with_baseline_shims(
    grid_area_size.width,
  )
  let contribution = item.minimum_contribution_cached(
    self.view,
    self.axis,
    axis_tracks,
    grid_area_size,
    self.inner_node_size,
  )
  contribution + grid_size_get_value(margin_axis_sums, self.axis)
}

///|
/// 轨道尺寸算法（https://www.w3.org/TR/css-grid-1/#layout-algorithm，Taffy
/// `compute/grid/track_sizing.rs`）。间距当作固定尺寸的轨道一起算。
/// `get_track_size_estimate` 给出另一条轴上每条轨道的估计尺寸
fn[C] grid_track_sizing_algorithm(
  view : ChicleView[C],
  axis : AbstractAxis,
  axis_min_size : Double?,
  axis_max_size : Double?,
  axis_alignment : AlignContent,
  other_axis_alignment : AlignContent,
  available_grid_space : Size[AvailableSpace],
  inner_node_size : Size[Double?],
  axis_tracks : Array[GridTrack],
  other_axis_tracks : Array[GridTrack],
  items : Array[GridItem],
  get_track_size_estimate : (GridTrack, Double?) -> Double?,
  has_baseline_aligned_item : Bool,
) -> Unit raise ChicleError {
  // 11.4 初始化每条轨道的基础尺寸和增长上限；百分比按容器内容盒尺寸算，没有就按
  // 最小尺寸算
  let axis_inner_node_size = grid_size_get(inner_node_size, axis)
  let percentage_basis = match axis_inner_node_size {
    Some(size) => Some(size)
    None => axis_min_size
  }
  grid_initialize_track_sizes(axis_tracks, percentage_basis)
  // `fit-content()` 的上限按容器内容盒尺寸解析，这一轮里不再变
  for track in axis_tracks {
    track.resolve_fit_content_limit(axis_inner_node_size)
  }

  // 11.5.1 基线对齐的网格项垫一段，让它们的内容尺寸贡献算上基线对齐
  if has_baseline_aligned_item {
    grid_resolve_item_baselines(view, axis, items, inner_node_size)
  }

  // 每条轨道的最小尺寸函数都是定值、基础尺寸又等于增长上限时尺寸已经定了，后面
  // 不用算。最小尺寸函数是固有尺寸的轨道还可能长过定值的增长上限
  // （比如 `minmax(auto, 0px)`），不能跳过
  let mut all_final = true
  for track in axis_tracks {
    if !(track.base_size == track.growth_limit &&
      grid_min_has_definite_value(
        track.min_track_sizing_function,
        percentage_basis,
      )) {
      all_final = false
    }
  }
  if all_final {
    return
  }

  // 量网格项时另一条轴的估计尺寸里，对齐方式分给每个间距的尺寸
  let gutter_alignment_adjustment = grid_compute_alignment_gutter_adjustment(
    other_axis_alignment,
    grid_size_get(inner_node_size, axis.grid_other()),
    get_track_size_estimate,
    other_axis_tracks,
  )
  let other_len = other_axis_tracks.length()
  if other_len > 3 {
    // 偶数下标是间距，第一个（0 号）是网格最前面的线，不算
    let mut i = 2
    while i < other_len {
      other_axis_tracks[i].content_alignment_adjustment = gutter_alignment_adjustment
      i += 2
    }
  }

  // 11.5 按内容定轨道尺寸
  grid_resolve_intrinsic_track_sizes(
    view,
    axis,
    axis_tracks,
    other_axis_tracks,
    items,
    grid_available_get(available_grid_space, axis),
    inner_node_size,
    get_track_size_estimate,
  )
  // 11.6 把空闲空间分给增长上限有限的轨道，最多到上限
  grid_maximise_tracks(
    axis_tracks,
    grid_available_get(available_grid_space, axis),
  )

  // 后面两步（展开弹性轨道、拉伸 auto 轨道）只应该用容器自己的尺寸多出来的空间
  // （样式里的尺寸，或者父节点拉伸给的），不是随便什么可用空间。所以容器内容盒
  // 尺寸不确定时，确定的可用空间按最大内容宽度算。块轴上的最小内容约束也按最大
  // 内容宽度算：网格容器的最小内容高度就是它的最大内容高度
  let axis_available_space_for_expansion = match axis_inner_node_size {
    Some(size) => @geometry.AvailDefinite(size)
    None =>
      match grid_available_get(available_grid_space, axis) {
        AvailMinContent if axis is Inline => @geometry.AvailMinContent
        _ => @geometry.AvailMaxContent
      }
  }
  // 11.7 展开弹性轨道：在不超出可用空间的前提下给每 fr 最大的尺寸
  grid_expand_flexible_tracks(
    view, axis, axis_tracks, other_axis_tracks, items, axis_min_size, axis_max_size,
    axis_available_space_for_expansion, inner_node_size, get_track_size_estimate,
  )
  // 11.8 拉伸 auto 轨道：最大尺寸函数是 auto 的轨道平分剩下的、确定的空闲空间
  if axis_alignment is AlignStretch {
    grid_stretch_auto_tracks(
      axis_tracks, axis_min_size, axis_available_space_for_expansion,
    )
  }
}

///|
fn grid_available_get(
  size : Size[AvailableSpace],
  axis : AbstractAxis,
) -> AvailableSpace {
  match axis {
    Inline => size.width
    Block => size.height
  }
}

///|
/// 11.4 初始化轨道：最小尺寸函数是定值时基础尺寸就是它，否则是 0；最大尺寸函数是
/// 定值时增长上限就是它，否则（固有尺寸、弹性）是无穷大。增长上限不小于基础尺寸
fn grid_initialize_track_sizes(
  axis_tracks : Array[GridTrack],
  axis_inner_node_size : Double?,
) -> Unit {
  for track in axis_tracks {
    track.base_size = track.min_track_sizing_function
      .definite_value(axis_inner_node_size)
      .unwrap_or(0.0)
    track.growth_limit = track.max_track_sizing_function
      .definite_value(axis_inner_node_size)
      .unwrap_or(grid_infinity())
    if track.growth_limit < track.base_size {
      track.growth_limit = track.base_size
    }
  }
}

///|
/// 11.5.1 按基线对齐的网格项：量出它们的基线，同一行里最大的基线减去自己的，垫在
/// 上外边距上（`baseline_shim`），这样算行高时它们就是对齐的
fn[C] grid_resolve_item_baselines(
  view : ChicleView[C],
  axis : AbstractAxis,
  items : Array[GridItem],
  inner_node_size : Size[Double?],
) -> Unit raise ChicleError {
  let other_axis = axis.grid_other()
  // 按另一条轴上的起点排好，同一行（列）的挨在一起
  let count = items.length()
  let order : Array[Int32] = []
  for i in 0..<count {
    order.push(i)
  }
  order.sort_by(fn(a, b) {
    let by_line = items[a].placement(other_axis).start.compare(
      items[b].placement(other_axis).start,
    )
    if by_line != 0 {
      by_line
    } else {
      a.compare(b)
    }
  })
  let min_content : Size[AvailableSpace] = Size(
    width=@geometry.AvailMinContent,
    height=@geometry.AvailMinContent,
  )
  let mut start = 0
  while start < count {
    let current_row = items[order[start]].placement(other_axis).start
    let mut end = start
    while end < count &&
          items[order[end]].placement(other_axis).start == current_row {
      end += 1
    }
    // 这一行里参加基线对齐的不到两个时，基线对齐等于什么都没做
    let baseline_item_count = grid_count_baseline_items(
      items, order, start, end,
    )
    if baseline_item_count > 1 {
      for k in start..<end {
        let item = items[order[k]]
        if !item.participates_in_baseline_alignment() {
          continue
        }
        // 和 Taffy 一样完整布局一遍（`perform_child_layout`），高度和基线取这次的返回值：
        // 命中缓存时节点上存的布局和基线可能是别的请求留下的
        let output = view.compute_child_layout(
          item.node,
          {
            ..layout_input_for_perform_layout(
              Size(width=None, height=None),
              min_content,
            ),
            parent_size: inner_node_size,
          },
          false,
        )
        let height = output.size.height
        let measured = output.first_baselines.y.unwrap_or(height)
        // 滚动容器的基线夹在它的边框盒里 https://github.com/w3c/csswg-drafts/issues/7660
        let baseline = if grid_overflow_is_scroll_container(
            item.style.overflow.y,
          ) {
          grid_num_clamp(measured, Some(0.0), Some(height))
        } else {
          measured
        }
        item.baseline = Some(
          baseline +
          grid_resolve_dim(item.style.margin.top, inner_node_size.width).unwrap_or(
            0.0,
          ),
        )
      }
      let mut row_max_baseline = 0.0
      for k in start..<end {
        let item = items[order[k]]
        if item.participates_in_baseline_alignment() {
          row_max_baseline = @util.max_double(
            row_max_baseline,
            item.baseline.unwrap_or(0.0),
          )
        }
      }
      for k in start..<end {
        let item = items[order[k]]
        if item.participates_in_baseline_alignment() {
          item.baseline_shim = row_max_baseline - item.baseline.unwrap_or(0.0)
          // 垫片算进已知尺寸里，得重算
          item.known_dimensions_cache = None
        }
      }
    }
    start = end
  }
}

///|
fn grid_count_baseline_items(
  items : Array[GridItem],
  order : Array[Int32],
  start : Int32,
  end : Int32,
) -> Int32 {
  let mut count = 0
  for k in start..<end {
    if items[order[k]].participates_in_baseline_alignment() {
      count += 1
    }
  }
  count
}

///|
/// 量另一条轴的内容尺寸时，如果容器在这一条轴上的尺寸和网格项的尺寸都是确定的，
/// `align-content` / `justify-content` 会把空闲空间分到间距里，分给每个间距的
/// 尺寸加在网格项估计的网格区域尺寸上（Taffy `compute_alignment_gutter_adjustment`）
fn grid_compute_alignment_gutter_adjustment(
  alignment : AlignContent,
  axis_inner_node_size : Double?,
  get_track_size_estimate : (GridTrack, Double?) -> Double?,
  tracks : Array[GridTrack],
) -> Double {
  if tracks.length() <= 1 {
    return 0.0
  }
  // 网格项从不跨最外层的两个间距，起点和终点可以按一样算
  let outer_gutter_weight : Int32 = match alignment {
    AlignStart | AlignFlexStart | AlignEnd | AlignFlexEnd | AlignCenter => 1
    AlignStretch | AlignSpaceBetween => 0
    AlignSpaceAround | AlignSpaceEvenly => 1
  }
  let inner_gutter_weight : Int32 = match alignment {
    AlignFlexStart
    | AlignStart
    | AlignFlexEnd
    | AlignEnd
    | AlignCenter
    | AlignStretch => 0
    AlignSpaceBetween => 1
    AlignSpaceAround => 2
    AlignSpaceEvenly => 1
  }
  if inner_gutter_weight == 0 {
    return 0.0
  }
  match axis_inner_node_size {
    Some(axis_inner_node_size) => {
      let mut track_size_sum : Double? = Some(0.0)
      for track in tracks {
        match get_track_size_estimate(track, Some(axis_inner_node_size)) {
          Some(size) =>
            track_size_sum = track_size_sum.map(fn(sum) { sum + size })
          None => track_size_sum = None
        }
      }
      let free_space = match track_size_sum {
        Some(sum) => @util.max_double(axis_inner_node_size - sum, 0.0)
        None => 0.0
      }
      let weighted_track_count = (tracks.length() - 3) / 2 * inner_gutter_weight +
        2 * outer_gutter_weight
      if weighted_track_count == 0 {
        0.0
      } else {
        free_space /
        weighted_track_count.to_double() *
        inner_gutter_weight.to_double()
      }
    }
    None => 0.0
  }
}

///|
/// 把网格项的位置换算成轨道向量里的下标（Taffy `resolve_item_track_indexes`）
fn grid_resolve_item_track_indexes(
  items : Array[GridItem],
  column_counts : TrackCounts,
  row_counts : TrackCounts,
) -> Unit {
  for item in items {
    item.column_indexes = Line(
      start=column_counts.track_vec_index(item.column.start),
      end=column_counts.track_vec_index(item.column.end),
    )
    item.row_indexes = Line(
      start=row_counts.track_vec_index(item.row.start),
      end=row_counts.track_vec_index(item.row.end),
    )
  }
}

///|
/// 网格项在每条轴上有没有跨到弹性轨道、固有尺寸的轨道（Taffy
/// `determine_if_item_crosses_flexible_or_intrinsic_tracks`）
fn grid_determine_item_track_crossings(
  items : Array[GridItem],
  columns : Array[GridTrack],
  rows : Array[GridTrack],
) -> Unit {
  for item in items {
    item.crosses_flexible_column = item.spans_track_matching(Inline, columns, fn(
      track,
    ) {
      track.is_flexible()
    })
    item.crosses_intrinsic_column = item.spans_track_matching(Inline, columns, fn(
      track,
    ) {
      track.has_intrinsic_sizing_function()
    })
    item.crosses_flexible_row = item.spans_track_matching(Block, rows, fn(
      track,
    ) {
      track.is_flexible()
    })
    item.crosses_intrinsic_row = item.spans_track_matching(Block, rows, fn(
      track,
    ) {
      track.has_intrinsic_sizing_function()
    })
  }
}

///|
/// 网格项跨过的轨道里弹性轨道的弹性系数之和
fn grid_crossed_flex_factor_sum(
  tracks : Array[GridTrack],
  range : (Int32, Int32),
) -> Double {
  let mut sum = 0.0
  for i in range.0..<range.1 {
    let track = tracks[i]
    if track.is_flexible() {
      sum += track.flex_factor()
    }
  }
  sum
}
