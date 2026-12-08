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
/// 绝对定位的盒子在一条轴上的定位参数（Taffy `compute/oof.rs` 的 `OofAxis`）。
/// 网格容器是它直接子节点里绝对定位的那些的包含块，它们的定位区域是
/// `grid-row` / `grid-column` 指的那块网格区域，没指的话是内边距盒
/// https://www.w3.org/TR/css-position-3
priv struct GridOofAxis {
  /// 定位区域在这条轴上的长度
  cb_size : Double
  /// 两边的 inset，auto 是 None
  inset : Line[Double?]
  /// 两边的外边距，auto 是 None
  margin : Line[Double?]
  /// 静态位置矩形在这条轴上的范围，相对定位区域
  static_area : Line[Double]
  /// 静态位置矩形里怎么对齐：0 起点，1 终点，2 居中
  static_edge : Int32
  /// 自己的对齐方式（没写时 normal，不看容器的 `*-items`）：0 normal，1 stretch，
  /// 2 start，3 center，4 end
  alignment : Int32
  /// 行内轴
  is_inline : Bool
  /// 容器在这条轴上是不是滚动容器
  is_scroll_axis : Bool
}

///|
const GRID_OOF_ALIGNMENT_NORMAL : Int32 = 0

///|
const GRID_OOF_ALIGNMENT_STRETCH : Int32 = 1

///|
const GRID_OOF_ALIGNMENT_CENTER : Int32 = 3

///|
const GRID_OOF_ALIGNMENT_END : Int32 = 4

///|
const GRID_STATIC_EDGE_START : Int32 = 0

///|
const GRID_STATIC_EDGE_END : Int32 = 1

///|
const GRID_STATIC_EDGE_CENTER : Int32 = 2

///|
/// 自己的对齐方式换成数字（Taffy `OofAlignment::from_resolved`）
fn grid_oof_alignment_from_self(alignment : AlignItems?) -> Int32 {
  match alignment {
    None => GRID_OOF_ALIGNMENT_NORMAL
    Some(ItemsStretch) => GRID_OOF_ALIGNMENT_STRETCH
    Some(ItemsCenter) => GRID_OOF_ALIGNMENT_CENTER
    Some(ItemsEnd) | Some(ItemsFlexEnd) => GRID_OOF_ALIGNMENT_END
    // 基线对齐的回落是起点对齐
    Some(ItemsStart) | Some(ItemsFlexStart) | Some(ItemsBaseline) => 2
  }
}

///|
/// 静态位置矩形里的对齐方式（Taffy `AxisStaticPosition::from_alignment`）：
/// 终点类是终点，居中是居中，其余（包括 normal、stretch、基线）都是起点
fn grid_static_edge_from_alignment(alignment : AlignItems?) -> Int32 {
  match alignment {
    Some(ItemsEnd) | Some(ItemsFlexEnd) => GRID_STATIC_EDGE_END
    Some(ItemsCenter) => GRID_STATIC_EDGE_CENTER
    _ => GRID_STATIC_EDGE_START
  }
}

///|
fn grid_align_in_line(
  container : Line[Double],
  size : Double,
  edge : Int32,
) -> Double {
  match edge {
    GRID_STATIC_EDGE_END => container.end - size
    GRID_STATIC_EDGE_CENTER => (container.start + container.end - size) / 2.0
    _ => container.start
  }
}

///|
/// inset 修改过的包含块（IMCB）：扣掉两边的 inset。一边是 auto 时当 0；两边都是
/// auto 时按静态位置矩形来：静态位置在起点，包含块从静态位置矩形的起点到包含块的
/// 终点；在终点，从 0 到静态位置矩形的终点；居中时以静态位置的中心为中心，不超出
/// 离得近的那条边。两边的 inset 把包含块挤成负的时，弱的那一边让步
/// https://www.w3.org/TR/css-position-3/#resolving-insets
fn GridOofAxis::inset_modified_containing_block(
  self : GridOofAxis,
) -> Line[Double] {
  let imcb = match (self.inset.start, self.inset.end) {
    (Some(start), Some(end)) => Line(start~, end=self.cb_size - end)
    // 单独一边 auto 的 inset 当 0
    (Some(start), None) => Line(start~, end=self.cb_size)
    (None, Some(end)) => Line(start=0.0, end=self.cb_size - end)
    (None, None) =>
      match self.static_edge {
        GRID_STATIC_EDGE_END => Line(start=0.0, end=self.static_area.end)
        GRID_STATIC_EDGE_CENTER => {
          let center = (self.static_area.start + self.static_area.end) / 2.0
          let start_distance = center
          let end_distance = self.cb_size - center
          if @util.abs_double(start_distance) <= @util.abs_double(end_distance) {
            Line(start=0.0, end=2.0 * start_distance)
          } else {
            Line(start=self.cb_size - 2.0 * end_distance, end=self.cb_size)
          }
        }
        _ => Line(start=self.static_area.start, end=self.cb_size)
      }
  }
  // 弱的 inset 让步：两个 inset 都有，或者缺的是终点那一边，是终点让步；
  // 缺的是起点那一边，是起点让步
  let start_is_weaker = self.inset.start is None && self.inset.end is Some(_)
  if imcb.end < imcb.start {
    if start_is_weaker {
      Line(start=imcb.end, end=imcb.end)
    } else {
      Line(start=imcb.start, end=imcb.start)
    }
  } else {
    imcb
  }
}

///|
fn GridOofAxis::inset_modified_containing_block_size(
  self : GridOofAxis,
) -> Double {
  let imcb = self.inset_modified_containing_block()
  imcb.end - imcb.start
}

///|
/// 拉伸适配尺寸：IMCB 扣掉不是 auto 的外边距，不小于 0
fn GridOofAxis::stretch_fit_size(self : GridOofAxis) -> Double {
  let non_auto_margin_sum = self.margin.start.unwrap_or(0.0) +
    self.margin.end.unwrap_or(0.0)
  @util.max_double(
    self.inset_modified_containing_block_size() - non_auto_margin_sum,
    0.0,
  )
}

///|
/// 两边的 inset 都有，并且对齐方式是 stretch（没写时 normal 也算）时，自动尺寸就是
/// 拉伸适配尺寸
fn GridOofAxis::is_stretch_sized(self : GridOofAxis) -> Bool {
  let no_auto_inset = self.inset.start is Some(_) && self.inset.end is Some(_)
  no_auto_inset &&
  (
    self.alignment == GRID_OOF_ALIGNMENT_STRETCH ||
    self.alignment == GRID_OOF_ALIGNMENT_NORMAL
  )
}

///|
/// 解析自动外边距：inset 不全的时候 auto 当 0；两边 inset 都有才把空闲空间分给
/// 它们。行内轴上空闲空间是负的时候全给终点那一边
/// https://www.w3.org/TR/css-position-3/#abspos-margins
fn GridOofAxis::resolve_margins(
  self : GridOofAxis,
  size : Double,
) -> Line[Double] {
  let both_insets = self.inset.start is Some(_) && self.inset.end is Some(_)
  let imcb = self.inset_modified_containing_block()
  let free_space = imcb.end - imcb.start - size
  match (self.margin.start, self.margin.end) {
    (Some(start), Some(end)) => Line(start~, end~)
    _ if !both_insets =>
      Line(
        start=self.margin.start.unwrap_or(0.0),
        end=self.margin.end.unwrap_or(0.0),
      )
    (Some(start), None) => Line(start~, end=free_space - start)
    (None, Some(end)) => Line(start=free_space - end, end~)
    (None, None) =>
      if free_space < 0.0 && self.is_inline {
        Line(start=0.0, end=free_space)
      } else {
        Line(start=free_space / 2.0, end=free_space / 2.0)
      }
  }
}

///|
/// 盒子的外边距框在 IMCB 里的起点（相对定位区域），加上起点那边的外边距
/// https://www.w3.org/TR/css-position-3/#abspos-alignment
fn GridOofAxis::position(
  self : GridOofAxis,
  size : Double,
  margin : Line[Double],
) -> Double {
  let imcb = self.inset_modified_containing_block()
  match (self.inset.start, self.inset.end) {
    // 两边都是 auto：按静态位置矩形对齐
    (None, None) => {
      let margin_box_size = size + margin.start + margin.end
      grid_align_in_line(self.static_area, margin_box_size, self.static_edge) +
      margin.start
    }
    // 只有一边：外边距框贴在有 inset 的那一边
    (Some(_), None) => imcb.start + margin.start
    (None, Some(_)) => imcb.end - size - margin.end
    (Some(_), Some(_)) => {
      // 有 auto 外边距时空闲空间已经全分给它了
      if self.margin.start is None || self.margin.end is None {
        return imcb.start + margin.start
      }
      let margin_box_size = size + margin.start + margin.end
      let imcb_size = imcb.end - imcb.start
      let edge = match self.alignment {
        GRID_OOF_ALIGNMENT_CENTER => GRID_STATIC_EDGE_CENTER
        GRID_OOF_ALIGNMENT_END => GRID_STATIC_EDGE_END
        _ => GRID_STATIC_EDGE_START
      }
      // 默认的溢出对齐（https://www.w3.org/TR/css-align-3/#auto-safety-position）
      if margin_box_size <= imcb_size ||
        self.alignment == GRID_OOF_ALIGNMENT_NORMAL {
        // 1. 在 IMCB 里放得下：照对齐方式排
        grid_align_in_line(imcb, margin_box_size, edge) + margin.start
      } else {
        // 溢出限定的矩形：IMCB 和包含块的并集，滚动容器的可滚动方向上无限长
        let mut limit = Line(
          start=@util.min_double(imcb.start, 0.0),
          end=@util.max_double(imcb.end, self.cb_size),
        )
        if self.is_scroll_axis {
          limit = { ..limit, end: grid_infinity(), }
        }
        if margin_box_size <= limit.end - limit.start {
          // 2. 在溢出限定的矩形里放得下：盖住 IMCB，在不超出限定的前提下尽量照
          // 对齐方式排
          let start = grid_align_in_line(imcb, margin_box_size, edge)
          @util.max_double(
            @util.min_double(start, limit.end - margin_box_size),
            limit.start,
          ) +
          margin.start
        } else {
          // 3. 在溢出限定的矩形里也放不下：贴着它的起点
          grid_align_in_line(limit, margin_box_size, GRID_STATIC_EDGE_START) +
          margin.start
        }
      }
    }
  }
}

///|
/// 某条轴上轨道的范围：第 `index` 条轨道（下标从 0 起）的起点和终点，相对网格容器
/// 的边框盒
fn grid_track_line(tracks : Array[GridTrack], index : Int32) -> Line[Double] {
  let track = tracks[2 * index + 1]
  Line(start=track.offset, end=track.offset + track.base_size)
}

///|
/// 绝对定位的网格项在某条轴上的定位区域：`grid-row` / `grid-column` 指的线之间
/// 的区域。起点那条线是它后面一条轨道的起点，终点那条线是它前面一条轨道的终点，
/// 所以区域不包括外面的间距；线是 auto 或者在网格之外时落到 `padding_start` /
/// `padding_end`（内边距盒的边）。返回的两条线相对网格容器的边框盒
/// （Taffy `DetailedGridTracksInfo::resolve_absolute_grid_axis`）
fn grid_resolve_absolute_grid_axis(
  placement : Line[GridPlacement],
  counts : TrackCounts,
  tracks : Array[GridTrack],
  padding_start : Double,
  padding_end : Double,
) -> Line[Double] {
  let lines = grid_placement_line_into_origin_zero(placement, counts.explicit).resolve_absolutely_positioned()
  // 指到网格外面的线当作 auto
  let min_line = -counts.negative_implicit
  let max_line = counts.explicit + counts.positive_implicit
  let start_index : Int32? = match lines.start {
    Some(line) if line >= min_line && line <= max_line =>
      Some(line + counts.negative_implicit)
    _ => None
  }
  let end_index : Int32? = match lines.end {
    Some(line) if line >= min_line && line <= max_line =>
      Some(line + counts.negative_implicit)
    _ => None
  }
  let track_count = counts.len()
  let start_position = match start_index {
    Some(index) =>
      if index < track_count {
        grid_track_line(tracks, index).start
      } else if track_count > 0 {
        // 网格的最后一条线
        grid_track_line(tracks, track_count - 1).end
      } else {
        // 这条轴上一条轨道都没有，只有一条线
        tracks[0].offset
      }
    None => padding_start
  }
  let end_position = match end_index {
    Some(0) =>
      if track_count > 0 {
        grid_track_line(tracks, 0).start
      } else {
        // 这条轴上一条轨道都没有，只有一条线，按对齐方式摆好了
        tracks[0].offset
      }
    Some(index) => grid_track_line(tracks, index - 1).end
    None => padding_end
  }
  Line(start=start_position, end=@util.max_double(start_position, end_position))
}

///|
/// 静态位置矩形在某条轴上的范围（相对网格容器的边框盒）：线和
/// `grid_resolve_absolute_grid_axis` 一样解析，auto 或者在网格之外的线落到
/// `padding_start` / `padding_end`（Taffy `resolve_static_position_grid_area`）
fn grid_static_position_grid_axis(
  placement : Line[GridPlacement],
  counts : TrackCounts,
  tracks : Array[GridTrack],
  padding_start : Double,
  padding_end : Double,
) -> Line[Double] {
  let lines = grid_placement_line_into_origin_zero(placement, counts.explicit).resolve_absolutely_positioned()
  let start : Int32? = match lines.start {
    Some(line) => counts.try_track_vec_index(line)
    None => None
  }
  let end : Int32? = match lines.end {
    Some(line) => counts.try_track_vec_index(line)
    None => None
  }
  // 线在轨道向量里的下标是它前面那个间距的
  let start_position = match start {
    Some(index) =>
      if index + 1 < tracks.length() {
        // 起点那条线：后面一条轨道的起点（隔着间距）
        tracks[index + 1].offset
      } else {
        tracks[index].offset
      }
    None => padding_start
  }
  let end_position = match end {
    Some(0) =>
      // 终点那条线是网格的第一条线：第一条轨道的起点，没有轨道就是那条线自己
      if tracks.length() > 1 {
        tracks[1].offset
      } else {
        tracks[0].offset
      }
    // 终点那条线：前面那条轨道的终点（隔着间距），也就是那个间距自己的位置
    Some(index) => tracks[index].offset
    None => padding_end
  }
  Line(start=start_position, end=end_position)
}

///|
/// 外边距按宽度解析，auto 和解析不了的边是 None
fn grid_resolve_margin_opt(
  rect : Rect[Dimension],
  width : Double?,
) -> Rect[Double?] {
  Rect(
    left=grid_resolve_dim(rect.left, width),
    right=grid_resolve_dim(rect.right, width),
    top=grid_resolve_dim(rect.top, width),
    bottom=grid_resolve_dim(rect.bottom, width),
  )
}

///|
/// 摆好网格容器的绝对定位子节点和 `display: none` 的子节点（Taffy 的
/// `compute_oof_layout` 跟在 `compute_grid_layout` 后面那一遍）。所有在流里的
/// 节点都是绝对定位后代的包含块，所以这里只要管直接的子节点。绝对定位的子节点
/// 不占格、不撑出隐式轨道，位置和尺寸跟轨道没关系，等轨道排完再摆
fn[C] grid_layout_absolute_and_hidden_children(
  view : ChicleView[C],
  node_id : NodeId,
  columns : Array[GridTrack],
  rows : Array[GridTrack],
  col_counts : TrackCounts,
  row_counts : TrackCounts,
  border : Rect[Double],
  scrollbar_gutter : Point[Double],
  container_border_box : Size[Double],
  container_justify_items : AlignItems?,
  container_align_items : AlignItems?,
) -> Unit raise ChicleError {
  let tree = view.tree
  let container_overflow = tree.nodes[node_id].style.overflow
  // 定位的参考区域：边框盒扣掉边框和滚动条占的位置
  let padding_start_x = border.left
  let padding_end_x = container_border_box.width -
    border.right -
    scrollbar_gutter.x
  let padding_start_y = border.top
  let padding_end_y = container_border_box.height -
    border.bottom -
    scrollbar_gutter.y
  for child_id in tree.children[node_id] {
    let child = match tree.nodes.get(child_id) {
      Some(c) => c
      None => raise InvalidNodeId(child_id)
    }
    match child.style.display {
      DisplayNone => compute_hidden_layout(tree, child_id)
      _ =>
        if child.style.position is PosAbsolute {
          grid_layout_absolute_child(
            view, child_id, columns, rows, col_counts, row_counts, container_justify_items,
            container_align_items, container_overflow, padding_start_x, padding_end_x,
            padding_start_y, padding_end_y,
          )
        }
    }
  }
}

///|
/// 摆一个绝对定位的子节点（Taffy `layout_oof_box`，网格容器是包含块的情形）
fn[C] grid_layout_absolute_child(
  view : ChicleView[C],
  child_id : NodeId,
  columns : Array[GridTrack],
  rows : Array[GridTrack],
  col_counts : TrackCounts,
  row_counts : TrackCounts,
  container_justify_items : AlignItems?,
  container_align_items : AlignItems?,
  container_overflow : Point[Overflow],
  padding_start_x : Double,
  padding_end_x : Double,
  padding_start_y : Double,
  padding_end_y : Double,
) -> Unit raise ChicleError {
  let tree = view.tree
  let style = tree.nodes[child_id].style
  // 两边的 inset 都是 auto 时按静态位置对齐：静态位置矩形是网格区域，auto 的边
  // 落到内边距盒的边上
  let static_x = grid_static_position_grid_axis(
    style.grid_column,
    col_counts,
    columns,
    padding_start_x,
    padding_end_x,
  )
  let static_y = grid_static_position_grid_axis(
    style.grid_row,
    row_counts,
    rows,
    padding_start_y,
    padding_end_y,
  )
  // 定位区域：网格区域，auto 的边落到内边距盒的边上
  let grid_x = grid_resolve_absolute_grid_axis(
    style.grid_column,
    col_counts,
    columns,
    padding_start_x,
    padding_end_x,
  )
  let grid_y = grid_resolve_absolute_grid_axis(
    style.grid_row,
    row_counts,
    rows,
    padding_start_y,
    padding_end_y,
  )
  let area_width = grid_x.end - grid_x.start
  let area_height = grid_y.end - grid_y.start
  let area_size : Size[Double?] = Size(
    width=Some(area_width),
    height=Some(area_height),
  )
  let aspect_ratio = style.aspect_ratio
  // 外边距、内边距、边框都按定位区域的宽度算；inset 左右按宽度，上下按高度
  let margin = grid_resolve_margin_opt(style.margin, Some(area_width))
  let padding = grid_resolve_rect_zero(style.padding, Some(area_width))
  let border = grid_resolve_rect_zero(style.border, Some(area_width))
  let padding_border_sum = Size(
    width=padding.left + padding.right + border.left + border.right,
    height=padding.top + padding.bottom + border.top + border.bottom,
  )
  let box_sizing_adjustment = if style.box_sizing is ContentBox {
    padding_border_sum
  } else {
    Size::zero()
  }
  // 写了的尺寸按最小、最大尺寸夹过；尺寸的下限是内边距加边框
  let style_size = grid_size_add(
    grid_size_apply_aspect_ratio(
      grid_resolve_size(style.size, area_size),
      aspect_ratio,
    ),
    box_sizing_adjustment,
  )
  let min_size = grid_size_max(
    grid_opt_or_size(
      grid_size_add(
        grid_size_apply_aspect_ratio(
          grid_resolve_size(style.min_size, area_size),
          aspect_ratio,
        ),
        box_sizing_adjustment,
      ),
      grid_size_some(padding_border_sum),
    ),
    padding_border_sum,
  )
  let max_size = grid_size_add(
    grid_size_apply_aspect_ratio(
      grid_resolve_size(style.max_size, area_size),
      aspect_ratio,
    ),
    box_sizing_adjustment,
  )
  let mut known_dimensions = grid_size_clamp(style_size, min_size, max_size)
  // 自己的对齐方式，没写时是 normal：绝对定位的盒子不看容器的 `*-items`
  let justify_self = style.justify_self
  let align_self = style.align_self
  // 静态位置按对齐方式落在静态位置矩形里：自己的 `*-self`，没写时用容器的 `*-items`；
  // 而下面 IMCB 里的对齐只用 `*-self`，没写时是 normal
  let static_justify = match justify_self {
    Some(v) => Some(v)
    None => container_justify_items
  }
  let static_align = match align_self {
    Some(v) => Some(v)
    None => container_align_items
  }
  // 静态位置是相对容器的边框盒的，换成相对定位区域
  let horizontal = {
    ..grid_oof_axis(
      area_width,
      style.inset.left,
      style.inset.right,
      margin.left,
      margin.right,
      static_x.start - grid_x.start,
      static_x.end - grid_x.start,
    ),
    static_edge: grid_static_edge_from_alignment(static_justify),
    alignment: grid_oof_alignment_from_self(justify_self),
    is_inline: true,
    is_scroll_axis: grid_overflow_is_scroll_container(container_overflow.x),
  }
  let vertical = {
    ..grid_oof_axis(
      area_height,
      style.inset.top,
      style.inset.bottom,
      margin.top,
      margin.bottom,
      static_y.start - grid_y.start,
      static_y.end - grid_y.start,
    ),
    static_edge: grid_static_edge_from_alignment(static_align),
    alignment: grid_oof_alignment_from_self(align_self),
    is_inline: false,
    is_scroll_axis: grid_overflow_is_scroll_container(container_overflow.y),
  }
  // 给盒子的边框盒用的可用空间是它的拉伸适配尺寸（IMCB 扣掉不是 auto 的外边距），
  // 再按最小、最大尺寸夹一道
  let stretch_fit_size = Size(
    width=horizontal.stretch_fit_size(),
    height=vertical.stretch_fit_size(),
  )
  let available_space = Size(
    width=@geometry.AvailDefinite(
      grid_num_clamp(stretch_fit_size.width, min_size.width, max_size.width),
    ),
    height=@geometry.AvailDefinite(
      grid_num_clamp(stretch_fit_size.height, min_size.height, max_size.height),
    ),
  )
  // 自动尺寸 https://www.w3.org/TR/css-position-3/#abspos-auto-size：对齐方式是
  // stretch（没写时 normal 也算）并且两边的 inset 都不是 auto 时，是拉伸适配尺寸；
  // 不然是按内容量的尺寸。先解析拉伸适配尺寸，另一条轴的尺寸才能按宽高比传过来。
  // 块轴是依赖宽高比的那条轴，所以行内轴拉伸出来的尺寸按宽高比传给块轴，块轴
  // 自己不拉伸；两边都明确写了 stretch 时两边都拉伸，不管宽高比
  let stretch_width = known_dimensions.width is None &&
    horizontal.is_stretch_sized()
  let stretch_height = known_dimensions.height is None &&
    vertical.is_stretch_sized()
  let both_explicit_stretch = horizontal.alignment == GRID_OOF_ALIGNMENT_STRETCH &&
    vertical.alignment == GRID_OOF_ALIGNMENT_STRETCH
  let stretch_aspect_ratio = if stretch_width &&
    stretch_height &&
    both_explicit_stretch {
    None
  } else {
    aspect_ratio
  }
  if stretch_width {
    known_dimensions = Size(
      width=Some(stretch_fit_size.width),
      height=known_dimensions.height,
    )
    known_dimensions = grid_size_clamp(
      grid_size_apply_aspect_ratio(known_dimensions, stretch_aspect_ratio),
      min_size,
      max_size,
    )
  }
  if known_dimensions.height is None && stretch_height {
    known_dimensions = Size(
      width=known_dimensions.width,
      height=Some(stretch_fit_size.height),
    )
    known_dimensions = grid_size_clamp(
      grid_size_apply_aspect_ratio(known_dimensions, stretch_aspect_ratio),
      min_size,
      max_size,
    )
  }
  // 还有 auto 的轴按内容量
  let final_size = match (known_dimensions.width, known_dimensions.height) {
    (Some(width), Some(height)) => Size(width~, height~)
    _ => {
      let measured_size = grid_measure_child_size_both(
        view, child_id, known_dimensions, area_size, available_space,
      )
      Size(
        width=known_dimensions.width.unwrap_or(measured_size.width),
        height=known_dimensions.height.unwrap_or(measured_size.height),
      )
    }
  }
  let final_size = grid_size_clamp_definite(final_size, min_size, max_size)
  grid_perform_child_layout(
    view,
    child_id,
    grid_size_some(final_size),
    area_size,
    available_space,
  )
  let layout = tree.nodes[child_id].unrounded_layout
  // 解析自动外边距，再把外边距框排在 IMCB 里
  let horizontal_margin = horizontal.resolve_margins(final_size.width)
  let vertical_margin = vertical.resolve_margins(final_size.height)
  let location = Point(
    x=horizontal.position(final_size.width, horizontal_margin) + grid_x.start,
    y=vertical.position(final_size.height, vertical_margin) + grid_y.start,
  )
  tree.set_unrounded_layout(child_id, { ..layout, location, size: final_size, })
}

///|
fn grid_oof_axis(
  cb_size : Double,
  inset_start : Dimension,
  inset_end : Dimension,
  margin_start : Double?,
  margin_end : Double?,
  static_area_start : Double,
  static_area_end : Double,
) -> GridOofAxis {
  {
    cb_size,
    inset: Line(
      start=grid_resolve_dim(inset_start, Some(cb_size)),
      end=grid_resolve_dim(inset_end, Some(cb_size)),
    ),
    margin: Line(start=margin_start, end=margin_end),
    static_area: Line(start=static_area_start, end=static_area_end),
    static_edge: GRID_STATIC_EDGE_START,
    alignment: GRID_OOF_ALIGNMENT_NORMAL,
    is_inline: false,
    is_scroll_axis: false,
  }
}
