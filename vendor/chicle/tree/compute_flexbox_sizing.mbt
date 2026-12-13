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

// flex 布局里定尺寸的几步：Taffy 0.15.0 `compute/flexbox.rs` 的
// `determine_container_main_size` 到 `determine_used_cross_size`。

///|
/// 容器的主轴尺寸没定，就从子项定（Taffy 的 `determine_container_main_size`）：主轴上的
/// 可用空间确定时是最长的一行（折成多行时至少是可用空间）；要最小内容宽度、容器又折行
/// 时也是最长的一行；要最大内容宽度（或者不折行的容器要最小内容宽度）时，每个子项按它
/// 对容器主轴的内容贡献算。算出来再按容器的上下限夹取。
fn[C] fx_determine_container_main_size(
  view : ChicleView[C],
  available_space : Size[AvailableSpace],
  lines : Array[FlexLine],
  constants : FlexConstants,
) -> Unit raise ChicleError {
  let dir = constants.dir
  let main_content_box_inset = fx_rect_main_sum(
    constants.content_box_inset,
    dir,
  )
  let main_axis_gap = fx_size_main(constants.gap, dir)

  // 最长的一行：每个子项的基准尺寸（至少是它的下限）加外边距，再加上间距
  fn longest_line_length(
    lines : Array[FlexLine],
    dir : FlexDir,
    main_axis_gap : Double,
  ) -> Double {
    let mut longest = 0.0
    for line in lines {
      let mut total_target_size = 0.0
      for child in line.items {
        let padding_border_sum = fx_rect_main_sum(
          fx_rect_add(child.padding, child.border),
          dir,
        )
        total_target_size = total_target_size +
          fx_maxf(
            fx_max(child.flex_basis, fx_size_main(child.min_size, dir)) +
            fx_rect_main_sum(child.margin, dir),
            padding_border_sum,
          )
      }
      longest = fx_maxf(
        longest,
        total_target_size + fx_sum_axis_gaps(main_axis_gap, line.items.length()),
      )
    }
    longest
  }

  let outer_main_size = match fx_size_main(constants.node_outer_size, dir) {
    Some(v) => v
    None =>
      match fx_size_main(available_space, dir) {
        @geometry.AvailDefinite(main_axis_available_space) => {
          let size = longest_line_length(lines, dir, main_axis_gap) +
            main_content_box_inset
          // 折成了多行，容器的主轴尺寸至少是可用空间
          if lines.length() > 1 {
            fx_maxf(size, main_axis_available_space)
          } else {
            size
          }
        }
        @geometry.AvailMinContent if constants.is_wrap =>
          longest_line_length(lines, dir, main_axis_gap) +
          main_content_box_inset
        @geometry.AvailMinContent | @geometry.AvailMaxContent => {
          // 容器的最大内容尺寸是子项对主轴的内容贡献最大的一行之和
          let mut main_size = 0.0
          for line in lines {
            for item in line.items {
              let style_min = fx_size_main(item.min_size, dir)
              let style_preferred = fx_size_main(item.size, dir)
              let style_max = fx_size_main(item.max_size, dir)
              let main_margin = fx_rect_main_sum(item.margin, dir)
              // 横向容器里基准尺寸至少是子项自己的主轴尺寸样式（和浏览器一致），
              // 纵向容器只看基准尺寸。下面的上下限各自只取这个数值（`flex-shrink` /
              // `flex-grow` 为 0 时才有），数值直接算，不拼 `Option`
              let clamping_basis = if dir.is_row {
                match style_preferred {
                  Some(preferred) =>
                    if item.flex_basis > preferred {
                      item.flex_basis
                    } else {
                      preferred
                    }
                  None => item.flex_basis
                }
              } else {
                item.flex_basis
              }
              let has_flex_basis_min = item.flex_shrink == 0.0
              let has_flex_basis_max = item.flex_grow == 0.0
              let resolved_minimum = item.resolved_minimum_main_size
              // `fx_opt_or(fx_opt_max(style_min, flex_basis_min), flex_basis_min)`：
              // 两个都有取大的，只有样式的下限取它，只有基准尺寸的取它，都没有取自动下限
              let min_candidate = match style_min {
                Some(style_min_value) =>
                  if has_flex_basis_min {
                    if style_min_value > clamping_basis {
                      style_min_value
                    } else {
                      clamping_basis
                    }
                  } else {
                    style_min_value
                  }
                None =>
                  if has_flex_basis_min {
                    clamping_basis
                  } else {
                    resolved_minimum
                  }
              }
              let min_main_size = fx_maxf(min_candidate, resolved_minimum)
              // `fx_opt_or(fx_opt_min(style_max, flex_basis_max), flex_basis_max)`
              let max_main_size = match style_max {
                Some(style_max_value) =>
                  if has_flex_basis_max {
                    if style_max_value < clamping_basis {
                      style_max_value
                    } else {
                      clamping_basis
                    }
                  } else {
                    style_max_value
                  }
                None =>
                  if has_flex_basis_max {
                    clamping_basis
                  } else {
                    1.0 / 0.0
                  }
              }

              // 上下限已经把尺寸定死了，就不用量内容尺寸了
              let mut early_found = false
              let mut early_value = 0.0
              match style_preferred {
                Some(preferred) if max_main_size <= min_main_size ||
                  max_main_size <= preferred => {
                  early_found = true
                  early_value = fx_maxf(
                      fx_minf(preferred, max_main_size),
                      min_main_size,
                    ) +
                    main_margin
                }
                _ =>
                  if max_main_size <= min_main_size {
                    early_found = true
                    early_value = min_main_size + main_margin
                  }
              }
              let content_contribution = match early_found {
                true => early_value
                false =>
                  if fx_item_is_scroll_container(item) {
                    item.flex_basis + main_margin
                  } else {
                    match style_preferred {
                      // 主轴尺寸是确定的值：就是它的内容贡献（至少是内边距加边框）
                      Some(pref) => {
                        let item_pb_main = fx_rect_main_sum(
                          fx_rect_add(item.padding, item.border),
                          dir,
                        )
                        let inner_main_size = fx_maxf(pref, item_pb_main)
                        if dir.is_row {
                          fx_clamp(
                            inner_main_size + main_margin,
                            style_min,
                            style_max,
                          )
                        } else {
                          fx_clamp(
                            fx_maxf(inner_main_size, item.flex_basis) +
                            main_margin,
                            style_min,
                            style_max,
                          )
                        }
                      }
                      // 主轴尺寸没定：量一次内容尺寸
                      None => {
                        // 交叉轴上的可用空间，扣掉外边距，按上下限夹取
                        let child_min_cross = fx_size_cross(item.min_size, dir)
                        let child_max_cross = fx_size_cross(item.max_size, dir)
                        let cross_axis_available_space = match
                          fx_size_cross(available_space, dir) {
                          @geometry.AvailDefinite(val) =>
                            @geometry.AvailDefinite(
                              fx_clamp(
                                fx_maxf(
                                  val - fx_rect_cross_sum(item.margin, dir),
                                  0.0,
                                ),
                                child_min_cross,
                                child_max_cross,
                              ),
                            )
                          space => space
                        }
                        let child_available_space = fx_size_with_cross(
                          available_space, dir, cross_axis_available_space,
                        )

                        // 交给子项的已知尺寸：交叉轴上样式给了就是它（按经宽高比换算
                        // 的上下限夹过），`stretch` 而且没给时是交叉轴上的可用空间。
                        // 主轴上没有已知尺寸
                        let transferred_min_size = fx_opt_size_apply_aspect(
                          item.min_size,
                          item.aspect_ratio,
                        )
                        let transferred_max_size = fx_opt_size_apply_aspect(
                          item.max_size,
                          item.aspect_ratio,
                        )
                        let mut known_cross = fx_opt_clamp(
                          fx_size_cross(item.size, dir),
                          fx_size_cross(transferred_min_size, dir),
                          fx_size_cross(transferred_max_size, dir),
                        )
                        if item.align_self is ItemsStretch &&
                          known_cross is None {
                          known_cross = fx_avail_into_opt(
                            cross_axis_available_space,
                          )
                        }
                        let child_known_dimensions = if known_cross is None {
                          no_known_dimensions
                        } else {
                          fx_opt_size_from_cross(dir, known_cross)
                        }
                        let measured_main_size = view.measure_child_size(
                          item.node,
                          child_known_dimensions,
                          constants.node_inner_size,
                          child_available_space,
                          ContentSize,
                          if dir.is_row {
                            AbsoluteAxis::Horizontal
                          } else {
                            AbsoluteAxis::Vertical
                          },
                          no_collapse_margins,
                        )

                        // 交叉轴上已知的尺寸经宽高比换算过来，是主轴尺寸的下限
                        let transferred_main_size = match
                          (item.aspect_ratio, known_cross) {
                          (Some(ratio), Some(cross)) =>
                            Some(
                              if dir.is_row {
                                cross * ratio
                              } else {
                                cross / ratio
                              },
                            )
                          _ => None
                        }
                        let inner_main_size = fx_max(
                          measured_main_size, transferred_main_size,
                        )

                        // 横向容器和纵向容器不对称：纵向容器的主轴尺寸至少是基准尺寸
                        if dir.is_row {
                          fx_clamp(
                            inner_main_size + main_margin,
                            style_min,
                            style_max,
                          )
                        } else {
                          fx_clamp(
                            fx_maxf(inner_main_size, item.flex_basis) +
                            main_margin,
                            style_min,
                            style_max,
                          )
                        }
                      }
                    }
                  }
              }
              item.content_flex_fraction = {
                let diff = content_contribution - item.flex_basis
                if diff > 0.0 {
                  diff / fx_maxf(1.0, item.flex_grow)
                } else if diff < 0.0 {
                  let scaled_shrink_factor = fx_maxf(1.0, item.flex_shrink) *
                    item.inner_flex_basis
                  diff / scaled_shrink_factor
                } else {
                  0.0
                }
              }
            }

            // 每个子项：基准尺寸加上它的伸缩系数乘内容份额
            let mut item_main_size_sum = 0.0
            for item in line.items {
              let flex_contribution = if item.content_flex_fraction > 0.0 {
                fx_maxf(1.0, item.flex_grow) * item.content_flex_fraction
              } else if item.content_flex_fraction < 0.0 {
                let scaled_shrink_factor = fx_maxf(1.0, item.flex_shrink) *
                  item.inner_flex_basis
                if scaled_shrink_factor == 0.0 {
                  0.0
                } else {
                  scaled_shrink_factor * item.content_flex_fraction
                }
              } else {
                0.0
              }
              let size = item.flex_basis + flex_contribution
              item.set_outer_target_main(dir, size)
              item.set_target_main(dir, size)
              item_main_size_sum = item_main_size_sum + size
            }
            let gap_sum = fx_sum_axis_gaps(main_axis_gap, line.items.length())
            main_size = fx_maxf(main_size, item_main_size_sum + gap_sum)
          }
          main_size + main_content_box_inset
        }
      }
  }

  let outer_main_size = fx_clamp(
    outer_main_size,
    fx_size_main(constants.min_size, dir),
    fx_size_main(constants.max_size, dir),
  )
  let outer_main_size = fx_maxf(
    outer_main_size,
    main_content_box_inset - fx_point_main(constants.scrollbar_gutter, dir),
  )
  let inner_main_size = fx_maxf(outer_main_size - main_content_box_inset, 0.0)
  constants.set_container_main(dir, outer_main_size)
  constants.set_inner_container_main(dir, inner_main_size)
  constants.node_inner_size = fx_size_with_main(
    constants.node_inner_size,
    dir,
    Some(inner_main_size),
  )
}

///|
/// 解这一行里每个子项的伸缩，定它们的主轴尺寸（Taffy 的 `resolve_flexible_lengths`，
/// CSS Flexbox §9.7）。
fn fx_resolve_flexible_lengths(
  line : FlexLine,
  constants : FlexConstants,
) -> Unit {
  let dir = constants.dir
  let items = line.items
  let total_main_axis_gap = fx_sum_axis_gaps(
    fx_size_main(constants.gap, dir),
    items.length(),
  )

  // 1. 假定的主轴尺寸加间距比容器的内部主轴尺寸小就是伸长，大就是收缩
  let mut total_hypothetical_outer_main_size = 0.0
  for child in items {
    total_hypothetical_outer_main_size = total_hypothetical_outer_main_size +
      child.hyp_outer_main(dir)
  }
  let used_flex_factor = total_main_axis_gap +
    total_hypothetical_outer_main_size
  let inner_main = fx_size_main(constants.node_inner_size, dir).unwrap_or(0.0)
  let growing = used_flex_factor < inner_main
  let shrinking = used_flex_factor > inner_main
  let exactly_sized = !growing && !shrinking

  // 2. 不伸缩的子项先定下来：两个伸缩系数都是 0，或者伸缩只会让它越过基准尺寸的
  for child in items {
    let inner_target_size = child.hyp_inner_main(dir)
    child.set_target_main(dir, inner_target_size)
    if exactly_sized ||
      (child.flex_grow == 0.0 && child.flex_shrink == 0.0) ||
      (growing && child.flex_basis > inner_target_size) ||
      (shrinking && child.flex_basis < inner_target_size) {
      child.frozen = true
      child.set_outer_target_main(
        dir,
        inner_target_size + fx_rect_main_sum(child.margin, dir),
      )
    }
  }
  if exactly_sized {
    return
  }

  // 已定下来的子项按目标尺寸算，没定的按基准尺寸算
  fn used_space(
    items : Array[FlexItem],
    dir : FlexDir,
    total_main_axis_gap : Double,
  ) -> Double {
    let mut used = total_main_axis_gap
    for child in items {
      used = used +
        (if child.frozen {
          child.outer_target_main(dir)
        } else {
          child.flex_basis + fx_rect_main_sum(child.margin, dir)
        })
    }
    used
  }

  // 3. 初始的剩余空间
  let mut used = used_space(items, dir, total_main_axis_gap)
  let initial_free_space = inner_main - used
  let inner_main_known = fx_size_main(constants.node_inner_size, dir)

  // 4. 反复分剩余空间，直到每个子项都定下来
  while true {
    // a. 都定下来了就结束
    let mut all_frozen = true
    // b. 剩余空间。没定的子项的伸缩系数加起来不到 1 时，初始剩余空间按这个和缩
    let mut sum_flex_grow = 0.0
    let mut sum_flex_shrink = 0.0
    for child in items {
      if !child.frozen {
        all_frozen = false
        sum_flex_grow = sum_flex_grow + child.flex_grow
        sum_flex_shrink = sum_flex_shrink + child.flex_shrink
      }
    }
    if all_frozen {
      break
    }
    let remaining = inner_main - used
    let free_space = if growing && sum_flex_grow < 1.0 {
      let scaled = initial_free_space * sum_flex_grow - total_main_axis_gap
      if inner_main_known is Some(_) {
        fx_minf(scaled, remaining)
      } else {
        scaled
      }
    } else if shrinking && sum_flex_shrink < 1.0 {
      let scaled = initial_free_space * sum_flex_shrink - total_main_axis_gap
      if inner_main_known is Some(_) {
        fx_maxf(scaled, remaining)
      } else {
        scaled
      }
    } else if inner_main_known is Some(_) {
      remaining
    } else {
      used_flex_factor - used
    }

    // c. 按伸缩系数分
    if fx_is_normal(free_space) {
      if growing && sum_flex_grow > 0.0 {
        for child in items {
          if !child.frozen {
            child.set_target_main(
              dir,
              child.flex_basis + free_space * (child.flex_grow / sum_flex_grow),
            )
          }
        }
      } else if shrinking && sum_flex_shrink > 0.0 {
        let mut sum_scaled_shrink_factor = 0.0
        for child in items {
          if !child.frozen {
            sum_scaled_shrink_factor = sum_scaled_shrink_factor +
              child.inner_flex_basis * child.flex_shrink
          }
        }
        if sum_scaled_shrink_factor > 0.0 {
          for child in items {
            if !child.frozen {
              let scaled_shrink_factor = child.inner_flex_basis *
                child.flex_shrink
              child.set_target_main(
                dir,
                child.flex_basis +
                free_space * (scaled_shrink_factor / sum_scaled_shrink_factor),
              )
            }
          }
        }
      }
    }

    // d. 按上下限夹取，内容盒的尺寸至少是 0；记下夹取前后差了多少
    let mut total_violation = 0.0
    for child in items {
      if !child.frozen {
        let clamped = fx_maxf(
          fx_maxf(
            fx_min(child.target_main(dir), fx_size_main(child.max_size, dir)),
            child.resolved_minimum_main_size,
          ),
          0.0,
        )
        child.violation = clamped - child.target_main(dir)
        child.set_target_main(dir, clamped)
        child.set_outer_target_main(
          dir,
          clamped + fx_rect_main_sum(child.margin, dir),
        )
        total_violation = total_violation + child.violation
      }
    }

    // e. 差的总量是正的就定下被下限抬过的，负的就定下被上限压过的，是 0 就全定下
    if total_violation == 0.0 {
      break
    }
    for child in items {
      if !child.frozen {
        child.frozen = if total_violation > 0.0 {
          child.violation > 0.0
        } else if total_violation < 0.0 {
          child.violation < 0.0
        } else {
          true
        }
      }
    }
    used = used_space(items, dir, total_main_axis_gap)
  }
}

///|
/// 子项交回去的已知尺寸算不算确定的（Taffy 的 `item_known_dimension_definiteness`，
/// CSS Flexbox §9.8）：主轴上，容器的主轴尺寸确定或者子项的基准尺寸确定才算；交叉轴
/// 上，被拉伸、样式给了尺寸，或者纵向容器的交叉轴可用空间确定才算。
fn fx_item_known_dimension_definiteness(
  constants : FlexConstants,
  item : FlexItem,
) -> Size[Bool] {
  let dir = constants.dir
  let main_is_definite = constants.has_definite_main_size ||
    item.flex_basis_is_definite
  let has_cross_auto_margins = fx_rect_cross_start(item.margin_is_auto, dir) ||
    fx_rect_cross_end(item.margin_is_auto, dir)
  let cross_size = fx_size_cross(item.size_style, dir)
  let is_stretched = !has_cross_auto_margins &&
    item.align_self is ItemsStretch &&
    cross_size is DimAuto
  let cross_is_definite = is_stretched ||
    fx_size_cross(item.size, dir) is Some(_) ||
    (!dir.is_row && constants.cross_axis_available_space_is_definite)
  // 主轴、交叉轴两个分量换回宽、高（`fx_size_with_cross(fx_size_with_main(..))`）
  if dir.is_row {
    bool_size(main_is_definite, cross_is_definite)
  } else {
    bool_size(cross_is_definite, main_is_definite)
  }
}

///|
/// 定每个子项假定的交叉轴尺寸（Taffy 的 `determine_hypothetical_cross_size`，CSS Flexbox
/// §9.4 的第 7 步）：按主轴上用着的尺寸排一遍，交叉轴上当作 fit-content。
fn[C] fx_determine_hypothetical_cross_size(
  view : ChicleView[C],
  line : FlexLine,
  constants : FlexConstants,
  available_space : Size[AvailableSpace],
) -> Unit raise ChicleError {
  let dir = constants.dir
  for child in line.items {
    let padding_border_sum = fx_item_padding_border_cross(child, dir)

    // 经宽高比换算到交叉轴上的上下限
    let transferred_min_cross = fx_size_cross(
      fx_opt_size_apply_aspect(child.min_size, child.aspect_ratio),
      dir,
    )
    let transferred_max_cross = fx_size_cross(
      fx_opt_size_apply_aspect(child.max_size, child.aspect_ratio),
      dir,
    )

    // 样式给了交叉轴尺寸就是它（夹过以后），至少是内边距加边框
    let child_inner_cross = match
      fx_opt_clamp(
        fx_size_cross(child.size, dir),
        transferred_min_cross,
        transferred_max_cross,
      ) {
      Some(v) => fx_maxf(v, padding_border_sum)
      // 单叶容器没有额外高度约束，横向溢出时叶子也保持固有宽度。
      None if child.intrinsic is Some(size) =>
        fx_maxf(size.height, padding_border_sum)
      // 样式没给交叉轴尺寸：按主轴上的目标尺寸量一遍
      None => {
        // 交给子项的主轴可用空间：容器的边框盒减去子项的外边距
        let child_available_main = @geometry.AvailDefinite(
          fx_maxf(
            constants.container_main(dir) - fx_rect_main_sum(child.margin, dir),
            0.0,
          ),
        )
        // 交叉轴上的可用空间：扣掉子项的外边距，按上下限夹取，至少是内边距加边框
        let child_available_cross = match fx_size_cross(available_space, dir) {
          @geometry.AvailDefinite(val) =>
            @geometry.AvailDefinite(
              fx_maxf(
                fx_clamp(
                  fx_maxf(val - fx_rect_cross_sum(child.margin, dir), 0.0),
                  transferred_min_cross,
                  transferred_max_cross,
                ),
                padding_border_sum,
              ),
            )
          space => space
        }
        let output = view.compute_child_layout(
          child.node,
          fx_layout_input(
            ComputeSize,
            ContentSize,
            if dir.is_row {
              RequestedVertical
            } else {
              RequestedHorizontal
            },
            if dir.is_row {
              Size(width=Some(child.target_w), height=None)
            } else {
              Size(width=None, height=Some(child.target_h))
            },
            fx_item_known_dimension_definiteness(constants, child),
            constants.node_inner_size,
            if dir.is_row {
              Size(width=child_available_main, height=child_available_cross)
            } else {
              Size(width=child_available_cross, height=child_available_main)
            },
          ),
          false,
        )
        let measured_cross = fx_size_cross(output.size, dir)
        fx_maxf(
          fx_clamp(measured_cross, transferred_min_cross, transferred_max_cross),
          padding_border_sum,
        )
      }
    }
    let child_outer_cross = child_inner_cross +
      fx_rect_cross_sum(child.margin, dir)
    child.set_hyp_inner_cross(dir, child_inner_cross)
    child.set_hyp_outer_cross(dir, child_outer_cross)
  }
}

///|
/// 量子项的基线（Taffy 的 `calculate_children_base_lines`）。只有横向容器要：交叉轴
/// 是竖直方向，基线对齐才有意义。一行里参加基线对齐的子项不到两个就不用量。
///
/// 这一步是按样式排（`PerformLayout`），子项自己的布局会被完整地排一遍。
fn[C] fx_calculate_children_base_lines(
  view : ChicleView[C],
  node_size : Size[Double?],
  available_space : Size[AvailableSpace],
  flex_lines : Array[FlexLine],
  constants : FlexConstants,
) -> Unit raise ChicleError {
  let dir = constants.dir
  if !dir.is_row {
    return
  }
  for line in flex_lines {
    let mut line_baseline_child_count = 0
    for child in line.items {
      if fx_item_participates_in_baseline(child, dir) {
        line_baseline_child_count = line_baseline_child_count + 1
      }
    }
    if line_baseline_child_count <= 1 {
      continue
    }
    for child in line.items {
      if !fx_item_participates_in_baseline(child, dir) {
        continue
      }
      // 交给子项的可用空间：主轴是容器的边框盒，交叉轴是容器拿到的空间（容器的交叉轴
      // 尺寸定了就是它），都扣掉子项的外边距
      let margin_sum = fx_rect_sum_axes(child.margin)
      let output = view.compute_child_layout(
        child.node,
        fx_layout_input(
          PerformLayout,
          ContentSize,
          RequestedBoth,
          Size(
            width=Some(child.target_w),
            height=Some(child.hyp_inner_cross(dir)),
          ),
          fx_item_known_dimension_definiteness(constants, child),
          constants.node_inner_size,
          fx_avail_size_max(
            fx_avail_size_sub(
              Size(
                width=@geometry.AvailDefinite(constants.container_w),
                height=available_space.height.maybe_set(node_size.height),
              ),
              margin_sum,
            ),
            Size::zero(),
          ),
        ),
        false,
      )
      let baseline : Double? = output.first_baselines.y
      let height = output.size.height

      // 滚动容器的基线按没滚动时的内容算，而且不出它的边框盒
      let baseline = if fx_is_scroll_container(child.overflow.y) {
        fx_clamp(baseline.unwrap_or(height), Some(0.0), Some(height))
      } else {
        baseline.unwrap_or(height)
      }
      child.baseline = baseline + child.margin.top
    }
  }
}

///|
/// 定每一行的交叉轴尺寸（Taffy 的 `calculate_cross_size`，CSS Flexbox §9.4 的第 8 步）。
/// 不折行、容器的交叉轴尺寸又定了时，行就是容器的内部交叉轴尺寸；否则是子项的边框盒
/// （参加基线对齐的子项按基线算）里最大的，不折行时再按容器的上下限夹取。
fn fx_calculate_cross_size(
  flex_lines : Array[FlexLine],
  node_size : Size[Double?],
  constants : FlexConstants,
) -> Unit {
  let dir = constants.dir
  let cross_axis_padding_border = fx_rect_cross_sum(
    constants.content_box_inset,
    dir,
  )
  let cross_min_size = fx_size_cross(constants.min_size, dir)
  let cross_max_size = fx_size_cross(constants.max_size, dir)
  if !constants.is_wrap && fx_size_cross(node_size, dir) is Some(_) {
    flex_lines[0].cross_size = match fx_size_cross(node_size, dir) {
      Some(known) =>
        fx_maxf(
          fx_clamp(known, cross_min_size, cross_max_size) -
          cross_axis_padding_border,
          0.0,
        )
      None => 0.0
    }
  } else {
    for line in flex_lines {
      let mut max_baseline = 0.0
      for child in line.items {
        max_baseline = fx_maxf(max_baseline, child.baseline)
      }
      let mut cross_size = 0.0
      for child in line.items {
        let contribution = if fx_item_participates_in_baseline(child, dir) {
          max_baseline - child.baseline + child.hyp_outer_cross(dir)
        } else {
          child.hyp_outer_cross(dir)
        }
        cross_size = fx_maxf(cross_size, contribution)
      }
      line.cross_size = cross_size
    }

    // 不折行的容器：行按容器的上下限（扣掉内边距和边框）夹取
    if !constants.is_wrap {
      // `fx_clamp(行, 下限 - 内边距边框, 上限 - 内边距边框)`，不建 `Option`
      let line_cross_size = flex_lines[0].cross_size
      let capped = match cross_max_size {
        Some(max) => fx_minf(line_cross_size, max - cross_axis_padding_border)
        None => line_cross_size
      }
      flex_lines[0].cross_size = match cross_min_size {
        Some(min) => fx_maxf(capped, min - cross_axis_padding_border)
        None => capped
      }
    }
  }
}

///|
/// `align-content: stretch`（Taffy 的 `handle_align_content_stretch`）：容器的交叉轴尺寸
/// 定了，各行加起来比它小时，平分多出来的部分
fn fx_handle_align_content_stretch(
  flex_lines : Array[FlexLine],
  node_size : Size[Double?],
  constants : FlexConstants,
) -> Unit {
  if !(constants.align_content is AlignStretch) {
    return
  }
  let dir = constants.dir
  let cross_axis_padding_border = fx_rect_cross_sum(
    constants.content_box_inset,
    dir,
  )
  let cross_min_size = fx_size_cross(constants.min_size, dir)
  let cross_max_size = fx_size_cross(constants.max_size, dir)
  let base = fx_opt_or(fx_size_cross(node_size, dir), cross_min_size)
  let container_min_inner_cross = match base {
    Some(base_size) =>
      fx_maxf(
        fx_clamp(base_size, cross_min_size, cross_max_size) -
        cross_axis_padding_border,
        0.0,
      )
    None => 0.0
  }
  let total_cross_axis_gap = fx_sum_axis_gaps(
    fx_size_cross(constants.gap, dir),
    flex_lines.length(),
  )
  let mut lines_total_cross = total_cross_axis_gap
  for line in flex_lines {
    lines_total_cross = lines_total_cross + line.cross_size
  }
  if lines_total_cross < container_min_inner_cross && flex_lines.length() > 0 {
    let remaining = container_min_inner_cross - lines_total_cross
    let addition = remaining / flex_lines.length().to_double()
    for line in flex_lines {
      line.cross_size = line.cross_size + addition
    }
  }
}

///|
/// 定每个子项用着的交叉轴尺寸（Taffy 的 `determine_used_cross_size`，CSS Flexbox §9.4 的
/// 第 11 步）：`align-self: stretch`、交叉轴尺寸是 auto、交叉轴两边的具体外边距都不是
/// auto 时，拉伸到行的交叉轴尺寸（扣掉外边距，按上下限夹取）；其余就是假定的交叉轴
/// 尺寸。这一步不改主轴尺寸。
fn[C] fx_determine_used_cross_size(
  tree : ChicleTree[C],
  flex_lines : Array[FlexLine],
  constants : FlexConstants,
) -> Unit {
  let dir = constants.dir
  for line in flex_lines {
    let line_cross_size = line.cross_size
    for child in line.items {
      let child_style = tree.nodes[child.node].style
      let target_cross = if !fx_rect_cross_start(child.margin_is_auto, dir) &&
        !fx_rect_cross_end(child.margin_is_auto, dir) &&
        child.align_self is ItemsStretch &&
        fx_size_cross(child_style.size, dir) is DimAuto {
        // 这里的上限不看经宽高比换算的：浏览器都这样。只用到交叉轴上的那一维
        // （`fx_opt_size_add(fx_resolve_size(max_size, node_inner_size), fx_size_opts(box_sizing_adjustment))`）
        let box_sizing_adjustment_cross = if child_style.box_sizing
          is ContentBox {
          let padding = @util.resolve_rect_width_basis(
            child_style.padding,
            fx_parent_available(constants.node_inner_size),
          )
          let border = @util.resolve_rect_width_basis(
            child_style.border,
            fx_parent_available(constants.node_inner_size),
          )
          fx_size_cross(fx_rect_sum_axes(fx_rect_add(padding, border)), dir)
        } else {
          0.0
        }
        let max_cross_ignoring_aspect_ratio = opt_add_f(
          resolve_dimension_opt(
            fx_size_cross(child_style.max_size, dir),
            fx_size_cross(constants.node_inner_size, dir),
          ),
          box_sizing_adjustment_cross,
        )
        fx_clamp(
          fx_maxf(line_cross_size - fx_rect_cross_sum(child.margin, dir), 0.0),
          fx_size_cross(child.min_size, dir),
          max_cross_ignoring_aspect_ratio,
        )
      } else {
        child.hyp_inner_cross(dir)
      }
      child.set_target_cross(dir, target_cross)
      child.set_outer_target_cross(
        dir,
        target_cross + fx_rect_cross_sum(child.margin, dir),
      )
    }
  }
}
