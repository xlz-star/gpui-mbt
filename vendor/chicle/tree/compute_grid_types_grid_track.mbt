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
/// 轨道，或者轨道之间的间距（网格线）。Taffy 把间距也当作固定尺寸的轨道，一起走
/// 轨道尺寸算法（`compute/grid/types/grid_track.rs`）：一个轴的轨道向量里偶数下标
/// 是间距、奇数下标是轨道，两头各一个间距，长度一定是奇数。
priv enum GridTrackKind {
  GridTrackKindTrack
  GridTrackKindGutter
}

///|
priv struct GridTrack {
  mut kind : GridTrackKind
  /// 被折叠的 `auto-fit` 轨道（和它后面的间距）在尺寸算法里当作不存在
  mut is_collapsed : Bool
  mut min_track_sizing_function : MinTrackSizingFunction
  mut max_track_sizing_function : MaxTrackSizingFunction
  /// 轨道起点到网格容器边框盒左上角的距离
  mut offset : Double
  /// 轨道的尺寸
  mut base_size : Double
  /// 尺寸算法的临时值，可以是无穷大
  mut growth_limit : Double
  /// 对齐方式（`space-*`）分给每个间距的尺寸，量另一条轴时加在网格区域的估计尺寸上
  mut content_alignment_adjustment : Double
  /// 分配空间时的临时值，避免覆盖下面两个“计划增量”
  mut item_incurred_increase : Double
  mut base_size_planned_increase : Double
  mut growth_limit_planned_increase : Double
  /// 见 https://www.w3.org/TR/css3-grid-layout/#infinitely-growable
  mut infinitely_growable : Bool
  /// 最大尺寸函数里 `fit-content()` 的上限，不是 `fit-content()` 或者解析不了时是无穷大
  mut fit_content_limit : Double
}

///|
fn grid_infinity() -> Double {
  1.0 / 0.0
}

///|
fn GridTrack::new(
  min_track_sizing_function : MinTrackSizingFunction,
  max_track_sizing_function : MaxTrackSizingFunction,
) -> GridTrack {
  {
    kind: GridTrackKindTrack,
    is_collapsed: false,
    min_track_sizing_function,
    max_track_sizing_function,
    offset: 0.0,
    base_size: 0.0,
    growth_limit: 0.0,
    content_alignment_adjustment: 0.0,
    item_incurred_increase: 0.0,
    base_size_planned_increase: 0.0,
    growth_limit_planned_increase: 0.0,
    infinitely_growable: false,
    fit_content_limit: grid_infinity(),
  }
}

///|
fn GridTrack::gutter(size : LengthPercentage) -> GridTrack {
  let track = GridTrack::new(MinTrackFixed(size), MaxTrackFixed(size))
  track.kind = GridTrackKindGutter
  track
}

///|
fn GridTrack::collapse(self : GridTrack) -> Unit {
  self.is_collapsed = true
  self.min_track_sizing_function = MinTrackFixed(LengthPercentageLength(0.0))
  self.max_track_sizing_function = MaxTrackFixed(LengthPercentageLength(0.0))
  self.fit_content_limit = grid_infinity()
}

///|
fn GridTrack::is_flexible(self : GridTrack) -> Bool {
  self.max_track_sizing_function.is_flexible()
}

///|
fn GridTrack::uses_percentage(self : GridTrack) -> Bool {
  self.min_track_sizing_function.uses_percentage() ||
  self.max_track_sizing_function.uses_percentage()
}

///|
fn GridTrack::has_intrinsic_sizing_function(self : GridTrack) -> Bool {
  self.min_track_sizing_function.is_intrinsic() ||
  self.max_track_sizing_function.is_intrinsic()
}

///|
fn GridTrack::resolve_fit_content_limit(
  self : GridTrack,
  axis_inner_node_size : Double?,
) -> Unit {
  self.fit_content_limit = match
    grid_max_fit_content_limit(
      self.max_track_sizing_function,
      axis_inner_node_size,
    ) {
    Some(limit) => limit
    None => grid_infinity()
  }
}

///|
fn GridTrack::fit_content_limited_growth_limit(self : GridTrack) -> Double {
  @util.min_double(self.growth_limit, self.fit_content_limit)
}

///|
/// 弹性轨道的弹性系数，不是弹性轨道时是 0
fn GridTrack::flex_factor(self : GridTrack) -> Double {
  match self.max_track_sizing_function {
    MaxTrackFraction(value) => value
    _ => 0.0
  }
}

///|
/// 一个轴上的轨道数：显式网格前面的、显式的、后面的（`compute/grid/types/grid_track_counts.rs`）
priv struct TrackCounts {
  mut negative_implicit : Int32
  explicit : Int32
  mut positive_implicit : Int32
}

///|
/// 复制一份：轨道数是会变的（放置网格项时加轨道），别处存下的要是当时的值
fn TrackCounts::copy(self : TrackCounts) -> TrackCounts {
  {
    negative_implicit: self.negative_implicit,
    explicit: self.explicit,
    positive_implicit: self.positive_implicit,
  }
}

///|
fn TrackCounts::len(self : TrackCounts) -> Int32 {
  self.negative_implicit + self.explicit + self.positive_implicit
}

///|
/// 隐式网格起点那条线的编号（原点零坐标）
fn TrackCounts::implicit_start_line(self : TrackCounts) -> Int32 {
  -self.negative_implicit
}

///|
fn TrackCounts::implicit_end_line(self : TrackCounts) -> Int32 {
  self.explicit + self.positive_implicit
}

///|
/// 一条线后面紧跟着的轨道在占用矩阵里的下标
fn TrackCounts::oz_line_to_next_track(
  self : TrackCounts,
  index : Int32,
) -> Int32 {
  index + self.negative_implicit
}

///|
/// 一个轨道前面那条线的编号
fn TrackCounts::track_to_prev_oz_line(
  self : TrackCounts,
  index : Int32,
) -> Int32 {
  index - self.negative_implicit
}

///|
/// 一条线在轨道向量里的下标（那条线前面那个间距的下标）；线在网格之外时是 None
fn TrackCounts::try_track_vec_index(self : TrackCounts, line : Int32) -> Int32? {
  if line < -self.negative_implicit {
    None
  } else if line > self.explicit + self.positive_implicit {
    None
  } else {
    Some(2 * (line + self.negative_implicit))
  }
}

// ---- 最小、最大轨道尺寸函数（Taffy `style/compact_length.rs`、`style/grid.rs`）----

///|
fn grid_min_has_definite_value(
  f : MinTrackSizingFunction,
  parent_size : Double?,
) -> Bool {
  f.definite_value(parent_size) is Some(_)
}

///|
fn grid_min_is_auto(f : MinTrackSizingFunction) -> Bool {
  f is MinTrackAuto
}

///|
/// 容器尺寸还不确定时，百分比的最小尺寸函数当作 auto
fn grid_min_behaves_as_auto(
  f : MinTrackSizingFunction,
  parent_size : Double?,
) -> Bool {
  grid_min_is_auto(f) || (parent_size is None && f.uses_percentage())
}

///|
fn grid_min_is_max_content(f : MinTrackSizingFunction) -> Bool {
  f is MinTrackMaxContent
}

///|
fn grid_min_is_min_or_max_content(f : MinTrackSizingFunction) -> Bool {
  f is MinTrackMinContent || f is MinTrackMaxContent
}

///|
fn grid_max_has_definite_value(
  f : MaxTrackSizingFunction,
  parent_size : Double?,
) -> Bool {
  f.definite_value(parent_size) is Some(_)
}

///|
fn grid_max_is_auto(f : MaxTrackSizingFunction) -> Bool {
  f is MaxTrackAuto
}

///|
fn grid_max_is_min_content(f : MaxTrackSizingFunction) -> Bool {
  f is MaxTrackMinContent
}

///|
fn grid_max_is_fit_content(f : MaxTrackSizingFunction) -> Bool {
  f is MaxTrackFitContent(_)
}

///|
fn grid_max_is_max_or_fit_content(f : MaxTrackSizingFunction) -> Bool {
  f is MaxTrackMaxContent || f is MaxTrackFitContent(_)
}

///|
/// `fit-content()` 的上限：像素值直接是上限，百分比按容器内容盒尺寸算，解析不了是 None
fn grid_max_fit_content_limit(
  f : MaxTrackSizingFunction,
  parent_size : Double?,
) -> Double? {
  match f {
    MaxTrackFitContent(LengthPercentageLength(size)) => Some(size)
    MaxTrackFitContent(LengthPercentagePercent(fraction)) =>
      parent_size.map(fn(size) { size * fraction })
    _ => None
  }
}

///|
/// 最大轨道尺寸函数的弹性系数
fn grid_max_flex_factor(f : MaxTrackSizingFunction) -> Double {
  match f {
    MaxTrackFraction(value) => value
    _ => 0.0
  }
}

///|
/// 模板里的一个轨道（一个 `Dimension`）的最小、最大尺寸函数，同 Taffy 的
/// `From<Dimension> for TrackSizingFunction`：`auto` 是 `minmax(auto, auto)`，
/// `fr` 是 `minmax(auto, fr)`，`fit-content(x)` 是 `minmax(auto, fit-content(x))`；
/// 不能当最小（最大）尺寸函数用的值换成 auto
fn grid_track_sizing_pair(
  track : Dimension,
) -> (MinTrackSizingFunction, MaxTrackSizingFunction) {
  (grid_track_min_sizing_function(track), grid_track_max_sizing_function(track))
}

///|
fn grid_track_min_sizing_function(track : Dimension) -> MinTrackSizingFunction {
  match track {
    DimLength(value) => MinTrackFixed(LengthPercentageLength(value))
    DimPercent(fraction) => MinTrackFixed(LengthPercentagePercent(fraction))
    DimMinContent => MinTrackMinContent
    DimMaxContent => MinTrackMaxContent
    DimMinMax(min, _) => grid_track_min_sizing_function(min)
    DimAuto | DimFr(_) | DimFitContent(_) | DimRepeat(_, _) => MinTrackAuto
  }
}

///|
fn grid_track_max_sizing_function(track : Dimension) -> MaxTrackSizingFunction {
  match track {
    DimLength(value) => MaxTrackFixed(LengthPercentageLength(value))
    DimPercent(fraction) => MaxTrackFixed(LengthPercentagePercent(fraction))
    DimMinContent => MaxTrackMinContent
    DimMaxContent => MaxTrackMaxContent
    DimFitContent(limit) =>
      match limit {
        DimLength(value) => MaxTrackFitContent(LengthPercentageLength(value))
        DimPercent(fraction) =>
          MaxTrackFitContent(LengthPercentagePercent(fraction))
        _ => MaxTrackAuto
      }
    DimFr(value) => MaxTrackFraction(value)
    DimMinMax(_, max) => grid_track_max_sizing_function(max)
    DimAuto | DimRepeat(_, _) => MaxTrackAuto
  }
}

///|
/// 最小或者最大尺寸函数里有没有定值（像素或百分比）
fn grid_track_has_fixed_component(track : Dimension) -> Bool {
  let pair = grid_track_sizing_pair(track)
  pair.0 is MinTrackFixed(_) || pair.1 is MaxTrackFixed(_)
}

// ---- 按 Taffy `util/math.rs` 的 `MaybeMath` 写的一小套尺寸运算 ----

///|
fn grid_size_opt_eq(a : Size[Double?], b : Size[Double?]) -> Bool {
  @util.optional_double_equal(a.width, b.width) &&
  @util.optional_double_equal(a.height, b.height)
}

///|
/// 最小、最大都有的话先限在最大值以内，再抬到最小值（最小值优先）
fn grid_opt_clamp(
  value : Double?,
  min_size : Double?,
  max_size : Double?,
) -> Double? {
  match value {
    Some(base) => Some(grid_num_clamp(base, min_size, max_size))
    None => None
  }
}

///|
fn grid_num_clamp(
  value : Double,
  min_size : Double?,
  max_size : Double?,
) -> Double {
  let v = match max_size {
    Some(max) => @util.min_double(value, max)
    None => value
  }
  match min_size {
    Some(min) => @util.max_double(v, min)
    None => v
  }
}

///|
fn grid_size_clamp(
  value : Size[Double?],
  min_size : Size[Double?],
  max_size : Size[Double?],
) -> Size[Double?] {
  Size(
    width=grid_opt_clamp(value.width, min_size.width, max_size.width),
    height=grid_opt_clamp(value.height, min_size.height, max_size.height),
  )
}

///|
fn grid_size_clamp_definite(
  value : Size[Double],
  min_size : Size[Double?],
  max_size : Size[Double?],
) -> Size[Double] {
  Size(
    width=grid_num_clamp(value.width, min_size.width, max_size.width),
    height=grid_num_clamp(value.height, min_size.height, max_size.height),
  )
}

///|
/// 一条轴有值、另一条是 auto 时按宽高比补上另一条
fn grid_size_apply_aspect_ratio(
  size : Size[Double?],
  aspect_ratio : Double?,
) -> Size[Double?] {
  match aspect_ratio {
    Some(ratio) =>
      match (size.width, size.height) {
        (Some(width), None) =>
          Size(width=Some(width), height=Some(width / ratio))
        (None, Some(height)) =>
          Size(width=Some(height * ratio), height=Some(height))
        _ => size
      }
    None => size
  }
}

///|
/// 有值的轴不小于下限，auto 的轴还是 auto
fn grid_size_max(size : Size[Double?], lower : Size[Double]) -> Size[Double?] {
  Size(
    width=size.width.map(fn(v) { @util.max_double(v, lower.width) }),
    height=size.height.map(fn(v) { @util.max_double(v, lower.height) }),
  )
}

///|
/// 有值的轴减去 `sub`，auto 的轴还是 auto
fn grid_size_sub(size : Size[Double?], sub : Size[Double]) -> Size[Double?] {
  Size(
    width=size.width.map(fn(v) { v - sub.width }),
    height=size.height.map(fn(v) { v - sub.height }),
  )
}

///|
/// 有值的轴加上 `add`，auto 的轴还是 auto
fn grid_size_add(size : Size[Double?], add : Size[Double]) -> Size[Double?] {
  Size(
    width=size.width.map(fn(v) { v + add.width }),
    height=size.height.map(fn(v) { v + add.height }),
  )
}

///|
fn grid_size_some(size : Size[Double]) -> Size[Double?] {
  Size(width=Some(size.width), height=Some(size.height))
}

///|
fn grid_available_clamp(
  space : AvailableSpace,
  min_size : Double?,
  max_size : Double?,
) -> AvailableSpace {
  match space {
    AvailDefinite(value) =>
      AvailDefinite(grid_num_clamp(value, min_size, max_size))
    _ => space
  }
}

///|
/// 有定值的可用空间不小于 `lower`，不确定的（最大、最小内容宽度）原样
fn grid_available_max(space : AvailableSpace, lower : Double) -> AvailableSpace {
  match space {
    AvailDefinite(value) => AvailDefinite(@util.max_double(value, lower))
    _ => space
  }
}

///|
/// 可用空间里扣掉已用的空间：最大内容宽度下是无穷大，最小内容宽度下是 0
/// （Taffy `AvailableSpace::compute_free_space`）
fn grid_free_space(space : AvailableSpace, used_space : Double) -> Double {
  match space {
    AvailMaxContent => grid_infinity()
    AvailMinContent => 0.0
    AvailDefinite(value) => value - used_space
  }
}

// ---- 按包含块尺寸解析样式 ----

///|
/// 尺寸样式按包含块尺寸解析（Taffy `Dimension::maybe_resolve`）：百分比在包含 block
/// 尺寸不确定时是 None
fn grid_resolve_dim(d : Dimension, basis : Double?) -> Double? {
  match d {
    DimLength(value) => Some(value)
    DimPercent(fraction) => basis.map(fn(size) { size * fraction })
    DimMinMax(_, _)
    | DimAuto
    | DimFr(_)
    | DimMinContent
    | DimMaxContent
    | DimFitContent(_)
    | DimRepeat(_, _) => None
  }
}

///|
fn grid_resolve_size(
  size : Size[Dimension],
  basis : Size[Double?],
) -> Size[Double?] {
  Size(
    width=grid_resolve_dim(size.width, basis.width),
    height=grid_resolve_dim(size.height, basis.height),
  )
}

///|
/// 四条边都按宽度算（CSS 的规则），auto 是 0，解析不了也是 0
fn grid_resolve_rect_zero(
  rect : Rect[Dimension],
  width : Double?,
) -> Rect[Double] {
  fn resolve(d : Dimension) -> Double {
    grid_resolve_dim(d, width).unwrap_or(0.0)
  }
  Rect(
    left=resolve(rect.left),
    right=resolve(rect.right),
    top=resolve(rect.top),
    bottom=resolve(rect.bottom),
  )
}

///|
fn grid_rect_sum_axes(rect : Rect[Double]) -> Size[Double] {
  Size(width=rect.left + rect.right, height=rect.top + rect.bottom)
}

///|
fn grid_overflow_is_scroll_container(overflow : Overflow) -> Bool {
  match overflow {
    OverflowVisible | OverflowClip => false
    OverflowHidden | OverflowScroll => true
  }
}

///|
/// 一条线在轨道向量里的下标（那条线前面那个间距的下标）。网格项放好以后线一定在
/// 网格里面，万一不在就夹到两头
fn TrackCounts::track_vec_index(self : TrackCounts, line : Int32) -> Int32 {
  match self.try_track_vec_index(line) {
    Some(index) => index
    None => if line < -self.negative_implicit { 0 } else { 2 * self.len() }
  }
}
