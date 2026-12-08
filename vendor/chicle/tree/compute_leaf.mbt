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
/// 叶子节点（没有子节点的节点）的尺寸：Taffy 0.15.0 `compute/leaf.rs` 的
/// `compute_leaf_layout`。
///
/// 百分比按父节点传下来的 `parent_size` 解析：内边距、边框（四边都是）按父节点的宽度，
/// 尺寸和上下限按各自的方向，父节点那一维不确定时当作 auto。求内容尺寸
/// （`SizingMode::ContentSize`）时只有已知尺寸算数，样式里的尺寸、上下限和宽高比都不看。
fn[C] compute_leaf_layout(
  view : ChicleView[C],
  node_id : NodeId,
  inputs : LayoutInput,
) -> Unit raise ChicleError {
  let tree = view.tree
  let node = match tree.nodes.get(node_id) {
    Some(n) => n
    None => raise InvalidNodeId(node_id)
  }
  let style = node.style
  let known_dimensions = inputs.known_dimensions
  let parent_size = inputs.parent_size
  let run_mode = inputs.run_mode
  let style_aspect_ratio = style.aspect_ratio

  // 四条边上的百分比内边距和边框都按包含块的行内尺寸（宽度）算，这是 CSS 的规定
  let padding = @util.resolve_rect_width_basis(
    style.padding,
    fx_parent_available(parent_size),
  )
  let border = @util.resolve_rect_width_basis(
    style.border,
    fx_parent_available(parent_size),
  )
  let padding_border_sum = Size(
    width=padding.left + padding.right + border.left + border.right,
    height=padding.top + padding.bottom + border.top + border.bottom,
  )
  let box_sizing_adjustment = if style.box_sizing is ContentBox {
    padding_border_sum
  } else {
    Size::zero()
  }

  // 尺寸、上下限：求内容尺寸时只认已知尺寸，按样式排时再按样式解析
  let (node_size, node_min_size, node_max_size, aspect_ratio) = if inputs.sizing_mode
    is ContentSize {
    (known_dimensions, fx_opt_size_none(), fx_opt_size_none(), None)
  } else {
    let style_size = fx_opt_size_add(
      fx_opt_size_apply_aspect(
        fx_resolve_size(style.size, parent_size),
        style_aspect_ratio,
      ),
      fx_size_opts(box_sizing_adjustment),
    )
    let style_min_size = fx_opt_size_add(
      fx_opt_size_apply_aspect(
        fx_resolve_size(style.min_size, parent_size),
        style_aspect_ratio,
      ),
      fx_size_opts(box_sizing_adjustment),
    )
    let style_max_size = fx_opt_size_add(
      fx_resolve_size(style.max_size, parent_size),
      fx_size_opts(box_sizing_adjustment),
    )
    (
      fx_opt_size_or(known_dimensions, style_size),
      style_min_size,
      style_max_size,
      style_aspect_ratio,
    )
  }

  // 滚动条槽：纵向滚动占横向的空间，横向滚动占纵向的空间
  let scrollbar_gutter = Point(
    x=if style.overflow.y is OverflowScroll {
      style.scrollbar_width
    } else {
      0.0
    },
    y=if style.overflow.x is OverflowScroll {
      style.scrollbar_width
    } else {
      0.0
    },
  )
  let content_box_inset = Rect(
    left=padding.left + border.left,
    right=padding.right + border.right + scrollbar_gutter.x,
    top=padding.top + border.top,
    bottom=padding.bottom + border.bottom + scrollbar_gutter.y,
  )
  let is_scroll_container = fx_point_is_scroll_container(style.overflow)

  // 块级的空盒子（高度 0、上下没有内边距和边框、不滚动、在文档流里）才能被外边距
  // 折叠穿过去
  let has_styles_preventing_being_collapsed_through = !(style.display
    is DisplayBlock) ||
    is_scroll_container ||
    style.position is PosAbsolute ||
    padding.top > 0.0 ||
    padding.bottom > 0.0 ||
    border.top > 0.0 ||
    border.bottom > 0.0 ||
    (match node_size.height {
      Some(h) => h > 0.0
      None => false
    }) ||
    (match node_min_size.height {
      Some(h) => h > 0.0
      None => false
    })

  // 算完以后存下布局，再记下外边距（块级布局折叠外边距时读它）
  fn finish(
    size : Size[Double],
    content_size : Size[Double],
    can_collapse_through : Bool,
  ) -> Unit {
    // 块级的空盒子可以被外边距折叠穿过去（Taffy 的 `margins_can_collapse_through`）
    tree.nodes[node_id].margins_can_collapse_through = can_collapse_through
    fx_leaf_store_layout(
      tree, node_id, size, content_size, scrollbar_gutter, padding, border,
    )
    let resolved_margin = @util.resolve_rect_width_basis(
      style.margin,
      fx_parent_available(parent_size),
    )
    set_effective_margin_states(
      tree,
      node_id,
      margin_collapse_state_from(resolved_margin.top),
      margin_collapse_state_from(resolved_margin.bottom),
    )
  }

  // 两个方向都知道了、又只是求尺寸：不再调测量函数
  if run_mode is ComputeSize && has_styles_preventing_being_collapsed_through {
    match (node_size.width, node_size.height) {
      (Some(_), Some(_)) => {
        let size = fx_opt_size_max(
          fx_opt_size_clamp(node_size, node_min_size, node_max_size),
          fx_size_opts(padding_border_sum),
        )
        // 没有量，内容尺寸是空的
        finish(
          Size(width=size.width.unwrap(), height=size.height.unwrap()),
          Size::zero(),
          false,
        )
        return
      }
      _ => ()
    }
  }

  // 交给测量的可用空间：已知的尺寸，其次是样式的尺寸，都没有才是调用方给的；确定的
  // 值按上下限夹取，扣掉内边距、边框和滚动条槽
  let width_space = match known_dimensions.width {
    Some(w) => @geometry.AvailDefinite(w)
    None => inputs.available_space.width
  }
  let width_space = width_space
    .maybe_set(known_dimensions.width)
    .maybe_set(node_size.width)
  let height_space = match known_dimensions.height {
    Some(h) => @geometry.AvailDefinite(h)
    None => inputs.available_space.height
  }
  let height_space = height_space
    .maybe_set(known_dimensions.height)
    .maybe_set(node_size.height)
  let measure_available_space = Size(
    width=fx_avail_map_definite(width_space, s => {
      fx_clamp(s, node_min_size.width, node_max_size.width) -
      (content_box_inset.left + content_box_inset.right)
    }),
    height=fx_avail_map_definite(height_space, s => {
      fx_clamp(s, node_min_size.height, node_max_size.height) -
      (content_box_inset.top + content_box_inset.bottom)
    }),
  )
  // 按样式排的时候测量函数不看已知尺寸（它从可用空间里拿到）
  let measure_known = if run_mode is ComputeSize {
    known_dimensions
  } else {
    Size(width=None, height=None)
  }
  let measured_size = match
    find_leaf_measure_cache(
      node.cache,
      measure_known,
      measure_available_space,
      run_mode,
    ) {
    Some(output) => output.size
    None => {
      let m = (view.measure_function)(
        measure_known,
        measure_available_space,
        node_id,
        tree.node_context_data[node_id],
        style,
      )
      store_leaf_measure_cache(
        node.cache,
        measure_known,
        measure_available_space,
        run_mode,
        m,
      )
      m
    }
  }

  // 已知的尺寸，其次样式的尺寸，都没有才用量出来的加内边距和边框；再按上下限夹取。
  // 有宽高比时高度不小于宽度除以比值。
  let inner_size = fx_opt_size_or(known_dimensions, node_size)
  let clamped_size = fx_size_clamp(
    Size(
      width=match inner_size.width {
        Some(w) => w
        None =>
          measured_size.width + content_box_inset.left + content_box_inset.right
      },
      height=match inner_size.height {
        Some(h) => h
        None =>
          measured_size.height +
          content_box_inset.top +
          content_box_inset.bottom
      },
    ),
    node_min_size,
    node_max_size,
  )
  let size = fx_size_max(
    Size(
      width=clamped_size.width,
      height=match aspect_ratio {
        Some(ratio) => fx_maxf(clamped_size.height, clamped_size.width / ratio)
        None => clamped_size.height
      },
    ),
    fx_size_opts(padding_border_sum),
  )
  // 滚动容器自己末尾的内边距属于可滚动区域的一部分，其余盒子的不算
  let content_size = Size(
    width=padding.left +
      measured_size.width +
      (if is_scroll_container { padding.right } else { 0.0 }),
    height=padding.top +
      measured_size.height +
      (if is_scroll_container { padding.bottom } else { 0.0 }),
  )
  finish(
    size,
    content_size,
    !has_styles_preventing_being_collapsed_through &&
    size.height == 0.0 &&
    measured_size.height == 0.0,
  )
}

///|
fn[C] fx_leaf_store_layout(
  tree : ChicleTree[C],
  node_id : NodeId,
  size : Size[Double],
  content_size : Size[Double],
  scrollbar_gutter : Point[Double],
  padding : Rect[Double],
  border : Rect[Double],
) -> Unit {
  tree.set_unrounded_layout(node_id, {
    ..Layout::zero(),
    location: Point::zero(),
    size,
    content_size,
    scrollbar_size: Size(width=scrollbar_gutter.x, height=scrollbar_gutter.y),
    border,
    padding,
  })
}
