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
/// 放置网格项，顺带确定隐式网格有多少条轨道（Taffy `compute/grid/placement.rs`，
/// https://www.w3.org/TR/css-grid-1/#placement）。`items` 和 `placements` 都按文档顺序
fn grid_place_grid_items(
  cell_occupancy_matrix : CellOccupancyMatrix,
  items : Array[GridItem],
  placements : Array[GridItemPlacement],
  grid_auto_flow : GridAutoFlow,
) -> Unit {
  let primary_axis = grid_auto_flow.primary_axis()
  let secondary_axis = primary_axis.grid_other()

  // 1. 两条轴的位置都确定的
  for i, item in items {
    let placement = placements[i]
    if !(placement.horizontal.is_definite() && placement.vertical.is_definite()) {
      continue
    }
    let primary_span = placement.get(primary_axis).resolve_definite_grid_lines()
    let secondary_span = placement
      .get(secondary_axis)
      .resolve_definite_grid_lines()
    grid_record_grid_placement(
      cell_occupancy_matrix,
      item,
      primary_axis,
      primary_span,
      secondary_span,
      CellDefinitelyPlaced,
    )
  }

  // 2. 只有副轴的位置确定的
  for i, item in items {
    let placement = placements[i]
    if !(placement.get(secondary_axis).is_definite() &&
      !placement.get(primary_axis).is_definite()) {
      continue
    }
    let spans = grid_place_definite_secondary_axis_item(
      cell_occupancy_matrix, placement, grid_auto_flow,
    )
    grid_record_grid_placement(
      cell_occupancy_matrix,
      item,
      primary_axis,
      spans.0,
      spans.1,
      CellAutoPlaced,
    )
  }

  // 3. 列数这时已经定了：显式网格的列，加上前面两步和网格尺寸估计补上的隐式列
  //
  // 4. 其余的网格项（只有主轴的位置确定，或者两条轴都不确定）
  let primary_axis_grid_start_line = cell_occupancy_matrix
    .track_counts(primary_axis)
    .implicit_start_line()
  let secondary_axis_grid_start_line = cell_occupancy_matrix
    .track_counts(secondary_axis)
    .implicit_start_line()
  let grid_start_position = (
    primary_axis_grid_start_line, secondary_axis_grid_start_line,
  )
  let mut grid_position = grid_start_position
  for i, item in items {
    let placement = placements[i]
    if placement.get(secondary_axis).is_definite() {
      continue
    }
    let spans = grid_place_indefinitely_positioned_item(
      cell_occupancy_matrix, placement, grid_auto_flow, grid_position,
    )
    grid_record_grid_placement(
      cell_occupancy_matrix,
      item,
      primary_axis,
      spans.0,
      spans.1,
      CellAutoPlaced,
    )
    // dense 每放一个都从头找，会把前面的空洞填上；不然从这一个的后面接着放
    grid_position = if grid_auto_flow.is_dense() {
      grid_start_position
    } else {
      (spans.0.end, spans.1.start)
    }
  }
}

///|
fn GridItemPlacement::get(
  self : GridItemPlacement,
  axis : AbsoluteAxis,
) -> OzLine {
  match axis {
    Horizontal => self.horizontal
    Vertical => self.vertical
  }
}

///|
/// 副轴的位置确定：从游标（dense 时从网格开头）起沿主轴找第一个放得下的位置
fn grid_place_definite_secondary_axis_item(
  cell_occupancy_matrix : CellOccupancyMatrix,
  placement : GridItemPlacement,
  auto_flow : GridAutoFlow,
) -> (Line[Int32], Line[Int32]) {
  let primary_axis = auto_flow.primary_axis()
  let secondary_axis = primary_axis.grid_other()
  let primary_axis_grid_start_line = cell_occupancy_matrix
    .track_counts(primary_axis)
    .implicit_start_line()
  let secondary_axis_placement = placement
    .get(secondary_axis)
    .resolve_definite_grid_lines()
  let starting_position = if auto_flow.is_dense() {
    primary_axis_grid_start_line
  } else {
    match
      cell_occupancy_matrix.auto_placement_cursor(
        primary_axis,
        secondary_axis_placement.start,
      ) {
      Some(cursor) => cursor
      None => primary_axis_grid_start_line
    }
  }
  let primary_axis_span = placement.get(primary_axis).indefinite_span()
  let mut position = starting_position
  for _ in 0..<GRID_PLACEMENT_MAX_STEPS {
    let primary_axis_placement = grid_resolve_indefinite_span(
      position, primary_axis_span,
    )
    match
      cell_occupancy_matrix.line_area_collision_jump(
        primary_axis, primary_axis_placement, secondary_axis_placement,
      ) {
      None => return (primary_axis_placement, secondary_axis_placement)
      Some(next_position) => position = next_position
    }
  }
  let fallback = grid_resolve_indefinite_span(position, primary_axis_span)
  (fallback, secondary_axis_placement)
}

///|
/// 两条轴都不确定，或者只有主轴的位置确定（Taffy `place_indefinitely_positioned_item`）
fn grid_place_indefinitely_positioned_item(
  cell_occupancy_matrix : CellOccupancyMatrix,
  placement : GridItemPlacement,
  auto_flow : GridAutoFlow,
  grid_position : (Int32, Int32),
) -> (Line[Int32], Line[Int32]) {
  let primary_axis = auto_flow.primary_axis()
  let secondary_axis = primary_axis.grid_other()
  let primary_placement_style = placement.get(primary_axis)
  let secondary_placement_style = placement.get(secondary_axis)
  let secondary_span_count = secondary_placement_style.indefinite_span()
  let has_definite_primary_axis_position = primary_placement_style.is_definite()
  let primary_axis_grid_start_line = cell_occupancy_matrix
    .track_counts(primary_axis)
    .implicit_start_line()
  let primary_axis_grid_end_line = cell_occupancy_matrix
    .track_counts(primary_axis)
    .implicit_end_line()
  let secondary_axis_grid_start_line = cell_occupancy_matrix
    .track_counts(secondary_axis)
    .implicit_start_line()
  let (primary_start, secondary_start) = grid_position
  let mut secondary_idx = secondary_start

  if has_definite_primary_axis_position {
    let primary_span = primary_placement_style.resolve_definite_grid_lines()
    // 主轴的位置固定，副轴一格一格往后找
    secondary_idx = if auto_flow.is_dense() {
      secondary_axis_grid_start_line
    } else if primary_span.start < primary_start {
      grid_advance_position(secondary_idx)
    } else {
      secondary_idx
    }
    let mut secondary_span = grid_resolve_indefinite_span(
      secondary_idx, secondary_span_count,
    )
    for _ in 0..<GRID_PLACEMENT_MAX_STEPS {
      secondary_span = grid_resolve_indefinite_span(
        secondary_idx, secondary_span_count,
      )
      match
        cell_occupancy_matrix.line_area_collision_jump(
          secondary_axis, secondary_span, primary_span,
        ) {
        None => return (primary_span, secondary_span)
        Some(next_position) => secondary_idx = next_position
      }
    }
    return (primary_span, secondary_span)
  }
  let primary_span_count = primary_placement_style.indefinite_span()
  // 跨过主轴上所有轨道的网格项只能放在主轴的开头，并且副轴跨过的轨道都得是空的
  let spans_all_primary_tracks = primary_span_count >=
    cell_occupancy_matrix.track_counts(primary_axis).len()
  // 沿主轴找到已有轨道的尽头，再回到开头、副轴往下（或往右）挪一格
  let mut primary_idx = primary_start
  let mut primary_span = grid_resolve_indefinite_span(
    primary_idx, primary_span_count,
  )
  let mut secondary_span = grid_resolve_indefinite_span(
    secondary_idx, secondary_span_count,
  )
  for _ in 0..<GRID_PLACEMENT_MAX_STEPS {
    primary_span = grid_resolve_indefinite_span(primary_idx, primary_span_count)
    secondary_span = grid_resolve_indefinite_span(
      secondary_idx, secondary_span_count,
    )
    let primary_out_of_bounds = primary_span.end > primary_axis_grid_end_line
    if primary_out_of_bounds {
      // 从起点起就放不下的话再找也放不下，交出去夹在网格范围里
      if primary_idx == primary_axis_grid_start_line {
        return (primary_span, secondary_span)
      }
      secondary_idx = grid_advance_position(secondary_idx)
      primary_idx = primary_axis_grid_start_line
      continue
    }
    if spans_all_primary_tracks {
      match
        cell_occupancy_matrix.occupied_track_jump(
          secondary_axis, secondary_span,
        ) {
        Some(next_position) => {
          secondary_idx = next_position
          primary_idx = primary_axis_grid_start_line
          continue
        }
        None => return (primary_span, secondary_span)
      }
    }
    match
      cell_occupancy_matrix.line_area_collision_jump(
        primary_axis, primary_span, secondary_span,
      ) {
      None => return (primary_span, secondary_span)
      Some(next_position) => primary_idx = next_position
    }
  }
  (primary_span, secondary_span)
}

///|
/// 找位置的循环步数的上限。位置都夹在正负一万条线以内，正常走不到这么多步，
/// 只是保证不会死循环
const GRID_PLACEMENT_MAX_STEPS : Int32 = 2_000_000

///|
/// 记下网格项的位置并占用那块区域（Taffy `record_grid_placement`）
fn grid_record_grid_placement(
  cell_occupancy_matrix : CellOccupancyMatrix,
  item : GridItem,
  primary_axis : AbsoluteAxis,
  primary_span : Line[Int32],
  secondary_span : Line[Int32],
  placement_type : CellOccupancyState,
) -> Unit {
  // 夹在允许的网格范围里，免得加隐式轨道时算术溢出
  // https://www.w3.org/TR/css-grid-1/#overlarge-grids
  let primary_span = grid_clamp_span_to_limited_grid(primary_span)
  let secondary_span = grid_clamp_span_to_limited_grid(secondary_span)
  cell_occupancy_matrix.mark_area_as(
    primary_axis, primary_span, secondary_span, placement_type,
  )
  let (column, row) = match primary_axis {
    Horizontal => (primary_span, secondary_span)
    Vertical => (secondary_span, primary_span)
  }
  item.column = column
  item.row = row
}
