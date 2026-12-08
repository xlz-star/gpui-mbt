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
/// 一个在流里的网格项（Taffy `compute/grid/types/grid_item.rs`）。下面几个缓存只在
/// 一轮轨道尺寸算法里有效，`compute_grid_layout` 在需要的时候清掉它们
priv struct GridItem {
  node : NodeId
  style : Style
  /// 放置算法定下的行、列，原点零坐标的线号
  mut row : Line[Int32]
  mut column : Line[Int32]
  /// 同样的位置换成轨道向量里的下标
  mut row_indexes : Line[Int32]
  mut column_indexes : Line[Int32]
  /// 生效的 self 对齐方式；自己和容器都没写时是 None，也就是 normal
  align_self : AlignItems?
  justify_self : AlignItems?
  /// 第一条基线，只在基线对齐的行里算
  mut baseline : Double?
  /// 基线对齐时像多出来的一段上外边距
  mut baseline_shim : Double
  mut crosses_flexible_row : Bool
  mut crosses_flexible_column : Bool
  mut crosses_intrinsic_row : Bool
  mut crosses_intrinsic_column : Bool
  mut grid_area_size_cache : Size[Double?]?
  /// (`grid_area_size`, 按它算出来的已知尺寸)，`grid_area_size` 变了就得重算
  mut known_dimensions_cache : (Size[Double?], Size[Double?])?
  mut min_content_contribution_cache : Size[Double?]
  mut minimum_contribution_cache : Size[Double?]
  mut max_content_contribution_cache : Size[Double?]
  /// 最终的纵坐标和高度，给网格容器自己算基线用
  mut y_position : Double
  mut height : Double
}

///|
fn GridItem::new(
  node : NodeId,
  style : Style,
  parent_align_items : AlignItems?,
  parent_justify_items : AlignItems?,
) -> GridItem {
  {
    node,
    style,
    row: Line(start=0, end=0),
    column: Line(start=0, end=0),
    row_indexes: Line(start=0, end=0),
    column_indexes: Line(start=0, end=0),
    align_self: match style.align_self {
      Some(v) => Some(v)
      None => parent_align_items
    },
    justify_self: match style.justify_self {
      Some(v) => Some(v)
      None => parent_justify_items
    },
    baseline: None,
    baseline_shim: 0.0,
    crosses_flexible_row: false,
    crosses_flexible_column: false,
    crosses_intrinsic_row: false,
    crosses_intrinsic_column: false,
    grid_area_size_cache: None,
    known_dimensions_cache: None,
    min_content_contribution_cache: Size(width=None, height=None),
    minimum_contribution_cache: Size(width=None, height=None),
    max_content_contribution_cache: Size(width=None, height=None),
    y_position: 0.0,
    height: 0.0,
  }
}

///|
fn GridItem::has_auto_block_margin(self : GridItem) -> Bool {
  self.style.margin.top is DimAuto || self.style.margin.bottom is DimAuto
}

///|
/// 高度是百分比、又跨着固有尺寸或者弹性的行：高度依赖行高，行高又依赖基线对齐，
/// 这样的网格项不参加基线对齐（https://www.w3.org/TR/css-grid-1/#row-align）
fn GridItem::has_cyclic_block_size_dependency(self : GridItem) -> Bool {
  self.style.size.height is DimPercent(_) &&
  (self.crosses_intrinsic_row || self.crosses_flexible_row)
}

///|
/// 参加基线对齐：`align-self: baseline`，并且上下外边距都不是 auto
fn GridItem::participates_in_baseline_alignment(self : GridItem) -> Bool {
  (match self.align_self {
    Some(ItemsBaseline) => true
    _ => false
  }) &&
  !self.has_auto_block_margin() &&
  !self.has_cyclic_block_size_dependency()
}

///|
fn GridItem::placement(self : GridItem, axis : AbstractAxis) -> Line[Int32] {
  match axis {
    Block => self.row
    Inline => self.column
  }
}

///|
fn GridItem::placement_indexes(
  self : GridItem,
  axis : AbstractAxis,
) -> Line[Int32] {
  match axis {
    Block => self.row_indexes
    Inline => self.column_indexes
  }
}

///|
/// 网格项跨过的轨道和它们之间的间距在轨道向量里的下标范围（不含两头的线），
/// 终点不含
fn GridItem::track_range(
  self : GridItem,
  axis : AbstractAxis,
) -> (Int32, Int32) {
  let indexes = self.placement_indexes(axis)
  (indexes.start + 1, indexes.end)
}

///|
/// 网格项跨过的轨道里有没有满足 `predicate` 的
fn GridItem::spans_track_matching(
  self : GridItem,
  axis : AbstractAxis,
  axis_tracks : Array[GridTrack],
  predicate : (GridTrack) -> Bool,
) -> Bool {
  let range = self.track_range(axis)
  for i in range.0..<range.1 {
    if predicate(axis_tracks[i]) {
      return true
    }
  }
  false
}

///|
fn GridItem::span(self : GridItem, axis : AbstractAxis) -> Int32 {
  self.placement(axis).oz_span()
}

///|
fn GridItem::crosses_flexible_track(
  self : GridItem,
  axis : AbstractAxis,
) -> Bool {
  match axis {
    Inline => self.crosses_flexible_column
    Block => self.crosses_flexible_row
  }
}

///|
fn GridItem::crosses_intrinsic_track(
  self : GridItem,
  axis : AbstractAxis,
) -> Bool {
  match axis {
    Inline => self.crosses_intrinsic_column
    Block => self.crosses_intrinsic_row
  }
}

///|
/// 跨过的轨道的最大尺寸函数都是定值（`fit-content()` 的上限也算）时，它们之和是
/// 这个网格项的最小、最大内容贡献的上限
fn GridItem::spanned_track_limit(
  self : GridItem,
  axis : AbstractAxis,
  axis_tracks : Array[GridTrack],
  axis_parent_size : Double?,
) -> Double? {
  let range = self.track_range(axis)
  let mut all_fixed = true
  let mut sum = 0.0
  for i in range.0..<range.1 {
    match
      axis_tracks[i].max_track_sizing_function.definite_limit(axis_parent_size) {
      Some(limit) => sum += limit
      None => all_fixed = false
    }
  }
  if all_fixed {
    Some(sum)
  } else {
    None
  }
}

///|
/// 同 `spanned_track_limit`，但 `fit-content()` 的上限不算定值。用来夹网格项的
/// 自动最小尺寸
fn GridItem::spanned_fixed_track_limit(
  self : GridItem,
  axis : AbstractAxis,
  axis_tracks : Array[GridTrack],
  axis_parent_size : Double?,
) -> Double? {
  let range = self.track_range(axis)
  let mut all_fixed = true
  let mut sum = 0.0
  for i in range.0..<range.1 {
    match
      axis_tracks[i].max_track_sizing_function.definite_value(axis_parent_size) {
      Some(limit) => sum += limit
      None => all_fixed = false
    }
  }
  if all_fixed {
    Some(sum)
  } else {
    None
  }
}

///|
fn GridItem::padding_border_size(
  self : GridItem,
  grid_area_size : Size[Double?],
) -> Size[Double] {
  let padding = grid_resolve_rect_zero(self.style.padding, grid_area_size.width)
  let border = grid_resolve_rect_zero(self.style.border, grid_area_size.width)
  Size(
    width=padding.left + padding.right + border.left + border.right,
    height=padding.top + padding.bottom + border.top + border.bottom,
  )
}

///|
fn GridItem::box_sizing_adjustment(
  self : GridItem,
  grid_area_size : Size[Double?],
) -> Size[Double] {
  if self.style.box_sizing is ContentBox {
    self.padding_border_size(grid_area_size)
  } else {
    Size::zero()
  }
}

///|
/// 按网格区域的尺寸算出来、交给子节点布局的已知尺寸。主要是拉伸对齐：网格项在
/// 这条轴上没写尺寸、对齐方式是 stretch、两个方向的自动外边距都没有时，尺寸就是
/// 网格区域扣掉外边距。这样树下更深的百分比有时才能解析
fn GridItem::known_dimensions(
  self : GridItem,
  grid_area_size : Size[Double?],
) -> Size[Double?] {
  let margins = self.margins_axis_sums_with_baseline_shims(grid_area_size.width)
  let aspect_ratio = self.style.aspect_ratio
  // 内边距、边框的百分比按包含块（这里是网格区域）的宽度算
  // https://www.w3.org/TR/css-grid-1/#item-margins
  let box_sizing_adjustment = self.box_sizing_adjustment(grid_area_size)
  let padding_border_size = self.padding_border_size(grid_area_size)
  let inherent_size = grid_size_apply_aspect_ratio(
    grid_size_add(
      grid_resolve_size(self.style.size, grid_area_size),
      box_sizing_adjustment,
    ),
    aspect_ratio,
  )
  // 尺寸的下限是它自己的内边距加边框
  let min_size = grid_size_max(
    grid_opt_or_size(
      grid_size_apply_aspect_ratio(
        grid_size_add(
          grid_resolve_size(self.style.min_size, grid_area_size),
          box_sizing_adjustment,
        ),
        aspect_ratio,
      ),
      grid_size_some(padding_border_size),
    ),
    padding_border_size,
  )
  let max_size = grid_size_add(
    grid_size_apply_aspect_ratio(
      grid_resolve_size(self.style.max_size, grid_area_size),
      aspect_ratio,
    ),
    box_sizing_adjustment,
  )
  let grid_area_minus_item_margins_size = grid_size_max(
    grid_size_sub(grid_area_size, margins),
    Size::zero(),
  )
  let margin = self.style.margin
  let width = match inherent_size.width {
    Some(width) => Some(width)
    None =>
      if !(margin.left is DimAuto) &&
        !(margin.right is DimAuto) &&
        grid_is_stretch_aligned(self.justify_self) {
        grid_area_minus_item_margins_size.width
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
      if !(margin.top is DimAuto) &&
        !(margin.bottom is DimAuto) &&
        grid_is_stretch_aligned(self.align_self) {
        grid_area_minus_item_margins_size.height
      } else {
        None
      }
  }
  let size = grid_size_apply_aspect_ratio(
    Size(width=size.width, height~),
    aspect_ratio,
  )
  grid_size_clamp(size, min_size, max_size)
}

///|
/// `a` 这条轴是 auto 时用 `b` 的
fn grid_opt_or_size(a : Size[Double?], b : Size[Double?]) -> Size[Double?] {
  Size(
    width=match a.width {
      Some(_) => a.width
      None => b.width
    },
    height=match a.height {
      Some(_) => a.height
      None => b.height
    },
  )
}

///|
fn GridItem::known_dimensions_cached(
  self : GridItem,
  grid_area_size : Size[Double?],
) -> Size[Double?] {
  match self.known_dimensions_cache {
    Some(entry) =>
      if grid_size_opt_eq(entry.0, grid_area_size) {
        return entry.1
      }
    None => ()
  }
  let known_dimensions = self.known_dimensions(grid_area_size)
  self.known_dimensions_cache = Some((grid_area_size, known_dimensions))
  known_dimensions
}

///|
/// 量网格项的内容尺寸时给它的包含块尺寸：量的这条轴上，跨过的每条轨道最小、最大
/// 尺寸函数都是定值而且相等时才是确定的（用轨道的基础尺寸），否则不确定；另一条轴
/// 上是各条轨道的估计尺寸之和，加上对齐时分给间距的尺寸
/// https://www.w3.org/TR/css-grid-1/#algo-overview
fn GridItem::grid_area_size(
  self : GridItem,
  axis : AbstractAxis,
  axis_tracks : Array[GridTrack],
  other_axis_tracks : Array[GridTrack],
  available_space : Size[Double?],
  get_track_size_estimate : (GridTrack, Double?) -> Double?,
) -> Size[Double?] {
  let range = self.track_range(axis)
  let mut size : Double? = Some(0.0)
  for i in range.0..<range.1 {
    let track = axis_tracks[i]
    let min_size = track.min_track_sizing_function.definite_value(
      grid_size_get(available_space, axis),
    )
    let max_size = track.max_track_sizing_function.definite_value(
      grid_size_get(available_space, axis),
    )
    match (min_size, max_size) {
      (Some(min_size), Some(max_size)) =>
        if min_size == max_size {
          size = size.map(fn(sum) { sum + track.base_size })
        } else {
          size = None
        }
      _ => size = None
    }
  }
  let other_range = self.track_range(axis.grid_other())
  let mut other : Double? = Some(0.0)
  for i in other_range.0..<other_range.1 {
    let track = other_axis_tracks[i]
    match
      get_track_size_estimate(
        track,
        grid_size_get(available_space, axis.grid_other()),
      ) {
      Some(estimate) =>
        other = other.map(fn(sum) {
          sum + estimate + track.content_alignment_adjustment
        })
      None => other = None
    }
  }
  Size(
    width=if axis is Inline { size } else { other },
    height=if axis is Block { size } else { other },
  )
}

///|
fn GridItem::grid_area_size_cached(
  self : GridItem,
  axis : AbstractAxis,
  axis_tracks : Array[GridTrack],
  other_axis_tracks : Array[GridTrack],
  available_space : Size[Double?],
  get_track_size_estimate : (GridTrack, Double?) -> Double?,
) -> Size[Double?] {
  match self.grid_area_size_cache {
    Some(cached) => cached
    None => {
      let grid_area_size = self.grid_area_size(
        axis, axis_tracks, other_axis_tracks, available_space, get_track_size_estimate,
      )
      self.grid_area_size_cache = Some(grid_area_size)
      grid_area_size
    }
  }
}

///|
/// 算内容尺寸贡献时网格项的外边距在两条轴上的和。左右外边距的百分比一律按 0 算：
/// 容器宽度还不确定，不然会循环依赖。上下外边距按 `inner_node_width` 算，
/// 再加上基线对齐的垫片
fn GridItem::margins_axis_sums_with_baseline_shims(
  self : GridItem,
  inner_node_width : Double?,
) -> Size[Double] {
  let margin = self.style.margin
  Size(
    width=grid_resolve_dim(margin.left, Some(0.0)).unwrap_or(0.0) +
      grid_resolve_dim(margin.right, Some(0.0)).unwrap_or(0.0),
    height=grid_resolve_dim(margin.top, inner_node_width).unwrap_or(0.0) +
      self.baseline_shim +
      grid_resolve_dim(margin.bottom, inner_node_width).unwrap_or(0.0),
  )
}

///|
/// 网格项的外边距框里剩下的可用空间：确定的轴扣掉外边距，不小于 0
fn GridItem::available_space_minus_margins(
  self : GridItem,
  grid_area_size : Size[Double?],
  available_space : Size[Double?],
) -> Size[Double?] {
  if available_space.width is None && available_space.height is None {
    return available_space
  }
  let margin = grid_resolve_rect_zero(self.style.margin, grid_area_size.width)
  let horizontal = margin.left + margin.right
  let vertical = margin.top + margin.bottom
  Size(
    width=available_space.width.map(fn(width) {
      @util.max_double(width - horizontal, 0.0)
    }),
    height=available_space.height.map(fn(height) {
      @util.max_double(height - vertical - self.baseline_shim, 0.0)
    }),
  )
}

///|
/// `grid_area_size` 去掉量的这条轴（当作不确定），剩下的可用空间交给子节点
fn GridItem::measure_available_space(
  self : GridItem,
  axis : AbstractAxis,
  grid_area_size : Size[Double?],
  indefinite : AvailableSpace,
) -> Size[AvailableSpace] {
  let space = self.available_space_minus_margins(
    grid_area_size,
    Size(
      width=if axis is Inline { None } else { grid_area_size.width },
      height=if axis is Block { None } else { grid_area_size.height },
    ),
  )
  Size(
    width=match space.width {
      Some(width) => AvailDefinite(width)
      None => indefinite
    },
    height=match space.height {
      Some(height) => AvailDefinite(height)
      None => indefinite
    },
  )
}

///|
/// `stretch`，或者 `normal`（没写）：这两种对齐方式会把网格项拉伸到网格区域
fn grid_is_stretch_aligned(alignment : AlignItems?) -> Bool {
  match alignment {
    None => true
    Some(ItemsStretch) => true
    _ => false
  }
}

///|
fn grid_dim_get(size : Size[Dimension], axis : AbstractAxis) -> Dimension {
  match axis {
    Inline => size.width
    Block => size.height
  }
}

///|
fn AbstractAxis::grid_other(self : AbstractAxis) -> AbstractAxis {
  match self {
    Inline => Block
    Block => Inline
  }
}

///|
fn AbstractAxis::as_abs_naive(self : AbstractAxis) -> AbsoluteAxis {
  match self {
    Inline => Horizontal
    Block => Vertical
  }
}

///|
fn grid_size_get(size : Size[Double?], axis : AbstractAxis) -> Double? {
  match axis {
    Inline => size.width
    Block => size.height
  }
}

///|
fn grid_size_get_value(size : Size[Double], axis : AbstractAxis) -> Double {
  match axis {
    Inline => size.width
    Block => size.height
  }
}

///|
fn grid_size_set(
  size : Size[Double?],
  axis : AbstractAxis,
  value : Double?,
) -> Size[Double?] {
  match axis {
    Inline => { ..size, width: value, }
    Block => { ..size, height: value, }
  }
}

///|
fn grid_contribution_cache_get(
  cache : Size[Double?],
  axis : AbstractAxis,
) -> Double? {
  grid_size_get(cache, axis)
}

///|
fn grid_contribution_cache_set(
  cache : Size[Double?],
  axis : AbstractAxis,
  value : Double?,
) -> Size[Double?] {
  grid_size_set(cache, axis, value)
}

///|
/// 最小内容贡献。量的这条轴上尺寸已知时就是那个尺寸，不用问子节点；不然按最小
/// 内容宽度量子节点，另一条轴上按网格区域的尺寸约束
fn[C] GridItem::min_content_contribution(
  self : GridItem,
  view : ChicleView[C],
  axis : AbstractAxis,
  grid_area_size : Size[Double?],
) -> Double raise ChicleError {
  let known_dimensions = self.known_dimensions_cached(grid_area_size)
  match grid_size_get(known_dimensions, axis) {
    Some(size) => size
    None =>
      view.measure_child_size(
        self.node,
        known_dimensions,
        grid_area_size,
        self.measure_available_space(axis, grid_area_size, AvailMinContent),
        InherentSize,
        axis.as_abs_naive(),
        Line(start=false, end=false),
      )
  }
}

///|
fn[C] GridItem::min_content_contribution_cached(
  self : GridItem,
  view : ChicleView[C],
  axis : AbstractAxis,
  grid_area_size : Size[Double?],
) -> Double raise ChicleError {
  match grid_contribution_cache_get(self.min_content_contribution_cache, axis) {
    Some(size) => size
    None => {
      let size = self.min_content_contribution(view, axis, grid_area_size)
      self.min_content_contribution_cache = grid_contribution_cache_set(
        self.min_content_contribution_cache,
        axis,
        Some(size),
      )
      size
    }
  }
}

///|
/// 最大内容贡献，同最小内容贡献，只是量的这条轴上按最大内容宽度量
fn[C] GridItem::max_content_contribution(
  self : GridItem,
  view : ChicleView[C],
  axis : AbstractAxis,
  grid_area_size : Size[Double?],
) -> Double raise ChicleError {
  let known_dimensions = self.known_dimensions_cached(grid_area_size)
  match grid_size_get(known_dimensions, axis) {
    Some(size) => size
    None =>
      view.measure_child_size(
        self.node,
        known_dimensions,
        grid_area_size,
        self.measure_available_space(axis, grid_area_size, AvailMaxContent),
        InherentSize,
        axis.as_abs_naive(),
        Line(start=false, end=false),
      )
  }
}

///|
fn[C] GridItem::max_content_contribution_cached(
  self : GridItem,
  view : ChicleView[C],
  axis : AbstractAxis,
  grid_area_size : Size[Double?],
) -> Double raise ChicleError {
  match grid_contribution_cache_get(self.max_content_contribution_cache, axis) {
    Some(size) => size
    None => {
      let size = self.max_content_contribution(view, axis, grid_area_size)
      self.max_content_contribution_cache = grid_contribution_cache_set(
        self.max_content_contribution_cache,
        axis,
        Some(size),
      )
      size
    }
  }
}

///|
/// 最小贡献是网格项能有的最小的外尺寸：
///   - 这条轴上写了确定的尺寸：用最小、最大尺寸夹过的那个尺寸；
///   - 不然是按最小内容宽度量的内容尺寸，再按跨过的轨道的定值最大尺寸函数夹一道
///     （自动最小尺寸，https://www.w3.org/TR/css-grid-1/#min-size-auto）
/// 滚动容器的自动最小尺寸是 0
fn[C] GridItem::minimum_contribution(
  self : GridItem,
  view : ChicleView[C],
  axis : AbstractAxis,
  axis_tracks : Array[GridTrack],
  grid_area_size : Size[Double?],
  inner_node_size : Size[Double?],
) -> Double raise ChicleError {
  let padding_border_size = self.padding_border_size(grid_area_size)
  let box_sizing_adjustment = self.box_sizing_adjustment(grid_area_size)
  let aspect_ratio = self.style.aspect_ratio
  let preferred = grid_size_get(
    grid_size_apply_aspect_ratio(
      grid_size_add(
        grid_resolve_size(self.style.size, grid_area_size),
        box_sizing_adjustment,
      ),
      aspect_ratio,
    ),
    axis,
  )
  match preferred {
    Some(size) => {
      let min_size = grid_dim_get(self.style.min_size, axis)
      let max_size = grid_dim_get(self.style.max_size, axis)
      if min_size is DimAuto && max_size is DimAuto {
        return size
      }
      let basis = grid_size_get(grid_area_size, axis)
      let adjustment = grid_size_get_value(box_sizing_adjustment, axis)
      grid_num_clamp(
        size,
        grid_resolve_dim(min_size, basis).map(fn(v) { v + adjustment }),
        grid_resolve_dim(max_size, basis).map(fn(v) { v + adjustment }),
      )
    }
    None => {
      // 写了最小尺寸就用最小尺寸；百分比按 0 解析（当作确定）
      let resolved_min = grid_size_get(
        grid_size_apply_aspect_ratio(
          grid_size_add(
            grid_resolve_size(
              self.style.min_size,
              Size(
                width=Some(grid_size_get(grid_area_size, Inline).unwrap_or(0.0)),
                height=Some(grid_size_get(grid_area_size, Block).unwrap_or(0.0)),
              ),
            ),
            box_sizing_adjustment,
          ),
          aspect_ratio,
        ),
        axis,
      )
      match resolved_min {
        Some(size) => size
        None =>
          if grid_overflow_is_scroll_container(
              grid_point_get(self.style.overflow, axis.as_abs_naive()),
            ) {
            0.0
          } else {
            self.automatic_minimum_size(
              view, axis, axis_tracks, grid_area_size, inner_node_size, padding_border_size,
            )
          }
      }
    }
  }
}

///|
fn grid_point_get(point : Point[Overflow], axis : AbsoluteAxis) -> Overflow {
  match axis {
    Horizontal => point.x
    Vertical => point.y
  }
}

///|
/// 自动最小尺寸：跨过的轨道里有一条的最小尺寸函数是 auto（容器尺寸不确定时百分比
/// 也算），并且只跨一条轨道、或者跨过的轨道都不是弹性的，才是按内容算的最小尺寸
/// （再用跨过的轨道的定值最大尺寸函数夹一道，但不小于内边距加边框）；不然是 0
fn[C] GridItem::automatic_minimum_size(
  self : GridItem,
  view : ChicleView[C],
  axis : AbstractAxis,
  axis_tracks : Array[GridTrack],
  grid_area_size : Size[Double?],
  inner_node_size : Size[Double?],
  padding_border_size : Size[Double],
) -> Double raise ChicleError {
  let range = self.track_range(axis)
  let axis_inner_node_size = grid_size_get(inner_node_size, axis)
  let spans_auto_min_track = self.spans_track_matching(axis, axis_tracks, fn(
    track,
  ) {
    grid_min_behaves_as_auto(
      track.min_track_sizing_function,
      axis_inner_node_size,
    )
  })
  let only_span_one_track = range.1 - range.0 == 1
  let use_content_based_minimum = spans_auto_min_track &&
    (
      only_span_one_track ||
      !self.spans_track_matching(axis, axis_tracks, fn(track) {
        track.is_flexible()
      })
    )
  if !use_content_based_minimum {
    return 0.0
  }
  let minimum_contribution = self.min_content_contribution_cached(
    view, axis, grid_area_size,
  )
  let limit = self.spanned_fixed_track_limit(
    axis, axis_tracks, axis_inner_node_size,
  )
  match limit {
    Some(limit) =>
      @util.min_double(
        minimum_contribution,
        @util.max_double(limit, grid_size_get_value(padding_border_size, axis)),
      )
    None => minimum_contribution
  }
}

///|
fn[C] GridItem::minimum_contribution_cached(
  self : GridItem,
  view : ChicleView[C],
  axis : AbstractAxis,
  axis_tracks : Array[GridTrack],
  grid_area_size : Size[Double?],
  inner_node_size : Size[Double?],
) -> Double raise ChicleError {
  match grid_contribution_cache_get(self.minimum_contribution_cache, axis) {
    Some(size) => size
    None => {
      let size = self.minimum_contribution(
        view, axis, axis_tracks, grid_area_size, inner_node_size,
      )
      self.minimum_contribution_cache = grid_contribution_cache_set(
        self.minimum_contribution_cache,
        axis,
        Some(size),
      )
      size
    }
  }
}
