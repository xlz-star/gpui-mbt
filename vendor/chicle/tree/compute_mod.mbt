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
/// 布局树的根：Taffy 0.15.0 `compute/mod.rs` 的 `compute_root_layout`。
///
/// 根的包含块是初始包含块（可用空间那么大，原点在画布原点）：根的边框盒从它的外边距
/// 开始（位置就是外边距），根的子项可用的空间先扣掉外边距；`display: block` 的根宽度
/// 自动时占满可用的宽度。`position: relative` 的偏移按初始包含块算，加在位置上。根
/// 自己是 `position: absolute`、可用空间又都确定时，按绝对定位的规则排（静态位置在
/// 原点）。
fn[C] ChicleView::compute_root_layout(
  self : ChicleView[C],
  root : NodeId,
  available_space : Size[AvailableSpace],
) -> Unit raise ChicleError {
  let tree = self.tree
  // Normal layout reaches every child through recursive `perform_child_layout`.
  // MoonBit uses the same normal path below. The trampoline is deliberately
  // checked first only for the narrow shape that overflows the legacy `wasm`
  // backend stack: a deep chain of default single-child flex containers ending
  // in a measured leaf under max-content constraints.
  //
  // This is not a compatibility layer and must not become a second layout
  // algorithm. If the tree shape or style is not proven equivalent to Rust's
  // recursive path, the trampoline returns false and the normal recursive
  // compute path runs.
  if !compute_default_single_child_chain_trampoline(self, root, available_space) {
    let absolute_root = tree.nodes[root].style.position is PosAbsolute &&
      available_space.width is @geometry.AvailDefinite(_) &&
      available_space.height is @geometry.AvailDefinite(_)
    if absolute_root {
      fx_layout_absolute_root(self, root, available_space)
    } else {
      compute_in_flow_root_layout(self, root, available_space)
    }
  }
  finalize_layout_tree(tree, root, tree.config.use_rounding)
}

///|
/// 在文档流里的根（Taffy 的 `compute_in_flow_root_layout`）：先定下根的已知尺寸
/// （样式尺寸、上下限，块级的根再加上可用宽度），排完以后把根放到它的外边距上。
fn[C] compute_in_flow_root_layout(
  view : ChicleView[C],
  root : NodeId,
  available_space : Size[AvailableSpace],
) -> Unit raise ChicleError {
  let tree = view.tree
  let style = tree.nodes[root].style
  let parent_size = fx_avail_size_into_opts(available_space)

  // 根可用的空间不包括自己的外边距（百分比的外边距按可用宽度算）
  let margin = @util.resolve_rect_width_basis(style.margin, available_space)
  let root_available_space = fx_avail_size_max(
    fx_avail_size_sub(
      available_space,
      Size(width=margin.left + margin.right, height=margin.top + margin.bottom),
    ),
    Size::zero(),
  )

  let mut known_dimensions = fx_opt_size_none()
  if style.display is DisplayBlock {
    // 块级的盒子宽度自动时填满可用的宽度
    let padding = @util.resolve_rect_width_basis(style.padding, available_space)
    let border = @util.resolve_rect_width_basis(style.border, available_space)
    let padding_border_size = fx_rect_sum_axes(fx_rect_add(padding, border))
    let box_sizing_adjustment = if style.box_sizing is ContentBox {
      padding_border_size
    } else {
      Size::zero()
    }
    let aspect_ratio = style.aspect_ratio
    let min_size = fx_opt_size_add(
      fx_opt_size_apply_aspect(
        fx_resolve_size(style.min_size, parent_size),
        aspect_ratio,
      ),
      fx_size_opts(box_sizing_adjustment),
    )
    let max_size = fx_opt_size_add(
      fx_opt_size_apply_aspect(
        fx_resolve_size(style.max_size, parent_size),
        aspect_ratio,
      ),
      fx_size_opts(box_sizing_adjustment),
    )
    let clamped_style_size = fx_opt_size_clamp(
      fx_opt_size_add(
        fx_opt_size_apply_aspect(
          fx_resolve_size(style.size, parent_size),
          aspect_ratio,
        ),
        fx_size_opts(box_sizing_adjustment),
      ),
      min_size,
      max_size,
    )
    // 两边都给了、上限又不大于下限的方向，尺寸就定为下限
    let min_max_definite_size = fx_min_max_definite(min_size, max_size)
    // 高度不从可用空间来，只有宽度自动时填满可用宽度
    let available_space_based_size = Size(
      width=root_available_space.width.into_option(),
      height=None,
    )
    let sized = fx_opt_size_or(min_max_definite_size, clamped_style_size)
    let sized = fx_opt_size_or(sized, available_space_based_size)
    known_dimensions = fx_opt_size_max(sized, fx_size_opts(padding_border_size))
  }

  let output = view.compute_child_layout(
    root,
    fx_layout_input(
      PerformLayout,
      InherentSize,
      RequestedBoth,
      known_dimensions,
      fx_all_definite(),
      parent_size,
      root_available_space,
    ),
    true,
  )

  // 根的边框盒放在初始包含块的原点上，也就是从自己的外边距开始
  let padding = @util.resolve_rect_width_basis(style.padding, available_space)
  let border = @util.resolve_rect_width_basis(style.border, available_space)
  let scrollbar_size = Size(
    width=if style.overflow.y is OverflowScroll {
      style.scrollbar_width
    } else {
      0.0
    },
    height=if style.overflow.x is OverflowScroll {
      style.scrollbar_width
    } else {
      0.0
    },
  )
  let mut location = Point(x=margin.left, y=margin.top)
  if style.position is PosRelative {
    let inset = fx_resolve_rect_opts(style.inset, parent_size)
    let dx = match (inset.left, inset.right) {
      (Some(left), _) => left
      (None, Some(right)) => -right
      _ => 0.0
    }
    let dy = match (inset.top, inset.bottom) {
      (Some(top), _) => top
      (None, Some(bottom)) => -bottom
      _ => 0.0
    }
    location = Point(x=location.x + dx, y=location.y + dy)
  }
  tree.set_unrounded_layout(root, {
    ..tree.nodes[root].unrounded_layout,
    order: 0,
    location,
    size: output.size,
    scrollbar_size,
    padding,
    border,
  })
}

///|
// Stack-safety trampoline for the one layout shape that is known to exceed the
// JavaScript call stack when running the legacy `wasm` target.
//
// The general algorithm computes this case by recursively walking a chain of default flex
// containers until it reaches the measured leaf. For this exact shape, every
// intermediate container has no style contribution: no margins, padding,
// border, gap, inset, min/max/explicit size, wrapping, alignment override,
// absolute positioning, grid tracks, or aspect ratio. The recursive Rust result
// is therefore the measured leaf size copied to each ancestor at origin zero.
//
// The guard below encodes that proof. The function returns `true` only after
// verifying:
// - the available space is max-content in both axes;
// - the chain is deep enough to matter for stack safety;
// - every ancestor is a default single-child flex container;
// - the leaf is a default measurable leaf;
// - the same four measure probes observable in Rust's cache test are executed.
//
// Any unsupported style bit, branching child list, missing context, non-default
// grid/flex setting, or short chain returns `false` and lets the normal Rust-like
// recursive compute path handle the layout. Keep this function narrow: broadening
// it requires a proof that the resulting layout and measure-call behavior remain
// identical to the general recursive path.
fn[C] compute_default_single_child_chain_trampoline(
  view : ChicleView[C],
  root : NodeId,
  available_space : Size[AvailableSpace],
) -> Bool {
  let tree = view.tree
  if !(available_space.width is @geometry.AvailMaxContent) ||
    !(available_space.height is @geometry.AvailMaxContent) {
    return false
  }
  let chain : Array[NodeId] = []
  let mut cur = root
  while true {
    let node = tree.nodes[cur]
    if !node.alive {
      return false
    }
    if tree.children[cur].length() == 0 {
      if chain.length() < 32 ||
        tree.node_context_data[cur] is None ||
        !is_default_flex_chain_leaf(node.style) {
        return false
      }
      let size = measure_default_flex_chain_leaf(view, cur, available_space)
      tree.set_unrounded_layout(cur, {
        ..Layout::zero(),
        location: Point::zero(),
        size,
      })
      for parent_id in chain {
        tree.set_unrounded_layout(parent_id, {
          ..Layout::zero(),
          location: Point::zero(),
          size,
        })
      }
      return true
    }
    if tree.children[cur].length() != 1 ||
      !is_default_flex_chain_container(node.style) {
      return false
    }
    chain.push(cur)
    cur = tree.children[cur][0]
  }
  false
}

///|
fn is_default_flex_chain_leaf(style : Style) -> Bool {
  (style.display is DisplayFlex || style.display is DisplayGrid) &&
  has_default_flex_item_style(style)
}

///|
/// 测量叶子在 flex 中完全由固有尺寸决定，外侧没有边距或定位偏移。
fn has_default_flex_item_style(style : Style) -> Bool {
  style.overflow.x is OverflowVisible &&
  style.overflow.y is OverflowVisible &&
  style.scrollbar_width == 0.0 &&
  style.position is PosRelative &&
  dimension_is_auto(style.inset.left) &&
  dimension_is_auto(style.inset.right) &&
  dimension_is_auto(style.inset.top) &&
  dimension_is_auto(style.inset.bottom) &&
  dimension_is_auto(style.size.width) &&
  dimension_is_auto(style.size.height) &&
  dimension_is_auto(style.min_size.width) &&
  dimension_is_auto(style.min_size.height) &&
  dimension_is_auto(style.max_size.width) &&
  dimension_is_auto(style.max_size.height) &&
  style.aspect_ratio is None &&
  rect_is_zero(style.margin) &&
  rect_is_zero(style.padding) &&
  rect_is_zero(style.border) &&
  style.align_self is None &&
  dimension_is_auto(style.flex_basis) &&
  style.flex_grow == 0.0 &&
  style.flex_shrink == 1.0
}

///|
fn[C] measure_default_flex_chain_leaf(
  view : ChicleView[C],
  leaf : NodeId,
  available_space : Size[AvailableSpace],
) -> Size[Double] {
  let tree = view.tree
  let node = tree.nodes[leaf]
  let context = tree.node_context_data[leaf]
  let unconstrained = Size(width=None, height=None)
  let measured = (view.measure_function)(
    unconstrained,
    available_space,
    leaf,
    context,
    node.style,
  )
  let width_known = Size(width=Some(measured.width), height=None)
  ignore(
    (view.measure_function)(
      width_known,
      available_space,
      leaf,
      context,
      node.style,
    ),
  )
  let height_known = Size(width=None, height=Some(measured.height))
  ignore(
    (view.measure_function)(
      height_known,
      available_space,
      leaf,
      context,
      node.style,
    ),
  )
  let fully_known = Size(
    width=Some(measured.width),
    height=Some(measured.height),
  )
  ignore(
    (view.measure_function)(
      fully_known,
      available_space,
      leaf,
      context,
      node.style,
    ),
  )
  measured
}

///|
fn is_default_flex_chain_container(style : Style) -> Bool {
  style.display is DisplayFlex &&
  style.overflow.x is OverflowVisible &&
  style.overflow.y is OverflowVisible &&
  style.scrollbar_width == 0.0 &&
  style.position is PosRelative &&
  dimension_is_auto(style.inset.left) &&
  dimension_is_auto(style.inset.right) &&
  dimension_is_auto(style.inset.top) &&
  dimension_is_auto(style.inset.bottom) &&
  dimension_is_auto(style.size.width) &&
  dimension_is_auto(style.size.height) &&
  dimension_is_auto(style.min_size.width) &&
  dimension_is_auto(style.min_size.height) &&
  dimension_is_auto(style.max_size.width) &&
  style.aspect_ratio is None &&
  rect_is_zero(style.margin) &&
  rect_is_zero(style.padding) &&
  rect_is_zero(style.border) &&
  style.align_items is None &&
  style.align_self is None &&
  style.justify_items is None &&
  style.justify_self is None &&
  style.align_content is None &&
  style.justify_content is None &&
  dimension_is_length_zero(style.gap.width) &&
  dimension_is_length_zero(style.gap.height) &&
  style.flex_direction is FlexRow &&
  style.flex_wrap is FlexNoWrap &&
  dimension_is_auto(style.flex_basis) &&
  style.flex_grow == 0.0 &&
  style.flex_shrink == 1.0 &&
  style.grid_template_rows.length() == 0 &&
  style.grid_template_columns.length() == 0 &&
  style.grid_auto_rows.length() == 0 &&
  style.grid_auto_columns.length() == 0 &&
  style.grid_auto_flow is Row &&
  style.grid_row.start is PlaceAuto &&
  style.grid_row.end is PlaceAuto &&
  style.grid_column.start is PlaceAuto &&
  style.grid_column.end is PlaceAuto &&
  style.grid_row_start is None &&
  style.grid_column_start is None
}

///|
fn dimension_is_auto(value : Dimension) -> Bool {
  value is DimAuto
}

///|
fn dimension_is_length_zero(value : Dimension) -> Bool {
  match value {
    DimLength(v) => v == 0.0
    _ => false
  }
}

///|
fn dimension_with_box_sizing_inset(
  value : Dimension,
  available : AvailableSpace,
  inset : Double,
) -> Dimension {
  match @util.resolve_optional_dimension(value, available) {
    Some(resolved) => DimLength(resolved + inset)
    None => value
  }
}

///|
fn style_with_border_box_sizing(
  style : Style,
  available_space : Size[AvailableSpace],
) -> Style {
  match style.box_sizing {
    BorderBox => style
    ContentBox => {
      let padding = @util.resolve_rect_width_basis(
        style.padding,
        available_space,
      )
      let border = @util.resolve_rect_width_basis(style.border, available_space)
      let horizontal_inset = padding.left +
        padding.right +
        border.left +
        border.right
      let vertical_inset = padding.top +
        padding.bottom +
        border.top +
        border.bottom
      {
        ..style,
        box_sizing: BorderBox,
        size: Size(
          width=dimension_with_box_sizing_inset(
            style.size.width,
            available_space.width,
            horizontal_inset,
          ),
          height=dimension_with_box_sizing_inset(
            style.size.height,
            available_space.height,
            vertical_inset,
          ),
        ),
        min_size: Size(
          width=dimension_with_box_sizing_inset(
            style.min_size.width,
            available_space.width,
            horizontal_inset,
          ),
          height=dimension_with_box_sizing_inset(
            style.min_size.height,
            available_space.height,
            vertical_inset,
          ),
        ),
        max_size: Size(
          width=dimension_with_box_sizing_inset(
            style.max_size.width,
            available_space.width,
            horizontal_inset,
          ),
          height=dimension_with_box_sizing_inset(
            style.max_size.height,
            available_space.height,
            vertical_inset,
          ),
        ),
      }
    }
  }
}

///|
fn rect_is_zero(rect : Rect[Dimension]) -> Bool {
  dimension_is_length_zero(rect.left) &&
  dimension_is_length_zero(rect.right) &&
  dimension_is_length_zero(rect.top) &&
  dimension_is_length_zero(rect.bottom)
}

///|
/// 布局算完以后定下 `root` 下面每个节点的最终布局，并把节点标成干净的。
///
/// 节点的位置相对父节点存放，取整却要按绝对坐标做：从布局根起把位置逐层加起来，
/// 每条边各自取整，子节点再减去父节点取整后的位置，各条边都落在整像素上（父节点
/// 在 0.6、子节点相对它 -0.4 时，子节点取整到 0.2 所在的 0，而不是 1 - 0）。相对
/// 位置取整后差多少取决于子树被放到了哪里，所以沿用了缓存的子树也要每次都走一遍。
///
/// 每帧整棵树都要走一遍，多数节点的最终布局和上一帧一样：算出来和上一次每一位都
/// 相同、其余各项也还是那几个对象时，沿用上一次的最终布局，不另建。
fn[C] finalize_layout_tree(
  tree : ChicleTree[C],
  root : NodeId,
  round : Bool,
) -> Unit {
  // 栈留在树里，容量下次接着用：每帧每个布局树都要走一遍
  let stack = tree.finalize_stack
  let mut count = 0
  stack.set(count, root, 0.0, 0.0, 0.0, 0.0)
  count += 1
  while count > 0 {
    count -= 1
    let node_id = stack.nodes[count]
    let cur_x = stack.x[count]
    let cur_y = stack.y[count]
    let cur_rounded_x = stack.rounded_x[count]
    let cur_rounded_y = stack.rounded_y[count]
    let node = tree.nodes[node_id]
    if !node.alive {
      continue
    }
    let layout = node.unrounded_layout
    let left = cur_x + layout.location.x
    let top = cur_y + layout.location.y
    let rounded_left = left.round()
    let rounded_top = top.round()
    if round {
      let rounded_right = (left + layout.size.width).round()
      let rounded_bottom = (top + layout.size.height).round()
      let x = rounded_left - cur_rounded_x
      let y = rounded_top - cur_rounded_y
      let width = @util.max_double(rounded_right - rounded_left, 0.0)
      let height = @util.max_double(rounded_bottom - rounded_top, 0.0)
      let previous = node.final_layout
      let unchanged = previous.order == layout.order &&
        physical_equal(previous.content_size, layout.content_size) &&
        physical_equal(previous.scrollbar_size, layout.scrollbar_size) &&
        physical_equal(previous.border, layout.border) &&
        physical_equal(previous.padding, layout.padding) &&
        same_bits(previous.location.x, x) &&
        same_bits(previous.location.y, y) &&
        same_bits(previous.size.width, width) &&
        same_bits(previous.size.height, height)
      if !unchanged {
        node.final_layout = {
          ..layout,
          location: point_reusing(x, y, previous.location),
          size: size_reusing(width, height, previous.size),
        }
      }
    } else {
      node.final_layout = layout
    }
    node.dirty = false
    let rounded_x = if round { rounded_left } else { left }
    let rounded_y = if round { rounded_top } else { top }
    for child_id in tree.children[node_id] {
      stack.set(count, child_id, left, top, rounded_x, rounded_y)
      count += 1
    }
  }
}

///|
/// 定最终布局时还没处理的节点：它的绝对位置，取整前的（子节点从这里接着累计）
/// 和取整后的（子节点的相对位置要减去它）。几列分开存，压栈不建对象。
priv struct FinalizeStack {
  nodes : Array[NodeId]
  x : Array[Double]
  y : Array[Double]
  rounded_x : Array[Double]
  rounded_y : Array[Double]
}

///|
fn FinalizeStack::new() -> FinalizeStack {
  { nodes: [], x: [], y: [], rounded_x: [], rounded_y: [], }
}

///|
/// 写第 `index` 个位置（`index` 不超过已有的长度，等于时往后加）
fn FinalizeStack::set(
  self : FinalizeStack,
  index : Int32,
  node : NodeId,
  x : Double,
  y : Double,
  rounded_x : Double,
  rounded_y : Double,
) -> Unit {
  if index < self.nodes.length() {
    self.nodes[index] = node
    self.x[index] = x
    self.y[index] = y
    self.rounded_x[index] = rounded_x
    self.rounded_y[index] = rounded_y
  } else {
    self.nodes.push(node)
    self.x.push(x)
    self.y.push(y)
    self.rounded_x.push(rounded_x)
    self.rounded_y.push(rounded_y)
  }
}

///|
/// 两个数拼成点；和 `existing` 每一位都相同时直接返回它，不另建对象
fn point_reusing(
  x : Double,
  y : Double,
  existing : Point[Double],
) -> Point[Double] {
  if same_bits(x, existing.x) && same_bits(y, existing.y) {
    existing
  } else {
    Point(x~, y~)
  }
}

///|
/// 按 `inputs` 算出 `node_id` 的布局，再把它放到 `location`（相对父节点的边框盒
/// 左上角）。布局算法给出的位置只有 `position: relative` 的偏移（见
/// `apply_relative_inset_after_layout`），在父节点里的位置在这里加上。只求尺寸的
/// 时候也要放：父节点排完子元素以后会读它们的位置。
fn[C] ChicleView::place_child(
  self : ChicleView[C],
  node_id : NodeId,
  inputs : LayoutInput,
  location : Point[Double],
  is_layout_root : Bool,
) -> Unit raise ChicleError {
  let tree = self.tree
  ignore(self.compute_child_layout(node_id, inputs, is_layout_root))
  let layout = tree.nodes[node_id].unrounded_layout
  tree.set_unrounded_layout(node_id, {
    ..layout,
    location: Point(
      x=layout.location.x + location.x,
      y=layout.location.y + location.y,
    ),
  })
}

///|
/// 算出 `node_id` 在 `inputs` 下的布局，返回父节点要用的尺寸等信息。
///
/// 位置相对父节点存放，布局结果放在哪里都一样：样式没变（标脏时缓存已经清掉）、
/// 输入（已知尺寸、它算不算确定、父节点的尺寸、可用空间、求法）和上次完整布局相同的
/// 节点，直接沿用那一次的结果，不再进子树，见 `Cache::final_layout_entry`。
fn[C] ChicleView::compute_child_layout(
  self : ChicleView[C],
  node_id : NodeId,
  inputs : LayoutInput,
  is_layout_root : Bool,
) -> LayoutOutput raise ChicleError {
  let tree = self.tree
  let node = match tree.nodes.get(node_id) {
    Some(n) => n
    None => raise InvalidNodeId(node_id)
  }
  let run_mode = if inputs.run_mode is PerformHiddenLayout ||
    node.style.display is DisplayNone {
    PerformHiddenLayout
  } else {
    inputs.run_mode
  }
  match find_node_layout_cache(node.cache, inputs, run_mode, is_layout_root) {
    Some(entry) => {
      node.restore_cache_entry(entry)
      return entry.content
    }
    None => ()
  }
  let has_children = tree.children[node_id].length() > 0
  // Flex and block layout size each child several times per pass, and every
  // size request lays out the whole subtree. Without this cache the cost of a
  // container grows exponentially with nesting depth.
  let can_use_measure_cache = run_mode is ComputeSize && has_children
  let key_hash = if can_use_measure_cache {
    layout_input_cache_hash(inputs)
  } else {
    0L
  }
  if can_use_measure_cache {
    match find_container_measure_cache(node.cache, inputs, key_hash) {
      Some(cached) => {
        node.restore_cache_entry(cached)
        return cached.content
      }
      None => ()
    }
  }
  // 沿用的整次布局只恢复这个节点自己，要求子节点还是那一次排出来的位置和尺寸。
  // 尺寸请求和隐藏布局会把子树重排一遍，之后子节点的状态和保存的那一条对不上，
  // 所以先作废；完整布局排完会重新保存一条。
  if !(run_mode is PerformLayout) && has_children {
    node.cache.final_layout_entry = None
  }
  // 节点自己的百分比都按父节点的尺寸算（内边距、边框四边都按父节点的宽度）
  let parent_size = inputs.parent_size
  let original_style = node.style
  let uses_content_box = original_style.box_sizing is ContentBox
  if uses_content_box {
    node.style = style_with_border_box_sizing(
      original_style,
      fx_parent_available(parent_size),
    )
  }
  node.first_baselines = no_first_baselines
  node.cached_baseline = None
  // 只有块级布局会报“能不能被折叠穿过去”，其余布局都是不能
  node.margins_can_collapse_through = false
  if run_mode is PerformHiddenLayout {
    compute_hidden_layout(tree, node_id)
  } else {
    match node.style.display {
      DisplayNone => compute_hidden_layout(tree, node_id)
      DisplayGrid =>
        if !has_children {
          compute_leaf_layout(self, node_id, inputs)
        } else {
          // 网格自己算百分比要包含块的尺寸（父节点的内容盒），和可用空间是两回事；
          // 只求宽度时算完列就能返回；求内容尺寸时不看自己的尺寸样式
          compute_grid_layout(
            self,
            node_id,
            inputs.known_dimensions,
            inputs.parent_size,
            inputs.available_space,
            inputs.run_mode,
            inputs.axis,
            inputs.sizing_mode,
          )
        }
      DisplayBlock =>
        if !has_children {
          compute_leaf_layout(self, node_id, inputs)
        } else {
          compute_block_layout(self, node_id, inputs)
        }
      _ =>
        if !has_children {
          compute_leaf_layout(self, node_id, inputs)
        } else {
          compute_flexbox_layout(self, node_id, inputs)
        }
    }
  }

  apply_relative_inset_after_layout(tree, node_id, node.style, parent_size)
  if run_mode is PerformLayout && has_children {
    assign_child_layout_orders(tree, node_id, node.style.display)
  }
  finalize_layout_metadata(tree, node_id, node.style, parent_size)
  let output = LayoutOutput::from_layout_and_first_baselines(
    node.unrounded_layout,
    node.first_baselines,
  )
  // 基线跟着布局走：上层按基线对齐时会一路读到子树深处（见 `baseline_offset_y`）。
  // 命中的缓存只恢复这个节点自己，子树里还是上一次的位置，所以每个有子节点的节点
  // 排完都把自己的基线记下来，之后一律读记下的那一个。
  if has_children {
    node.cached_baseline = Some(baseline_offset_y(tree, node_id))
  }
  save_node_layout_cache(node, inputs, output, run_mode, is_layout_root)
  if can_use_measure_cache {
    store_container_measure_entry(node, inputs, key_hash, output)
  }
  if uses_content_box {
    node.style = original_style
  }
  output
}

///|
fn[C] assign_child_layout_orders(
  tree : ChicleTree[C],
  node_id : NodeId,
  display : Display,
) -> Unit {
  match display {
    DisplayGrid => {
      let mut order = 0
      for child_id in tree.children[node_id] {
        let child = tree.nodes[child_id]
        if !(child.style.display is DisplayNone) &&
          child.style.position is PosRelative {
          child.set_layout_order(order)
          order = order + 1
        }
      }
      for child_id in tree.children[node_id] {
        let child = tree.nodes[child_id]
        if child.style.display is DisplayNone {
          order = order + 1
        } else if child.style.position is PosAbsolute {
          child.set_layout_order(order)
          order = order + 1
        }
      }
    }
    DisplayFlex =>
      for source_order, child_id in tree.children[node_id] {
        let child = tree.nodes[child_id]
        if !(child.style.display is DisplayNone) {
          child.set_layout_order(source_order)
        }
      }
    DisplayBlock => {
      let mut order = 0
      for child_id in tree.children[node_id] {
        let child = tree.nodes[child_id]
        if !(child.style.display is DisplayNone) {
          child.set_layout_order(order)
          order = order + 1
        }
      }
    }
    DisplayNone => ()
  }
}

///|
/// 改节点布局里的次序；已经是它时不换掉整个布局
fn NodeData::set_layout_order(self : NodeData, order : Int32) -> Unit {
  let layout = self.unrounded_layout
  if layout.order != order {
    self.unrounded_layout = { ..layout, order, }
  }
}

///|
/// 两个数的每一位都相同（区分 `0.0` 和 `-0.0`）：沿用已有的对象时要求数值一位不差
fn same_bits(a : Double, b : Double) -> Bool {
  a.reinterpret_as_int64() == b.reinterpret_as_int64()
}

///|
/// 四条边按包含块的宽度解析（同 `@util.resolve_rect_width_basis`，宽度不确定时按 0
/// 算）。和 `existing` 每一位都相同时直接返回它，不另建对象。
fn rect_width_basis_reusing(
  rect : Rect[Dimension],
  basis_width : Double,
  existing : Rect[Double],
) -> Rect[Double] {
  let left = @util.resolve_dimension_width_basis(rect.left, basis_width)
  let right = @util.resolve_dimension_width_basis(rect.right, basis_width)
  let top = @util.resolve_dimension_width_basis(rect.top, basis_width)
  let bottom = @util.resolve_dimension_width_basis(rect.bottom, basis_width)
  if same_bits(left, existing.left) &&
    same_bits(right, existing.right) &&
    same_bits(top, existing.top) &&
    same_bits(bottom, existing.bottom) {
    existing
  } else {
    Rect(left~, right~, top~, bottom~)
  }
}

///|
/// 父节点的宽度当百分比基数：不确定时按 0 算（同 `fx_parent_available` 再交给
/// `@util.resolve_rect_width_basis`）
fn parent_width_basis(parent_size : Size[Double?]) -> Double {
  match parent_size.width {
    Some(v) => v
    None => 0.0
  }
}

///|
/// 排完以后补上节点布局里的内边距、边框、滚动条槽和内容尺寸。内容尺寸是自己的
/// 内容盒和每个子节点的内容贡献里最大的那个：子节点在可见（`visible`）的方向上
/// 取边框盒和它的内容尺寸里大的，其余方向取边框盒，再加上它的位置；两个方向有
/// 一个不是正数时不贡献。各项和布局里已有的每一位都相同时沿用原来的对象，都没变
/// 就不换掉布局。
fn[C] finalize_layout_metadata(
  tree : ChicleTree[C],
  node_id : NodeId,
  style : Style,
  parent_size : Size[Double?],
) -> Unit {
  if style.display is DisplayNone {
    return
  }
  let node = tree.nodes[node_id]
  let layout = node.unrounded_layout
  let basis_width = parent_width_basis(parent_size)
  let padding = node.padding_memo.resolve(style.padding, basis_width)
  let border = node.border_memo.resolve(style.border, basis_width)
  let scrollbar_width = style.scrollbar_width
  let scrollbar_w = match style.overflow.y {
    OverflowScroll => scrollbar_width
    _ => 0.0
  }
  let scrollbar_h = match style.overflow.x {
    OverflowScroll => scrollbar_width
    _ => 0.0
  }
  let scrollbar_size = if same_bits(scrollbar_w, layout.scrollbar_size.width) &&
    same_bits(scrollbar_h, layout.scrollbar_size.height) {
    layout.scrollbar_size
  } else {
    Size(width=scrollbar_w, height=scrollbar_h)
  }
  let children = tree.children[node_id]
  let content_size = if children.length() == 0 {
    layout.content_size
  } else {
    let horizontal_inset = padding.left +
      padding.right +
      border.left +
      border.right +
      scrollbar_w
    let vertical_inset = padding.top +
      padding.bottom +
      border.top +
      border.bottom +
      scrollbar_h
    let mut width = @util.max_double(layout.size.width - horizontal_inset, 0.0)
    let mut height = @util.max_double(layout.size.height - vertical_inset, 0.0)
    for child_id in children {
      let child = tree.nodes[child_id]
      if !(child.style.display is DisplayNone) {
        // 子节点的内容贡献，直接算成两个数，不建中间的尺寸
        let child_layout = child.unrounded_layout
        let overflow = child.style.overflow
        let contribution_width = match overflow.x {
          OverflowVisible =>
            @util.max_double(
              child_layout.size.width,
              child_layout.content_size.width,
            )
          _ => child_layout.size.width
        }
        let contribution_height = match overflow.y {
          OverflowVisible =>
            @util.max_double(
              child_layout.size.height,
              child_layout.content_size.height,
            )
          _ => child_layout.size.height
        }
        let visible = contribution_width > 0.0 && contribution_height > 0.0
        width = @util.max_double(
          width,
          if visible {
            child_layout.location.x + contribution_width
          } else {
            0.0
          },
        )
        height = @util.max_double(
          height,
          if visible {
            child_layout.location.y + contribution_height
          } else {
            0.0
          },
        )
      }
    }
    if same_bits(width, layout.content_size.width) &&
      same_bits(height, layout.content_size.height) {
      layout.content_size
    } else {
      Size(width~, height~)
    }
  }
  if physical_equal(padding, layout.padding) &&
    physical_equal(border, layout.border) &&
    physical_equal(scrollbar_size, layout.scrollbar_size) &&
    physical_equal(content_size, layout.content_size) {
    return
  }
  node.unrounded_layout = {
    ..layout,
    content_size,
    scrollbar_size,
    border,
    padding,
  }
}

///|
fn[C] ChicleView::measure_child_size(
  self : ChicleView[C],
  node_id : NodeId,
  known_dimensions : Size[Double?],
  parent_size : Size[Double?],
  available_space : Size[AvailableSpace],
  sizing_mode : SizingMode,
  axis : AbsoluteAxis,
  vertical_margins_are_collapsible : Line[Bool],
) -> Double raise ChicleError {
  // 同 `layout_input_for_compute_size(..)`，已知尺寸都算确定的（共用 `all_definite`，
  // 不用它默认参数里每次新建的那个）
  let inputs : LayoutInput = {
    run_mode: ComputeSize,
    sizing_mode,
    axis: requested_axis_from_absolute(axis),
    known_dimensions,
    known_dimensions_are_definite: all_definite,
    parent_size,
    available_space,
    vertical_margins_are_collapsible,
  }
  let size = self.compute_child_layout(node_id, inputs, false).size
  match axis {
    Horizontal => size.width
    Vertical => size.height
  }
}

///|
/// 把缓存的那一次布局结果恢复到节点上：节点自己的布局、基线和外边距。子树不恢复：
/// 整次布局的缓存要求子节点还是那一次排出来的样子；尺寸请求不决定最终位置，之后的
/// 完整布局会重新排子树。
fn NodeData::restore_cache_entry(
  self : NodeData,
  entry : NodeLayoutCacheEntry,
) -> Unit {
  self.unrounded_layout = entry.layout
  self.cached_baseline = entry.baseline
  self.effective_margin_top = entry.effective_margin_top
  self.effective_margin_bottom = entry.effective_margin_bottom
  self.effective_margin_top_max_pos = entry.effective_margin_top_max_pos
  self.effective_margin_top_min_neg = entry.effective_margin_top_min_neg
  self.effective_margin_bottom_max_pos = entry.effective_margin_bottom_max_pos
  self.effective_margin_bottom_min_neg = entry.effective_margin_bottom_min_neg
  self.margins_can_collapse_through = entry.margins_can_collapse_through
}

///|
fn[C] apply_relative_inset_after_layout(
  tree : ChicleTree[C],
  node_id : NodeId,
  style : Style,
  parent_size : Size[Double?],
) -> Unit raise ChicleError {
  if style.display is DisplayNone {
    return
  }
  match style.position {
    PosRelative => {
      let inset = style.inset
      let dx = match resolve_dimension_opt(inset.left, parent_size.width) {
        Some(v) => v
        None =>
          match resolve_dimension_opt(inset.right, parent_size.width) {
            Some(v) => -v
            None => 0.0
          }
      }
      let dy = match resolve_dimension_opt(inset.top, parent_size.height) {
        Some(v) => v
        None =>
          match resolve_dimension_opt(inset.bottom, parent_size.height) {
            Some(v) => -v
            None => 0.0
          }
      }
      if dx != 0.0 || dy != 0.0 {
        offset_layout(tree, node_id, dx, dy)
      }
    }
    PosAbsolute => ()
  }
}

///|
/// 一个方向上的尺寸样式按父节点这一维的尺寸解析（Taffy `MaybeResolve`）：百分比在
/// 父节点这一维不确定时当作 auto。同 `@util.resolve_optional_dimension` 配
/// `fx_opt_available`，不建可用空间。
fn resolve_dimension_opt(d : Dimension, basis : Double?) -> Double? {
  match d {
    DimAuto => None
    DimLength(v) => Some(v)
    DimPercent(p) =>
      match basis {
        Some(v) => Some(v * p)
        None => None
      }
    DimMinMax(_, max) => resolve_dimension_opt(max, basis)
    _ => None
  }
}

///|
fn node_layout_cache_entry(
  node : NodeData,
  inputs : LayoutInput,
  output : LayoutOutput,
  is_layout_root : Bool,
) -> NodeLayoutCacheEntry {
  {
    inputs,
    content: output,
    layout: node.unrounded_layout,
    effective_margin_top: node.effective_margin_top,
    effective_margin_bottom: node.effective_margin_bottom,
    effective_margin_top_max_pos: node.effective_margin_top_max_pos,
    effective_margin_top_min_neg: node.effective_margin_top_min_neg,
    effective_margin_bottom_max_pos: node.effective_margin_bottom_max_pos,
    effective_margin_bottom_min_neg: node.effective_margin_bottom_min_neg,
    margins_can_collapse_through: node.margins_can_collapse_through,
    is_layout_root,
    baseline: node.cached_baseline,
  }
}

///|
/// 存下这次完整布局的结果。节点每次完整布局都会走到这里，已经有一条时原地更新，
/// 不每次新建。
fn save_node_layout_cache(
  node : NodeData,
  inputs : LayoutInput,
  output : LayoutOutput,
  run_mode : RunMode,
  is_layout_root : Bool,
) -> Unit {
  if !(run_mode is PerformLayout) {
    return
  }
  match node.cache.final_layout_entry {
    Some(entry) => {
      entry.inputs = inputs
      entry.content = output
      entry.layout = node.unrounded_layout
      entry.effective_margin_top = node.effective_margin_top
      entry.effective_margin_bottom = node.effective_margin_bottom
      entry.effective_margin_top_max_pos = node.effective_margin_top_max_pos
      entry.effective_margin_top_min_neg = node.effective_margin_top_min_neg
      entry.effective_margin_bottom_max_pos = node.effective_margin_bottom_max_pos
      entry.effective_margin_bottom_min_neg = node.effective_margin_bottom_min_neg
      entry.margins_can_collapse_through = node.margins_can_collapse_through
      entry.is_layout_root = is_layout_root
      entry.baseline = node.cached_baseline
    }
    None =>
      node.cache.final_layout_entry = Some(
        node_layout_cache_entry(node, inputs, output, is_layout_root),
      )
  }
}

///|
/// 存下这次尺寸请求的结果。条目没满就新建一条；满了（`size_cache_capacity`）就把最旧的
/// 那条原地改成这一次的，不新建、不释放：缓存满了以后每次未命中都走这里。散列另存
/// 在 `Cache::container_measure_hashes` 里（条目里不再存一份）。
fn store_container_measure_entry(
  node : NodeData,
  inputs : LayoutInput,
  key_hash : Int64,
  output : LayoutOutput,
) -> Unit {
  let cache = node.cache
  let entries = cache.container_measure_entries
  if entries.length() < size_cache_capacity {
    entries.push(node_layout_cache_entry(node, inputs, output, false))
    cache.container_measure_hashes.push(key_hash)
    return
  }
  let slot = cache.container_measure_next
  let entry = entries[slot]
  entry.inputs = inputs
  entry.content = output
  entry.layout = node.unrounded_layout
  entry.effective_margin_top = node.effective_margin_top
  entry.effective_margin_bottom = node.effective_margin_bottom
  entry.effective_margin_top_max_pos = node.effective_margin_top_max_pos
  entry.effective_margin_top_min_neg = node.effective_margin_top_min_neg
  entry.effective_margin_bottom_max_pos = node.effective_margin_bottom_max_pos
  entry.effective_margin_bottom_min_neg = node.effective_margin_bottom_min_neg
  entry.margins_can_collapse_through = node.margins_can_collapse_through
  entry.is_layout_root = false
  entry.baseline = node.cached_baseline
  cache.container_measure_hashes[slot] = key_hash
  cache.container_measure_next = (slot + 1) % size_cache_capacity
}
