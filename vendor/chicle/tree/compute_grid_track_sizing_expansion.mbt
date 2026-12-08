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
/// 11.6 最大化轨道：把确定的空闲空间分给增长上限有限的轨道，最多到上限
/// （Taffy `maximise_tracks`）
fn grid_maximise_tracks(
  axis_tracks : Array[GridTrack],
  axis_available_grid_space : AvailableSpace,
) -> Unit {
  let mut used_space = 0.0
  for track in axis_tracks {
    used_space += track.base_size
  }
  let free_space = grid_free_space(axis_available_grid_space, used_space)
  if free_space == grid_infinity() {
    for track in axis_tracks {
      track.base_size = track.growth_limit
    }
  } else if free_space > 0.0 {
    let range = (0, axis_tracks.length())
    ignore(
      grid_distribute_space_up_to_limit_values(
        free_space,
        axis_tracks,
        range,
        fn(track) { track.base_size },
        fn(track) { track.fit_content_limited_growth_limit() },
      ),
    )
    for track in axis_tracks {
      track.base_size += track.item_incurred_increase
      track.item_incurred_increase = 0.0
    }
  }
}

///|
/// 最大化轨道用的简化分法：每条轨道平分，记到 `item_incurred_increase` 里
fn grid_distribute_space_up_to_limit_values(
  space_to_distribute : Double,
  tracks : Array[GridTrack],
  range : (Int32, Int32),
  affected_property : (GridTrack) -> Double,
  limit : (GridTrack) -> Double,
) -> Double {
  let max_iterations = range.1 - range.0 + 1
  let mut space_to_distribute = space_to_distribute
  for _ in 0..<max_iterations {
    if space_to_distribute <= 0.01 {
      break
    }
    let mut growable = 0
    for i in range.0..<range.1 {
      let track = tracks[i]
      if affected_property(track) + track.item_incurred_increase < limit(track) {
        growable += 1
      }
    }
    if growable == 0 {
      break
    }
    let mut min_increase_limit = grid_infinity()
    for i in range.0..<range.1 {
      let track = tracks[i]
      if affected_property(track) + track.item_incurred_increase < limit(track) {
        let candidate = limit(track) -
          affected_property(track) -
          track.item_incurred_increase
        if candidate < min_increase_limit {
          min_increase_limit = candidate
        }
      }
    }
    let iteration_item_incurred_increase = @util.min_double(
      min_increase_limit,
      space_to_distribute / growable.to_double(),
    )
    for i in range.0..<range.1 {
      let track = tracks[i]
      let increase = iteration_item_incurred_increase
      if increase > 0.0 &&
        affected_property(track) + track.item_incurred_increase + increase <=
        limit(track) + 0.01 {
        track.item_incurred_increase += increase
        space_to_distribute -= increase
      }
    }
  }
  space_to_distribute
}

///|
/// 11.7 展开弹性轨道：不超出可用空间的前提下，给每 fr 最大的尺寸
/// （Taffy `expand_flexible_tracks`）
fn[C] grid_expand_flexible_tracks(
  view : ChicleView[C],
  axis : AbstractAxis,
  axis_tracks : Array[GridTrack],
  other_axis_tracks : Array[GridTrack],
  items : Array[GridItem],
  axis_min_size : Double?,
  axis_max_size : Double?,
  axis_available_space_for_expansion : AvailableSpace,
  inner_node_size : Size[Double?],
  get_track_size_estimate : (GridTrack, Double?) -> Double?,
) -> Unit raise ChicleError {
  // 先算出每 fr 用多少（used flex fraction）
  let flex_fraction = match axis_available_space_for_expansion {
    // 空闲空间是 0 就是 0；是确定的长度时，拿全部轨道和可用空间算
    AvailDefinite(available_space) => {
      let mut used_space = 0.0
      for track in axis_tracks {
        used_space += track.base_size
      }
      let free_space = available_space - used_space
      if free_space <= 0.0 {
        0.0
      } else {
        grid_find_size_of_fr(
          axis_tracks,
          (0, axis_tracks.length()),
          available_space,
        )
      }
    }
    // 容器在最小内容约束下：每 fr 是 0
    AvailMinContent => 0.0
    // 空闲空间不确定：取下面两个里最大的
    AvailMaxContent => {
      let mut from_tracks = 0.0
      for track in axis_tracks {
        if grid_max_is_flexible(track.max_track_sizing_function) {
          let flex_factor = track.flex_factor()
          // 弹性轨道的弹性系数大于 1 时是基础尺寸除以弹性系数，不然是基础尺寸
          let candidate = if flex_factor > 1.0 {
            track.base_size / flex_factor
          } else {
            track.base_size
          }
          if candidate > from_tracks {
            from_tracks = candidate
          }
        }
      }
      // 每个跨到弹性轨道的网格项：拿它跨过的轨道和它的最大内容贡献算
      let sizer : GridIntrinsicSizer[C] = {
        view,
        axis,
        inner_node_size,
        get_track_size_estimate,
      }
      let mut from_items = 0.0
      for item in items {
        if !item.crosses_flexible_track(axis) {
          continue
        }
        let max_content_contribution = sizer.max_content_contribution(
          item, axis_tracks, other_axis_tracks,
        )
        let range = item.track_range(axis)
        let candidate = grid_find_size_of_fr(
          axis_tracks, range, max_content_contribution,
        )
        if candidate > from_items {
          from_items = candidate
        }
      }
      let flex_fraction = @util.max_double(from_tracks, from_items)
      // 这样算出来的网格比容器的最小尺寸小（或者比最大尺寸大）的话，把最小（最大）
      // 尺寸当作确定的空闲空间重算一遍（最小尺寸优先）
      let mut hypothetical_grid_size = 0.0
      for track in axis_tracks {
        if grid_max_is_flexible(track.max_track_sizing_function) {
          hypothetical_grid_size += @util.max_double(
            track.base_size,
            grid_max_flex_factor(track.max_track_sizing_function) *
            flex_fraction,
          )
        } else {
          hypothetical_grid_size += track.base_size
        }
      }
      let axis_min = axis_min_size.unwrap_or(0.0)
      let axis_max = axis_max_size.unwrap_or(grid_infinity())
      if hypothetical_grid_size < axis_min {
        grid_find_size_of_fr(axis_tracks, (0, axis_tracks.length()), axis_min)
      } else if hypothetical_grid_size > axis_max {
        grid_find_size_of_fr(axis_tracks, (0, axis_tracks.length()), axis_max)
      } else {
        flex_fraction
      }
    }
  }
  // 弹性系数乘以每 fr 的尺寸比基础尺寸大的轨道，基础尺寸设成那个乘积
  for track in axis_tracks {
    if grid_max_is_flexible(track.max_track_sizing_function) {
      track.base_size = @util.max_double(
        track.base_size,
        grid_max_flex_factor(track.max_track_sizing_function) * flex_fraction,
      )
    }
  }
}

///|
fn grid_max_is_flexible(f : MaxTrackSizingFunction) -> Bool {
  f is MaxTrackFraction(_)
}

///|
/// 11.7.1 算每 fr 用多少：不超出 `space_to_fill` 的前提下 fr 能取到的最大尺寸
/// （Taffy `find_size_of_fr`）。弹性系数乘以每 fr 的尺寸不到基础尺寸的弹性轨道，
/// 这一轮当作不弹性的，重算；每轮至少多一条，所以最多轨道数加一轮
fn grid_find_size_of_fr(
  tracks : Array[GridTrack],
  range : (Int32, Int32),
  space_to_fill : Double,
) -> Double {
  // 没有空间可分时直接返回，不然后面的循环停不下来
  if space_to_fill == 0.0 {
    return 0.0
  }
  let mut hypothetical_fr_size = grid_infinity()
  let mut previous_iter_hypothetical_fr_size = grid_infinity()
  let max_iterations = range.1 - range.0 + 1
  for _ in 0..<max_iterations {
    // 不弹性的轨道的基础尺寸之和，和还按弹性算的轨道的弹性系数之和（不到 1 按 1 算）
    let mut used_space = 0.0
    let mut naive_flex_factor_sum = 0.0
    for i in range.0..<range.1 {
      let track = tracks[i]
      if grid_max_is_flexible(track.max_track_sizing_function) &&
        grid_max_flex_factor(track.max_track_sizing_function) *
        hypothetical_fr_size >=
        track.base_size {
        naive_flex_factor_sum += grid_max_flex_factor(
          track.max_track_sizing_function,
        )
      } else {
        used_space += track.base_size
      }
    }
    let leftover_space = space_to_fill - used_space
    let flex_factor = @util.max_double(naive_flex_factor_sum, 1.0)
    previous_iter_hypothetical_fr_size = hypothetical_fr_size
    hypothetical_fr_size = leftover_space / flex_factor
    // 弹性系数乘以每 fr 的尺寸又不到某条弹性轨道的基础尺寸的话，把这样的轨道当作
    // 不弹性的重来
    let mut is_valid = true
    for i in range.0..<range.1 {
      let track = tracks[i]
      if grid_max_is_flexible(track.max_track_sizing_function) {
        let ff = grid_max_flex_factor(track.max_track_sizing_function)
        if !(ff * hypothetical_fr_size >= track.base_size ||
          ff * previous_iter_hypothetical_fr_size < track.base_size) {
          is_valid = false
        }
      }
    }
    if is_valid {
      break
    }
  }
  hypothetical_fr_size
}

///|
/// 11.8 拉伸 auto 轨道：最大尺寸函数是 auto 的轨道平分剩下的、确定的空闲空间。
/// 空闲空间不确定但容器有最小尺寸时，按最小尺寸算（Taffy `stretch_auto_tracks`）
fn grid_stretch_auto_tracks(
  axis_tracks : Array[GridTrack],
  axis_min_size : Double?,
  axis_available_space_for_expansion : AvailableSpace,
) -> Unit {
  let mut num_auto_tracks = 0
  for track in axis_tracks {
    if grid_max_is_auto(track.max_track_sizing_function) {
      num_auto_tracks += 1
    }
  }
  if num_auto_tracks == 0 {
    return
  }
  let mut used_space = 0.0
  for track in axis_tracks {
    used_space += track.base_size
  }
  let free_space = match axis_available_space_for_expansion {
    AvailDefinite(_) =>
      grid_free_space(axis_available_space_for_expansion, used_space)
    AvailMinContent | AvailMaxContent =>
      match axis_min_size {
        Some(size) => size - used_space
        None => 0.0
      }
  }
  if free_space > 0.0 {
    let extra_space_per_auto_track = free_space / num_auto_tracks.to_double()
    for track in axis_tracks {
      if grid_max_is_auto(track.max_track_sizing_function) {
        track.base_size += extra_space_per_auto_track
      }
    }
  }
}
