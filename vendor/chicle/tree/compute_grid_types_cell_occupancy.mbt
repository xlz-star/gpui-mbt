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
/// 网格项放置时记录哪些格子被占了（Taffy `compute/grid/types/cell_occupancy.rs`）。
/// 每条轨道记一串互不相交的区间，区间用原点零坐标的线号，所以往网格前面加轨道时
/// 不用挪
priv enum CellOccupancyState {
  CellDefinitelyPlaced
  CellAutoPlaced
}

///|
fn grid_cell_state_eq(a : CellOccupancyState, b : CellOccupancyState) -> Bool {
  match (a, b) {
    (CellDefinitelyPlaced, CellDefinitelyPlaced) => true
    (CellAutoPlaced, CellAutoPlaced) => true
    _ => false
  }
}

///|
priv struct OccupiedInterval {
  start : Int32
  /// 区间的终点，不含
  mut end : Int32
  state : CellOccupancyState
}

///|
priv struct TrackIntervals {
  mut intervals : Array[OccupiedInterval]
  /// 自动放置的游标：这条轨道里已经放到哪条线为止（只有自动放置过的轨道才有）
  mut auto_placement_cursor : Int32?
}

///|
fn TrackIntervals::new() -> TrackIntervals {
  { intervals: [], auto_placement_cursor: None, }
}

///|
fn TrackIntervals::is_empty(self : TrackIntervals) -> Bool {
  self.intervals.is_empty()
}

///|
fn TrackIntervals::paint(
  self : TrackIntervals,
  range_start : Int32,
  range_end : Int32,
  state : CellOccupancyState,
) -> Unit {
  if range_start >= range_end {
    return
  }
  let count = self.intervals.length()
  // 常见情形：整段在已有区间之后
  if count == 0 {
    self.intervals.push({ start: range_start, end: range_end, state, })
    return
  }
  let last = self.intervals[count - 1]
  if last.end <= range_start {
    if grid_cell_state_eq(last.state, state) && last.end == range_start {
      last.end = range_end
    } else {
      self.intervals.push({ start: range_start, end: range_end, state, })
    }
    return
  }
  let result : Array[OccupiedInterval] = []
  // 整段或者前半截在要画的范围之前的区间
  for interval in self.intervals {
    if interval.end <= range_start {
      result.push({
        start: interval.start,
        end: interval.end,
        state: interval.state,
      })
    } else if interval.start < range_start {
      result.push({
        start: interval.start,
        end: range_start,
        state: interval.state,
      })
    }
  }
  // 要画的范围，前一个区间同一种状态并且紧挨着时并进去
  let n = result.length()
  if n > 0 &&
    grid_cell_state_eq(result[n - 1].state, state) &&
    result[n - 1].end == range_start {
    result[n - 1].end = range_end
  } else {
    result.push({ start: range_start, end: range_end, state, })
  }
  // 整段或者后半截在要画的范围之后的区间
  for interval in self.intervals {
    let (trimmed_start, trimmed_end) = if interval.start >= range_end {
      (interval.start, interval.end)
    } else if interval.end > range_end {
      (range_end, interval.end)
    } else {
      continue
    }
    let k = result.length()
    if k > 0 &&
      grid_cell_state_eq(result[k - 1].state, interval.state) &&
      result[k - 1].end == trimmed_start {
      result[k - 1].end = trimmed_end
    } else {
      result.push({
        start: trimmed_start,
        end: trimmed_end,
        state: interval.state,
      })
    }
  }
  self.intervals = result
}

///|
/// 和 `range` 重叠的最后一个区间占到的最后一格（线号）
fn TrackIntervals::collision_extent(
  self : TrackIntervals,
  range_start : Int32,
  range_end : Int32,
) -> Int32? {
  let mut found : Int32? = None
  for interval in self.intervals {
    // 从后往前走到终点不越过范围起点的第一个为止
    if interval.end > range_start &&
      interval.start < range_end &&
      interval.end > range_start {
      found = Some(interval.end - 1)
    }
  }
  found
}

///|
priv struct CellOccupancyMatrix {
  columns : TrackCounts
  rows : TrackCounts
  mut row_intervals : Array[TrackIntervals]
  mut column_intervals : Array[TrackIntervals]
}

///|
fn CellOccupancyMatrix::with_track_counts(
  columns : TrackCounts,
  rows : TrackCounts,
) -> CellOccupancyMatrix {
  let row_intervals : Array[TrackIntervals] = []
  for _ in 0..<rows.len() {
    row_intervals.push(TrackIntervals::new())
  }
  let column_intervals : Array[TrackIntervals] = []
  for _ in 0..<columns.len() {
    column_intervals.push(TrackIntervals::new())
  }
  { columns, rows, row_intervals, column_intervals, }
}

///|
fn CellOccupancyMatrix::track_lists(
  self : CellOccupancyMatrix,
  track_axis : AbsoluteAxis,
) -> Array[TrackIntervals] {
  match track_axis {
    Horizontal => self.column_intervals
    Vertical => self.row_intervals
  }
}

///|
fn CellOccupancyMatrix::track_counts(
  self : CellOccupancyMatrix,
  track_type : AbsoluteAxis,
) -> TrackCounts {
  match track_type {
    Horizontal => self.columns
    Vertical => self.rows
  }
}

///|
/// 网格前后加上轨道，让 `row_span`、`col_span` 都落在网格里
fn CellOccupancyMatrix::expand_to_fit_range(
  self : CellOccupancyMatrix,
  row_span : Line[Int32],
  col_span : Line[Int32],
) -> Unit {
  let req_negative_rows = grid_max_int(
    -self.rows.negative_implicit - row_span.start,
    0,
  )
  let req_positive_rows = grid_max_int(
    row_span.end - self.rows.implicit_end_line(),
    0,
  )
  let req_negative_cols = grid_max_int(
    -self.columns.negative_implicit - col_span.start,
    0,
  )
  let req_positive_cols = grid_max_int(
    col_span.end - self.columns.implicit_end_line(),
    0,
  )
  if req_negative_rows > 0 {
    let grown : Array[TrackIntervals] = []
    for _ in 0..<req_negative_rows {
      grown.push(TrackIntervals::new())
    }
    for track in self.row_intervals {
      grown.push(track)
    }
    self.row_intervals = grown
  }
  if req_positive_rows > 0 {
    for _ in 0..<req_positive_rows {
      self.row_intervals.push(TrackIntervals::new())
    }
  }
  if req_negative_cols > 0 {
    let grown : Array[TrackIntervals] = []
    for _ in 0..<req_negative_cols {
      grown.push(TrackIntervals::new())
    }
    for track in self.column_intervals {
      grown.push(track)
    }
    self.column_intervals = grown
  }
  if req_positive_cols > 0 {
    for _ in 0..<req_positive_cols {
      self.column_intervals.push(TrackIntervals::new())
    }
  }
  self.rows.negative_implicit += req_negative_rows
  self.rows.positive_implicit += req_positive_rows
  self.columns.negative_implicit += req_negative_cols
  self.columns.positive_implicit += req_positive_cols
}

///|
/// 把一块区域记成已占用，网格不够宽（高）时先加轨道
fn CellOccupancyMatrix::mark_area_as(
  self : CellOccupancyMatrix,
  primary_axis : AbsoluteAxis,
  primary_span : Line[Int32],
  secondary_span : Line[Int32],
  value : CellOccupancyState,
) -> Unit {
  let (row_span, column_span) = match primary_axis {
    Horizontal => (secondary_span, primary_span)
    Vertical => (primary_span, secondary_span)
  }
  self.expand_to_fit_range(row_span, column_span)
  if value is CellAutoPlaced &&
    primary_span.start < primary_span.end &&
    secondary_span.start < secondary_span.end {
    self.advance_auto_placement_cursor(
      primary_axis,
      secondary_span.start,
      primary_span.end,
    )
  }
  let row_range = self.rows.oz_line_range_to_track_range(row_span)
  let col_range = self.columns.oz_line_range_to_track_range(column_span)
  for row_index in row_range.start..<row_range.end {
    self.row_intervals[row_index].paint(
      column_span.start,
      column_span.end,
      value,
    )
  }
  for column_index in col_range.start..<col_range.end {
    self.column_intervals[column_index].paint(
      row_span.start,
      row_span.end,
      value,
    )
  }
}

///|
/// `secondary_span` 覆盖的每条轨道里，和 `primary_span` 撞上的最后一格后面一条线的
/// 位置；哪里都不撞时是 None
fn CellOccupancyMatrix::line_area_collision_jump(
  self : CellOccupancyMatrix,
  primary_axis : AbsoluteAxis,
  primary_span : Line[Int32],
  secondary_span : Line[Int32],
) -> Int32? {
  let track_lists = self.track_lists(primary_axis.grid_other())
  let secondary_counts = self.track_counts(primary_axis.grid_other())
  let secondary_range = secondary_counts.oz_line_range_to_track_range(
    secondary_span,
  )
  // 网格外面的格子当作没被占
  let secondary_start = grid_max_int(secondary_range.start, 0)
  let secondary_end = grid_min_int(secondary_range.end, track_lists.length())
  let mut extent : Int32? = None
  for secondary_index in secondary_start..<secondary_end {
    let cell = track_lists[secondary_index].collision_extent(
      primary_span.start,
      primary_span.end,
    )
    match cell {
      None => ()
      Some(cell) =>
        extent = Some(
          match extent {
            None => cell
            Some(best) => grid_max_int(best, cell)
          },
        )
    }
  }
  extent.map(fn(cell) { cell + 1 })
}

///|
/// `span` 覆盖的轨道里最后一条不空的轨道后面一条线的位置，都空时是 None
fn CellOccupancyMatrix::occupied_track_jump(
  self : CellOccupancyMatrix,
  axis : AbsoluteAxis,
  span : Line[Int32],
) -> Int32? {
  let counts = self.track_counts(axis)
  let track_lists = self.track_lists(axis)
  let range = counts.oz_line_range_to_track_range(span)
  let start = grid_max_int(range.start, 0)
  let end = grid_min_int(range.end, track_lists.length())
  let mut index = end - 1
  let mut found : Int32? = None
  while index >= start {
    if !track_lists[index].is_empty() {
      found = Some(index)
      index = start - 1
    } else {
      index = index - 1
    }
  }
  found.map(fn(track_index) { counts.track_to_prev_oz_line(track_index) + 1 })
}

///|
fn CellOccupancyMatrix::row_is_occupied(
  self : CellOccupancyMatrix,
  row_index : Int32,
) -> Bool {
  row_index < self.row_intervals.length() &&
  !self.row_intervals[row_index].is_empty()
}

///|
fn CellOccupancyMatrix::column_is_occupied(
  self : CellOccupancyMatrix,
  column_index : Int32,
) -> Bool {
  column_index < self.column_intervals.length() &&
  !self.column_intervals[column_index].is_empty()
}

///|
/// `start_at` 这条线后面那条轨道（在 `track_type` 的另一条轴上）的自动放置游标，
/// 没有这条轨道或者没有游标时是 None
fn CellOccupancyMatrix::auto_placement_cursor(
  self : CellOccupancyMatrix,
  track_type : AbsoluteAxis,
  start_at : Int32,
) -> Int32? {
  let track_counts = self.track_counts(track_type.grid_other())
  let track_index = track_counts.oz_line_to_next_track(start_at)
  let track_lists = self.track_lists(track_type.grid_other())
  if track_index < 0 || track_index >= track_lists.length() {
    None
  } else {
    track_lists[track_index].auto_placement_cursor
  }
}

///|
/// 自动放置以后，`secondary_start` 后面那条轨道的游标推进到 `primary_end`
fn CellOccupancyMatrix::advance_auto_placement_cursor(
  self : CellOccupancyMatrix,
  primary_axis : AbsoluteAxis,
  secondary_start : Int32,
  primary_end : Int32,
) -> Unit {
  let track_index = self
    .track_counts(primary_axis.grid_other())
    .oz_line_to_next_track(secondary_start)
  let tracks = match primary_axis {
    Horizontal => self.row_intervals
    Vertical => self.column_intervals
  }
  if track_index < 0 || track_index >= tracks.length() {
    return
  }
  tracks[track_index].auto_placement_cursor = match
    tracks[track_index].auto_placement_cursor {
    Some(cursor) => Some(grid_max_int(cursor, primary_end))
    None => Some(primary_end)
  }
}

///|
/// 两条线之间的轨道在占用矩阵里的下标范围，终点不含
fn TrackCounts::oz_line_range_to_track_range(
  self : TrackCounts,
  input : Line[Int32],
) -> Line[Int32] {
  Line(
    start=self.oz_line_to_next_track(input.start),
    end=self.oz_line_to_next_track(input.end),
  )
}

///|
fn AbsoluteAxis::grid_other(self : AbsoluteAxis) -> AbsoluteAxis {
  match self {
    Horizontal => Vertical
    Vertical => Horizontal
  }
}
