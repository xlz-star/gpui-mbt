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
/// 排列方向的两个判断：主轴是不是横向的、排布是不是反向的。下面的 `fx_size_*`、
/// `fx_rect_*` 按它取主轴、交叉轴上的那一个分量（Taffy 0.15.0 `geometry.rs` 的
/// `main`、`cross` 一族）。
priv struct FlexDir {
  is_row : Bool
  is_reverse : Bool
}

///|
/// 四种排列方向，`FlexDir` 不可变，各处共用
let fx_dir_row : FlexDir = { is_row: true, is_reverse: false, }

///|
let fx_dir_row_reverse : FlexDir = { is_row: true, is_reverse: true, }

///|
let fx_dir_column : FlexDir = { is_row: false, is_reverse: false, }

///|
let fx_dir_column_reverse : FlexDir = { is_row: false, is_reverse: true, }

///|
fn fx_dir(direction : FlexDirection) -> FlexDir {
  match direction {
    FlexRow => fx_dir_row
    FlexRowReverse => fx_dir_row_reverse
    FlexColumn => fx_dir_column
    FlexColumnReverse => fx_dir_column_reverse
  }
}

///|
fn[T] fx_size_main(size : Size[T], dir : FlexDir) -> T {
  if dir.is_row {
    size.width
  } else {
    size.height
  }
}

///|
fn[T] fx_size_cross(size : Size[T], dir : FlexDir) -> T {
  if dir.is_row {
    size.height
  } else {
    size.width
  }
}

///|
fn[T] fx_size_with_main(size : Size[T], dir : FlexDir, value : T) -> Size[T] {
  if dir.is_row {
    { width: value, height: size.height, }
  } else {
    { width: size.width, height: value, }
  }
}

///|
fn[T] fx_size_with_cross(size : Size[T], dir : FlexDir, value : T) -> Size[T] {
  if dir.is_row {
    { width: size.width, height: value, }
  } else {
    { width: value, height: size.height, }
  }
}

///|
/// 只有交叉轴上有值的尺寸（Taffy `Size::from_cross`）
fn fx_opt_size_from_cross(dir : FlexDir, value : Double?) -> Size[Double?] {
  if dir.is_row {
    Size(width=None, height=value)
  } else {
    Size(width=value, height=None)
  }
}

///|
fn fx_rect_main_sum(rect : Rect[Double], dir : FlexDir) -> Double {
  if dir.is_row {
    rect.left + rect.right
  } else {
    rect.top + rect.bottom
  }
}

///|
fn fx_rect_cross_sum(rect : Rect[Double], dir : FlexDir) -> Double {
  if dir.is_row {
    rect.top + rect.bottom
  } else {
    rect.left + rect.right
  }
}

///|
fn[T] fx_rect_main_start(rect : Rect[T], dir : FlexDir) -> T {
  if dir.is_row {
    rect.left
  } else {
    rect.top
  }
}

///|
fn[T] fx_rect_main_end(rect : Rect[T], dir : FlexDir) -> T {
  if dir.is_row {
    rect.right
  } else {
    rect.bottom
  }
}

///|
fn[T] fx_rect_cross_start(rect : Rect[T], dir : FlexDir) -> T {
  if dir.is_row {
    rect.top
  } else {
    rect.left
  }
}

///|
fn[T] fx_rect_cross_end(rect : Rect[T], dir : FlexDir) -> T {
  if dir.is_row {
    rect.bottom
  } else {
    rect.right
  }
}

///|
fn fx_rect_sum_axes(rect : Rect[Double]) -> Size[Double] {
  Size(width=rect.left + rect.right, height=rect.top + rect.bottom)
}

///|
fn fx_rect_add(a : Rect[Double], b : Rect[Double]) -> Rect[Double] {
  Rect(
    left=a.left + b.left,
    right=a.right + b.right,
    top=a.top + b.top,
    bottom=a.bottom + b.bottom,
  )
}

///|
/// 尺寸的两个分量都是 `None`
fn fx_opt_size_none() -> Size[Double?] {
  Size(width=None, height=None)
}

///|
fn fx_size_opts(size : Size[Double]) -> Size[Double?] {
  Size(width=Some(size.width), height=Some(size.height))
}

// ---- 数值的四则和夹取（Taffy `util/math.rs` 的 MaybeMath）--------------------------

///|
fn fx_opt_max(a : Double?, b : Double?) -> Double? {
  match (a, b) {
    (Some(l), Some(r)) => Some(if l > r { l } else { r })
    (Some(_), None) => a
    _ => None
  }
}

///|
fn fx_opt_add(a : Double?, b : Double?) -> Double? {
  match (a, b) {
    (Some(l), Some(r)) => Some(l + r)
    (Some(_), None) => a
    _ => None
  }
}

///|
/// 先按上限截，再按下限抬（两边都设了而且上限小于下限时下限赢）。结果和 `v` 里的值
/// 每一位都相同时直接返回 `v`，不新建。
fn fx_opt_clamp(v : Double?, lo : Double?, hi : Double?) -> Double? {
  match v {
    None => None
    Some(base) => {
      let capped = match hi {
        Some(h) => if base < h { base } else { h }
        None => base
      }
      let result = match lo {
        Some(l) => if capped > l { capped } else { l }
        None => capped
      }
      if same_bits(result, base) {
        v
      } else {
        Some(result)
      }
    }
  }
}

///|
fn fx_min(v : Double, b : Double?) -> Double {
  match b {
    Some(b) => if v < b { v } else { b }
    None => v
  }
}

///|
fn fx_max(v : Double, b : Double?) -> Double {
  match b {
    Some(b) => if v > b { v } else { b }
    None => v
  }
}

///|
fn fx_clamp(v : Double, lo : Double?, hi : Double?) -> Double {
  fx_max(fx_min(v, hi), lo)
}

///|
fn fx_maxf(a : Double, b : Double) -> Double {
  if a > b {
    a
  } else {
    b
  }
}

///|
/// 同 `fx_min(a, Some(b))`，不建 `Some`
fn fx_minf(a : Double, b : Double) -> Double {
  if a < b {
    a
  } else {
    b
  }
}

///|
/// 既不是 0、NaN，也不是无穷
fn fx_is_normal(v : Double) -> Bool {
  v != 0.0 && v == v && v < 1.0 / 0.0 && v > -1.0 / 0.0
}

// ---- 可用空间 ---------------------------------------------------------------------------

///|
fn fx_opt_available(basis : Double?) -> AvailableSpace {
  match basis {
    Some(v) => @geometry.AvailDefinite(v)
    None => @geometry.AvailMaxContent
  }
}

///|
/// 父节点的尺寸换成百分比解析用的可用空间：确定的尺寸是确定的可用空间，不确定的是
/// 最大内容宽度（百分比当作 auto，长度照常）
fn fx_parent_available(parent_size : Size[Double?]) -> Size[AvailableSpace] {
  Size(
    width=fx_opt_available(parent_size.width),
    height=fx_opt_available(parent_size.height),
  )
}

///|
fn fx_avail_into_opt(space : AvailableSpace) -> Double? {
  match space {
    @geometry.AvailDefinite(v) => Some(v)
    _ => None
  }
}

///|
fn fx_avail_size_into_opts(space : Size[AvailableSpace]) -> Size[Double?] {
  Size(
    width=fx_avail_into_opt(space.width),
    height=fx_avail_into_opt(space.height),
  )
}

///|
fn fx_avail_maxf(space : AvailableSpace, b : Double) -> AvailableSpace {
  match space {
    @geometry.AvailDefinite(v) =>
      @geometry.AvailDefinite(if v > b { v } else { b })
    _ => space
  }
}

///|
fn fx_avail_subf(space : AvailableSpace, b : Double) -> AvailableSpace {
  match space {
    @geometry.AvailDefinite(v) => @geometry.AvailDefinite(v - b)
    _ => space
  }
}

///|
fn fx_avail_size_sub(
  space : Size[AvailableSpace],
  rhs : Size[Double],
) -> Size[AvailableSpace] {
  Size(
    width=fx_avail_subf(space.width, rhs.width),
    height=fx_avail_subf(space.height, rhs.height),
  )
}

///|
fn fx_avail_size_max(
  space : Size[AvailableSpace],
  rhs : Size[Double],
) -> Size[AvailableSpace] {
  Size(
    width=fx_avail_maxf(space.width, rhs.width),
    height=fx_avail_maxf(space.height, rhs.height),
  )
}

// ---- `Size[Double?]` ----------------------------------------------------------------------

///|
fn fx_opt_size_or(a : Size[Double?], b : Size[Double?]) -> Size[Double?] {
  Size(width=fx_opt_or(a.width, b.width), height=fx_opt_or(a.height, b.height))
}

///|
fn fx_opt_size_max(a : Size[Double?], b : Size[Double?]) -> Size[Double?] {
  Size(
    width=fx_opt_max(a.width, b.width),
    height=fx_opt_max(a.height, b.height),
  )
}

///|
fn fx_opt_size_add(a : Size[Double?], b : Size[Double?]) -> Size[Double?] {
  Size(
    width=fx_opt_add(a.width, b.width),
    height=fx_opt_add(a.height, b.height),
  )
}

///|
fn fx_opt_size_clamp(
  v : Size[Double?],
  lo : Size[Double?],
  hi : Size[Double?],
) -> Size[Double?] {
  Size(
    width=fx_opt_clamp(v.width, lo.width, hi.width),
    height=fx_opt_clamp(v.height, lo.height, hi.height),
  )
}

///|
/// 两个方向只定了一个、又有宽高比时，另一个按宽高比算（Taffy
/// `Size::maybe_apply_aspect_ratio`）：宽除以比值得高，高乘比值得宽
fn fx_opt_size_apply_aspect(
  size : Size[Double?],
  ratio : Double?,
) -> Size[Double?] {
  match ratio {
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

// ---- `Size[Double]` -----------------------------------------------------------------------

///|
fn fx_size_clamp(
  v : Size[Double],
  lo : Size[Double?],
  hi : Size[Double?],
) -> Size[Double] {
  Size(
    width=fx_clamp(v.width, lo.width, hi.width),
    height=fx_clamp(v.height, lo.height, hi.height),
  )
}

// ---- 样式的解析 ---------------------------------------------------------------------------

///|
/// 尺寸样式按父节点的尺寸解析（Taffy `MaybeResolve`）：百分比按各自方向上父节点的
/// 尺寸，父节点这一维不确定时当作 auto
fn fx_resolve_size(
  size : Size[Dimension],
  parent : Size[Double?],
) -> Size[Double?] {
  Size(
    width=@util.resolve_optional_dimension(
      size.width,
      fx_opt_available(parent.width),
    ),
    height=@util.resolve_optional_dimension(
      size.height,
      fx_opt_available(parent.height),
    ),
  )
}

///|
/// 四条边按宽、高两个基数解析，auto 留给调用方区分（外边距、定位的 `inset`）
fn fx_resolve_rect_opts(
  rect : Rect[Dimension],
  basis : Size[Double?],
) -> Rect[Double?] {
  Rect(
    left=@util.resolve_optional_dimension(
      rect.left,
      fx_opt_available(basis.width),
    ),
    right=@util.resolve_optional_dimension(
      rect.right,
      fx_opt_available(basis.width),
    ),
    top=@util.resolve_optional_dimension(
      rect.top,
      fx_opt_available(basis.height),
    ),
    bottom=@util.resolve_optional_dimension(
      rect.bottom,
      fx_opt_available(basis.height),
    ),
  )
}

///|
/// 两边都给了而上限不大于下限的方向，尺寸就定为下限（Taffy `min_max_definite_size`）
fn fx_min_max_definite(
  min_size : Size[Double?],
  max_size : Size[Double?],
) -> Size[Double?] {
  fn pick(min : Double?, max : Double?) -> Double? {
    match (min, max) {
      (Some(lo), Some(hi)) => if hi <= lo { Some(lo) } else { None }
      _ => None
    }
  }
  Size(
    width=pick(min_size.width, max_size.width),
    height=pick(min_size.height, max_size.height),
  )
}

// ---- 对齐（Taffy `compute/common/alignment.rs`）---------------------------------------------

///|
/// 一行放不下或者只有一项时，分布类的对齐要退化（Taffy 的 `apply_alignment_fallback`）：
/// `stretch`、`space-between` 退化成 `flex-start`，`space-around`、`space-evenly` 退化成
/// `center`；放不下（剩余空间不是正的）时，退化出来的这两种按“安全”的规则再退到起点
/// （不越过容器的边）。
fn fx_apply_alignment_fallback(
  free_space : Double,
  num_items : Int32,
  alignment_mode : AlignContent,
) -> AlignContent {
  let mut keyword = alignment_mode
  let mut safe = false
  if num_items <= 1 || free_space <= 0.0 {
    let (fallback, fallback_is_safe) = match keyword {
      AlignStretch | AlignSpaceBetween => (AlignContent::AlignFlexStart, true)
      AlignSpaceAround | AlignSpaceEvenly => (AlignContent::AlignCenter, true)
      other => (other, false)
    }
    keyword = fallback
    safe = fallback_is_safe
  }
  if free_space <= 0.0 && safe {
    keyword = AlignContent::AlignStart
  }
  keyword
}

///|
/// 按 `alignment_mode` 排 `num_items` 项、每项之间隔着 `gap` 时，第一项（`is_first`）
/// 的起点，或者其后每一项比上一项多出来的间隔
fn fx_compute_alignment_offset(
  free_space : Double,
  num_items : Int32,
  gap : Double,
  alignment_mode : AlignContent,
  layout_is_flex_reversed : Bool,
  is_first : Bool,
) -> Double {
  if is_first {
    match alignment_mode {
      AlignStart => 0.0
      AlignFlexStart => if layout_is_flex_reversed { free_space } else { 0.0 }
      AlignEnd => free_space
      AlignFlexEnd => if layout_is_flex_reversed { 0.0 } else { free_space }
      AlignCenter => free_space / 2.0
      AlignStretch => 0.0
      AlignSpaceBetween => 0.0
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
    let free_space = fx_maxf(free_space, 0.0)
    let between = match alignment_mode {
      AlignStart
      | AlignFlexStart
      | AlignEnd
      | AlignFlexEnd
      | AlignCenter
      | AlignStretch => 0.0
      AlignSpaceBetween => free_space / (num_items - 1).to_double()
      AlignSpaceAround => free_space / num_items.to_double()
      AlignSpaceEvenly => free_space / (num_items + 1).to_double()
    }
    gap + between
  }
}

///|
/// `num_items` 项之间的间隔总数：间隔只在项与项之间
fn fx_sum_axis_gaps(gap : Double, num_items : Int32) -> Double {
  if num_items <= 1 {
    0.0
  } else {
    gap * (num_items - 1).to_double()
  }
}

///|
/// 子节点的外边距不和父节点的折叠（flex、grid 的子项都是这样）。`Line` 不可变，各处
/// 共用这一个
let no_collapse_margins : Line[Bool] = Line(start=false, end=false)

///|
/// 把子节点交给布局算法排一遍，返回算法给的结果。已知尺寸算不算确定的尺寸
/// （`known_definite`）单列：父节点按内容分下来的尺寸不算确定，子节点里的百分比
/// 不按它算。
fn fx_layout_input(
  run_mode : RunMode,
  sizing_mode : SizingMode,
  axis : RequestedAxis,
  known : Size[Double?],
  known_definite : Size[Bool],
  parent_size : Size[Double?],
  available_space : Size[AvailableSpace],
) -> LayoutInput {
  {
    run_mode,
    sizing_mode,
    axis,
    known_dimensions: known,
    known_dimensions_are_definite: known_definite,
    parent_size,
    available_space,
    vertical_margins_are_collapsible: no_collapse_margins,
  }
}

///|
/// 两个方向是否确定的四种组合，`Size` 不可变，各处共用
let all_definite : Size[Bool] = Size(width=true, height=true)

///|
let only_width_definite : Size[Bool] = Size(width=true, height=false)

///|
let only_height_definite : Size[Bool] = Size(width=false, height=true)

///|
let none_definite : Size[Bool] = Size(width=false, height=false)

///|
/// 两个布尔值拼成的尺寸，取共用的那一个
fn bool_size(width : Bool, height : Bool) -> Size[Bool] {
  match (width, height) {
    (true, true) => all_definite
    (true, false) => only_width_definite
    (false, true) => only_height_definite
    (false, false) => none_definite
  }
}

///|
fn fx_all_definite() -> Size[Bool] {
  all_definite
}

///|
/// 有值就是它，否则是 `b`
fn fx_opt_or(a : Double?, b : Double?) -> Double? {
  match a {
    Some(_) => a
    None => b
  }
}

///|
/// `Point` 的主轴分量（横向是 `x`，纵向是 `y`）
fn fx_point_main(point : Point[Double], dir : FlexDir) -> Double {
  if dir.is_row {
    point.x
  } else {
    point.y
  }
}

///|
/// `Point` 的交叉轴分量（横向是 `y`，纵向是 `x`）
fn fx_point_cross(point : Point[Double], dir : FlexDir) -> Double {
  if dir.is_row {
    point.y
  } else {
    point.x
  }
}

///|
/// 是不是滚动容器（Taffy 的 `Overflow::is_scroll_container`）：`hidden` 和 `scroll` 是，
/// `visible` 和 `clip` 不是
fn fx_is_scroll_container(overflow : Overflow) -> Bool {
  overflow is OverflowScroll || overflow is OverflowHidden
}

///|
fn fx_point_is_scroll_container(overflow : Point[Overflow]) -> Bool {
  fx_is_scroll_container(overflow.x) || fx_is_scroll_container(overflow.y)
}

///|
/// 子项和容器里反复改一个分量的尺寸，拍平成宽、高两个标量：改一个分量不用再新建
/// `Size`。`*_main`、`*_cross` 按主轴方向取、写其中一个分量。
fn FlexItem::hyp_inner_main(self : FlexItem, dir : FlexDir) -> Double {
  if dir.is_row {
    self.hyp_inner_w
  } else {
    self.hyp_inner_h
  }
}

///|
fn FlexItem::hyp_inner_cross(self : FlexItem, dir : FlexDir) -> Double {
  if dir.is_row {
    self.hyp_inner_h
  } else {
    self.hyp_inner_w
  }
}

///|
fn FlexItem::set_hyp_inner_main(
  self : FlexItem,
  dir : FlexDir,
  value : Double,
) -> Unit {
  if dir.is_row {
    self.hyp_inner_w = value
  } else {
    self.hyp_inner_h = value
  }
}

///|
fn FlexItem::set_hyp_inner_cross(
  self : FlexItem,
  dir : FlexDir,
  value : Double,
) -> Unit {
  if dir.is_row {
    self.hyp_inner_h = value
  } else {
    self.hyp_inner_w = value
  }
}

///|
fn FlexItem::hyp_outer_main(self : FlexItem, dir : FlexDir) -> Double {
  if dir.is_row {
    self.hyp_outer_w
  } else {
    self.hyp_outer_h
  }
}

///|
fn FlexItem::hyp_outer_cross(self : FlexItem, dir : FlexDir) -> Double {
  if dir.is_row {
    self.hyp_outer_h
  } else {
    self.hyp_outer_w
  }
}

///|
fn FlexItem::set_hyp_outer_main(
  self : FlexItem,
  dir : FlexDir,
  value : Double,
) -> Unit {
  if dir.is_row {
    self.hyp_outer_w = value
  } else {
    self.hyp_outer_h = value
  }
}

///|
fn FlexItem::set_hyp_outer_cross(
  self : FlexItem,
  dir : FlexDir,
  value : Double,
) -> Unit {
  if dir.is_row {
    self.hyp_outer_h = value
  } else {
    self.hyp_outer_w = value
  }
}

///|
fn FlexItem::target_main(self : FlexItem, dir : FlexDir) -> Double {
  if dir.is_row {
    self.target_w
  } else {
    self.target_h
  }
}

///|
fn FlexItem::set_target_main(
  self : FlexItem,
  dir : FlexDir,
  value : Double,
) -> Unit {
  if dir.is_row {
    self.target_w = value
  } else {
    self.target_h = value
  }
}

///|
fn FlexItem::set_target_cross(
  self : FlexItem,
  dir : FlexDir,
  value : Double,
) -> Unit {
  if dir.is_row {
    self.target_h = value
  } else {
    self.target_w = value
  }
}

///|
fn FlexItem::outer_target_main(self : FlexItem, dir : FlexDir) -> Double {
  if dir.is_row {
    self.outer_target_w
  } else {
    self.outer_target_h
  }
}

///|
fn FlexItem::outer_target_cross(self : FlexItem, dir : FlexDir) -> Double {
  if dir.is_row {
    self.outer_target_h
  } else {
    self.outer_target_w
  }
}

///|
fn FlexItem::set_outer_target_main(
  self : FlexItem,
  dir : FlexDir,
  value : Double,
) -> Unit {
  if dir.is_row {
    self.outer_target_w = value
  } else {
    self.outer_target_h = value
  }
}

///|
fn FlexItem::set_outer_target_cross(
  self : FlexItem,
  dir : FlexDir,
  value : Double,
) -> Unit {
  if dir.is_row {
    self.outer_target_h = value
  } else {
    self.outer_target_w = value
  }
}

///|
fn FlexConstants::container_main(self : FlexConstants, dir : FlexDir) -> Double {
  if dir.is_row {
    self.container_w
  } else {
    self.container_h
  }
}

///|
fn FlexConstants::set_container_main(
  self : FlexConstants,
  dir : FlexDir,
  value : Double,
) -> Unit {
  if dir.is_row {
    self.container_w = value
  } else {
    self.container_h = value
  }
}

///|
fn FlexConstants::set_container_cross(
  self : FlexConstants,
  dir : FlexDir,
  value : Double,
) -> Unit {
  if dir.is_row {
    self.container_h = value
  } else {
    self.container_w = value
  }
}

///|
fn FlexConstants::inner_container_main(
  self : FlexConstants,
  dir : FlexDir,
) -> Double {
  if dir.is_row {
    self.inner_container_w
  } else {
    self.inner_container_h
  }
}

///|
fn FlexConstants::inner_container_cross(
  self : FlexConstants,
  dir : FlexDir,
) -> Double {
  if dir.is_row {
    self.inner_container_h
  } else {
    self.inner_container_w
  }
}

///|
fn FlexConstants::set_inner_container_main(
  self : FlexConstants,
  dir : FlexDir,
  value : Double,
) -> Unit {
  if dir.is_row {
    self.inner_container_w = value
  } else {
    self.inner_container_h = value
  }
}

///|
fn FlexConstants::set_inner_container_cross(
  self : FlexConstants,
  dir : FlexDir,
  value : Double,
) -> Unit {
  if dir.is_row {
    self.inner_container_h = value
  } else {
    self.inner_container_w = value
  }
}

///|
fn FlexConstants::container_cross(
  self : FlexConstants,
  dir : FlexDir,
) -> Double {
  if dir.is_row {
    self.container_h
  } else {
    self.container_w
  }
}
