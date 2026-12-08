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
/// 可以折叠的一组外边距（Taffy 的 `CollapsibleMarginSet`）用（最大正值，最小负值）
/// 两个数表示，用的时候相加。并进一个外边距：正数取最大，负数取最小。这里是最大
/// 正值那一半
fn collapse_pos_add(max_pos : Double, margin : Double) -> Double {
  if margin > 0.0 && margin > max_pos {
    margin
  } else {
    max_pos
  }
}

///|
/// 并进一个外边距的最小负值那一半，见 `collapse_pos_add`
fn collapse_neg_add(min_neg : Double, margin : Double) -> Double {
  if margin < 0.0 && margin < min_neg {
    margin
  } else {
    min_neg
  }
}

///|
/// 合并两组外边距的最大正值那一半
fn collapse_merge_pos(a : Double, b : Double) -> Double {
  if a > b {
    a
  } else {
    b
  }
}

///|
/// 合并两组外边距的最小负值那一半
fn collapse_merge_neg(a : Double, b : Double) -> Double {
  if a < b {
    a
  } else {
    b
  }
}

///|
/// 和父元素在同一个格式化上下文里的子元素：上下外边距都能和父元素一起折叠。`Line`
/// 不可变，各处共用这一个
let collapsible_margins : Line[Bool] = Line(start=true, end=true)

///|
/// 按基数解析长度百分比；`min-content`、`max-content` 这类关键字和基数未知时的百分比
/// 都当作 auto。基数确定时同 `@util.resolve_optional_dimension` 配
/// `AvailDefinite(basis)`。
fn bp_resolve(d : Dimension, basis : Double?) -> Double? {
  match basis {
    Some(_) => resolve_dimension_opt(d, basis)
    None =>
      match d {
        DimLength(v) => Some(v)
        _ => None
      }
  }
}

///|
/// 基数确定时 `bp_resolve` 有没有值：长度、百分比有，auto 和关键字没有
fn bp_resolves(d : Dimension) -> Bool {
  match d {
    DimLength(_) | DimPercent(_) => true
    DimMinMax(_, max) => bp_resolves(max)
    _ => false
  }
}

///|
/// `bp_resolve(d, Some(basis)).unwrap_or(0.0)`，不建 `Option`
fn bp_resolved_or_zero(d : Dimension, basis : Double) -> Double {
  if bp_resolves(d) {
    @util.resolve_dimension_width_basis(d, basis)
  } else {
    0.0
  }
}

///|
/// 尺寸样式的宽度按 `basis` 解析，没有宽度时由高度按宽高比换算（同
/// `bp_size_apply_ar` 之后的宽度）
fn bp_resolve_width_ar(
  size : Size[Dimension],
  basis : Size[Double?],
  ratio : Double?,
) -> Double? {
  let width = bp_resolve(size.width, basis.width)
  match width {
    Some(_) => width
    None =>
      match ratio {
        Some(r) =>
          match bp_resolve(size.height, basis.height) {
            Some(h) => Some(h * r)
            None => None
          }
        None => None
      }
  }
}

///|
/// 尺寸样式的高度按 `basis` 解析，没有高度时由宽度按宽高比换算（同
/// `bp_size_apply_ar` 之后的高度）
fn bp_resolve_height_ar(
  size : Size[Dimension],
  basis : Size[Double?],
  ratio : Double?,
) -> Double? {
  let height = bp_resolve(size.height, basis.height)
  match height {
    Some(_) => height
    None =>
      match ratio {
        Some(r) =>
          match bp_resolve(size.width, basis.width) {
            Some(w) => Some(w / r)
            None => None
          }
        None => None
      }
  }
}

///|
/// 块级盒子一个方向上的已知尺寸：父节点给的优先，其次最小最大同时给出且最大不大于
/// 最小时的最小，再其次是按上下限夹过的尺寸样式（`clamped`），都至少是内边距加边框
/// （`bp_size_max(bp_size_or(known, bp_size_or(min_max_definite, clamped)), padding_border)`）
fn bp_known_dimension(
  known : Double?,
  min : Double?,
  max : Double?,
  clamped : Double?,
  padding_border : Double,
) -> Double? {
  let base = match known {
    Some(_) => known
    None =>
      match (min, max) {
        (Some(lo), Some(hi)) if hi <= lo => min
        _ => clamped
      }
  }
  match base {
    Some(v) => Some(if v > padding_border { v } else { padding_border })
    None => None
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
/// 记下块级盒子报给父节点的外边距：顶部、底部可以折叠的那组外边距（最大正值、最小
/// 负值），以及能不能被折叠穿过去
fn block_set_margin_state(
  node : NodeData,
  top_max_pos : Double,
  top_min_neg : Double,
  bottom_max_pos : Double,
  bottom_min_neg : Double,
  can_collapse_through : Bool,
) -> Unit {
  node.effective_margin_top_max_pos = top_max_pos
  node.effective_margin_top_min_neg = top_min_neg
  node.effective_margin_bottom_max_pos = bottom_max_pos
  node.effective_margin_bottom_min_neg = bottom_min_neg
  node.effective_margin_top = top_max_pos + top_min_neg
  node.effective_margin_bottom = bottom_max_pos + bottom_min_neg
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
/// `compute_block_align_content_offset`）：只有一个对齐对象，`stretch`、
/// `space-between` 退成起点对齐；`space-around`、`space-evenly` 退成居中，而且是
/// safe 的：放不下（剩余空间不大于 0）时从起点排（Taffy `apply_alignment_fallback`）。
/// 直接写的 `center`、`end` 放不下时照样溢出。
fn block_align_content_offset(
  align : AlignContent,
  free_space : Double,
) -> Double {
  match align {
    AlignEnd | AlignFlexEnd => free_space
    AlignCenter => free_space / 2.0
    AlignSpaceAround | AlignSpaceEvenly =>
      if free_space <= 0.0 {
        0.0
      } else {
        free_space / 2.0
      }
    _ => 0.0
  }
}
