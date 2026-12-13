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
///
/// 整树重排时每个叶子每帧要排好几遍，所以不建中间的 `Size`、`Rect`：宽、高两个方向
/// 分开算，每一步和 Taffy 的 `Size` 运算（`maybe_add`、`maybe_clamp`、`maybe_max`
/// 等）逐项相同，加法的先后也相同。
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

  // 四条边上的百分比内边距和边框都按包含块的行内尺寸（宽度）算，这是 CSS 的规定
  let basis_width = parent_width_basis(parent_size)
  let padding = node.padding_memo.resolve(style.padding, basis_width)
  let border = node.border_memo.resolve(style.border, basis_width)
  let padding_border_width = padding.left +
    padding.right +
    border.left +
    border.right
  let padding_border_height = padding.top +
    padding.bottom +
    border.top +
    border.bottom
  let content_box = style.box_sizing is ContentBox
  let box_sizing_width = if content_box { padding_border_width } else { 0.0 }
  let box_sizing_height = if content_box { padding_border_height } else { 0.0 }

  // 尺寸、上下限：求内容尺寸时只认已知尺寸，按样式排时再按样式解析（尺寸、下限按
  // 宽高比补另一维，上限不补），再加上 `content-box` 的内边距和边框
  let mut node_width = known_dimensions.width
  let mut node_height = known_dimensions.height
  let mut min_width : Double? = None
  let mut min_height : Double? = None
  let mut max_width : Double? = None
  let mut max_height : Double? = None
  let mut aspect_ratio : Double? = None
  if inputs.sizing_mode is InherentSize {
    let ratio = style.aspect_ratio
    aspect_ratio = ratio
    let mut size_width = resolve_dimension_opt(
      style.size.width,
      parent_size.width,
    )
    let mut size_height = resolve_dimension_opt(
      style.size.height,
      parent_size.height,
    )
    match ratio {
      Some(r) =>
        match (size_width, size_height) {
          (Some(w), None) => size_height = Some(w / r)
          (None, Some(h)) => size_width = Some(h * r)
          _ => ()
        }
      None => ()
    }
    if node_width is None {
      node_width = opt_add_f(size_width, box_sizing_width)
    }
    if node_height is None {
      node_height = opt_add_f(size_height, box_sizing_height)
    }
    let mut style_min_width = resolve_dimension_opt(
      style.min_size.width,
      parent_size.width,
    )
    let mut style_min_height = resolve_dimension_opt(
      style.min_size.height,
      parent_size.height,
    )
    match ratio {
      Some(r) =>
        match (style_min_width, style_min_height) {
          (Some(w), None) => style_min_height = Some(w / r)
          (None, Some(h)) => style_min_width = Some(h * r)
          _ => ()
        }
      None => ()
    }
    min_width = opt_add_f(style_min_width, box_sizing_width)
    min_height = opt_add_f(style_min_height, box_sizing_height)
    max_width = opt_add_f(
      resolve_dimension_opt(style.max_size.width, parent_size.width),
      box_sizing_width,
    )
    max_height = opt_add_f(
      resolve_dimension_opt(style.max_size.height, parent_size.height),
      box_sizing_height,
    )
  }

  // 滚动条槽：纵向滚动占横向的空间，横向滚动占纵向的空间
  let scrollbar_gutter_x = if style.overflow.y is OverflowScroll {
    style.scrollbar_width
  } else {
    0.0
  }
  let scrollbar_gutter_y = if style.overflow.x is OverflowScroll {
    style.scrollbar_width
  } else {
    0.0
  }
  let inset_left = padding.left + border.left
  let inset_right = padding.right + border.right + scrollbar_gutter_x
  let inset_top = padding.top + border.top
  let inset_bottom = padding.bottom + border.bottom + scrollbar_gutter_y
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
    (match node_height {
      Some(h) => h > 0.0
      None => false
    }) ||
    (match min_height {
      Some(h) => h > 0.0
      None => false
    })

  // 两个方向都知道了、又只是求尺寸：不再调测量函数
  if run_mode is ComputeSize && has_styles_preventing_being_collapsed_through {
    match (node_width, node_height) {
      (Some(w), Some(h)) => {
        // 没有量，内容尺寸是空的
        leaf_finish(
          node,
          style,
          basis_width,
          fx_maxf(fx_clamp(w, min_width, max_width), padding_border_width),
          fx_maxf(fx_clamp(h, min_height, max_height), padding_border_height),
          0.0,
          0.0,
          false,
          scrollbar_gutter_x,
          scrollbar_gutter_y,
          padding,
          border,
          zero_size,
        )
        return
      }
      _ => ()
    }
  }

  // 交给测量的可用空间：已知的尺寸，其次是样式的尺寸，都没有才是调用方给的；确定的
  // 值按上下限夹取，扣掉内边距、边框和滚动条槽。每一维拆成“确定的值”和“最小、最大
  // 内容”两种：多数请求命中缓存，命中时不用拼出 `Size`
  let inset_width = inset_left + inset_right
  let inset_height = inset_top + inset_bottom
  let mut width_definite = true
  let mut width_value = 0.0
  let mut width_space : @geometry.AvailableSpace = @geometry.AvailMaxContent
  match node_width {
    Some(w) => width_value = fx_clamp(w, min_width, max_width) - inset_width
    None =>
      match inputs.available_space.width {
        @geometry.AvailDefinite(s) =>
          width_value = fx_clamp(s, min_width, max_width) - inset_width
        space => {
          width_definite = false
          width_space = space
        }
      }
  }
  let mut height_definite = true
  let mut height_value = 0.0
  let mut height_space : @geometry.AvailableSpace = @geometry.AvailMaxContent
  match node_height {
    Some(h) => height_value = fx_clamp(h, min_height, max_height) - inset_height
    None =>
      match inputs.available_space.height {
        @geometry.AvailDefinite(s) =>
          height_value = fx_clamp(s, min_height, max_height) - inset_height
        space => {
          height_definite = false
          height_space = space
        }
      }
  }
  // 按样式排的时候测量函数不看已知尺寸（它从可用空间里拿到）
  let measure_known = if run_mode is ComputeSize {
    known_dimensions
  } else {
    no_known_dimensions
  }
  let cached = if run_mode is ComputeSize {
    find_leaf_measure_cache_parts(
      node.cache,
      measure_known,
      width_definite,
      width_value,
      width_space,
      height_definite,
      height_value,
      height_space,
    )
  } else {
    None
  }
  let measured_size = match cached {
    Some(size) => size
    None => {
      let measure_available_space = Size(
        width=if width_definite {
          @geometry.AvailDefinite(width_value)
        } else {
          width_space
        },
        height=if height_definite {
          @geometry.AvailDefinite(height_value)
        } else {
          height_space
        },
      )
      let m = (view.measure_function)(
        measure_known,
        measure_available_space,
        node_id,
        tree.node_context_data[node_id],
        style,
      )
      if run_mode is ComputeSize {
        store_leaf_measure_cache_parts(
          node.cache,
          measure_known,
          width_definite,
          width_value,
          width_space,
          height_definite,
          height_value,
          height_space,
          m,
        )
      }
      m
    }
  }

  // 已知的尺寸，其次样式的尺寸，都没有才用量出来的加内边距和边框；再按上下限夹取。
  // 有宽高比时高度不小于宽度除以比值。
  let clamped_width = fx_clamp(
    match node_width {
      Some(w) => w
      None => measured_size.width + inset_left + inset_right
    },
    min_width,
    max_width,
  )
  let clamped_height = fx_clamp(
    match node_height {
      Some(h) => h
      None => measured_size.height + inset_top + inset_bottom
    },
    min_height,
    max_height,
  )
  let height = fx_maxf(
    match aspect_ratio {
      Some(ratio) => fx_maxf(clamped_height, clamped_width / ratio)
      None => clamped_height
    },
    padding_border_height,
  )
  leaf_finish(
    node,
    style,
    basis_width,
    fx_maxf(clamped_width, padding_border_width),
    height,
    // 滚动容器自己末尾的内边距属于可滚动区域的一部分，其余盒子的不算
    padding.left +
    measured_size.width +
    (if is_scroll_container { padding.right } else { 0.0 }),
    padding.top +
    measured_size.height +
    (if is_scroll_container { padding.bottom } else { 0.0 }),
    !has_styles_preventing_being_collapsed_through &&
    height == 0.0 &&
    measured_size.height == 0.0,
    scrollbar_gutter_x,
    scrollbar_gutter_y,
    padding,
    border,
    measured_size,
  )
}

///|
/// `Some` 时加上 `b`（Taffy 的 `maybe_add`），`None` 还是 `None`。加 0（`content-box`
/// 之外几乎总是）不改数值时直接沿用 `a`，不新建；`v` 是 0 时不沿用：`-0.0 + 0.0`
/// 是 `0.0`，每一位要和相加的结果相同。
fn opt_add_f(a : Double?, b : Double) -> Double? {
  match a {
    Some(v) => if b == 0.0 && v != 0.0 { a } else { Some(v + b) }
    None => None
  }
}

///|
/// 叶子算完以后存下布局，再记下外边距（块级布局折叠外边距时读它）。块级的空盒子
/// 可以被外边距折叠穿过去（Taffy 的 `margins_can_collapse_through`）。
fn leaf_finish(
  node : NodeData,
  style : Style,
  basis_width : Double,
  width : Double,
  height : Double,
  content_width : Double,
  content_height : Double,
  can_collapse_through : Bool,
  scrollbar_gutter_x : Double,
  scrollbar_gutter_y : Double,
  padding : Rect[Double],
  border : Rect[Double],
  measured : Size[Double],
) -> Unit {
  node.margins_can_collapse_through = can_collapse_through
  node.store_own_layout(
    width,
    height,
    content_width,
    content_height,
    scrollbar_gutter_x,
    scrollbar_gutter_y,
    border,
    padding,
    measured~,
  )
  let margin = node.margin_memo.resolve(style.margin, basis_width)
  node.set_own_margin_states(margin.top, margin.bottom)
}
