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
/// 合并两个可以折叠的外边距（Taffy 的 `CollapsibleMarginSet`）：正数取最大，负数取最小，
/// 用的时候相加。用 `(最大正值, 最小负值)` 表示。
fn collapse_state_add(
  state : (Double, Double),
  margin : Double,
) -> (Double, Double) {
  let mut max_pos = state.0
  let mut min_neg = state.1
  if margin > 0.0 {
    if margin > max_pos {
      max_pos = margin
    } else {
      ()
    }
  } else if margin < 0.0 {
    if margin < min_neg {
      min_neg = margin
    } else {
      ()
    }
  } else {
    ()
  }
  (max_pos, min_neg)
}

///|
fn collapse_state_value(state : (Double, Double)) -> Double {
  state.0 + state.1
}

///|
fn collapse_state_from(margin : Double) -> (Double, Double) {
  collapse_state_add((0.0, 0.0), margin)
}

///|
fn collapse_state_merge(
  a : (Double, Double),
  b : (Double, Double),
) -> (Double, Double) {
  (if a.0 > b.0 { a.0 } else { b.0 }, if a.1 < b.1 { a.1 } else { b.1 })
}

///|
fn bp_opt(available : AvailableSpace) -> Double? {
  match available {
    @geometry.AvailDefinite(v) => Some(v)
    _ => None
  }
}

///|
/// 按基数解析长度百分比；`min-content`、`max-content` 这类关键字和基数未知时的百分比
/// 都当作 auto。
fn bp_resolve(d : Dimension, basis : Double?) -> Double? {
  match basis {
    Some(b) => @util.resolve_optional_dimension(d, @geometry.AvailDefinite(b))
    None =>
      match d {
        DimLength(v) => Some(v)
        _ => None
      }
  }
}

///|
fn bp_resolve_rect(rect : Rect[Dimension], basis : Double?) -> Rect[Double] {
  let b = basis.unwrap_or(0.0)
  Rect(
    left=@util.resolve_dimension_width_basis(rect.left, b),
    right=@util.resolve_dimension_width_basis(rect.right, b),
    top=@util.resolve_dimension_width_basis(rect.top, b),
    bottom=@util.resolve_dimension_width_basis(rect.bottom, b),
  )
}

///|
fn bp_opt_max(a : Double?, b : Double?) -> Double? {
  match (a, b) {
    (Some(x), Some(y)) => Some(if x > y { x } else { y })
    (Some(x), None) => Some(x)
    _ => None
  }
}

///|
/// `None` 的一维保持 `None`（Taffy 的 `maybe_clamp`）。最大最小同时给出且最大不大于
/// 最小时取最小。
fn bp_opt_clamp(v : Double?, min : Double?, max : Double?) -> Double? {
  match v {
    Some(x) => Some(clamp_f(x, min, max))
    None => None
  }
}

///|
fn bp_size_clamp(
  s : Size[Double?],
  min : Size[Double?],
  max : Size[Double?],
) -> Size[Double?] {
  Size(
    width=bp_opt_clamp(s.width, min.width, max.width),
    height=bp_opt_clamp(s.height, min.height, max.height),
  )
}

///|
fn clamp_f(v : Double, min : Double?, max : Double?) -> Double {
  let v0 = match max {
    Some(m) => if v > m { m } else { v }
    None => v
  }
  match min {
    Some(m) => if v0 < m { m } else { v0 }
    None => v0
  }
}

///|
/// 只有宽高之一给定时按宽高比补出另一维（Taffy 的 `maybe_apply_aspect_ratio`）。
fn bp_size_apply_ar(s : Size[Double?], ratio : Double?) -> Size[Double?] {
  match ratio {
    Some(r) =>
      match (s.width, s.height) {
        (Some(w), None) => { ..s, height: Some(w / r), }
        (None, Some(h)) => { ..s, width: Some(h * r), }
        _ => s
      }
    None => s
  }
}

///|
fn bp_size_or(a : Size[Double?], b : Size[Double?]) -> Size[Double?] {
  Size(
    width=match a.width {
      Some(w) => Some(w)
      None => b.width
    },
    height=match a.height {
      Some(h) => Some(h)
      None => b.height
    },
  )
}

///|
fn bp_size_max(s : Size[Double?], floor : Size[Double]) -> Size[Double?] {
  Size(
    width=bp_opt_max(s.width, Some(floor.width)),
    height=bp_opt_max(s.height, Some(floor.height)),
  )
}

///|
fn bp_maybe_sub(v : Double?, sub : Double) -> Double? {
  match v {
    Some(x) => Some(x - sub)
    None => None
  }
}

///|
fn bp_avail_sub(a : AvailableSpace, rhs : Double) -> AvailableSpace {
  match a {
    @geometry.AvailDefinite(v) => @geometry.AvailDefinite(v - rhs)
    _ => a
  }
}

///|
fn bp_max0(a : AvailableSpace) -> AvailableSpace {
  match a {
    @geometry.AvailDefinite(v) =>
      @geometry.AvailDefinite(@util.max_double(v, 0.0))
    _ => a
  }
}

///|
fn bp_is_scroll_container(overflow : Point[Overflow]) -> Bool {
  match (overflow.x, overflow.y) {
    (OverflowVisible, OverflowVisible)
    | (OverflowVisible, OverflowClip)
    | (OverflowClip, OverflowVisible)
    | (OverflowClip, OverflowClip) => false
    _ => true
  }
}

///|
/// 块级子元素在父节点内容盒里的尺寸（Taffy 的 `generate_item_list`）：尺寸、最小最大
/// 尺寸按父节点的内容盒解析百分比，内边距和边框按父节点内容盒的宽度。
priv struct BlockItemStyle {
  size : Size[Double?]
  min_size : Size[Double?]
  max_size : Size[Double?]
  padding_border_sum : Size[Double]
}

///|
fn block_item_style(
  style : Style,
  node_inner_size : Size[Double?],
) -> BlockItemStyle {
  let aspect_ratio = style.aspect_ratio
  let inner_width = match node_inner_size.width {
    Some(w) => @geometry.AvailDefinite(w)
    None => @geometry.AvailMaxContent
  }
  let basis = Size(width=inner_width, height=@geometry.AvailMaxContent)
  let padding = @util.resolve_rect_width_basis(style.padding, basis)
  let border = @util.resolve_rect_width_basis(style.border, basis)
  {
    size: bp_size_apply_ar(
      Size(
        width=bp_resolve(style.size.width, node_inner_size.width),
        height=bp_resolve(style.size.height, node_inner_size.height),
      ),
      aspect_ratio,
    ),
    min_size: bp_size_apply_ar(
      Size(
        width=bp_resolve(style.min_size.width, node_inner_size.width),
        height=bp_resolve(style.min_size.height, node_inner_size.height),
      ),
      aspect_ratio,
    ),
    max_size: bp_size_apply_ar(
      Size(
        width=bp_resolve(style.max_size.width, node_inner_size.width),
        height=bp_resolve(style.max_size.height, node_inner_size.height),
      ),
      aspect_ratio,
    ),
    padding_border_sum: Size(
      width=padding.left + padding.right + border.left + border.right,
      height=padding.top + padding.bottom + border.top + border.bottom,
    ),
  }
}

///|
/// 子元素是不是和父元素在同一个块级格式化上下文里：块级、在文档流里、自己不另起
/// 一个格式化上下文（滚动容器，或者设了 `align_content`）。只有这些子元素的外边距
/// 和父元素、兄弟的外边距一起折叠。
fn block_item_is_in_same_bfc(child : NodeData) -> Bool {
  child.style.display is DisplayBlock &&
  child.style.position is PosRelative &&
  !bp_is_scroll_container(child.style.overflow) &&
  child.style.align_content is None
}

///|
/// 子元素报上来的顶部（底部）外边距：块级容器报它和子元素折叠后的结果，其余节点
/// 报 0，由这里并上它自己的外边距。
fn block_item_margin_set(
  reported : (Double, Double),
  own : Double?,
) -> (Double, Double) {
  collapse_state_add(reported, own.unwrap_or(0.0))
}

///|
fn[C] block_item_reported_top(
  tree : ChicleTree[C],
  child_id : NodeId,
) -> (Double, Double) {
  let child = tree.nodes[child_id]
  if child.style.display is DisplayBlock && tree.children[child_id].length() > 0 {
    (child.effective_margin_top_max_pos, child.effective_margin_top_min_neg)
  } else {
    (0.0, 0.0)
  }
}

///|
fn[C] block_item_reported_bottom(
  tree : ChicleTree[C],
  child_id : NodeId,
) -> (Double, Double) {
  let child = tree.nodes[child_id]
  if child.style.display is DisplayBlock && tree.children[child_id].length() > 0 {
    (
      child.effective_margin_bottom_max_pos,
      child.effective_margin_bottom_min_neg,
    )
  } else {
    (0.0, 0.0)
  }
}

///|
/// 子元素能不能被折叠穿过去：由它自己的布局算好，记在节点上。
fn[C] block_item_can_collapse_through(
  tree : ChicleTree[C],
  child_id : NodeId,
) -> Bool {
  tree.nodes[child_id].margins_can_collapse_through
}

///|
fn[C] block_set_margin_state(
  tree : ChicleTree[C],
  node_id : NodeId,
  top : (Double, Double),
  bottom : (Double, Double),
  can_collapse_through : Bool,
) -> Unit {
  let node = tree.nodes[node_id]
  node.effective_margin_top_max_pos = top.0
  node.effective_margin_top_min_neg = top.1
  node.effective_margin_bottom_max_pos = bottom.0
  node.effective_margin_bottom_min_neg = bottom.1
  node.effective_margin_top = collapse_state_value(top)
  node.effective_margin_bottom = collapse_state_value(bottom)
  node.margins_can_collapse_through = can_collapse_through
}

///|
/// 把点 `(start + end) / 2` 当中心，给宽 `size` 的盒子在这条线上按 `edge` 对齐
/// （0 贴起点，1 居中，2 贴终点）。
fn block_align_in_line(
  start : Double,
  end : Double,
  size : Double,
  edge : Int32,
) -> Double {
  if edge == 1 {
    (start + end - size) / 2.0
  } else if edge == 2 {
    end - size
  } else {
    start
  }
}

///|
/// `align_content` 把整叠子元素当作一个整体挪动的距离（Taffy 的
/// `compute_block_align_content_offset`）：只有一个对齐对象，`space-*` 和 `stretch`
/// 退成起点对齐或居中。
fn block_align_content_offset(
  align : AlignContent,
  free_space : Double,
) -> Double {
  match align {
    AlignEnd | AlignFlexEnd => free_space
    AlignCenter | AlignSpaceAround | AlignSpaceEvenly => free_space / 2.0
    _ => 0.0
  }
}
