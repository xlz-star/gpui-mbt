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
/// 一个轴上的轨道数估计（Taffy `compute/grid/implicit_grid.rs`）。只是为了让占用矩阵
/// 一开始就有足够的轨道，少一些扩容；放网格项的时候还会按需再加
fn grid_compute_size_estimate(
  explicit_col_count : Int32,
  explicit_row_count : Int32,
  placements : Array[GridItemPlacement],
) -> (TrackCounts, TrackCounts) {
  let mut col_min = 0
  let mut col_max = 0
  let mut col_max_span = 0
  let mut row_min = 0
  let mut row_max = 0
  let mut row_max_span = 0
  for placement in placements {
    let col = grid_child_min_line_max_line_span(placement.horizontal)
    let row = grid_child_min_line_max_line_span(placement.vertical)
    col_min = grid_min_int(col_min, col.0)
    col_max = grid_max_int(col_max, col.1)
    col_max_span = grid_max_int(col_max_span, col.2)
    row_min = grid_min_int(row_min, row.0)
    row_max = grid_max_int(row_max, row.1)
    row_max_span = grid_max_int(row_max_span, row.2)
  }
  let negative_cols = if col_min < 0 { -col_min } else { 0 }
  let mut positive_cols = if col_max > explicit_col_count {
    col_max - explicit_col_count
  } else {
    0
  }
  let negative_rows = if row_min < 0 { -row_min } else { 0 }
  let mut positive_rows = if row_max > explicit_row_count {
    row_max - explicit_row_count
  } else {
    0
  }
  let total_cols = negative_cols + explicit_col_count + positive_cols
  if total_cols < col_max_span {
    positive_cols = col_max_span - explicit_col_count - negative_cols
  }
  let total_rows = negative_rows + explicit_row_count + positive_rows
  if total_rows < row_max_span {
    positive_rows = row_max_span - explicit_row_count - negative_rows
  }
  (
    {
      negative_implicit: negative_cols,
      explicit: explicit_col_count,
      positive_implicit: positive_cols,
    },
    {
      negative_implicit: negative_rows,
      explicit: explicit_row_count,
      positive_implicit: positive_rows,
    },
  )
}

///|
/// 一条轴上的位置：最靠前的线、最靠后的线、跨度（只有两头都不确定的才要算跨度，
/// 其余的位置靠前后两条线就够估计了）
fn grid_child_min_line_max_line_span(oz_line : OzLine) -> (Int32, Int32, Int32) {
  // 8.3.1 位置的冲突处理：两条线时起点在终点后面就对调，相等时去掉终点
  let min = match (oz_line.start, oz_line.end) {
    (OzLine(track1), OzLine(track2)) =>
      if track1 == track2 {
        track1
      } else {
        grid_min_int(track1, track2)
      }
    (OzLine(track), OzAuto) => track
    (OzLine(track), OzSpan(_)) => track
    (OzAuto, OzLine(track)) => track - 1
    (OzSpan(span), OzLine(track)) => track - span
    _ => 0
  }
  let max = match (oz_line.start, oz_line.end) {
    (OzLine(track1), OzLine(track2)) =>
      if track1 == track2 {
        track1 + 1
      } else {
        grid_max_int(track1, track2)
      }
    (OzLine(track), OzAuto) => track + 1
    (OzLine(track), OzSpan(span)) => track + span
    (OzAuto, OzLine(track)) => track
    (OzSpan(_), OzLine(track)) => track
    _ => 0
  }
  let span = match (oz_line.start, oz_line.end) {
    (OzAuto | OzSpan(_), OzAuto | OzSpan(_)) => oz_line.indefinite_span()
    _ => 1
  }
  (grid_max_int(min, MIN_OZ_LINE), grid_min_int(max, MAX_OZ_LINE), span)
}
