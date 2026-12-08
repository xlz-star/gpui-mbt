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
/// 网格布局（Taffy 0.15.0 的 `compute_grid_layout`，CSS Grid Level 1 的部分实现
/// https://www.w3.org/TR/css-grid-1），分几个阶段：解析显式网格、放置网格项（顺带
/// 定下隐式网格）、算轨道尺寸、对齐和最终摆放网格项。不支持的只有具名的线和
/// `grid-template-areas`、`calc()`，GPUI 写不出这些。
///
/// `parent_size` 是网格容器自己的包含块（父节点的内容盒）的尺寸，容器自己的百分比
/// 按它算；`available_space` 是能量容器的地方，两者不是一回事。只求尺寸
/// （`run_mode` 是 `ComputeSize`）时：尺寸都知道了就直接返回；只求宽度时算完列就
/// 返回，不算行（行高不影响列宽）。求内容尺寸（`sizing_mode` 是 `ContentSize`）时不看
/// 容器自己的 `size`，只有已知尺寸算数
fn[C] compute_grid_layout(
  view : ChicleView[C],
  node_id : NodeId,
  known_dimensions : Size[Double?],
  parent_size : Size[Double?],
  available_space : Size[AvailableSpace],
  run_mode : RunMode,
  axis : RequestedAxis,
  sizing_mode : SizingMode,
) -> Unit raise ChicleError {
  let tree = view.tree
  let node = match tree.nodes.get(node_id) {
    Some(n) => n
    None => raise InvalidNodeId(node_id)
  }
  let style = node.style
  let constants = grid_compute_container_constants(
    style, known_dimensions, parent_size, available_space, sizing_mode,
  )
  let border = constants.border
  let padding = constants.padding
  let padding_border_size = constants.padding_border_size
  let min_size = constants.min_size
  let max_size = constants.max_size
  let scrollbar_gutter = constants.scrollbar_gutter
  let content_box_inset = constants.content_box_inset
  let content_box_inset_sum = grid_rect_sum_axes(content_box_inset)
  let align_content = constants.align_content
  let justify_content = constants.justify_content
  let align_items = constants.align_items
  let justify_items = constants.justify_items
  let available_grid_space = constants.available_grid_space
  let outer_node_size = constants.outer_node_size
  let inner_min_size = constants.inner_min_size
  let inner_max_size = constants.inner_max_size
  let grid_template_columns = style.grid_template_columns
  let grid_template_rows = style.grid_template_rows
  let grid_auto_columns = style.grid_auto_columns
  let grid_auto_rows = style.grid_auto_rows

  // 只求尺寸而容器的尺寸已经定了：直接返回，子节点不用排
  if run_mode is ComputeSize {
    match (outer_node_size.width, outer_node_size.height) {
      (Some(width), Some(height)) => {
        grid_finish_early(
          view,
          node_id,
          style,
          parent_size,
          Size(width~, height~),
        )
        return
      }
      _ => ()
    }
  }

  // 2. 解析显式网格。`auto-fill` / `auto-fit` 重复几次看容器的内容盒尺寸：
  // 有确定的尺寸或者最大尺寸时取不溢出的最多重复次数，只有最小尺寸时取刚好溢出
  // 的最少重复次数，都没有就只重复一次
  let size_or_max = grid_opt_or_size(outer_node_size, max_size)
  let auto_fit_container_size = grid_size_sub(
    grid_size_max(
      grid_size_clamp(
        grid_opt_or_size(size_or_max, min_size),
        min_size,
        max_size,
      ),
      padding_border_size,
    ),
    content_box_inset_sum,
  )
  let (col_auto_repetition_count, grid_template_col_count) = grid_compute_explicit_grid_size_in_axis(
    grid_template_columns,
    style.gap.width,
    auto_fit_container_size.width,
    if size_or_max.width is Some(_) {
      GridRepeatMaxThatDoNotOverflow
    } else {
      GridRepeatMinThatDoOverflow
    },
  )
  let (row_auto_repetition_count, grid_template_row_count) = grid_compute_explicit_grid_size_in_axis(
    grid_template_rows,
    style.gap.height,
    auto_fit_container_size.height,
    if size_or_max.height is Some(_) {
      GridRepeatMaxThatDoNotOverflow
    } else {
      GridRepeatMinThatDoOverflow
    },
  )
  let explicit_col_count = grid_min_int(
    grid_template_col_count,
    MAX_GRID_TRACKS,
  )
  let explicit_row_count = grid_min_int(
    grid_template_row_count,
    MAX_GRID_TRACKS,
  )

  // 3. 按文档顺序建网格项，把 `grid-row` / `grid-column` 的线号换成原点零坐标。
  // 绝对定位的子节点不参加网格放置，也不撑出隐式轨道，所以不算进来
  let items : Array[GridItem] = []
  let placements : Array[GridItemPlacement] = []
  for child_node in tree.children[node_id] {
    let child = match tree.nodes.get(child_node) {
      Some(c) => c
      None => raise InvalidNodeId(child_node)
    }
    if child.style.display is DisplayNone || child.style.position is PosAbsolute {
      continue
    }
    placements.push({
      horizontal: grid_placement_line_into_origin_zero(
        grid_item_placement_line(
          child.style.grid_column,
          child.style.grid_column_start,
        ),
        explicit_col_count,
      ),
      vertical: grid_placement_line_into_origin_zero(
        grid_item_placement_line(
          child.style.grid_row,
          child.style.grid_row_start,
        ),
        explicit_row_count,
      ),
    })
    items.push(
      GridItem::new(child_node, child.style, align_items, justify_items),
    )
  }

  // 4. 估计隐式网格有多少行、列，好让占用矩阵一开始就够大
  let estimates = grid_compute_size_estimate(
    explicit_col_count, explicit_row_count, placements,
  )
  // 5. 放置网格项：给每个网格项一个确定的位置（起点、终点的线号）
  let cell_occupancy_matrix = CellOccupancyMatrix::with_track_counts(
    estimates.0,
    estimates.1,
  )
  grid_place_grid_items(
    cell_occupancy_matrix,
    items,
    placements,
    style.grid_auto_flow,
  )
  // 自动放置可能加轨道，轨道数从放置的结果里取
  let final_col_counts = cell_occupancy_matrix.columns.copy()
  let final_row_counts = cell_occupancy_matrix.rows.copy()

  // 5. 建轨道（显式的和隐式的）和间距，解析每条轨道的最小、最大尺寸函数
  let columns : Array[GridTrack] = []
  let rows : Array[GridTrack] = []
  grid_initialize_grid_tracks(
    columns,
    final_col_counts,
    grid_template_columns,
    grid_auto_columns,
    style.gap.width,
    col_auto_repetition_count,
    fn(index) { cell_occupancy_matrix.column_is_occupied(index) },
  )
  grid_initialize_grid_tracks(
    rows,
    final_row_counts,
    grid_template_rows,
    grid_auto_rows,
    style.gap.height,
    row_auto_repetition_count,
    fn(index) { cell_occupancy_matrix.row_is_occupied(index) },
  )

  // 6. 轨道尺寸。位置换算成轨道向量里的下标，再看每个网格项有没有跨到弹性的、
  // 固有尺寸的轨道
  grid_resolve_item_track_indexes(items, final_col_counts, final_row_counts)
  grid_determine_item_track_crossings(items, columns, rows)
  let mut has_baseline_aligned_item = false
  for item in items {
    if item.participates_in_baseline_alignment() {
      has_baseline_aligned_item = true
    }
  }
  // 列（行内轴）。量行高时列的估计尺寸用列的最大尺寸函数的定值
  let max_sizing_function_estimate = fn(
    track : GridTrack,
    parent_size : Double?,
  ) -> Double? {
    track.max_track_sizing_function.definite_value(parent_size)
  }
  // 量列宽时行的估计尺寸用行已经算出来的基础尺寸
  let base_size_estimate = fn(
    track : GridTrack,
    _parent_size : Double?,
  ) -> Double? {
    Some(track.base_size)
  }
  grid_track_sizing_algorithm(
    view,
    Inline,
    inner_min_size.width,
    inner_max_size.width,
    justify_content,
    align_content,
    available_grid_space,
    constants.inner_node_size,
    columns,
    rows,
    items,
    max_sizing_function_estimate,
    has_baseline_aligned_item,
  )
  let initial_column_sum = grid_track_base_size_sum(columns)
  // 只求宽度：列宽不受行高影响，行不用算
  if run_mode is ComputeSize && axis is RequestedHorizontal {
    let width = @util.max_double(
      grid_num_clamp(
        initial_column_sum + content_box_inset_sum.width,
        min_size.width,
        max_size.width,
      ),
      padding_border_size.width,
    )
    grid_finish_early(
      view,
      node_id,
      style,
      parent_size,
      Size(width~, height=0.0),
    )
    return
  }
  let mut inner_node_size = constants.inner_node_size
  // 容器的宽度原来不确定的话，现在就是列宽之和
  inner_node_size = match inner_node_size.width {
    Some(_) => inner_node_size
    None => { ..inner_node_size, width: Some(initial_column_sum), }
  }
  for item in items {
    item.grid_area_size_cache = None
  }
  // 行（块轴）
  grid_track_sizing_algorithm(
    view,
    Block,
    inner_min_size.height,
    inner_max_size.height,
    align_content,
    justify_content,
    available_grid_space,
    inner_node_size,
    rows,
    columns,
    items,
    base_size_estimate,
    false,
  )
  let initial_row_sum = grid_track_base_size_sum(rows)

  // 6. 容器的尺寸：写了的用写的（按最小、最大尺寸夹过），没写的就是轨道之和加上
  // 内边距、边框
  let resolved_style_size = grid_opt_or_size(
    known_dimensions,
    constants.preferred_size,
  )
  let mut container_border_box = grid_container_size(
    resolved_style_size, initial_column_sum, initial_row_sum, content_box_inset_sum,
    padding_border_size, min_size, max_size,
  )
  let mut container_content_box = grid_content_box(
    container_border_box, content_box_inset_sum,
  )
  // 只求尺寸就到这里：容器定了尺寸以后网格项的贡献可能变，列、行要重算，但那只在
  // 完整布局时做
  if run_mode is ComputeSize {
    grid_finish_early(view, node_id, style, parent_size, container_border_box)
    return
  }

  // 容器的尺寸定了，再算轨道尺寸时百分比就能按内容盒解析了。容器原来就写了尺寸的
  // 话这和刚才的 `inner_node_size` 一样
  let inner_node_size = grid_size_some(container_content_box)
  // 列要重算一次，如果：容器的宽度原来不确定而有列用了百分比；或者跨着固有尺寸的
  // 列的网格项的最小内容贡献变了
  let mut has_percentage_column = false
  for track in columns {
    if track.uses_percentage() {
      has_percentage_column = true
    }
  }
  let mut has_percentage_row = false
  for track in rows {
    if track.uses_percentage() {
      has_percentage_row = true
    }
  }
  let parent_width_indefinite = outer_node_size.width is None
  let mut rerun_column_sizing = parent_width_indefinite && has_percentage_column
  let mut intrinsic_row_contribution_changed = false
  // 行要重算一次，如果：容器的高度原来不确定而有行用了百分比；或者列重算过，
  // 跨着固有尺寸的行的网格项的最小内容贡献变了
  let mut rerun_row_sizing = outer_node_size.height is None &&
    has_percentage_row
  let intrinsic_column_contribution_changed = if rerun_column_sizing {
    for item in items {
      item.grid_area_size_cache = None
      item.min_content_contribution_cache = {
        ..item.min_content_contribution_cache,
        width: None,
      }
      item.max_content_contribution_cache = {
        ..item.max_content_contribution_cache,
        width: None,
      }
      item.minimum_contribution_cache = {
        ..item.minimum_contribution_cache,
        width: None,
      }
    }
    false
  } else {
    // 每个网格项都要走到：顺手更新它们的缓存
    let mut any_changed = false
    for item in items {
      if !item.crosses_intrinsic_column {
        continue
      }
      let grid_area_size = item.grid_area_size(
        Inline,
        columns,
        rows,
        inner_node_size,
        base_size_estimate,
      )
      let new_min_content_contribution = item.min_content_contribution(
        view,
        Inline,
        grid_area_size,
      )
      if Some(new_min_content_contribution) !=
        item.min_content_contribution_cache.width {
        any_changed = true
      }
      item.grid_area_size_cache = Some(grid_area_size)
      item.min_content_contribution_cache = {
        ..item.min_content_contribution_cache,
        width: Some(new_min_content_contribution),
      }
      item.max_content_contribution_cache = {
        ..item.max_content_contribution_cache,
        width: None,
      }
      item.minimum_contribution_cache = {
        ..item.minimum_contribution_cache,
        width: None,
      }
    }
    any_changed
  }
  if !rerun_column_sizing {
    rerun_column_sizing = intrinsic_column_contribution_changed
  }
  if rerun_row_sizing {
    for item in items {
      item.grid_area_size_cache = None
      item.min_content_contribution_cache = {
        ..item.min_content_contribution_cache,
        height: None,
      }
      item.max_content_contribution_cache = {
        ..item.max_content_contribution_cache,
        height: None,
      }
      item.minimum_contribution_cache = {
        ..item.minimum_contribution_cache,
        height: None,
      }
    }
  }
  if rerun_column_sizing {
    grid_track_sizing_algorithm(
      view,
      Inline,
      inner_min_size.width,
      inner_max_size.width,
      justify_content,
      align_content,
      available_grid_space,
      inner_node_size,
      columns,
      rows,
      items,
      base_size_estimate,
      has_baseline_aligned_item,
    )
    // 列宽可能变了，网格项按内容算的高度贡献得重算（除非行反正要重算，缓存已经清了）
    if !rerun_row_sizing {
      let mut any_changed = false
      for item in items {
        if !item.crosses_intrinsic_row {
          continue
        }
        let grid_area_size = item.grid_area_size(
          Block,
          rows,
          columns,
          inner_node_size,
          base_size_estimate,
        )
        let new_min_content_contribution = item.min_content_contribution(
          view,
          Block,
          grid_area_size,
        )
        if Some(new_min_content_contribution) !=
          item.min_content_contribution_cache.height {
          any_changed = true
        }
        item.grid_area_size_cache = Some(grid_area_size)
        item.min_content_contribution_cache = {
          ..item.min_content_contribution_cache,
          height: Some(new_min_content_contribution),
        }
        item.max_content_contribution_cache = {
          ..item.max_content_contribution_cache,
          height: None,
        }
        item.minimum_contribution_cache = {
          ..item.minimum_contribution_cache,
          height: None,
        }
      }
      intrinsic_row_contribution_changed = any_changed
      rerun_row_sizing = any_changed
    }
  }
  if rerun_row_sizing {
    grid_track_sizing_algorithm(
      view,
      Block,
      inner_min_size.height,
      inner_max_size.height,
      align_content,
      justify_content,
      available_grid_space,
      inner_node_size,
      rows,
      columns,
      items,
      base_size_estimate,
      false,
    )
  }
  // 贡献变了、重算之后轨道之和也变了的话，容器的尺寸跟着变（有百分比轨道的不算：
  // 那是按容器尺寸算出来的，会循环）
  if (intrinsic_column_contribution_changed && !has_percentage_column) ||
    (intrinsic_row_contribution_changed && !has_percentage_row) {
    container_border_box = grid_container_size(
      resolved_style_size,
      grid_track_base_size_sum(columns),
      grid_track_base_size_sum(rows),
      content_box_inset_sum,
      padding_border_size,
      min_size,
      max_size,
    )
    container_content_box = grid_content_box(
      container_border_box, content_box_inset_sum,
    )
  }

  // 8. 轨道对齐：在容器的内容盒里按 `justify-content` / `align-content` 摆
  let inline_size_without_scrollbar = @util.max_double(
    container_border_box.width - padding_border_size.width,
    0.0,
  )
  let inline_scrollbar_gutter_for_alignment = @util.min_double(
    scrollbar_gutter.x,
    inline_size_without_scrollbar,
  )
  grid_align_tracks(
    container_content_box.width,
    Line(
      start=padding.left,
      end=padding.right + inline_scrollbar_gutter_for_alignment,
    ),
    Line(start=border.left, end=border.right),
    columns,
    justify_content,
  )
  grid_align_tracks(
    container_content_box.height,
    Line(start=padding.top, end=padding.bottom),
    Line(start=border.top, end=border.bottom),
    rows,
    align_content,
  )

  // 9. 定尺寸、对齐、摆放网格项
  for item in items {
    // 网格区域是它两条线之间的范围：线是间距的起点，所以区域不含外面隔着的间距
    let grid_area = Rect(
      top=rows[item.row_indexes.start + 1].offset,
      bottom=rows[item.row_indexes.end].offset,
      left=columns[item.column_indexes.start + 1].offset,
      right=columns[item.column_indexes.end].offset,
    )
    grid_align_and_position_item(
      view,
      item,
      grid_area,
      justify_items,
      align_items,
      item.baseline_shim,
    )
  }

  tree.set_unrounded_layout(node_id, {
    ..Layout::zero(),
    location: Point::zero(),
    size: container_border_box,
  })
  // 绝对定位的子节点（位置、尺寸跟轨道无关，等轨道排完再摆）和隐藏的子节点
  grid_layout_absolute_and_hidden_children(
    view, node_id, columns, rows, final_col_counts, final_row_counts, border, scrollbar_gutter,
    container_border_box, justify_items, align_items,
  )
  // 容器自己的第一条基线：第一行里的网格项的位置加它的基线（没算过基线就是高度）。
  // 优先取第一行里参加基线对齐的网格项
  let mut container_baseline : Double? = None
  if items.length() > 0 {
    let mut first_row = items[0].row_indexes.start
    for item in items {
      first_row = grid_min_int(first_row, item.row_indexes.start)
    }
    let mut chosen : GridItem? = None
    for item in items {
      if item.row_indexes.start == first_row {
        match chosen {
          None => chosen = Some(item)
          Some(current) =>
            // 第一个不参加基线对齐时，找这一行里第一个参加的
            if !current.participates_in_baseline_alignment() &&
              item.participates_in_baseline_alignment() {
              chosen = Some(item)
            }
        }
        if chosen.unwrap().participates_in_baseline_alignment() {
          break
        }
      }
    }
    match chosen {
      Some(item) =>
        container_baseline = Some(
          item.y_position + item.baseline.unwrap_or(item.height),
        )
      None => ()
    }
  }
  tree.set_first_baselines(node_id, Point(x=None, y=container_baseline))
  let resolved_margin = grid_resolve_rect_zero(
    node.style.margin,
    parent_size.width,
  )
  set_effective_margin_states(
    tree,
    node_id,
    margin_collapse_state_from(resolved_margin.top),
    margin_collapse_state_from(resolved_margin.bottom),
  )
}

///|
/// 提前返回：只定下容器自己的尺寸（高度是 0 时表示没算），不摆子节点
fn[C] grid_finish_early(
  view : ChicleView[C],
  node_id : NodeId,
  style : Style,
  parent_size : Size[Double?],
  size : Size[Double],
) -> Unit {
  let tree = view.tree
  tree.set_unrounded_layout(node_id, {
    ..Layout::zero(),
    location: Point::zero(),
    size,
  })
  tree.set_first_baselines(node_id, Point(x=None, y=None))
  let resolved_margin = grid_resolve_rect_zero(style.margin, parent_size.width)
  set_effective_margin_states(
    tree,
    node_id,
    margin_collapse_state_from(resolved_margin.top),
    margin_collapse_state_from(resolved_margin.bottom),
  )
}

///|
/// `grid-row-start` 这类旧的写法：写了的话起点就是那条线，终点还是 `placement` 的
fn grid_item_placement_line(
  placement : Line[GridPlacement],
  legacy_start : Int32?,
) -> Line[GridPlacement] {
  match legacy_start {
    Some(v) => Line(start=PlaceLine(v), end=placement.end)
    None => placement
  }
}

///|
fn grid_track_base_size_sum(tracks : Array[GridTrack]) -> Double {
  let mut sum = 0.0
  for track in tracks {
    sum += track.base_size
  }
  sum
}

///|
/// 容器的边框盒尺寸：写了的轴用写的（按最小、最大尺寸夹过），没写的轴是轨道之和
/// 加上内边距、边框、滚动条；都不小于内边距加边框
fn grid_container_size(
  resolved_style_size : Size[Double?],
  column_sum : Double,
  row_sum : Double,
  content_box_inset_sum : Size[Double],
  padding_border_size : Size[Double],
  min_size : Size[Double?],
  max_size : Size[Double?],
) -> Size[Double] {
  Size(
    width=@util.max_double(
      grid_num_clamp(
        resolved_style_size.width.unwrap_or(
          column_sum + content_box_inset_sum.width,
        ),
        min_size.width,
        max_size.width,
      ),
      padding_border_size.width,
    ),
    height=@util.max_double(
      grid_num_clamp(
        resolved_style_size.height.unwrap_or(
          row_sum + content_box_inset_sum.height,
        ),
        min_size.height,
        max_size.height,
      ),
      padding_border_size.height,
    ),
  )
}

///|
fn grid_content_box(
  container_border_box : Size[Double],
  content_box_inset_sum : Size[Double],
) -> Size[Double] {
  Size(
    width=@util.max_double(
      container_border_box.width - content_box_inset_sum.width,
      0.0,
    ),
    height=@util.max_double(
      container_border_box.height - content_box_inset_sum.height,
      0.0,
    ),
  )
}

///|
/// 两个轴都要的尺寸请求（Taffy `measure_child_size_both`）：`parent_size` 是子节点算
/// 百分比的包含块尺寸（网格项是它的网格区域），`available_space` 是能量它的空间，
/// 两者不是一回事。尺寸取这次请求的返回值：命中缓存时节点上存的布局可能是别的
/// 请求留下的
fn[C] grid_measure_child_size_both(
  view : ChicleView[C],
  node : NodeId,
  known_dimensions : Size[Double?],
  parent_size : Size[Double?],
  available_space : Size[AvailableSpace],
) -> Size[Double] raise ChicleError {
  view.compute_child_layout(
    node,
    layout_input_for_compute_size(
      known_dimensions,
      parent_size,
      available_space,
      InherentSize,
      RequestedBoth,
      Line(start=false, end=false),
    ),
    false,
  ).size
}

///|
/// 完整布局一个子节点（Taffy `perform_child_layout`），`parent_size` 同上。位置先放在
/// 原点，由调用方对齐以后再挪
fn[C] grid_perform_child_layout(
  view : ChicleView[C],
  node : NodeId,
  known_dimensions : Size[Double?],
  parent_size : Size[Double?],
  available_space : Size[AvailableSpace],
) -> Unit raise ChicleError {
  view.place_child(
    node,
    {
      ..layout_input_for_perform_layout(known_dimensions, available_space),
      parent_size,
    },
    Point::zero(),
    false,
  )
}
