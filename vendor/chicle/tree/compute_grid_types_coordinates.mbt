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
/// 每个方向上从显式网格起点（原点零坐标的 0 号线）数起的最大轨道数，也是单个网格项
/// 的最大跨度（Taffy `compute/grid/types/coordinates.rs`）
const MAX_GRID_TRACKS : Int32 = 10_000

///|
const MIN_OZ_LINE : Int32 = -10_000

///|
const MAX_OZ_LINE : Int32 = 10_000

///|
/// 已经换到“原点零坐标”的网格项位置：`Line` 是线号，`Span` 是跨度
priv enum OzPlacement {
  OzAuto
  OzLine(Int32)
  OzSpan(Int32)
}

///|
/// 一个网格项在一条轴上的位置，起点和终点各是一个 `OzPlacement`
type OzLine = Line[OzPlacement]

///|
/// 一个网格项在两条轴上的位置
priv struct GridItemPlacement {
  horizontal : OzLine
  vertical : OzLine
}

///|
/// CSS 的线号换成原点零坐标：显式网格最左边（最上边）的线是 1，最右边是 -1，0 不合法
fn grid_line_into_origin_zero(
  line : Int32,
  explicit_track_count : Int32,
) -> Int32 {
  let line = line.clamp(min=-32768, max=32767)
  let oz_line = if line > 0 {
    line - 1
  } else {
    line + explicit_track_count + 1
  }
  oz_line.clamp(min=MIN_OZ_LINE, max=MAX_OZ_LINE)
}

///|
fn grid_placement_into_origin_zero(
  placement : GridPlacement,
  explicit_track_count : Int32,
) -> OzPlacement {
  match placement {
    PlaceAuto => OzAuto
    PlaceLine(0) => OzAuto
    PlaceLine(line) =>
      OzLine(grid_line_into_origin_zero(line, explicit_track_count))
    // 跨度 0 不合法，按 1 算
    PlaceSpan(span) => OzSpan(span.clamp(min=1, max=MAX_GRID_TRACKS))
  }
}

///|
fn grid_placement_line_into_origin_zero(
  placement : Line[GridPlacement],
  explicit_track_count : Int32,
) -> OzLine {
  Line(
    start=grid_placement_into_origin_zero(placement.start, explicit_track_count),
    end=grid_placement_into_origin_zero(placement.end, explicit_track_count),
  )
}

///|
/// 至少一头是线号时位置就是确定的
fn OzLine::is_definite(self : OzLine) -> Bool {
  self.start is OzLine(_) || self.end is OzLine(_)
}

///|
/// 不确定的位置的跨度（Taffy `Line::indefinite_span`）
fn OzLine::indefinite_span(self : OzLine) -> Int32 {
  match (self.start, self.end) {
    (OzLine(_), OzAuto) => 1
    (OzAuto, OzLine(_)) => 1
    (OzAuto, OzAuto) => 1
    (OzLine(_), OzSpan(span)) => span
    (OzSpan(span), OzLine(_)) => span
    (OzSpan(span), OzAuto) => span
    (OzAuto, OzSpan(span)) => span
    (OzSpan(span), OzSpan(_)) => span
    (OzLine(_), OzLine(_)) => 1
  }
}

///|
/// 确定的位置：两头都是线号时小的在起点，相等时终点是下一条线；一头是跨度时按跨度
/// 推出另一头
fn OzLine::resolve_definite_grid_lines(self : OzLine) -> Line[Int32] {
  match (self.start, self.end) {
    (OzLine(line1), OzLine(line2)) =>
      if line1 == line2 {
        Line(start=line1, end=line1 + 1)
      } else {
        Line(start=grid_min_int(line1, line2), end=grid_max_int(line1, line2))
      }
    (OzLine(line), OzSpan(span)) => Line(start=line, end=line + span)
    (OzLine(line), OzAuto) => Line(start=line, end=line + 1)
    (OzSpan(span), OzLine(line)) => Line(start=line - span, end=line)
    (OzAuto, OzLine(line)) => Line(start=line - 1, end=line)
    _ => Line(start=0, end=1)
  }
}

///|
/// 绝对定位的网格项：线号是确定的线，跨度另一头不是线号时是 None，auto 是 None。
/// None 的那一头最后落到网格容器内边距盒的边上
fn OzLine::resolve_absolutely_positioned(self : OzLine) -> Line[Int32?] {
  match (self.start, self.end) {
    (OzLine(line1), OzLine(line2)) =>
      if line1 == line2 {
        Line(start=Some(line1), end=Some(line1 + 1))
      } else {
        Line(
          start=Some(grid_min_int(line1, line2)),
          end=Some(grid_max_int(line1, line2)),
        )
      }
    (OzLine(line), OzSpan(span)) =>
      Line(start=Some(line), end=Some(line + span))
    (OzLine(line), OzAuto) => Line(start=Some(line), end=None)
    (OzSpan(span), OzLine(line)) =>
      Line(start=Some(line - span), end=Some(line))
    (OzAuto, OzLine(line)) => Line(start=None, end=Some(line))
    _ => Line(start=None, end=None)
  }
}

///|
/// 两条线之间跨过几条轨道
fn Line::oz_span(self : Line[Int32]) -> Int32 {
  grid_max_int(self.end - self.start, 0)
}

///|
/// 下一个位置，到 32767 为止
fn grid_advance_position(position : Int32) -> Int32 {
  grid_min_int(position + 1, 32767)
}

///|
/// 从 `position` 起跨 `span` 条轨道的位置，两头都夹在 16 位整数的范围里
fn grid_resolve_indefinite_span(position : Int32, span : Int32) -> Line[Int32] {
  Line(
    start=position.clamp(min=-32768, max=32767),
    end=(position + span).clamp(min=-32768, max=32767),
  )
}

///|
/// 把位置夹在允许的网格范围里
fn grid_clamp_span_to_limited_grid(span : Line[Int32]) -> Line[Int32] {
  let start = span.start.clamp(min=MIN_OZ_LINE, max=MAX_OZ_LINE - 1)
  let end = span.end.clamp(min=start + 1, max=MAX_OZ_LINE)
  Line(start~, end~)
}

///|
fn grid_max_int(a : Int32, b : Int32) -> Int32 {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn grid_min_int(a : Int32, b : Int32) -> Int32 {
  if a < b {
    a
  } else {
    b
  }
}
