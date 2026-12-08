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
/// 绝对定位的一根轴上的求解（Taffy 0.15.0 `compute/oof.rs` 的 `OofAxis`，从左到右、
/// 从上到下，不含安全对齐）。坐标都相对包含块去掉边框和滚动条槽以后的那一块。
priv struct BlockOofAxis {
  /// 包含块在这一轴的尺寸
  cb_size : Double
  /// `inset`，`None` 是 auto
  inset_start : Double?
  inset_end : Double?
  /// 外边距，`None` 是 auto
  margin_start : Double?
  margin_end : Double?
  /// 静态位置这条线的起点和终点
  sp_start : Double
  sp_end : Double
  /// 盒子贴静态位置的哪一边：0 起点，1 居中，2 终点
  sp_edge : Int32
  /// 自身对齐：0 normal，1 stretch，2 起点，3 居中，4 终点
  alignment : Int32
  is_inline : Bool
  is_scroll_axis : Bool
}

///|
/// 修改后的包含块：两边的 `inset` 都给了就是两边之间；只给一边时另一边到包含块的边；
/// 都没给时按静态位置和它的对齐定。
fn BlockOofAxis::imcb(self : BlockOofAxis) -> (Double, Double) {
  let mut start = 0.0
  let mut end = self.cb_size
  // 两边的 inset 互相矛盾时让哪一边
  let weaker_is_start = match (self.inset_start, self.inset_end) {
    (Some(s), Some(e)) => {
      start = s
      end = self.cb_size - e
      false
    }
    (Some(s), None) => {
      start = s
      false
    }
    (None, Some(e)) => {
      end = self.cb_size - e
      true
    }
    (None, None) => {
      match self.sp_edge {
        0 => start = self.sp_start
        2 => end = self.sp_end
        _ => {
          let center = (self.sp_start + self.sp_end) / 2.0
          if @util.abs_double(center) <= @util.abs_double(self.cb_size - center) {
            start = 0.0
            end = 2.0 * center
          } else {
            start = self.cb_size - 2.0 * (self.cb_size - center)
            end = self.cb_size
          }
        }
      }
      false
    }
  }
  if end < start {
    if weaker_is_start {
      start = end
    } else {
      end = start
    }
  } else {
    ()
  }
  (start, end)
}

///|
/// 撑满修改后的包含块时边框盒的尺寸：去掉不是 auto 的外边距，不小于 0。
fn BlockOofAxis::stretch_fit_size(self : BlockOofAxis) -> Double {
  let imcb = self.imcb()
  @util.max_double(
    imcb.1 -
    imcb.0 -
    self.margin_start.unwrap_or(0.0) -
    self.margin_end.unwrap_or(0.0),
    0.0,
  )
}

///|
/// 两边的 `inset` 都给了时，自动尺寸撑满包含块（`normal` 和 `stretch`），否则按内容。
fn BlockOofAxis::is_stretch_sized(self : BlockOofAxis) -> Bool {
  self.inset_start is Some(_) &&
  self.inset_end is Some(_) &&
  (self.alignment == 0 || self.alignment == 1)
}

///|
/// 解析这一轴的外边距。两边的 `inset` 都给了时 auto 外边距分掉剩余空间：两个
/// 平分（横向剩余为负时右侧吃掉负值），一个全给 auto 的那边。否则 auto 当作 0。
fn BlockOofAxis::resolve_margins(
  self : BlockOofAxis,
  size : Double,
) -> (Double, Double) {
  let both_insets = self.inset_start is Some(_) && self.inset_end is Some(_)
  match (self.margin_start, self.margin_end) {
    (Some(s), Some(e)) => (s, e)
    _ =>
      if !both_insets {
        (self.margin_start.unwrap_or(0.0), self.margin_end.unwrap_or(0.0))
      } else {
        let imcb = self.imcb()
        let free_space = imcb.1 - imcb.0 - size
        match (self.margin_start, self.margin_end) {
          (Some(s), None) => (s, free_space - s)
          (None, Some(e)) => (free_space - e, e)
          _ =>
            if free_space < 0.0 && self.is_inline {
              (0.0, free_space)
            } else {
              (free_space / 2.0, free_space / 2.0)
            }
        }
      }
  }
}

///|
/// 边框盒在这一轴的位置。只给了一边的 `inset` 时贴那一边；都没给时按静态位置和
/// 它的对齐放；都给了时按自身对齐放在包含块里（`normal` 贴起点）。
fn BlockOofAxis::position(
  self : BlockOofAxis,
  size : Double,
  margin_start : Double,
  margin_end : Double,
) -> Double {
  let imcb = self.imcb()
  match (self.inset_start, self.inset_end) {
    (None, None) => {
      let offset = block_align_in_line(
        self.sp_start,
        self.sp_end,
        size + margin_start + margin_end,
        self.sp_edge,
      )
      offset + margin_start
    }
    (Some(_), None) => imcb.0 + margin_start
    (None, Some(_)) => imcb.1 - size - margin_end
    (Some(_), Some(_)) => {
      // 有一边是 auto 外边距时，剩余空间已经分给了它，贴起点
      if self.margin_start is None || self.margin_end is None {
        return imcb.0 + margin_start
      } else {
        ()
      }
      let margin_box_size = size + margin_start + margin_end
      let imcb_size = imcb.1 - imcb.0
      let edge = if self.alignment == 3 {
        1
      } else if self.alignment == 4 {
        2
      } else {
        0
      }
      let border_box_start = if margin_box_size <= imcb_size ||
        self.alignment == 0 {
        block_align_in_line(imcb.0, imcb.1, margin_box_size, edge)
      } else {
        // 装不下时也不超出包含块（滚动方向上另一头可以超出）
        let limit_start = @util.min_double(imcb.0, 0.0)
        // 滚动方向上另一头没有限制
        let limit_end = if self.is_scroll_axis {
          1.0e300
        } else {
          @util.max_double(imcb.1, self.cb_size)
        }
        if margin_box_size <= limit_end - limit_start {
          let start = block_align_in_line(imcb.0, imcb.1, margin_box_size, edge)
          @util.max_double(
            @util.min_double(start, limit_end - margin_box_size),
            limit_start,
          )
        } else {
          block_align_in_line(limit_start, limit_end, margin_box_size, 0)
        }
      }
      border_box_start + margin_start
    }
  }
}

///|
fn block_oof_alignment(align : AlignItems) -> Int32 {
  match align {
    ItemsStretch => 1
    ItemsCenter => 3
    ItemsEnd | ItemsFlexEnd => 4
    _ => 2
  }
}

///|
/// 子元素的自对应齐把盒子贴到静态位置的哪一边：居中，贴终点，其余贴起点。
fn block_oof_static_edge(align : AlignItems) -> Int32 {
  match align {
    ItemsCenter => 1
    ItemsEnd | ItemsFlexEnd => 2
    _ => 0
  }
}

///|
/// 排绝对定位的子元素（Taffy 0.15.0 `compute/oof.rs` 的 `layout_oof_box`，不含表格、
/// 替换元素和尺寸关键字）。包含块是本节点的内边距盒。
///
/// 两边的 `inset` 都给了时自动尺寸撑满剩下的空间，否则按内容量；按内容量时可用
/// 空间是“修改后的包含块去掉不是 auto 的外边距”。位置由 `inset`、自动外边距、
/// 静态位置（横向是内容盒，纵向是 `abs_static_y` 那一条线）和子元素自己的
/// `justify_self`、`align_self` 一起定。`None` 的自对应齐当作 normal。
fn[C] compute_block_absolute_children(
  view : ChicleView[C],
  node_id : NodeId,
  abs_nodes : Array[NodeId],
  abs_static_y : Array[Double],
  container_outer_width : Double,
  container_outer_height : Double,
  border : Rect[Double],
  scrollbar_gutter : Rect[Double],
  resolved_content_box_inset : Rect[Double],
) -> Unit raise ChicleError {
  let tree = view.tree
  let area_offset = Point(
    x=border.left + scrollbar_gutter.left,
    y=border.top + scrollbar_gutter.top,
  )
  let area_size = Size(
    width=container_outer_width -
      border.left -
      border.right -
      scrollbar_gutter.left -
      scrollbar_gutter.right,
    height=container_outer_height -
      border.top -
      border.bottom -
      scrollbar_gutter.top -
      scrollbar_gutter.bottom,
  )
  let node_style = tree.nodes[node_id].style
  let is_scroll_x = node_style.overflow.x is OverflowHidden ||
    node_style.overflow.x is OverflowScroll
  let is_scroll_y = node_style.overflow.y is OverflowHidden ||
    node_style.overflow.y is OverflowScroll
  for i, child_id in abs_nodes {
    let child = tree.nodes[child_id]
    let style = child.style
    let aspect_ratio = style.aspect_ratio
    let margin = Rect(
      left=bp_resolve(style.margin.left, Some(area_size.width)),
      right=bp_resolve(style.margin.right, Some(area_size.width)),
      top=bp_resolve(style.margin.top, Some(area_size.width)),
      bottom=bp_resolve(style.margin.bottom, Some(area_size.width)),
    )
    let padding = bp_resolve_rect(style.padding, Some(area_size.width))
    let child_border = bp_resolve_rect(style.border, Some(area_size.width))
    let padding_border_sum = Size(
      width=padding.left +
        padding.right +
        child_border.left +
        child_border.right,
      height=padding.top +
        padding.bottom +
        child_border.top +
        child_border.bottom,
    )
    let left = bp_resolve(style.inset.left, Some(area_size.width))
    let right = bp_resolve(style.inset.right, Some(area_size.width))
    let top = bp_resolve(style.inset.top, Some(area_size.height))
    let bottom = bp_resolve(style.inset.bottom, Some(area_size.height))
    let style_size = bp_size_apply_ar(
      Size(
        width=bp_resolve(style.size.width, Some(area_size.width)),
        height=bp_resolve(style.size.height, Some(area_size.height)),
      ),
      aspect_ratio,
    )
    // 最小尺寸：先按宽高比补齐没给的那一维，再用内边距加边框补上仍然没有的、并且
    // 托底（Taffy `oof.rs`：`.maybe_apply_aspect_ratio(..).or(padding_border_sum)
    // .maybe_max(padding_border_sum)`）
    let min_size = bp_size_max(
      bp_size_or(
        bp_size_apply_ar(
          Size(
            width=bp_resolve(style.min_size.width, Some(area_size.width)),
            height=bp_resolve(style.min_size.height, Some(area_size.height)),
          ),
          aspect_ratio,
        ),
        Size(
          width=Some(padding_border_sum.width),
          height=Some(padding_border_sum.height),
        ),
      ),
      padding_border_sum,
    )
    let max_size = bp_size_apply_ar(
      Size(
        width=bp_resolve(style.max_size.width, Some(area_size.width)),
        height=bp_resolve(style.max_size.height, Some(area_size.height)),
      ),
      aspect_ratio,
    )
    let mut known_dimensions = bp_size_clamp(style_size, min_size, max_size)
    let justify = match style.justify_self {
      Some(a) => a
      None => node_style.justify_items.unwrap_or(ItemsStretch)
    }
    let align = style.align_self.unwrap_or(ItemsStretch)
    let horizontal = {
      cb_size: area_size.width,
      inset_start: left,
      inset_end: right,
      margin_start: margin.left,
      margin_end: margin.right,
      sp_start: resolved_content_box_inset.left - area_offset.x,
      sp_end: container_outer_width -
      resolved_content_box_inset.right -
      area_offset.x,
      sp_edge: block_oof_static_edge(justify),
      alignment: match style.justify_self {
        Some(a) => block_oof_alignment(a)
        None =>
          match node_style.justify_items {
            Some(a) => block_oof_alignment(a)
            None => 0
          }
      },
      is_inline: true,
      is_scroll_axis: is_scroll_x,
    }
    let vertical = {
      cb_size: area_size.height,
      inset_start: top,
      inset_end: bottom,
      margin_start: margin.top,
      margin_end: margin.bottom,
      sp_start: abs_static_y[i] - area_offset.y,
      sp_end: abs_static_y[i] - area_offset.y,
      sp_edge: block_oof_static_edge(align),
      alignment: match style.align_self {
        Some(a) => block_oof_alignment(a)
        None => 0
      },
      is_inline: false,
      is_scroll_axis: is_scroll_y,
    }
    let stretch_fit_size = Size(
      width=horizontal.stretch_fit_size(),
      height=vertical.stretch_fit_size(),
    )
    let available_space = Size(
      width=@geometry.AvailDefinite(
        clamp_f(stretch_fit_size.width, min_size.width, max_size.width),
      ),
      height=@geometry.AvailDefinite(
        clamp_f(stretch_fit_size.height, min_size.height, max_size.height),
      ),
    )
    let stretch_width = known_dimensions.width is None &&
      horizontal.is_stretch_sized()
    let stretch_height = known_dimensions.height is None &&
      vertical.is_stretch_sized()
    // 两维都因为 stretch 撑满时不再按宽高比互相约束
    let stretch_aspect_ratio = if stretch_width &&
      stretch_height &&
      horizontal.alignment == 1 &&
      vertical.alignment == 1 {
      None
    } else {
      aspect_ratio
    }
    if stretch_width {
      known_dimensions = bp_size_clamp(
        bp_size_apply_ar(
          { ..known_dimensions, width: Some(stretch_fit_size.width), },
          stretch_aspect_ratio,
        ),
        min_size,
        max_size,
      )
    } else {
      ()
    }
    // 撑满宽度时宽高比已经定出了高度，就不再撑高度（Taffy `oof.rs`）
    if known_dimensions.height is None && stretch_height {
      known_dimensions = bp_size_clamp(
        bp_size_apply_ar(
          { ..known_dimensions, height: Some(stretch_fit_size.height), },
          stretch_aspect_ratio,
        ),
        min_size,
        max_size,
      )
    } else {
      ()
    }
    let final_size = match (known_dimensions.width, known_dimensions.height) {
      (Some(w), Some(h)) => Size(width=w, height=h)
      _ => {
        ignore(
          view.compute_child_layout(
            child_id,
            {
              run_mode: ComputeSize,
              sizing_mode: ContentSize,
              axis: RequestedBoth,
              known_dimensions,
              known_dimensions_are_definite: Size(width=true, height=true),
              parent_size: Size(
                width=Some(area_size.width),
                height=Some(area_size.height),
              ),
              available_space,
              vertical_margins_are_collapsible: Line(start=false, end=false),
            },
            false,
          ),
        )
        let measured = tree.nodes[child_id].unrounded_layout.size
        Size(
          width=known_dimensions.width.unwrap_or(measured.width),
          height=known_dimensions.height.unwrap_or(measured.height),
        )
      }
    }
    let final_size = Size(
      width=clamp_f(final_size.width, min_size.width, max_size.width),
      height=clamp_f(final_size.height, min_size.height, max_size.height),
    )
    view.place_child(
      child_id,
      {
        run_mode: PerformLayout,
        sizing_mode: ContentSize,
        axis: RequestedBoth,
        known_dimensions: Size(
          width=Some(final_size.width),
          height=Some(final_size.height),
        ),
        known_dimensions_are_definite: Size(width=true, height=true),
        parent_size: Size(
          width=Some(area_size.width),
          height=Some(area_size.height),
        ),
        available_space,
        vertical_margins_are_collapsible: Line(start=false, end=false),
      },
      Point::zero(),
      false,
    )
    let (margin_start_x, margin_end_x) = horizontal.resolve_margins(
      final_size.width,
    )
    let (margin_start_y, margin_end_y) = vertical.resolve_margins(
      final_size.height,
    )
    let x = horizontal.position(final_size.width, margin_start_x, margin_end_x) +
      area_offset.x
    let y = vertical.position(final_size.height, margin_start_y, margin_end_y) +
      area_offset.y
    if x != 0.0 || y != 0.0 {
      offset_layout(tree, child_id, x, y)
    } else {
      ()
    }
  }
}
