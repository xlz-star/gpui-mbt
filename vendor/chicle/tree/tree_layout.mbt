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
suberror ChicleError {
  InvalidNodeId(Int32)
  CycleDetected(parent~ : Int32, child~ : Int32)
  ChildNotFound(parent~ : Int32, child~ : Int32)
  DuplicateChild(parent~ : Int32, child~ : Int32)
}

///|
pub type NodeId = Int32

///|
pub(all) struct Layout {
  order : Int32
  /// 相对父节点边框盒左上角的位置
  location : Point[Double]
  size : Size[Double]
  content_size : Size[Double]
  scrollbar_size : Size[Double]
  border : Rect[Double]
  padding : Rect[Double]
}

///|
pub fn Layout::zero() -> Layout {
  {
    order: 0,
    location: Point::zero(),
    size: Size::zero(),
    content_size: Size::zero(),
    scrollbar_size: Size::zero(),
    border: Rect(left=0.0, right=0.0, top=0.0, bottom=0.0),
    padding: Rect(left=0.0, right=0.0, top=0.0, bottom=0.0),
  }
}

///|
pub fn Layout::scroll_width(self : Layout) -> Double {
  @util.max_double(
    0.0,
    self.content_size.width +
    @util.min_double(self.scrollbar_size.width, self.size.width) -
    self.size.width +
    self.border.right,
  )
}

///|
pub fn Layout::scroll_height(self : Layout) -> Double {
  @util.max_double(
    0.0,
    self.content_size.height +
    @util.min_double(self.scrollbar_size.height, self.size.height) -
    self.size.height +
    self.border.bottom,
  )
}

///|
pub(all) enum RunMode {
  PerformLayout
  ComputeSize
  PerformHiddenLayout
}

///|
pub(all) enum SizingMode {
  ContentSize
  InherentSize
}

///|
pub(all) enum RequestedAxis {
  RequestedHorizontal
  RequestedVertical
  RequestedBoth
}

///|
/// 交给布局算法的输入。`known_dimensions` 和 `available_space` 是让节点排进去的约束；
/// `parent_size` 是父节点的内容盒尺寸，节点自己的百分比（尺寸、上下限、内边距、
/// 边框、外边距、定位）按它解析，某一维是 `None` 时百分比当作 auto。
pub(all) struct LayoutInput {
  run_mode : RunMode
  sizing_mode : SizingMode
  axis : RequestedAxis
  known_dimensions : Size[Double?]
  /// 已知尺寸算不算确定的尺寸（Taffy 的 `known_dimensions_are_definite`）。父节点按
  /// 内容分下来的尺寸不算确定：子节点里的百分比不按它算，折行也不按它分行。
  known_dimensions_are_definite : Size[Bool]
  parent_size : Size[Double?]
  available_space : Size[AvailableSpace]
  vertical_margins_are_collapsible : Line[Bool]
}

///|
pub fn LayoutInput::hidden() -> LayoutInput {
  {
    run_mode: PerformHiddenLayout,
    sizing_mode: InherentSize,
    axis: RequestedBoth,
    known_dimensions: Size(width=None, height=None),
    known_dimensions_are_definite: Size(width=true, height=true),
    parent_size: Size(width=None, height=None),
    available_space: Size(width=AvailMaxContent, height=AvailMaxContent),
    vertical_margins_are_collapsible: Line(start=false, end=false),
  }
}

///|
/// 按样式排一遍（`SizingMode::InherentSize`）。没有另外给父节点的尺寸，百分比按确定的
/// 可用空间算
pub fn layout_input_for_perform_layout(
  known_dimensions : Size[Double?],
  available_space : Size[AvailableSpace],
) -> LayoutInput {
  {
    run_mode: PerformLayout,
    sizing_mode: InherentSize,
    axis: RequestedBoth,
    known_dimensions,
    known_dimensions_are_definite: Size(width=true, height=true),
    parent_size: Size(
      width=available_space.width.into_option(),
      height=available_space.height.into_option(),
    ),
    available_space,
    vertical_margins_are_collapsible: Line(start=false, end=false),
  }
}

///|
pub fn layout_input_for_compute_size(
  known_dimensions : Size[Double?],
  parent_size : Size[Double?],
  available_space : Size[AvailableSpace],
  sizing_mode : SizingMode,
  axis : RequestedAxis,
  vertical_margins_are_collapsible : Line[Bool],
  known_dimensions_are_definite~ : Size[Bool] = Size(width=true, height=true),
) -> LayoutInput {
  {
    run_mode: ComputeSize,
    sizing_mode,
    axis,
    known_dimensions,
    known_dimensions_are_definite,
    parent_size,
    available_space,
    vertical_margins_are_collapsible,
  }
}

///|
pub fn requested_axis_from_absolute(axis : AbsoluteAxis) -> RequestedAxis {
  match axis {
    Horizontal => RequestedHorizontal
    Vertical => RequestedVertical
  }
}

///|
/// 布局输入里除已知尺寸、可用空间、运行方式以外的部分。它们同样决定布局的结果，所以
/// 和已知尺寸、可用空间一起是缓存的键（Taffy 0.15.0 `tree/cache.rs` 的 `CacheKey`、
/// `CacheMode`）。
priv struct LayoutKey {
  parent_size : Size[Double?]
  /// 已知尺寸算不算确定的（没有已知尺寸的方向算确定）
  known_definite : Size[Bool]
  sizing_mode : SizingMode
  axis : RequestedAxis
  vertical_margins_are_collapsible : Line[Bool]
}

///|
fn LayoutInput::key(self : LayoutInput) -> LayoutKey {
  {
    parent_size: self.parent_size,
    known_definite: {
      width: self.known_dimensions_are_definite.width ||
      self.known_dimensions.width is None,
      height: self.known_dimensions_are_definite.height ||
      self.known_dimensions.height is None,
    },
    sizing_mode: self.sizing_mode,
    axis: self.axis,
    vertical_margins_are_collapsible: self.vertical_margins_are_collapsible,
  }
}

///|
/// 完整布局的缓存只能沿用输入完全相同的那一条
fn layout_key_equal(a : LayoutKey, b : LayoutKey) -> Bool {
  @util.optional_double_equal(a.parent_size.width, b.parent_size.width) &&
  @util.optional_double_equal(a.parent_size.height, b.parent_size.height) &&
  a.known_definite.width == b.known_definite.width &&
  a.known_definite.height == b.known_definite.height &&
  sizing_mode_equal(a.sizing_mode, b.sizing_mode) &&
  requested_axis_equal(a.axis, b.axis) &&
  a.vertical_margins_are_collapsible.start ==
  b.vertical_margins_are_collapsible.start &&
  a.vertical_margins_are_collapsible.end ==
  b.vertical_margins_are_collapsible.end
}

///|
/// 尺寸请求的缓存：父节点的尺寸、已知尺寸是否确定、求法、外边距能不能折叠都要相同。
/// 只求了一个方向的尺寸的那一条只能给同一个方向的请求用，两个方向都求过的哪条都能用
fn measure_key_matches(entry : LayoutKey, key : LayoutKey) -> Bool {
  @util.optional_double_equal(entry.parent_size.width, key.parent_size.width) &&
  @util.optional_double_equal(entry.parent_size.height, key.parent_size.height) &&
  entry.known_definite.width == key.known_definite.width &&
  entry.known_definite.height == key.known_definite.height &&
  sizing_mode_equal(entry.sizing_mode, key.sizing_mode) &&
  (entry.axis is RequestedBoth || requested_axis_equal(entry.axis, key.axis)) &&
  entry.vertical_margins_are_collapsible.start ==
  key.vertical_margins_are_collapsible.start &&
  entry.vertical_margins_are_collapsible.end ==
  key.vertical_margins_are_collapsible.end
}

///|
fn sizing_mode_equal(a : SizingMode, b : SizingMode) -> Bool {
  match (a, b) {
    (ContentSize, ContentSize) => true
    (InherentSize, InherentSize) => true
    _ => false
  }
}

///|
fn requested_axis_equal(a : RequestedAxis, b : RequestedAxis) -> Bool {
  match (a, b) {
    (RequestedHorizontal, RequestedHorizontal) => true
    (RequestedVertical, RequestedVertical) => true
    (RequestedBoth, RequestedBoth) => true
    _ => false
  }
}

///|
priv struct CacheEntry[T] {
  known_dimensions : Size[Double?]
  available_space : Size[AvailableSpace]
  content : T
}

///|
type LeafMeasureCacheEntry = CacheEntry[Size[Double]]

///|
priv struct NodeLayoutCacheEntry {
  mut known_dimensions : Size[Double?]
  mut available_space : Size[AvailableSpace]
  mut key : LayoutKey
  mut content : LayoutOutput
  /// 节点自己的布局，位置只含 `position: relative` 的偏移（父节点给的位置不存）
  mut layout : Layout
  mut effective_margin_top : Double
  mut effective_margin_bottom : Double
  mut effective_margin_top_max_pos : Double
  mut effective_margin_top_min_neg : Double
  mut effective_margin_bottom_max_pos : Double
  mut effective_margin_bottom_min_neg : Double
  mut margins_can_collapse_through : Bool
  /// 存这一条时子元素的外边距能不能和本节点一起折叠。块级布局的结果取决于它，
  /// 所以也是缓存键的一部分
  mut is_layout_root : Bool
  /// 尺寸请求排完时节点自己的基线（从它的子树算出来的），只给尺寸缓存用
  mut baseline : Double?
}

///|
priv struct ChicleConfig {
  mut use_rounding : Bool
}

///|
fn ChicleConfig::ChicleConfig() -> ChicleConfig {
  { use_rounding: true, }
}

///|
pub(all) struct LayoutOutput {
  size : Size[Double]
  content_size : Size[Double]
  first_baselines : Point[Double?]
  top_margin : (Double, Double)
  bottom_margin : (Double, Double)
  margins_can_collapse_through : Bool
}

///|
pub fn LayoutOutput::from_outer_size(size : Size[Double]) -> LayoutOutput {
  {
    size,
    content_size: Size::zero(),
    first_baselines: Point(x=None, y=None),
    top_margin: (0.0, 0.0),
    bottom_margin: (0.0, 0.0),
    margins_can_collapse_through: false,
  }
}

///|
pub fn LayoutOutput::from_layout(layout : Layout) -> LayoutOutput {
  {
    ..LayoutOutput::from_outer_size(layout.size),
    content_size: layout.content_size,
  }
}

///|
fn LayoutOutput::from_layout_and_first_baselines(
  layout : Layout,
  first_baselines : Point[Double?],
) -> LayoutOutput {
  { ..LayoutOutput::from_layout(layout), first_baselines, }
}

///|
pub fn LayoutOutput::outer_size(self : LayoutOutput) -> Size[Double] {
  ignore(self.content_size)
  ignore(self.first_baselines)
  ignore(self.top_margin)
  ignore(self.bottom_margin)
  ignore(self.margins_can_collapse_through)
  self.size
}

///|
priv struct Cache {
  /// 上一次完整布局的结果：节点没被标脏过、已知尺寸和可用空间都相同时沿用。位置
  /// 相对父节点存放，所以节点被放到哪里都能沿用，子树不用再排。它只恢复节点
  /// 自己，前提是子节点还保持那一次排出来的位置和尺寸；子树被尺寸请求或隐藏布局
  /// 重排过就作废，见 `ChicleView::compute_child_layout`。
  mut final_layout_entry : NodeLayoutCacheEntry?
  /// Size-only results of leaves, at most `size_cache_capacity` entries.
  measure_entries : Array[LeafMeasureCacheEntry]
  mut measure_next : Int32
  /// Size-only results of nodes with children, bounded like `measure_entries`.
  container_measure_entries : Array[NodeLayoutCacheEntry]
  mut container_measure_next : Int32
}

///|
fn Cache::Cache() -> Cache {
  {
    final_layout_entry: None,
    measure_entries: [],
    measure_next: 0,
    container_measure_entries: [],
    container_measure_next: 0,
  }
}

///|
struct NodeData {
  mut style : Style
  mut unrounded_layout : Layout
  mut final_layout : Layout
  mut first_baselines : Point[Double?]
  /// 上一次尺寸请求排完时它的基线。尺寸请求命中缓存时不重排子树，基线从缓存
  /// 恢复；节点自己再被排过就清掉，重新从子树算，见 `baseline_offset_y`
  mut cached_baseline : Double?
  cache : Cache
  /// 块级布局报给父节点的结果：顶部、底部能和父节点、兄弟折叠的外边距，各记
  /// 最大正值和最小负值；以及本节点能不能被折叠穿过去
  mut effective_margin_top : Double
  mut effective_margin_bottom : Double
  mut effective_margin_top_max_pos : Double
  mut effective_margin_top_min_neg : Double
  mut effective_margin_bottom_max_pos : Double
  mut effective_margin_bottom_min_neg : Double
  mut margins_can_collapse_through : Bool
  mut alive : Bool
  mut dirty : Bool
}

///|
pub struct ChicleTree[C] {
  priv nodes : Array[NodeData]
  priv children : Array[Array[NodeId]]
  priv parents : Array[NodeId?]
  priv node_context_data : Array[C?]
  priv config : ChicleConfig
  /// 定最终布局用的栈，留在树里，容量下次接着用
  priv finalize_stack : Array[Pending]
}

///|
priv struct ChicleView[C] {
  tree : ChicleTree[C]
  measure_function : (Size[Double?], Size[AvailableSpace], NodeId, C?, Style) -> Size[
    Double,
  ]
}
