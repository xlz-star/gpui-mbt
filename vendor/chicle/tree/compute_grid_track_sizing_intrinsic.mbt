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
/// 分配的是最小尺寸的空间还是最大尺寸的空间。超出上限以后怎么分看这个
/// https://www.w3.org/TR/css-grid-1/#extra-space
priv enum GridIntrinsicContributionType {
  GridIntrinsicContributionMinimum
  GridIntrinsicContributionMaximum
}

///|
/// 11.5 按内容定轨道尺寸（Taffy `resolve_intrinsic_track_sizes`）。网格项按跨度从小
/// 到大处理，跨到弹性轨道的放在最后一起处理
fn[C] grid_resolve_intrinsic_track_sizes(
  view : ChicleView[C],
  axis : AbstractAxis,
  axis_tracks : Array[GridTrack],
  other_axis_tracks : Array[GridTrack],
  items : Array[GridItem],
  axis_available_grid_space : AvailableSpace,
  inner_node_size : Size[Double?],
  get_track_size_estimate : (GridTrack, Double?) -> Double?,
) -> Unit raise ChicleError {
  // 第 2 步：先处理不跨弹性轨道的，按跨度排好；跨弹性轨道的挪到最后
  let item_count = items.length()
  let front : Array[Int32] = []
  let back : Array[Int32] = []
  let mut needs_sort = false
  for i in 0..<item_count {
    if items[i].crosses_flexible_track(axis) {
      back.push(i)
    } else {
      needs_sort = items[i].span(axis) > 1 || needs_sort
      front.push(i)
    }
  }
  if needs_sort {
    // 稳定排序：跨度相同的保持原来的顺序
    front.sort_by(fn(a, b) {
      let by_span = items[a].span(axis).compare(items[b].span(axis))
      if by_span != 0 {
        by_span
      } else {
        a.compare(b)
      }
    })
  }
  let order : Array[Int32] = []
  for i in front {
    order.push(i)
  }
  for i in back {
    order.push(i)
  }
  let axis_inner_node_size = grid_size_get(inner_node_size, axis)
  let sizer : GridIntrinsicSizer[C] = {
    view,
    axis,
    inner_node_size,
    get_track_size_estimate,
  }

  // 第 2、3、4 步：2、3 是不跨弹性轨道的，按跨度从小到大，第 2 步是跨度 1 的情形；
  // 4 是跨弹性轨道的，不分跨度一起处理
  let mut index_offset = 0
  let mut current_is_flex = false
  while !(current_is_flex || index_offset >= item_count) {
    let first = items[order[index_offset]]
    let current_span = first.span(axis)
    current_is_flex = first.crosses_flexible_track(axis)
    let next_index_offset = if current_is_flex {
      item_count
    } else {
      let mut found = item_count
      for k in index_offset..<item_count {
        let item = items[order[k]]
        if item.crosses_flexible_track(axis) || item.span(axis) > current_span {
          found = k
          break
        }
      }
      found
    }
    let batch_start = index_offset
    let batch_end = next_index_offset
    index_offset = next_index_offset
    let is_flex = current_is_flex
    let batch_span = first.placement(axis).oz_span()

    if !is_flex && batch_span == 1 {
      // 2. 放进单条轨道的网格项：只看有固有尺寸函数、不是弹性的轨道
      for k in batch_start..<batch_end {
        let item = items[order[k]]
        let track_index = item.placement_indexes(axis).start + 1
        let track = axis_tracks[track_index]
        // 基础尺寸。规范说的是容器在最小、最大内容约束下时用限过的最小内容贡献代替
        // 最小贡献；但浏览器只对不是滚动容器的网格项这么做（overflow:hidden 也算
        // 滚动容器），滚动容器的自动最小尺寸（0）优先
        let not_scroll_container = !grid_overflow_is_scroll_container(
          grid_point_get(item.style.overflow, axis.as_abs_naive()),
        )
        let space : Double? = match track.min_track_sizing_function {
          MinTrackMinContent =>
            Some(
              sizer.min_content_contribution(
                item, axis_tracks, other_axis_tracks,
              ),
            )
          MinTrackMaxContent =>
            Some(
              sizer.max_content_contribution(
                item, axis_tracks, other_axis_tracks,
              ),
            )
          // 容器尺寸还不确定时，百分比的最小尺寸函数当作 auto
          _ if grid_min_behaves_as_auto(
              track.min_track_sizing_function,
              axis_inner_node_size,
            ) =>
            Some(
              match axis_available_grid_space {
                AvailMinContent | AvailMaxContent if not_scroll_container => {
                  let axis_minimum_size = sizer.minimum_contribution(
                    item, axis_tracks, other_axis_tracks,
                  )
                  let axis_min_content_size = sizer.min_content_contribution(
                    item, axis_tracks, other_axis_tracks,
                  )
                  let limit = track.max_track_sizing_function.definite_limit(
                    axis_inner_node_size,
                  )
                  @util.max_double(
                    grid_num_min_opt(axis_min_content_size, limit),
                    axis_minimum_size,
                  )
                }
                _ =>
                  sizer.minimum_contribution(
                    item, axis_tracks, other_axis_tracks,
                  )
              },
            )
          // 不是固有尺寸函数，不变
          _ => None
        }
        let new_base_size = match space {
          Some(space) => @util.max_double(track.base_size, space)
          None => track.base_size
        }
        axis_tracks[track_index].base_size = new_base_size

        // 增长上限。算贡献要问子节点，用到时才算。有固有尺寸函数的轨道里每个
        // 网格项的最小内容贡献都算：之后判断要不要重算尺寸就是拿它比的
        let track = axis_tracks[track_index]
        let max_track_sizing_function = track.max_track_sizing_function
        let fit_content_limit = track.fit_content_limit
        let min_content_contribution : Double? = if track.has_intrinsic_sizing_function() {
          Some(
            sizer.min_content_contribution(item, axis_tracks, other_axis_tracks),
          )
        } else {
          None
        }
        let planned_increase : Double? = if grid_max_is_fit_content(
            max_track_sizing_function,
          ) {
          // 增长上限至少是 `fit-content` 限过的最大内容贡献
          let max_content_contribution = @util.min_double(
            sizer.max_content_contribution(item, axis_tracks, other_axis_tracks),
            fit_content_limit,
          )
          // 不是滚动容器的话，至少是最大内容贡献和最小内容贡献里大的那个
          match min_content_contribution {
            Some(min_content_contribution) =>
              if !grid_overflow_is_scroll_container(
                  grid_point_get(item.style.overflow, axis.as_abs_naive()),
                ) {
                Some(
                  @util.max_double(
                    min_content_contribution, max_content_contribution,
                  ),
                )
              } else {
                Some(max_content_contribution)
              }
            None => Some(max_content_contribution)
          }
        } else if max_track_sizing_function.is_max_content_alike() ||
          (
            max_track_sizing_function.uses_percentage() &&
            axis_inner_node_size is None
          ) {
          // 容器尺寸还不确定时，百分比的最大尺寸函数当作 auto（同 Chrome）
          Some(
            sizer.max_content_contribution(item, axis_tracks, other_axis_tracks),
          )
        } else if max_track_sizing_function.is_intrinsic() {
          min_content_contribution
        } else {
          None
        }
        match planned_increase {
          Some(planned_increase) =>
            track.growth_limit_planned_increase = @util.max_double(
              track.growth_limit_planned_increase,
              planned_increase,
            )
          None => ()
        }
      }
      for track in axis_tracks {
        if track.growth_limit_planned_increase > 0.0 {
          track.growth_limit = if track.growth_limit == grid_infinity() {
            track.growth_limit_planned_increase
          } else {
            @util.max_double(
              track.growth_limit,
              track.growth_limit_planned_increase,
            )
          }
        }
        track.infinitely_growable = false
        track.growth_limit_planned_increase = 0.0
        if track.growth_limit < track.base_size {
          track.growth_limit = track.base_size
        }
      }
      continue
    }

    // 1. 固有尺寸的最小值：跨了最小尺寸函数是固有尺寸的轨道的网格项，把它们的
    // 最小贡献需要的空间分下去
    for k in batch_start..<batch_end {
      let item = items[order[k]]
      if !item.crosses_intrinsic_track(axis) {
        continue
      }
      let range = item.track_range(axis)
      // 同上，浏览器只对不是滚动容器的网格项用限过的最小内容贡献
      let not_scroll_container = !grid_overflow_is_scroll_container(
        grid_point_get(item.style.overflow, axis.as_abs_naive()),
      )
      let space = match axis_available_grid_space {
        AvailMinContent | AvailMaxContent if not_scroll_container => {
          let axis_minimum_size = sizer.minimum_contribution(
            item, axis_tracks, other_axis_tracks,
          )
          let axis_min_content_size = sizer.min_content_contribution(
            item, axis_tracks, other_axis_tracks,
          )
          let limit = item.spanned_track_limit(
            axis, axis_tracks, axis_inner_node_size,
          )
          let limited_min_content = @util.max_double(
            grid_num_min_opt(axis_min_content_size, limit),
            axis_minimum_size,
          )
          // 跨弹性轨道时，按内容来的贡献只按跨过的弹性系数之和（最多 1）的比例分给
          // 弹性轨道：比例用在不弹性的轨道之外的空间上，最小贡献是下限
          if is_flex {
            let inflexible_sizes = grid_inflexible_track_sizes(
              axis_tracks, range,
            )
            let scale = @util.min_double(
              grid_crossed_flex_factor_sum(axis_tracks, range),
              1.0,
            )
            let excess = @util.max_double(
              limited_min_content - inflexible_sizes,
              0.0,
            )
            @util.max_double(
              axis_minimum_size,
              inflexible_sizes + excess * scale,
            )
          } else {
            limited_min_content
          }
        }
        _ => sizer.minimum_contribution(item, axis_tracks, other_axis_tracks)
      }
      if space > 0.0 {
        grid_distribute_item_space_to_base_size(
          is_flex,
          space,
          axis_tracks,
          range,
          axis_inner_node_size,
          GridBaseStepIntrinsicMinimum,
          GridIntrinsicContributionMinimum,
        )
      }
    }
    grid_flush_planned_base_size_increases(axis_tracks)

    // 2. 内容最小值：最小尺寸函数是 min-content 或者 max-content 的轨道，按这些
    // 网格项的最小内容贡献长
    for k in batch_start..<batch_end {
      let item = items[order[k]]
      let range = item.track_range(axis)
      if !grid_range_has_track(axis_tracks, range, fn(track) {
          grid_min_is_min_or_max_content(track.min_track_sizing_function)
        }) {
        continue
      }
      let space = sizer.min_content_contribution(
        item, axis_tracks, other_axis_tracks,
      )
      if space > 0.0 {
        grid_distribute_item_space_to_base_size(
          is_flex,
          space,
          axis_tracks,
          range,
          axis_inner_node_size,
          GridBaseStepMinOrMaxContentMinimum,
          GridIntrinsicContributionMinimum,
        )
      }
    }
    grid_flush_planned_base_size_increases(axis_tracks)

    // 3. 最大内容最小值：容器在最大内容约束下时，最小尺寸函数是 auto 或者
    // max-content 的轨道按这些网格项限过的最大内容贡献长
    if axis_available_grid_space is AvailMaxContent {
      for k in batch_start..<batch_end {
        let item = items[order[k]]
        let range = item.track_range(axis)
        // 最小尺寸函数是 auto、最大尺寸函数不是 min-content 的轨道，或者最小尺寸
        // 函数是 max-content 的轨道
        let hits_max_content_min = grid_range_has_track(axis_tracks, range, fn(
          track,
        ) {
          grid_min_is_max_content(track.min_track_sizing_function)
        })
        let hits_auto_min = grid_range_has_track(axis_tracks, range, fn(track) {
          grid_min_is_auto(track.min_track_sizing_function) &&
          !grid_max_is_min_content(track.max_track_sizing_function)
        })
        if !(hits_max_content_min || hits_auto_min) {
          continue
        }
        let axis_max_content_size = sizer.max_content_contribution(
          item, axis_tracks, other_axis_tracks,
        )
        let limit = item.spanned_track_limit(
          axis, axis_tracks, axis_inner_node_size,
        )
        let mut space = grid_num_min_opt(axis_max_content_size, limit)
        if is_flex {
          // 同上，按弹性系数的比例算；从不弹性的轨道的尺寸算起，不和上一步叠加
          let inflexible_sizes = grid_inflexible_track_sizes(axis_tracks, range)
          let scale = @util.min_double(
            grid_crossed_flex_factor_sum(axis_tracks, range),
            1.0,
          )
          space = inflexible_sizes +
            @util.max_double(space - inflexible_sizes, 0.0) * scale
        }
        if space > 0.0 {
          // 跨过的轨道里有最小尺寸函数是 max-content 的，只分给那些轨道；不然分给
          // 最小尺寸函数是 auto 的轨道（规范没说优先 max-content，但 Chrome 和
          // Firefox 都这么做）
          // https://www.w3.org/TR/css-grid-1/#track-size-max-content-min
          if hits_max_content_min {
            grid_distribute_item_space_to_base_size(
              is_flex,
              space,
              axis_tracks,
              range,
              axis_inner_node_size,
              GridBaseStepMaxContentMinimum,
              GridIntrinsicContributionMaximum,
            )
          } else {
            grid_distribute_item_space_to_base_size(
              is_flex,
              space,
              axis_tracks,
              range,
              axis_inner_node_size,
              GridBaseStepAutoMinimum,
              GridIntrinsicContributionMaximum,
            )
          }
        }
      }
      grid_flush_planned_base_size_increases(axis_tracks)
    }

    // 不管什么约束，最小尺寸函数是 max-content 的轨道按这些网格项的最大内容贡献长
    for k in batch_start..<batch_end {
      let item = items[order[k]]
      let range = item.track_range(axis)
      if !grid_range_has_track(axis_tracks, range, fn(track) {
          grid_min_is_max_content(track.min_track_sizing_function)
        }) {
        continue
      }
      let space = sizer.max_content_contribution(
        item, axis_tracks, other_axis_tracks,
      )
      if space > 0.0 {
        grid_distribute_item_space_to_base_size(
          is_flex,
          space,
          axis_tracks,
          range,
          axis_inner_node_size,
          GridBaseStepMaxContentMinimum,
          GridIntrinsicContributionMaximum,
        )
      }
    }
    grid_flush_planned_base_size_increases(axis_tracks)

    // 4. 增长上限小于基础尺寸的，抬到基础尺寸
    for track in axis_tracks {
      if track.growth_limit < track.base_size {
        track.growth_limit = track.base_size
      }
    }

    // 弹性轨道的最大尺寸函数是弹性的，没有固有尺寸的最大尺寸函数，下面两步不用做
    if !is_flex {
      // 5. 固有尺寸的最大值：最大尺寸函数是固有尺寸的轨道，按这些网格项的最小
      // 内容贡献长增长上限
      for k in batch_start..<batch_end {
        let item = items[order[k]]
        let range = item.track_range(axis)
        if !grid_range_has_track(axis_tracks, range, fn(track) {
            !grid_max_has_definite_value(
              track.max_track_sizing_function,
              axis_inner_node_size,
            )
          }) {
          continue
        }
        let space = sizer.min_content_contribution(
          item, axis_tracks, other_axis_tracks,
        )
        if space > 0.0 {
          grid_distribute_item_space_to_growth_limit(
            space,
            axis_tracks,
            range,
            axis_inner_node_size,
            GridGrowthStepIntrinsicMaximum,
          )
        }
      }
      // 这一步里增长上限从无穷大变成有限的轨道，下一步当作可以无限增长
      grid_flush_planned_growth_limit_increases(axis_tracks, true)

      // 6. 最大内容的最大值：最大尺寸函数是 max-content 的轨道按这些网格项的最大
      // 内容贡献长增长上限，`fit-content()` 的轨道不超过它的上限
      for k in batch_start..<batch_end {
        let item = items[order[k]]
        let range = item.track_range(axis)
        if !grid_range_has_track(axis_tracks, range, fn(track) {
            track.max_track_sizing_function.is_max_content_alike() ||
            (
              track.max_track_sizing_function.uses_percentage() &&
              axis_inner_node_size is None
            )
          }) {
          continue
        }
        let space = sizer.max_content_contribution(
          item, axis_tracks, other_axis_tracks,
        )
        if space > 0.0 {
          grid_distribute_item_space_to_growth_limit(
            space,
            axis_tracks,
            range,
            axis_inner_node_size,
            GridGrowthStepMaxContentMaximum,
          )
        }
      }
      grid_flush_planned_growth_limit_increases(axis_tracks, false)
    }
  }

  // 第 5 步：增长上限还是无穷大的（没有网格项放进去，或者是弹性轨道），设成基础
  // 尺寸。这样下一步“最大化轨道”才不会动弹性轨道
  for track in axis_tracks {
    if track.growth_limit == grid_infinity() {
      track.growth_limit = track.base_size
    }
  }
}

///|
/// `value` 比 `limit` 大时限到 `limit`，没有上限时不变
fn grid_num_min_opt(value : Double, limit : Double?) -> Double {
  match limit {
    Some(limit) => @util.min_double(value, limit)
    None => value
  }
}

///|
/// 范围里不弹性的轨道（含间距）的基础尺寸之和
fn grid_inflexible_track_sizes(
  tracks : Array[GridTrack],
  range : (Int32, Int32),
) -> Double {
  let mut sum = 0.0
  for i in range.0..<range.1 {
    let track = tracks[i]
    if !track.is_flexible() {
      sum += track.base_size
    }
  }
  sum
}

///|
fn grid_range_has_track(
  tracks : Array[GridTrack],
  range : (Int32, Int32),
  predicate : (GridTrack) -> Bool,
) -> Bool {
  for i in range.0..<range.1 {
    if predicate(tracks[i]) {
      return true
    }
  }
  false
}

///|
fn grid_flush_planned_base_size_increases(tracks : Array[GridTrack]) -> Unit {
  for track in tracks {
    track.base_size += track.base_size_planned_increase
    track.base_size_planned_increase = 0.0
  }
}

///|
/// 把计划的增长增量加到增长上限上，清零；这一步里增长的轨道按 `set_infinitely_growable`
/// 标成可以无限增长（为下一步做准备），其余的取消标记
fn grid_flush_planned_growth_limit_increases(
  tracks : Array[GridTrack],
  set_infinitely_growable : Bool,
) -> Unit {
  for track in tracks {
    if track.growth_limit_planned_increase > 0.0 {
      track.growth_limit = if track.growth_limit == grid_infinity() {
        track.base_size + track.growth_limit_planned_increase
      } else {
        track.growth_limit + track.growth_limit_planned_increase
      }
      track.infinitely_growable = set_infinitely_growable
    } else {
      track.infinitely_growable = false
    }
    track.growth_limit_planned_increase = 0.0
  }
}

///|
/// 分基础尺寸的空间时，哪些轨道受影响、上限是多少（Taffy 里传进来的两个闭包）
priv enum GridBaseStep {
  /// 固有尺寸的最小值：最小尺寸函数不是定值的轨道，上限是增长上限
  GridBaseStepIntrinsicMinimum
  /// 内容最小值：最小尺寸函数是 min-content 或者 max-content 的轨道，上限是增长上限
  GridBaseStepMinOrMaxContentMinimum
  /// 最大内容最小值：最小尺寸函数是 max-content 的轨道，不设上限
  GridBaseStepMaxContentMinimum
  /// 最大内容最小值：最小尺寸函数是 auto 的轨道，上限是 `fit-content` 限过的增长上限
  GridBaseStepAutoMinimum
  /// 只用来当“超过上限接着分”的筛选：最大尺寸函数是固有尺寸的轨道
  GridBaseStepIntrinsicMaximum
  /// 只用来当“超过上限接着分”的筛选：最大尺寸函数是 max-content 或者 `fit-content()` 的轨道
  GridBaseStepMaxOrFitContentMaximum
}

///|
fn grid_base_step_limit(step : GridBaseStep, track : GridTrack) -> Double {
  match step {
    GridBaseStepMaxContentMinimum => grid_infinity()
    GridBaseStepAutoMinimum => track.fit_content_limited_growth_limit()
    _ => track.growth_limit
  }
}

///|
/// 11.5.1 把一个网格项的空间分到它跨过的轨道的基础尺寸上
/// https://www.w3.org/TR/css-grid-1/#extra-space。跨弹性轨道的网格项只分给弹性的轨道：
/// 它们的弹性系数之和大于 0 时按弹性系数的比例分，不然平分
/// （Taffy `distribute_item_space_to_base_size`）
fn grid_distribute_item_space_to_base_size(
  is_flex : Bool,
  space : Double,
  tracks : Array[GridTrack],
  range : (Int32, Int32),
  axis_inner_node_size : Double?,
  step : GridBaseStep,
  intrinsic_contribution_type : GridIntrinsicContributionType,
) -> Unit {
  if !is_flex {
    grid_distribute_item_space_to_base_size_inner(
      space, tracks, range, step, axis_inner_node_size, false, false, intrinsic_contribution_type,
    )
    return
  }
  let mut flex_factor_sum = 0.0
  for i in range.0..<range.1 {
    let track = tracks[i]
    if grid_track_is_affected(track, step, axis_inner_node_size, true) {
      flex_factor_sum += track.flex_factor()
    }
  }
  grid_distribute_item_space_to_base_size_inner(
    space,
    tracks,
    range,
    step,
    axis_inner_node_size,
    true,
    flex_factor_sum > 0.0,
    intrinsic_contribution_type,
  )
}

///|
/// `flex_only` 为真时只分给弹性的轨道；`by_flex_factor` 为真时按弹性系数的比例分，
/// 不然平分
fn grid_distribute_item_space_to_base_size_inner(
  space : Double,
  tracks : Array[GridTrack],
  range : (Int32, Int32),
  step : GridBaseStep,
  axis_inner_node_size : Double?,
  flex_only : Bool,
  by_flex_factor : Bool,
  intrinsic_contribution_type : GridIntrinsicContributionType,
) -> Unit {
  let is_affected = fn(track : GridTrack) -> Bool {
    grid_track_is_affected(track, step, axis_inner_node_size, flex_only)
  }
  // 没有空间可分，或者没有受影响的轨道，就不分
  let mut any_affected = false
  for i in range.0..<range.1 {
    if is_affected(tracks[i]) {
      any_affected = true
    }
  }
  if space == 0.0 || !any_affected {
    return
  }
  // 1. 要分的空间
  let mut track_sizes = 0.0
  for i in range.0..<range.1 {
    track_sizes += tracks[i].base_size
  }
  let extra_space = @util.max_double(space - track_sizes, 0.0)
  // 2. 分到各条轨道的上限为止
  let extra_space = grid_distribute_space_up_to_limits(
    extra_space,
    tracks,
    range,
    step,
    step,
    false,
    axis_inner_node_size,
    flex_only,
    by_flex_factor,
    GridLimitBaseStep,
  )
  // 3. 还有剩的，不管增长上限接着分。分最小贡献、最小内容贡献时，接着分给受影响的
  // 轨道里最大尺寸函数也是固有尺寸的；分最大内容贡献时，是最大尺寸函数为
  // max-content 或者 `fit-content()` 的。没有这样的轨道就分给所有受影响的轨道
  if extra_space > 0.000001 {
    let beyond : GridBaseStep = match intrinsic_contribution_type {
      GridIntrinsicContributionMinimum => GridBaseStepIntrinsicMaximum
      GridIntrinsicContributionMaximum => GridBaseStepMaxOrFitContentMaximum
    }
    let mut number_of_tracks = 0
    for i in range.0..<range.1 {
      let track = tracks[i]
      if is_affected(track) &&
        grid_track_is_affected(track, beyond, axis_inner_node_size, flex_only) {
        number_of_tracks += 1
      }
    }
    let use_second_filter = number_of_tracks != 0
    let second = if use_second_filter { beyond } else { step }
    // 超过上限分的时候增长上限不管了，但 `fit-content()` 的上限还管用
    ignore(
      grid_distribute_space_up_to_limits(
        extra_space,
        tracks,
        range,
        step,
        second,
        use_second_filter,
        axis_inner_node_size,
        flex_only,
        by_flex_factor,
        GridLimitFitContent,
      ),
    )
  }
  // 4. 每条受影响的轨道，这次分到的比自己计划的长还多的话，记到计划里
  for i in range.0..<range.1 {
    let track = tracks[i]
    if track.item_incurred_increase > track.base_size_planned_increase {
      track.base_size_planned_increase = track.item_incurred_increase
    }
    track.item_incurred_increase = 0.0
  }
}

///|
/// 轨道在这个分法里受不受影响。`flex_only` 为真时还要求它是弹性轨道
fn grid_track_is_affected(
  track : GridTrack,
  step : GridBaseStep,
  axis_inner_node_size : Double?,
  flex_only : Bool,
) -> Bool {
  let affected = match step {
    GridBaseStepIntrinsicMinimum =>
      !grid_min_has_definite_value(
        track.min_track_sizing_function,
        axis_inner_node_size,
      )
    GridBaseStepMinOrMaxContentMinimum =>
      grid_min_is_min_or_max_content(track.min_track_sizing_function)
    GridBaseStepMaxContentMinimum =>
      grid_min_is_max_content(track.min_track_sizing_function)
    GridBaseStepAutoMinimum =>
      grid_min_is_auto(track.min_track_sizing_function) &&
      !grid_max_is_min_content(track.max_track_sizing_function)
    GridBaseStepIntrinsicMaximum =>
      track.max_track_sizing_function.is_intrinsic()
    GridBaseStepMaxOrFitContentMaximum =>
      grid_max_is_max_or_fit_content(track.max_track_sizing_function)
  }
  if flex_only {
    track.is_flexible() && affected
  } else {
    affected
  }
}

///|
fn grid_track_proportion(track : GridTrack, by_flex_factor : Bool) -> Double {
  if by_flex_factor {
    track.flex_factor()
  } else {
    1.0
  }
}

///|
/// 分到上限为止时，上限是什么
priv enum GridLimit {
  /// 按分法定的上限：一般是增长上限
  GridLimitBaseStep
  /// `fit-content()` 的上限
  GridLimitFitContent
}

///|
fn grid_limit_value(
  limit : GridLimit,
  step : GridBaseStep,
  track : GridTrack,
) -> Double {
  match limit {
    GridLimitFitContent => track.fit_content_limit
    GridLimitBaseStep => grid_base_step_limit(step, track)
  }
}

///|
/// 把空间平分（或者按弹性系数的比例分）给受影响的轨道的基础尺寸，每条轨道最多长到
/// 上限；返回没分完的空间（Taffy `distribute_space_up_to_limits`）。
/// `use_second_filter` 为真时还要求轨道受 `second` 这一步影响
fn grid_distribute_space_up_to_limits(
  space_to_distribute : Double,
  tracks : Array[GridTrack],
  range : (Int32, Int32),
  step : GridBaseStep,
  second : GridBaseStep,
  use_second_filter : Bool,
  axis_inner_node_size : Double?,
  flex_only : Bool,
  by_flex_factor : Bool,
  limit : GridLimit,
) -> Double {
  let is_affected = fn(track : GridTrack) -> Bool {
    grid_track_is_affected(track, step, axis_inner_node_size, flex_only) &&
    (
      !use_second_filter ||
      grid_track_is_affected(track, second, axis_inner_node_size, flex_only)
    )
  }
  // 每一轮至少有一条轨道长到上限，所以最多轨道数加一轮
  let max_iterations = range.1 - range.0 + 1
  let mut space_to_distribute = space_to_distribute
  for _ in 0..<max_iterations {
    if space_to_distribute <= 0.01 {
      break
    }
    // 还能长的轨道的份数之和
    let mut proportion_sum = 0.0
    for i in range.0..<range.1 {
      let track = tracks[i]
      if is_affected(track) &&
        track.base_size + track.item_incurred_increase <
        grid_limit_value(limit, step, track) {
        proportion_sum += grid_track_proportion(track, by_flex_factor)
      }
    }
    if proportion_sum == 0.0 {
      break
    }
    // 这一轮每份能长多少：先到上限的那条说了算
    let mut min_increase_limit = grid_infinity()
    for i in range.0..<range.1 {
      let track = tracks[i]
      if is_affected(track) &&
        track.base_size + track.item_incurred_increase <
        grid_limit_value(limit, step, track) {
        let candidate = grid_limit_value(limit, step, track) -
          track.base_size -
          track.item_incurred_increase
        let candidate = candidate / grid_track_proportion(track, by_flex_factor)
        if candidate < min_increase_limit {
          min_increase_limit = candidate
        }
      }
    }
    let iteration_item_incurred_increase = @util.min_double(
      min_increase_limit,
      space_to_distribute / proportion_sum,
    )
    for i in range.0..<range.1 {
      let track = tracks[i]
      if is_affected(track) {
        let increase = iteration_item_incurred_increase *
          grid_track_proportion(track, by_flex_factor)
        if increase > 0.0 &&
          track.base_size + track.item_incurred_increase + increase <=
          grid_limit_value(limit, step, track) + 0.01 {
          track.item_incurred_increase += increase
          space_to_distribute -= increase
        }
      }
    }
  }
  space_to_distribute
}

///|
/// 增长上限的分法里哪些轨道受影响
priv enum GridGrowthStep {
  /// 固有尺寸的最大值：最大尺寸函数不是定值的轨道
  GridGrowthStepIntrinsicMaximum
  /// 最大内容的最大值：最大尺寸函数是 max-content 的轨道，或者容器尺寸不确定时的百分比
  GridGrowthStepMaxContentMaximum
}

///|
fn grid_growth_step_is_affected(
  track : GridTrack,
  step : GridGrowthStep,
  axis_inner_node_size : Double?,
) -> Bool {
  match step {
    GridGrowthStepIntrinsicMaximum =>
      !grid_max_has_definite_value(
        track.max_track_sizing_function,
        axis_inner_node_size,
      )
    GridGrowthStepMaxContentMaximum =>
      track.max_track_sizing_function.is_max_content_alike() ||
      (
        track.max_track_sizing_function.uses_percentage() &&
        axis_inner_node_size is None
      )
  }
}

///|
/// 增长上限还是无穷大的轨道，当作“受影响的尺寸”的是它的基础尺寸
fn grid_growth_limit_or_base_size(track : GridTrack) -> Double {
  if track.growth_limit == grid_infinity() {
    track.base_size
  } else {
    track.growth_limit
  }
}

///|
/// 把一个网格项的空间分到它跨过的轨道的增长上限上，是基础尺寸分法的简化版。
/// 返回没分完的空间。`only_infinitely_growable` 为真时只有可以无限增长的轨道
/// （或者增长上限还是无穷大的）才会长
fn grid_distribute_space_up_to_growth_limits(
  space_to_distribute : Double,
  tracks : Array[GridTrack],
  range : (Int32, Int32),
  axis_inner_node_size : Double?,
  step : GridGrowthStep,
  only_infinitely_growable : Bool,
) -> Double {
  let participates = fn(track : GridTrack) -> Bool {
    grid_growth_step_is_affected(track, step, axis_inner_node_size) &&
    (
      !only_infinitely_growable ||
      track.infinitely_growable ||
      track.growth_limit == grid_infinity()
    )
  }
  let max_iterations = range.1 - range.0 + 1
  let mut space_to_distribute = space_to_distribute
  for _ in 0..<max_iterations {
    if space_to_distribute <= 0.01 {
      break
    }
    let mut proportion_sum = 0.0
    for i in range.0..<range.1 {
      let track = tracks[i]
      if participates(track) &&
        grid_growth_limit_or_base_size(track) + track.item_incurred_increase <
        track.fit_content_limit {
        proportion_sum += 1.0
      }
    }
    if proportion_sum == 0.0 {
      break
    }
    let mut min_increase_limit = grid_infinity()
    for i in range.0..<range.1 {
      let track = tracks[i]
      if participates(track) &&
        grid_growth_limit_or_base_size(track) + track.item_incurred_increase <
        track.fit_content_limit {
        let candidate = track.fit_content_limit -
          grid_growth_limit_or_base_size(track) -
          track.item_incurred_increase
        if candidate < min_increase_limit {
          min_increase_limit = candidate
        }
      }
    }
    let iteration_item_incurred_increase = @util.min_double(
      min_increase_limit,
      space_to_distribute / proportion_sum,
    )
    for i in range.0..<range.1 {
      let track = tracks[i]
      if participates(track) {
        let increase = iteration_item_incurred_increase
        if increase > 0.0 &&
          grid_growth_limit_or_base_size(track) +
          track.item_incurred_increase +
          increase <=
          track.fit_content_limit + 0.01 {
          track.item_incurred_increase += increase
          space_to_distribute -= increase
        }
      }
    }
  }
  space_to_distribute
}

///|
/// 把一个网格项的空间分到它跨过的轨道的增长上限上（Taffy
/// `distribute_item_space_to_growth_limit`）。上限是增长上限自己，可以无限增长的
/// 轨道（增长上限还是无穷大的）以上是 `fit-content()` 的上限，没有就是无穷大
fn grid_distribute_item_space_to_growth_limit(
  space : Double,
  tracks : Array[GridTrack],
  range : (Int32, Int32),
  axis_inner_node_size : Double?,
  step : GridGrowthStep,
) -> Unit {
  let mut affected_count = 0
  for i in range.0..<range.1 {
    if grid_growth_step_is_affected(tracks[i], step, axis_inner_node_size) {
      affected_count += 1
    }
  }
  if space == 0.0 || affected_count == 0 {
    return
  }
  // 1. 要分的空间：增长上限是无穷大的轨道按基础尺寸算
  let mut track_sizes = 0.0
  for i in range.0..<range.1 {
    track_sizes += grid_growth_limit_or_base_size(tracks[i])
  }
  let extra_space = @util.max_double(space - track_sizes, 0.0)
  // 2. 分到上限为止：长不到增长上限的轨道这一步分不到
  let extra_space = grid_distribute_space_up_to_growth_limits(
    extra_space, tracks, range, axis_inner_node_size, step, true,
  )
  // 3. 还有剩的，所有受影响的轨道一起分，记到这一轮的增量里
  ignore(
    grid_distribute_space_up_to_growth_limits(
      extra_space, tracks, range, axis_inner_node_size, step, false,
    ),
  )
  // 4. 每条受影响的轨道，这次分到的比自己计划的长还多的话，记到计划里
  for i in range.0..<range.1 {
    let track = tracks[i]
    if track.item_incurred_increase > track.growth_limit_planned_increase {
      track.growth_limit_planned_increase = track.item_incurred_increase
    }
    track.item_incurred_increase = 0.0
  }
}
