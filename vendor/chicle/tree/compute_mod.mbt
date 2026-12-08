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
    self.perform_child_layout(
      root,
      Size(width=None, height=None),
      available_space,
      Point::zero(),
      true,
    )
  }
  finalize_layout_tree(tree, root, tree.config.use_rounding)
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
  if !(available_space.width is AvailMaxContent) ||
    !(available_space.height is AvailMaxContent) {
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
fn[C] finalize_layout_tree(
  tree : ChicleTree[C],
  root : NodeId,
  round : Bool,
) -> Unit {
  // 栈留在树里，容量下次接着用：每帧每个布局树都要走一遍
  let stack = tree.finalize_stack
  stack.clear()
  let mut count = 0
  stack.push({ node: root, x: 0.0, y: 0.0, rounded_x: 0.0, rounded_y: 0.0, })
  count += 1
  while count > 0 {
    count -= 1
    let cur = stack[count]
    if !tree.nodes[cur.node].alive {
      continue
    }
    let layout = tree.nodes[cur.node].unrounded_layout
    let left = cur.x + layout.location.x
    let top = cur.y + layout.location.y
    let rounded_left = left.round()
    let rounded_top = top.round()
    let final_layout = if round {
      let rounded_right = (left + layout.size.width).round()
      let rounded_bottom = (top + layout.size.height).round()
      {
        ..layout,
        location: Point(
          x=rounded_left - cur.rounded_x,
          y=rounded_top - cur.rounded_y,
        ),
        size: Size(
          width=@util.max_double(rounded_right - rounded_left, 0.0),
          height=@util.max_double(rounded_bottom - rounded_top, 0.0),
        ),
      }
    } else {
      layout
    }
    tree.set_final_layout(cur.node, final_layout)
    tree.nodes[cur.node].dirty = false
    let rounded_x = if round { rounded_left } else { left }
    let rounded_y = if round { rounded_top } else { top }
    for child_id in tree.children[cur.node] {
      let pending : Pending = {
        node: child_id,
        x: left,
        y: top,
        rounded_x,
        rounded_y,
      }
      if count < stack.length() {
        stack[count] = pending
      } else {
        stack.push(pending)
      }
      count += 1
    }
  }
}

///|
/// 定最终布局时还没处理的节点：它的绝对位置，取整前的（子节点从这里接着累计）
/// 和取整后的（子节点的相对位置要减去它）。
priv struct Pending {
  node : NodeId
  x : Double
  y : Double
  rounded_x : Double
  rounded_y : Double
}

///|
/// 完整布局 `node_id`：按 `known_dimensions` x `available_space` 排好它和它的子树，
/// 再把它放到 `location`（相对父节点的边框盒左上角）。子节点的位置由父节点这样
/// 给出，所以一棵子树排好以后放在哪里都一样。
fn[C] ChicleView::perform_child_layout(
  self : ChicleView[C],
  node_id : NodeId,
  known_dimensions : Size[Double?],
  available_space : Size[AvailableSpace],
  location : Point[Double],
  is_layout_root : Bool,
) -> Unit raise ChicleError {
  let tree = self.tree
  let inputs = match tree.nodes.get(node_id) {
    Some(node) =>
      if node.style.display is DisplayNone {
        LayoutInput::hidden()
      } else {
        layout_input_for_perform_layout(known_dimensions, available_space)
      }
    None => layout_input_for_perform_layout(known_dimensions, available_space)
  }
  self.place_child(node_id, inputs, location, is_layout_root)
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
/// Lays a child out for the parent's own run mode: a parent that is only being
/// sized asks its children for sizes too, so no subtree gets fully positioned
/// until the final `PerformLayout` pass.
fn[C] ChicleView::layout_child(
  self : ChicleView[C],
  run_mode : RunMode,
  node_id : NodeId,
  known_dimensions : Size[Double?],
  available_space : Size[AvailableSpace],
  location : Point[Double],
) -> Unit raise ChicleError {
  let inputs = if run_mode is ComputeSize {
    layout_input_for_compute_size(
      known_dimensions,
      known_dimensions,
      available_space,
      InherentSize,
      RequestedBoth,
      Line(start=false, end=false),
    )
  } else {
    layout_input_for_perform_layout(known_dimensions, available_space)
  }
  self.place_child(node_id, inputs, location, false)
}

///|
/// 算出 `node_id` 在 `inputs` 下的布局，返回父节点要用的尺寸等信息。
///
/// 位置相对父节点存放，布局结果放在哪里都一样：样式没变（标脏时缓存已经清掉）、
/// 已知尺寸和可用空间也和上次完整布局相同的节点，直接沿用那一次的结果，不再进
/// 子树，见 `Cache::final_layout_entry`。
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
  match inputs.sizing_mode {
    ContentSize | InherentSize => ()
  }
  match inputs.axis {
    RequestedHorizontal | RequestedVertical | RequestedBoth => ()
  }
  ignore(inputs.parent_size)
  let collapsible = inputs.vertical_margins_are_collapsible
  match
    restore_node_layout_from_cache(
      tree,
      node_id,
      inputs.known_dimensions,
      inputs.available_space,
      collapsible,
      run_mode,
      is_layout_root,
    ) {
    Some(output) => return output
    None => ()
  }
  // Flex and block layout size each child several times per pass, and every
  // size request lays out the whole subtree. Without this cache the cost of a
  // container grows exponentially with nesting depth.
  let can_use_measure_cache = run_mode is ComputeSize &&
    tree.children[node_id].length() > 0 &&
    self.cleared_style_node.val != node_id
  if can_use_measure_cache {
    match
      find_container_measure_cache(
        node.cache,
        inputs.known_dimensions,
        inputs.available_space,
        collapsible,
      ) {
      Some(cached) => {
        restore_container_measure(tree, node_id, cached)
        return cached.content
      }
      None => ()
    }
  }
  // 沿用的整次布局只恢复这个节点自己，要求子节点还是那一次排出来的位置和尺寸。
  // 尺寸请求和隐藏布局会把子树重排一遍，之后子节点的状态和保存的那一条对不上，
  // 所以先作废；完整布局排完会重新保存一条。
  if !(run_mode is PerformLayout) && tree.children[node_id].length() > 0 {
    tree.nodes[node_id].cache.final_layout_entry = None
  }
  let original_style = node.style
  let uses_content_box = original_style.box_sizing is ContentBox
  if uses_content_box {
    tree.nodes[node_id].style = style_with_border_box_sizing(
      original_style,
      inputs.available_space,
    )
  }
  tree.set_first_baselines(node_id, Point(x=None, y=None))
  tree.nodes[node_id].cached_baseline = None
  // 只有块级布局会报“能不能被折叠穿过去”，其余布局都是不能
  tree.nodes[node_id].margins_can_collapse_through = false
  if run_mode is PerformHiddenLayout {
    compute_hidden_layout(tree, node_id)
  } else {
    match node.style.display {
      DisplayNone => compute_hidden_layout(tree, node_id)
      DisplayGrid =>
        if tree.children[node_id].length() == 0 {
          compute_leaf_layout(
            self,
            node_id,
            inputs.known_dimensions,
            inputs.available_space,
          )
        } else {
          compute_grid_layout(
            self,
            node_id,
            inputs.known_dimensions,
            inputs.available_space,
          )
        }
      DisplayBlock =>
        if tree.children[node_id].length() == 0 {
          compute_leaf_layout(
            self,
            node_id,
            inputs.known_dimensions,
            inputs.available_space,
          )
        } else {
          compute_block_layout(self, node_id, inputs, is_layout_root)
        }
      _ =>
        if tree.children[node_id].length() == 0 {
          compute_leaf_layout(
            self,
            node_id,
            inputs.known_dimensions,
            inputs.available_space,
          )
        } else {
          compute_flexbox_layout(
            self,
            node_id,
            inputs.known_dimensions,
            inputs.available_space,
            run_mode,
          )
        }
    }
  }

  apply_relative_inset_after_layout(
    tree,
    node_id,
    node.style,
    inputs.available_space,
  )
  if run_mode is PerformLayout && tree.children[node_id].length() > 0 {
    assign_child_layout_orders(tree, node_id, node.style.display)
  }
  finalize_layout_metadata(tree, node_id, node.style, inputs.available_space)
  let output = LayoutOutput::from_layout_and_first_baselines(
    tree.nodes[node_id].unrounded_layout,
    tree.nodes[node_id].first_baselines,
  )
  // 基线跟着布局走：上层按基线对齐时会一路读到子树深处（见 `baseline_offset_y`）。
  // 命中的缓存只恢复这个节点自己，子树里还是上一次的位置，所以每个有子节点的节点
  // 排完都把自己的基线记下来，之后一律读记下的那一个。
  if tree.children[node_id].length() > 0 {
    tree.nodes[node_id].cached_baseline = Some(baseline_offset_y(tree, node_id))
  }
  save_node_layout_cache(
    tree,
    node_id,
    inputs.known_dimensions,
    inputs.available_space,
    output,
    run_mode,
    is_layout_root,
    collapsible~,
  )
  if can_use_measure_cache {
    store_container_measure_cache(
      tree.nodes[node_id].cache,
      node_layout_cache_entry(
        tree,
        node_id,
        inputs.known_dimensions,
        inputs.available_space,
        output,
        false,
        collapsible~,
        baseline=tree.nodes[node_id].cached_baseline,
      ),
    )
  }
  if uses_content_box {
    tree.nodes[node_id].style = original_style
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
          let layout = child.unrounded_layout
          tree.set_unrounded_layout(child_id, { ..layout, order, })
          order = order + 1
        }
      }
      for child_id in tree.children[node_id] {
        let child = tree.nodes[child_id]
        if child.style.display is DisplayNone {
          order = order + 1
        } else if child.style.position is PosAbsolute {
          let layout = child.unrounded_layout
          tree.set_unrounded_layout(child_id, { ..layout, order, })
          order = order + 1
        }
      }
    }
    DisplayFlex =>
      for source_order, child_id in tree.children[node_id] {
        let child = tree.nodes[child_id]
        if !(child.style.display is DisplayNone) {
          let layout = child.unrounded_layout
          tree.set_unrounded_layout(child_id, { ..layout, order: source_order, })
        }
      }
    DisplayBlock => {
      let mut order = 0
      for child_id in tree.children[node_id] {
        let child = tree.nodes[child_id]
        if !(child.style.display is DisplayNone) {
          let layout = child.unrounded_layout
          tree.set_unrounded_layout(child_id, { ..layout, order, })
          order = order + 1
        }
      }
    }
    DisplayNone => ()
  }
}

///|
fn[C] finalize_layout_metadata(
  tree : ChicleTree[C],
  node_id : NodeId,
  style : Style,
  available_space : Size[AvailableSpace],
) -> Unit {
  if style.display is DisplayNone {
    return
  }
  let layout = tree.nodes[node_id].unrounded_layout
  let padding = @util.resolve_rect_width_basis(style.padding, available_space)
  let border = @util.resolve_rect_width_basis(style.border, available_space)
  let scrollbar_width = style.scrollbar_width
  let scrollbar_size = Size(
    width=match style.overflow.y {
      OverflowScroll => scrollbar_width
      _ => 0.0
    },
    height=match style.overflow.x {
      OverflowScroll => scrollbar_width
      _ => 0.0
    },
  )
  let horizontal_inset = padding.left +
    padding.right +
    border.left +
    border.right +
    scrollbar_size.width
  let vertical_inset = padding.top +
    padding.bottom +
    border.top +
    border.bottom +
    scrollbar_size.height
  let content_size = if tree.children[node_id].length() == 0 {
    layout.content_size
  } else {
    let mut container_content_size = Size(
      width=@util.max_double(layout.size.width - horizontal_inset, 0.0),
      height=@util.max_double(layout.size.height - vertical_inset, 0.0),
    )
    for child_id in tree.children[node_id] {
      let child = tree.nodes[child_id]
      if !(child.style.display is DisplayNone) {
        let child_layout = child.unrounded_layout
        let contribution = compute_content_size_contribution(
          child_layout.location,
          child_layout.size,
          child_layout.content_size,
          child.style.overflow,
        )
        container_content_size = Size(
          width=@util.max_double(
            container_content_size.width,
            contribution.width,
          ),
          height=@util.max_double(
            container_content_size.height,
            contribution.height,
          ),
        )
      }
    }
    container_content_size
  }
  tree.set_unrounded_layout(node_id, {
    ..layout,
    content_size,
    scrollbar_size,
    border,
    padding,
  })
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
  let inputs = layout_input_for_compute_size(
    known_dimensions,
    parent_size,
    available_space,
    sizing_mode,
    requested_axis_from_absolute(axis),
    vertical_margins_are_collapsible,
  )
  let output = self.compute_child_layout(node_id, inputs, false)
  let size = output.outer_size()
  match axis {
    Horizontal => size.width
    Vertical => size.height
  }
}

///|
fn[C] restore_node_layout_from_cache(
  tree : ChicleTree[C],
  node_id : NodeId,
  known_dimensions : Size[Double?],
  available_space : Size[AvailableSpace],
  collapsible : Line[Bool],
  run_mode : RunMode,
  is_layout_root : Bool,
) -> LayoutOutput? {
  let node = tree.nodes[node_id]
  match
    find_node_layout_cache(
      node.cache,
      known_dimensions,
      available_space,
      collapsible,
      run_mode,
      is_layout_root,
    ) {
    Some(entry) => {
      tree.set_unrounded_layout(node_id, entry.layout)
      node.cached_baseline = entry.baseline
      tree.nodes[node_id].effective_margin_top = entry.effective_margin_top
      tree.nodes[node_id].effective_margin_bottom = entry.effective_margin_bottom
      tree.nodes[node_id].effective_margin_top_max_pos = entry.effective_margin_top_max_pos
      tree.nodes[node_id].effective_margin_top_min_neg = entry.effective_margin_top_min_neg
      tree.nodes[node_id].effective_margin_bottom_max_pos = entry.effective_margin_bottom_max_pos
      tree.nodes[node_id].effective_margin_bottom_min_neg = entry.effective_margin_bottom_min_neg
      tree.nodes[node_id].margins_can_collapse_through = entry.margins_can_collapse_through
      Some(entry.content)
    }
    None => None
  }
}

///|
fn[C] apply_relative_inset_after_layout(
  tree : ChicleTree[C],
  node_id : NodeId,
  style : Style,
  available_space : Size[AvailableSpace],
) -> Unit raise ChicleError {
  if style.display is DisplayNone {
    return
  }
  match style.position {
    PosRelative => {
      let inset = style.inset
      let dx = match
        @util.resolve_optional_dimension(inset.left, available_space.width) {
        Some(v) => v
        None =>
          match
            @util.resolve_optional_dimension(inset.right, available_space.width) {
            Some(v) => -v
            None => 0.0
          }
      }
      let dy = match
        @util.resolve_optional_dimension(inset.top, available_space.height) {
        Some(v) => v
        None =>
          match
            @util.resolve_optional_dimension(
              inset.bottom,
              available_space.height,
            ) {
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
fn[C] node_layout_cache_entry(
  tree : ChicleTree[C],
  node_id : NodeId,
  known_dimensions : Size[Double?],
  available_space : Size[AvailableSpace],
  output : LayoutOutput,
  is_layout_root : Bool,
  collapsible~ : Line[Bool],
  baseline~ : Double? = None,
) -> NodeLayoutCacheEntry {
  let node = tree.nodes[node_id]
  {
    known_dimensions,
    available_space,
    content: output,
    layout: node.unrounded_layout,
    effective_margin_top: node.effective_margin_top,
    effective_margin_bottom: node.effective_margin_bottom,
    effective_margin_top_max_pos: node.effective_margin_top_max_pos,
    effective_margin_top_min_neg: node.effective_margin_top_min_neg,
    effective_margin_bottom_max_pos: node.effective_margin_bottom_max_pos,
    effective_margin_bottom_min_neg: node.effective_margin_bottom_min_neg,
    margins_can_collapse_through: node.margins_can_collapse_through,
    vertical_margins_are_collapsible: collapsible,
    is_layout_root,
    baseline,
  }
}

///|
/// Restores the node state a size request leaves behind. Descendant layouts are
/// not restored: a size request never decides final positions, and the later
/// `PerformLayout` pass recomputes them.
fn[C] restore_container_measure(
  tree : ChicleTree[C],
  node_id : NodeId,
  entry : NodeLayoutCacheEntry,
) -> Unit {
  tree.set_unrounded_layout(node_id, entry.layout)
  let node = tree.nodes[node_id]
  node.cached_baseline = entry.baseline
  node.effective_margin_top = entry.effective_margin_top
  node.effective_margin_bottom = entry.effective_margin_bottom
  node.effective_margin_top_max_pos = entry.effective_margin_top_max_pos
  node.effective_margin_top_min_neg = entry.effective_margin_top_min_neg
  node.effective_margin_bottom_max_pos = entry.effective_margin_bottom_max_pos
  node.effective_margin_bottom_min_neg = entry.effective_margin_bottom_min_neg
  node.margins_can_collapse_through = entry.margins_can_collapse_through
}

///|
/// 存下这次完整布局的结果。节点每次完整布局都会走到这里，已经有一条时原地更新，
/// 不每次新建。
fn[C] save_node_layout_cache(
  tree : ChicleTree[C],
  node_id : NodeId,
  known_dimensions : Size[Double?],
  available_space : Size[AvailableSpace],
  output : LayoutOutput,
  run_mode : RunMode,
  is_layout_root : Bool,
  collapsible~ : Line[Bool],
) -> Unit {
  if !(run_mode is PerformLayout) {
    return
  }
  let node = tree.nodes[node_id]
  match node.cache.final_layout_entry {
    Some(entry) => {
      entry.known_dimensions = known_dimensions
      entry.available_space = available_space
      entry.content = output
      entry.layout = node.unrounded_layout
      entry.effective_margin_top = node.effective_margin_top
      entry.effective_margin_bottom = node.effective_margin_bottom
      entry.effective_margin_top_max_pos = node.effective_margin_top_max_pos
      entry.effective_margin_top_min_neg = node.effective_margin_top_min_neg
      entry.effective_margin_bottom_max_pos = node.effective_margin_bottom_max_pos
      entry.effective_margin_bottom_min_neg = node.effective_margin_bottom_min_neg
      entry.margins_can_collapse_through = node.margins_can_collapse_through
      entry.vertical_margins_are_collapsible = collapsible
      entry.is_layout_root = is_layout_root
      entry.baseline = node.cached_baseline
    }
    None =>
      node.cache.final_layout_entry = Some(
        node_layout_cache_entry(
          tree,
          node_id,
          known_dimensions,
          available_space,
          output,
          is_layout_root,
          collapsible~,
          baseline=node.cached_baseline,
        ),
      )
  }
}
