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
/// 网格容器解析好的盒子、尺寸上下限、对齐方式和可用空间，排网格之前从样式和布局
/// 输入里一次算好（Taffy `GridContainerConstants`）
priv struct GridContainerConstants {
  /// 容器解析好的内边距、边框
  padding : Rect[Double]
  border : Rect[Double]
  /// 内边距加边框在两条轴上的和
  padding_border_size : Size[Double]
  /// 边框盒的最小、最大尺寸，确定时有值
  min_size : Size[Double?]
  max_size : Size[Double?]
  /// 边框盒的期望尺寸（样式里的尺寸），确定时有值
  preferred_size : Size[Double?]
  /// 两条轴上给滚动条留的位置
  scrollbar_gutter : Point[Double]
  /// 内边距、边框、滚动条占的位置
  content_box_inset : Rect[Double]
  /// `normal` 按 stretch 算
  align_content : AlignContent
  justify_content : AlignContent
  align_items : AlignItems?
  justify_items : AlignItems?
  /// 两条轴上排轨道能用的空间：确定的尺寸扣掉内边距、边框、滚动条
  available_grid_space : Size[AvailableSpace]
  /// 容器的边框盒尺寸，确定时有值
  outer_node_size : Size[Double?]
  /// 内容盒的最小、最大尺寸（上下限是边框盒的，扣掉内边距那些）
  inner_min_size : Size[Double?]
  inner_max_size : Size[Double?]
  /// 内容盒的尺寸，确定时有值
  inner_node_size : Size[Double?]
}

///|
/// 解析网格容器的样式（`compute_grid_layout` 的第 1 步）。百分比按 `parent_size`
/// 算：容器自己的包含块（父节点的内容盒）的尺寸，不确定的轴是 None（Taffy
/// `compute_container_constants`）。它和可用空间是两回事
fn grid_compute_container_constants(
  style : Style,
  known_dimensions : Size[Double?],
  parent_size : Size[Double?],
  available_space : Size[AvailableSpace],
  sizing_mode : SizingMode,
) -> GridContainerConstants {
  // 1. 可用网格空间 https://www.w3.org/TR/css-grid-1/#available-grid-space
  let aspect_ratio = style.aspect_ratio
  let padding = grid_resolve_rect_zero(style.padding, parent_size.width)
  let border = grid_resolve_rect_zero(style.border, parent_size.width)
  let padding_border = Rect(
    left=padding.left + border.left,
    right=padding.right + border.right,
    top=padding.top + border.top,
    bottom=padding.bottom + border.bottom,
  )
  let padding_border_size = grid_rect_sum_axes(padding_border)
  let box_sizing_adjustment = if style.box_sizing is ContentBox {
    padding_border_size
  } else {
    Size::zero()
  }
  let min_size = grid_size_add(
    grid_size_apply_aspect_ratio(
      grid_resolve_size(style.min_size, parent_size),
      aspect_ratio,
    ),
    box_sizing_adjustment,
  )
  let max_size = grid_size_add(
    grid_size_apply_aspect_ratio(
      grid_resolve_size(style.max_size, parent_size),
      aspect_ratio,
    ),
    box_sizing_adjustment,
  )
  // 求内容尺寸时不看自己的尺寸样式（Taffy `grid/mod.rs` 的 `preferred_size`）
  let preferred_size = if sizing_mode is InherentSize {
    grid_size_add(
      grid_size_apply_aspect_ratio(
        grid_resolve_size(style.size, parent_size),
        aspect_ratio,
      ),
      box_sizing_adjustment,
    )
  } else {
    Size(width=None, height=None)
  }
  // `overflow: scroll` 的轴上给滚动条留位置，不过滚动条占的是另一条轴上的空间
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
    left=padding_border.left,
    right=padding_border.right + scrollbar_gutter.x,
    top=padding_border.top,
    bottom=padding_border.bottom + scrollbar_gutter.y,
  )
  let content_box_inset_sum = grid_rect_sum_axes(content_box_inset)
  // `normal` 在网格容器上按 stretch 算
  let align_content = match style.align_content {
    Some(v) => v
    None => AlignStretch
  }
  let justify_content = match style.justify_content {
    Some(v) => v
    None => AlignStretch
  }
  // 已知的尺寸（或者样式里的尺寸）哪条轴有值，哪条轴的可用空间就是确定的那个值，
  // 按最小、最大尺寸夹过，不小于内边距加边框
  let size_or_preferred = grid_opt_or_size(known_dimensions, preferred_size)
  let constrained = Size(
    width=grid_available_max(
      grid_available_clamp(
        match size_or_preferred.width {
          Some(width) => AvailDefinite(width)
          None => available_space.width
        },
        min_size.width,
        max_size.width,
      ),
      padding_border_size.width,
    ),
    height=grid_available_max(
      grid_available_clamp(
        match size_or_preferred.height {
          Some(height) => AvailDefinite(height)
          None => available_space.height
        },
        min_size.height,
        max_size.height,
      ),
      padding_border_size.height,
    ),
  )
  let available_grid_space = Size(
    width=grid_available_sub(constrained.width, content_box_inset_sum.width),
    height=grid_available_sub(constrained.height, content_box_inset_sum.height),
  )
  // 轨道尺寸算法是在内容盒上算的，上下限要换成内容盒的
  let outer_node_size = grid_size_max(
    grid_size_clamp(size_or_preferred, min_size, max_size),
    padding_border_size,
  )
  let inner_min_size = grid_size_sub(min_size, content_box_inset_sum)
  let inner_max_size = grid_size_sub(max_size, content_box_inset_sum)
  let inner_node_size = grid_size_sub(outer_node_size, content_box_inset_sum)
  {
    padding,
    border,
    padding_border_size,
    min_size,
    max_size,
    preferred_size,
    scrollbar_gutter,
    content_box_inset,
    align_content,
    justify_content,
    align_items: style.align_items,
    justify_items: style.justify_items,
    available_grid_space,
    outer_node_size,
    inner_min_size,
    inner_max_size,
    inner_node_size,
  }
}

///|
/// 确定的可用空间扣掉 `inset`，不确定的原样
fn grid_available_sub(space : AvailableSpace, inset : Double) -> AvailableSpace {
  match space {
    AvailDefinite(value) => AvailDefinite(value - inset)
    _ => space
  }
}
