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

// flex 容器里绝对定位的子项（以及自己是绝对定位的根）：Taffy 0.15.0 的
// `compute/flexbox.rs` 的 `collect_oof_candidates` 和 `compute/oof.rs` 的 `layout_oof_box`。
//
// Taffy 里绝对定位的盒子由它的包含块排：父节点是 `position: relative`（GPUI 的缺省值）
// 或者 `absolute` 时就是父节点。chicle 的样式只有这两种，所以绝对定位的子项总是由
// 父节点排，不会往上冒。块级布局有一份同样的求解（`compute_block_absolute.mbt`）。

///|
/// 静态位置上贴哪一边
priv enum OofEdge {
  OofEdgeStart
  OofEdgeCenter
  OofEdgeEnd
}

///|
/// 绝对定位的盒子在一条轴上的自身对齐（`justify-self`、`align-self`），`auto` 和 `normal`
/// 都是 `OofAlignNormal`
priv enum OofAlignment {
  OofAlignNormal
  OofAlignStretch
  OofAlignStart
  OofAlignCenter
  OofAlignEnd
}

///|
/// 一条轴上的静态位置：一条线的起点和终点，以及盒子在这条线上贴哪一边
priv struct OofStaticPosition {
  area : Line[Double]
  align : OofEdge
}

///|
priv struct OofCandidate {
  node : NodeId
  order : Int32
  static_position : Point[OofStaticPosition]
}

///|
/// 绝对定位的盒子在一条轴上的求解（Taffy 的 `OofAxis`）。坐标都相对包含块去掉边框和
/// 滚动条槽以后的那一块，从左到右、从上到下。
priv struct OofAxis {
  /// 包含块在这一轴的尺寸
  cb_size : Double
  /// `inset`，`None` 是 auto
  inset_start : Double?
  inset_end : Double?
  /// 外边距，`None` 是 auto
  margin_start : Double?
  margin_end : Double?
  static_position : OofStaticPosition
  alignment : OofAlignment
  /// 是不是包含块的行内轴（横向）
  is_inline : Bool
  /// 包含块在这一轴上是不是滚动容器
  is_scroll_axis : Bool
}

///|
/// 把 `size` 大的盒子在 `container` 这条线上贴 `edge` 那一边，返回它的起点
fn fx_align_in_line(
  container : Line[Double],
  size : Double,
  edge : OofEdge,
) -> Double {
  match edge {
    OofEdgeStart => container.start
    OofEdgeEnd => container.end - size
    OofEdgeCenter => (container.start + container.end - size) / 2.0
  }
}

///|
/// `align-self`、`justify-self` 折成绝对定位盒子的自身对齐：`normal` 是 `OofAlignNormal`，
/// `stretch` 是 `OofAlignStretch`，居中是 `OofAlignCenter`，各种终点是 `OofAlignEnd`，其余（包括基线，
/// 它的回退是起点）都是 `OofAlignStart`
fn fx_oof_alignment(alignment : AlignItems?) -> OofAlignment {
  match alignment {
    None => OofAlignNormal
    Some(ItemsStretch) => OofAlignStretch
    Some(ItemsCenter) => OofAlignCenter
    Some(ItemsEnd | ItemsFlexEnd) => OofAlignEnd
    Some(_) => OofAlignStart
  }
}

///|
/// 修改后的包含块（Taffy 的 `inset_modified_containing_block`）：两边的 `inset` 都给了就是
/// 两边之间；只给一边时另一边到包含块的边；都没给时按静态位置和它的对齐定。两边矛盾
/// 时让较弱的那一边，这条线的长度不小于 0。
fn fx_oof_imcb(axis : OofAxis) -> Line[Double] {
  let (imcb, weaker_is_start) = match (axis.inset_start, axis.inset_end) {
    (Some(start), Some(end)) => (Line(start~, end=axis.cb_size - end), false)
    (Some(start), None) => (Line(start~, end=axis.cb_size), false)
    (None, Some(end)) => (Line(start=0.0, end=axis.cb_size - end), true)
    (None, None) => {
      let sp = axis.static_position
      let line = match sp.align {
        OofEdgeStart => Line(start=sp.area.start, end=axis.cb_size)
        OofEdgeEnd => Line(start=0.0, end=sp.area.end)
        OofEdgeCenter => {
          // 以静态位置那一条线的中心为中心，两头最多到包含块的边
          let center = (sp.area.start + sp.area.end) / 2.0
          if @util.abs_double(center) <= @util.abs_double(axis.cb_size - center) {
            Line(start=0.0, end=2.0 * center)
          } else {
            Line(
              start=axis.cb_size - 2.0 * (axis.cb_size - center),
              end=axis.cb_size,
            )
          }
        }
      }
      (line, false)
    }
  }
  if imcb.end < imcb.start {
    if weaker_is_start {
      Line(start=imcb.end, end=imcb.end)
    } else {
      Line(start=imcb.start, end=imcb.start)
    }
  } else {
    imcb
  }
}

///|
/// 撑满修改后的包含块时边框盒的尺寸：扣掉不是 auto 的外边距，不小于 0
fn fx_oof_stretch_fit_size(axis : OofAxis) -> Double {
  let imcb = fx_oof_imcb(axis)
  @util.max_double(
    imcb.end -
    imcb.start -
    axis.margin_start.unwrap_or(0.0) -
    axis.margin_end.unwrap_or(0.0),
    0.0,
  )
}

///|
/// 两边的 `inset` 都给了时，自动尺寸撑满包含块（`normal` 和 `stretch`），否则按内容
fn fx_oof_is_stretch_sized(axis : OofAxis) -> Bool {
  axis.inset_start is Some(_) &&
  axis.inset_end is Some(_) &&
  (axis.alignment is OofAlignNormal || axis.alignment is OofAlignStretch)
}

///|
/// 解析这一轴的外边距。两边的 `inset` 都给了时 auto 外边距分掉剩余空间：两个平分
/// （行内轴上剩余为负时终点那边吃掉负值），一个全给 auto 的那边。否则 auto 当作 0
fn fx_oof_resolve_margins(axis : OofAxis, size : Double) -> (Double, Double) {
  let both_insets = axis.inset_start is Some(_) && axis.inset_end is Some(_)
  match (axis.margin_start, axis.margin_end) {
    (Some(start), Some(end)) => (start, end)
    _ =>
      if !both_insets {
        (axis.margin_start.unwrap_or(0.0), axis.margin_end.unwrap_or(0.0))
      } else {
        let imcb = fx_oof_imcb(axis)
        let free_space = imcb.end - imcb.start - size
        match (axis.margin_start, axis.margin_end) {
          (Some(start), None) => (start, free_space - start)
          (None, Some(end)) => (free_space - end, end)
          _ =>
            if free_space < 0.0 && axis.is_inline {
              (0.0, free_space)
            } else {
              (free_space / 2.0, free_space / 2.0)
            }
        }
      }
  }
}

///|
/// 定盒子边框盒的起点（Taffy 的 `position`）。两边的 `inset` 都是 auto 时按静态位置对齐；
/// 只给一边时贴那一边；两边都给了时在修改后的包含块里按自身对齐摆，摆不下（溢出）时
/// 按 CSS 的回退规则：先保证盖住包含块、尽量贴指定的边，实在不行贴起点的边。
fn fx_oof_position(
  axis : OofAxis,
  size : Double,
  margin_start : Double,
  margin_end : Double,
) -> Double {
  let imcb = fx_oof_imcb(axis)
  match (axis.inset_start, axis.inset_end) {
    (None, None) => {
      let margin_box_size = size + margin_start + margin_end
      fx_align_in_line(
        axis.static_position.area,
        margin_box_size,
        axis.static_position.align,
      ) +
      margin_start
    }
    (Some(_), None) => imcb.start + margin_start
    (None, Some(_)) => imcb.end - size - margin_end
    (Some(_), Some(_)) => {
      // auto 外边距已经吃掉了全部剩余空间
      if axis.margin_start is None || axis.margin_end is None {
        return imcb.start + margin_start
      }
      let margin_box_size = size + margin_start + margin_end
      let imcb_size = imcb.end - imcb.start
      // 自身对齐贴哪一边（从左到右、从上到下）
      let edge = match axis.alignment {
        OofAlignCenter => OofEdgeCenter
        OofAlignEnd => OofEdgeEnd
        _ => OofEdgeStart
      }
      let margin_box_start = if margin_box_size <= imcb_size ||
        axis.alignment is OofAlignNormal {
        // 放得下，或者 `normal`：照指定的对齐
        fx_align_in_line(imcb, margin_box_size, edge)
      } else {
        // 溢出限度的矩形：修改后的包含块和包含块的并集，滚动轴上朝着可滚动的方向无限长
        let mut limit = Line(
          start=@util.min_double(imcb.start, 0.0),
          end=@util.max_double(imcb.end, axis.cb_size),
        )
        if axis.is_scroll_axis {
          limit = { ..limit, end: 1.0 / 0.0, }
        }
        if margin_box_size <= limit.end - limit.start {
          // 在溢出限度的矩形里放得下：照指定的对齐，但不出这个矩形
          let start = fx_align_in_line(imcb, margin_box_size, edge)
          @util.max_double(
            @util.min_double(start, limit.end - margin_box_size),
            limit.start,
          )
        } else {
          // 实在放不下：贴起点的边
          fx_align_in_line(limit, margin_box_size, OofEdgeStart)
        }
      }
      margin_box_start + margin_start
    }
  }
}

///|
/// 排一个绝对定位的盒子（Taffy 的 `layout_oof_box`）：`area_size`、`area_offset` 是包含块
/// 去掉边框和滚动条槽以后的那一块（尺寸，以及相对包含块边框盒左上角的偏移），
/// `container_overflow` 是包含块的 `overflow`。
fn[C] fx_layout_oof_box(
  view : ChicleView[C],
  candidate : OofCandidate,
  area_size : Size[Double],
  area_offset : Point[Double],
  container_overflow : Point[Overflow],
) -> Unit raise ChicleError {
  let tree = view.tree
  let child_style = tree.nodes[candidate.node].style
  let area_width = area_size.width
  let area_height = area_size.height
  let aspect_ratio = child_style.aspect_ratio
  let area_parent_size = Size(width=Some(area_width), height=Some(area_height))
  let area_available = Size(
    width=@geometry.AvailDefinite(area_width),
    height=@geometry.AvailDefinite(area_height),
  )

  // 外边距的百分比按包含块的宽度算（四边都是）；内边距、边框也是
  let margin = fx_resolve_rect_opts(
    child_style.margin,
    Size(width=Some(area_width), height=Some(area_width)),
  )
  let padding = @util.resolve_rect_width_basis(
    child_style.padding,
    area_available,
  )
  let border = @util.resolve_rect_width_basis(
    child_style.border,
    area_available,
  )
  let padding_border_sum = fx_rect_sum_axes(fx_rect_add(padding, border))
  let box_sizing_adjustment = if child_style.box_sizing is ContentBox {
    padding_border_sum
  } else {
    Size::zero()
  }

  // `inset`：左右按包含块的宽，上下按包含块的高
  let left = @util.resolve_optional_dimension(
    child_style.inset.left,
    @geometry.AvailDefinite(area_width),
  )
  let right = @util.resolve_optional_dimension(
    child_style.inset.right,
    @geometry.AvailDefinite(area_width),
  )
  let top = @util.resolve_optional_dimension(
    child_style.inset.top,
    @geometry.AvailDefinite(area_height),
  )
  let bottom = @util.resolve_optional_dimension(
    child_style.inset.bottom,
    @geometry.AvailDefinite(area_height),
  )

  // 尺寸：样式定了就是它，再按上下限夹取。下限至少是内边距加边框
  let style_size = fx_opt_size_add(
    fx_opt_size_apply_aspect(
      fx_resolve_size(child_style.size, area_parent_size),
      aspect_ratio,
    ),
    fx_size_opts(box_sizing_adjustment),
  )
  // 下限：没给（auto）时是内边距加边框，给了也不小于它（Taffy `oof.rs` 的
  // `.or(padding_border_sum).maybe_max(padding_border_sum)`）
  let style_min_size = fx_opt_size_add(
    fx_opt_size_apply_aspect(
      fx_resolve_size(child_style.min_size, area_parent_size),
      aspect_ratio,
    ),
    fx_size_opts(box_sizing_adjustment),
  )
  let min_size = Size(
    width=Some(
      fx_maxf(
        style_min_size.width.unwrap_or(padding_border_sum.width),
        padding_border_sum.width,
      ),
    ),
    height=Some(
      fx_maxf(
        style_min_size.height.unwrap_or(padding_border_sum.height),
        padding_border_sum.height,
      ),
    ),
  )
  let max_size = fx_opt_size_add(
    fx_opt_size_apply_aspect(
      fx_resolve_size(child_style.max_size, area_parent_size),
      aspect_ratio,
    ),
    fx_size_opts(box_sizing_adjustment),
  )
  let mut known_dimensions = fx_opt_size_clamp(style_size, min_size, max_size)

  // 静态位置原是相对包含块的边框盒的，换成相对去掉边框和滚动条槽以后的那一块
  let static_position = Point(
    x={
      area: {
        start: candidate.static_position.x.area.start - area_offset.x,
        end: candidate.static_position.x.area.end - area_offset.x,
      },
      align: candidate.static_position.x.align,
    },
    y={
      area: {
        start: candidate.static_position.y.area.start - area_offset.y,
        end: candidate.static_position.y.area.end - area_offset.y,
      },
      align: candidate.static_position.y.align,
    },
  )
  let horizontal = OofAxis::{
    cb_size: area_width,
    inset_start: left,
    inset_end: right,
    margin_start: margin.left,
    margin_end: margin.right,
    static_position: static_position.x,
    alignment: fx_oof_alignment(child_style.justify_self),
    is_inline: true,
    is_scroll_axis: fx_is_scroll_container(container_overflow.x),
  }
  let vertical = OofAxis::{
    cb_size: area_height,
    inset_start: top,
    inset_end: bottom,
    margin_start: margin.top,
    margin_end: margin.bottom,
    static_position: static_position.y,
    alignment: fx_oof_alignment(child_style.align_self),
    is_inline: false,
    is_scroll_axis: fx_is_scroll_container(container_overflow.y),
  }
  let stretch_fit_size = Size(
    width=fx_oof_stretch_fit_size(horizontal),
    height=fx_oof_stretch_fit_size(vertical),
  )

  // 交给盒子的可用空间是它的 stretch-fit 尺寸（修改后的包含块扣掉不是 auto 的外边距），
  // 按上下限夹取
  let available_space = Size(
    width=@geometry.AvailDefinite(
      fx_clamp(stretch_fit_size.width, min_size.width, max_size.width),
    ),
    height=@geometry.AvailDefinite(
      fx_clamp(stretch_fit_size.height, min_size.height, max_size.height),
    ),
  )

  // 自动尺寸（CSS Position §7）：两边的 `inset` 都给了、自身对齐是 `stretch` 或者
  // `normal` 时撑满修改后的包含块，否则按内容（下面量）。先定撑满的那一轴，另一轴的
  // 尺寸经宽高比换算过来；两边都显式写 `stretch` 时都撑满，不看宽高比。
  let stretch_width = known_dimensions.width is None &&
    fx_oof_is_stretch_sized(horizontal)
  let stretch_height = known_dimensions.height is None &&
    fx_oof_is_stretch_sized(vertical)
  let stretch_aspect_ratio = if stretch_width &&
    stretch_height &&
    horizontal.alignment is OofAlignStretch &&
    vertical.alignment is OofAlignStretch {
    None
  } else {
    aspect_ratio
  }
  if stretch_width {
    known_dimensions = {
      width: Some(stretch_fit_size.width),
      height: known_dimensions.height,
    }
    known_dimensions = fx_opt_size_clamp(
      fx_opt_size_apply_aspect(known_dimensions, stretch_aspect_ratio),
      min_size,
      max_size,
    )
  }
  if known_dimensions.height is None && stretch_height {
    known_dimensions = {
      width: known_dimensions.width,
      height: Some(stretch_fit_size.height),
    }
    known_dimensions = fx_opt_size_clamp(
      fx_opt_size_apply_aspect(known_dimensions, stretch_aspect_ratio),
      min_size,
      max_size,
    )
  }

  // 两个方向的尺寸都知道了就不用量；缺的按内容量
  let final_size = match (known_dimensions.width, known_dimensions.height) {
    (Some(w), Some(h)) => Size(width=w, height=h)
    _ => {
      let measured_size = fx_measure_child_size_both(
        view,
        candidate.node,
        known_dimensions,
        area_parent_size,
        available_space,
      )
      Size(
        width=known_dimensions.width.unwrap_or(measured_size.width),
        height=known_dimensions.height.unwrap_or(measured_size.height),
      )
    }
  }
  let final_size = fx_size_clamp(final_size, min_size, max_size)

  // 按样式排一遍：两个方向的尺寸都作为确定的已知尺寸交给它
  let layout_output = view.compute_child_layout(
    candidate.node,
    fx_layout_input(
      PerformLayout,
      ContentSize,
      RequestedBoth,
      fx_size_opts(final_size),
      fx_all_definite(),
      area_parent_size,
      available_space,
    ),
    false,
  )

  // 解 auto 外边距，再在修改后的包含块里摆
  let horizontal_margin = fx_oof_resolve_margins(horizontal, final_size.width)
  let vertical_margin = fx_oof_resolve_margins(vertical, final_size.height)
  let location = Point(
    x=fx_oof_position(
        horizontal,
        final_size.width,
        horizontal_margin.0,
        horizontal_margin.1,
      ) +
      area_offset.x,
    y=fx_oof_position(
        vertical,
        final_size.height,
        vertical_margin.0,
        vertical_margin.1,
      ) +
      area_offset.y,
  )
  let scrollbar_size = Size(
    width=if child_style.overflow.y is OverflowScroll {
      child_style.scrollbar_width
    } else {
      0.0
    },
    height=if child_style.overflow.x is OverflowScroll {
      child_style.scrollbar_width
    } else {
      0.0
    },
  )
  tree.set_unrounded_layout(candidate.node, {
    order: candidate.order,
    location,
    size: final_size,
    content_size: layout_output.content_size,
    scrollbar_size,
    border,
    padding,
  })
}

///|
/// 绝对定位的子项在主轴上的静态位置贴哪一边：`justify-content` 是 `start`、`end` 时是
/// 书写模式相对的，其余按 flex 的方向走
fn fx_oof_main_edge(
  keyword : AlignContent,
  flex_start_reversed : Bool,
) -> OofEdge {
  // `start` / `end` 是书写模式相对的（从左到右时起点就是左边），不随反向排布翻转
  let start_position = !(keyword is AlignEnd)
  match keyword {
    AlignStart | AlignEnd =>
      if start_position {
        OofEdgeStart
      } else {
        OofEdgeEnd
      }
    AlignSpaceEvenly | AlignSpaceAround | AlignCenter => OofEdgeCenter
    // `flex-start`、`space-between`，以及 `stretch`、`normal`（当成 `flex-start`）
    AlignFlexEnd => if flex_start_reversed { OofEdgeStart } else { OofEdgeEnd }
    _ => if flex_start_reversed { OofEdgeEnd } else { OofEdgeStart }
  }
}

///|
/// 绝对定位的子项在交叉轴上的静态位置贴哪一边：`align-self` 的 `start`、`end`（以及回退到
/// `start` 的 `baseline`）是书写模式相对的，`flex-start`、`flex-end` 和 `stretch` 的回退
/// 是 flex 相对的（`wrap-reverse` 时翻转）
fn fx_oof_cross_edge(
  keyword : AlignItems,
  flex_start_reversed : Bool,
) -> OofEdge {
  let start_position = !(keyword is ItemsEnd)
  match keyword {
    ItemsStart | ItemsEnd | ItemsBaseline =>
      if start_position {
        OofEdgeStart
      } else {
        OofEdgeEnd
      }
    // `stretch` 对绝对定位的子项不适用，回退到 `flex-start`
    ItemsStretch | ItemsFlexStart =>
      if flex_start_reversed {
        OofEdgeEnd
      } else {
        OofEdgeStart
      }
    ItemsFlexEnd => if flex_start_reversed { OofEdgeStart } else { OofEdgeEnd }
    ItemsCenter => OofEdgeCenter
  }
}

///|
/// flex 容器里隐藏的子节点和绝对定位的子项（Taffy 的 `collect_oof_candidates`，以及
/// `compute_preliminary` 末尾的隐藏布局）。
///
/// 绝对定位的子项不参加 flex 的排布：静态位置按容器的 `justify-content`、子项的
/// `align-self` 定在内容盒里，尺寸和位置由 `fx_layout_oof_box` 按绝对定位的规则算。
fn[C] fx_layout_absolute_and_hidden_children(
  view : ChicleView[C],
  node_id : NodeId,
  constants : FlexConstants,
) -> Unit raise ChicleError {
  let tree = view.tree
  let dir = constants.dir
  let children = tree.children[node_id]
  // 没有隐藏的、绝对定位的子节点（多数容器）就没有要排的，下面的区域、尺寸都不用算
  let mut has_hidden_or_absolute = false
  for child in children {
    let child_style = tree.nodes[child].style
    if child_style.display is DisplayNone || child_style.position is PosAbsolute {
      has_hidden_or_absolute = true
      break
    }
  }
  if !has_hidden_or_absolute {
    return
  }

  // 隐藏的子节点：布局全是 0，子树也一起隐藏
  let max_content = Size(
    width=@geometry.AvailMaxContent,
    height=@geometry.AvailMaxContent,
  )
  for order in 0..<children.length() {
    let child = children[order]
    if tree.nodes[child].style.display is DisplayNone {
      tree.set_unrounded_layout(child, { ..Layout::zero(), order, })
      ignore(
        view.compute_child_layout(
          child,
          fx_layout_input(
            PerformLayout,
            ContentSize,
            RequestedBoth,
            fx_opt_size_none(),
            fx_all_definite(),
            fx_opt_size_none(),
            max_content,
          ),
          false,
        ),
      )
    }
  }

  // 静态位置的区域是容器的内容盒
  let main_area = Line(
    start=fx_rect_main_start(constants.content_box_inset, dir),
    end=constants.container_main(dir) -
      fx_rect_main_end(constants.content_box_inset, dir),
  )
  let cross_area = Line(
    start=fx_rect_cross_start(constants.content_box_inset, dir),
    end=constants.container_cross(dir) -
      fx_rect_cross_end(constants.content_box_inset, dir),
  )
  // 解析 `inset` 的那一块：边框盒去掉边框和滚动条槽
  let inset = fx_rect_sum_axes(
    Rect(
      left=constants.border.left,
      right=constants.border.right + constants.scrollbar_gutter.x,
      top=constants.border.top,
      bottom=constants.border.bottom + constants.scrollbar_gutter.y,
    ),
  )
  let area_size = Size(
    width=constants.container_w - inset.width,
    height=constants.container_h - inset.height,
  )
  let area_offset = Point(x=constants.border.left, y=constants.border.top)
  let container_overflow = tree.nodes[node_id].style.overflow

  for order in 0..<children.length() {
    let child = children[order]
    let child_style = tree.nodes[child].style
    if child_style.display is DisplayNone ||
      !(child_style.position is PosAbsolute) {
      continue
    }
    let align_self = match child_style.align_self {
      Some(v) => v
      None => constants.align_items
    }
    let main_edge = fx_oof_main_edge(constants.justify_content, dir.is_reverse)
    let cross_edge = fx_oof_cross_edge(align_self, constants.is_wrap_reverse)
    let static_position = if dir.is_row {
      Point(x={ area: main_area, align: main_edge, }, y={
        area: cross_area,
        align: cross_edge,
      })
    } else {
      Point(x={ area: cross_area, align: cross_edge, }, y={
        area: main_area,
        align: main_edge,
      })
    }
    fx_layout_oof_box(
      view,
      { node: child, order, static_position, },
      area_size,
      area_offset,
      container_overflow,
    )
  }
}

///|
/// 自己是 `position: absolute` 的根（Taffy 的 `compute_root_layout` 里 `oof_root_area` 的
/// 那一支）：初始包含块是包含块（可用空间都确定），静态位置在原点。
fn[C] fx_layout_absolute_root(
  view : ChicleView[C],
  root : NodeId,
  available_space : Size[AvailableSpace],
) -> Unit raise ChicleError {
  let origin = Line(start=0.0, end=0.0)
  let candidate : OofCandidate = {
    node: root,
    order: 0,
    static_position: Point(x={ area: origin, align: OofEdgeStart, }, y={
      area: origin,
      align: OofEdgeStart,
    }),
  }
  let area_size = Size(
    width=available_space.width.unwrap_or(0.0),
    height=available_space.height.unwrap_or(0.0),
  )
  fx_layout_oof_box(
    view,
    candidate,
    area_size,
    Point::zero(),
    Point(x=OverflowVisible, y=OverflowVisible),
  )
}

///|
/// 两个方向的尺寸都求一遍（Taffy 的 `measure_child_size_both`），求的是内容尺寸
fn[C] fx_measure_child_size_both(
  view : ChicleView[C],
  node_id : NodeId,
  known_dimensions : Size[Double?],
  parent_size : Size[Double?],
  available_space : Size[AvailableSpace],
) -> Size[Double] raise ChicleError {
  view.compute_child_layout(
    node_id,
    fx_layout_input(
      ComputeSize,
      ContentSize,
      RequestedBoth,
      known_dimensions,
      fx_all_definite(),
      parent_size,
      available_space,
    ),
    false,
  ).size
}
