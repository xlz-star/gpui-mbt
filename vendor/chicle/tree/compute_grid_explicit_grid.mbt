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
/// `auto-fill` / `auto-fit` 重复几次的算法（Taffy `compute/grid/explicit_grid.rs`）：
/// 容器有确定的尺寸或者最大尺寸时取不溢出的最多重复次数，只有最小尺寸时取刚好
/// 溢出的最少重复次数
priv enum GridAutoRepeatStrategy {
  GridRepeatMaxThatDoNotOverflow
  GridRepeatMinThatDoOverflow
}

///|
/// 显式网格在这条轴上有多少条轨道：返回（`auto-fill` / `auto-fit` 的重复次数，
/// 模板生成的轨道数）。模板为空、有不合法的重复时是 (0, 0)
fn grid_compute_explicit_grid_size_in_axis(
  template : Array[Dimension],
  gap : Dimension,
  auto_fit_container_size : Double?,
  auto_fit_strategy : GridAutoRepeatStrategy,
) -> (Int32, Int32) {
  if template.length() == 0 {
    return (0, 0)
  }
  // 重复里一条轨道都没有，整个模板作废
  for track_def in template {
    match track_def {
      DimRepeat(_, tracks) => if tracks.length() == 0 { return (0, 0) }
      _ => ()
    }
  }
  // 不自动重复的轨道数（重复次数固定的按次数乘）
  let mut non_auto_repeating_track_count = 0
  let mut auto_repetition_count = 0
  let mut all_track_defs_have_fixed_component = true
  for track_def in template {
    match track_def {
      DimRepeat(RepeatCount(count), tracks) =>
        non_auto_repeating_track_count = grid_saturating_add(
          non_auto_repeating_track_count,
          grid_mul_sat(count, tracks.length()),
        )
      DimRepeat(_, tracks) => {
        auto_repetition_count += 1
        for track in tracks {
          if !grid_track_has_fixed_component(track) {
            all_track_defs_have_fixed_component = false
          }
        }
      }
      _ => {
        non_auto_repeating_track_count = grid_saturating_add(
          non_auto_repeating_track_count, 1,
        )
        if !grid_track_has_fixed_component(track_def) {
          all_track_defs_have_fixed_component = false
        }
      }
    }
  }
  let non_auto_repeating_track_count = grid_min_int(
    non_auto_repeating_track_count,
    MAX_GRID_TRACKS,
  )
  // 只能有一个自动重复，而且别的轨道都得有定值，不然整个模板作废
  let template_is_valid = auto_repetition_count == 0 ||
    (auto_repetition_count == 1 && all_track_defs_have_fixed_component)
  if !template_is_valid {
    return (0, 0)
  }
  if auto_repetition_count == 0 {
    return (0, non_auto_repeating_track_count)
  }
  // 找到那个自动重复，顺便数出它前面有几条轨道
  let mut auto_repeat_insertion_point = 0
  let mut repetition_tracks : Array[Dimension] = []
  for track_def in template {
    match track_def {
      DimRepeat(RepeatCount(count), tracks) =>
        auto_repeat_insertion_point = grid_saturating_add(
          auto_repeat_insertion_point,
          grid_mul_sat(count, tracks.length()),
        )
      DimRepeat(_, tracks) => {
        repetition_tracks = tracks
        break
      }
      _ =>
        auto_repeat_insertion_point = grid_saturating_add(
          auto_repeat_insertion_point, 1,
        )
    }
  }
  let repetition_track_count = grid_min_int(repetition_tracks.length(), 32767)
  let num_repetitions = match auto_fit_container_size {
    None => 1
    Some(inner_container_size) => {
      let parent_size : Double? = Some(inner_container_size)
      let non_repeating_track_used_space = grid_non_repeating_used_space(
        template, parent_size,
      )
      let gap_size = grid_resolve_dim(gap, Some(inner_container_size)).unwrap_or(
        0.0,
      )
      let mut per_repetition_track_used_space = 0.0
      for track in repetition_tracks {
        per_repetition_track_used_space += grid_track_definite_value(
          track, parent_size,
        )
      }
      // 第一次重复单独算：它和别的轨道之间有几个间距，取决于别的轨道有几条
      let first_repetition_and_non_repeating_tracks_used_space = non_repeating_track_used_space +
        per_repetition_track_used_space +
        @util.max_double(
          (non_auto_repeating_track_count + repetition_track_count - 1).to_double(),
          0.0,
        ) *
        gap_size
      if first_repetition_and_non_repeating_tracks_used_space >
        inner_container_size {
        1
      } else {
        let per_repetition_gap_used_space = repetition_track_count.to_double() *
          gap_size
        let per_repetition_used_space = per_repetition_track_used_space +
          per_repetition_gap_used_space
        let num_repetition_that_fit = inner_container_size -
          first_repetition_and_non_repeating_tracks_used_space
        let fit = num_repetition_that_fit / per_repetition_used_space
        let floored = if fit.is_nan() { 0.0 } else { fit.floor() }
        match auto_fit_strategy {
          GridRepeatMaxThatDoNotOverflow =>
            grid_saturating_add_u32(floored.to_int())
          GridRepeatMinThatDoOverflow =>
            grid_saturating_add_u32(
              (if fit.is_nan() { 0.0 } else { fit.ceil() }).to_int(),
            )
        }
      }
    }
  }
  // 重复次数夹在上限里，让自动重复前面的轨道都留得住
  // https://www.w3.org/TR/css-grid-1/#overlarge-grids
  let remaining_tracks = grid_max_int(
    MAX_GRID_TRACKS - auto_repeat_insertion_point,
    0,
  )
  let num_repetitions = if remaining_tracks == 0 {
    0
  } else {
    let max_repetitions = (remaining_tracks + repetition_track_count - 1) /
      repetition_track_count
    num_repetitions.clamp(min=1, max=max_repetitions)
  }
  let grid_template_track_count = grid_min_int(
    non_auto_repeating_track_count + repetition_track_count * num_repetitions,
    MAX_GRID_TRACKS,
  )
  (num_repetitions, grid_template_track_count)
}

///|
/// 模板里不自动重复的轨道（固定次数的重复按次数乘）一共占多少尺寸
fn grid_non_repeating_used_space(
  template : Array[Dimension],
  parent_size : Double?,
) -> Double {
  let mut sum = 0.0
  for track_def in template {
    match track_def {
      DimRepeat(RepeatCount(count), tracks) => {
        let mut track_sum = 0.0
        for track in tracks {
          track_sum += grid_track_definite_value(track, parent_size)
        }
        sum += track_sum * count.to_double()
      }
      DimRepeat(_, _) => ()
      _ => sum += grid_track_definite_value(track_def, parent_size)
    }
  }
  sum
}

///|
fn grid_saturating_add(a : Int32, b : Int32) -> Int32 {
  if b > 2147483647 - a {
    2147483647
  } else {
    a + b
  }
}

///|
/// 两个非负整数相乘，超过 u32 上限时停在上限
fn grid_mul_sat(a : Int32, b : Int32) -> Int32 {
  let a = grid_max_int(a, 0)
  if a.to_double() * b.to_double() >= 4294967296.0 {
    2147483647
  } else {
    a * b
  }
}

///|
/// 一条轨道在算重复次数时占的尺寸：最大尺寸函数的定值（没有就用最小尺寸函数的）
fn grid_track_definite_value(
  track : Dimension,
  parent_size : Double?,
) -> Double {
  let pair = grid_track_sizing_pair(track)
  match pair.1.definite_value(parent_size) {
    Some(max_size) =>
      match pair.0.definite_value(parent_size) {
        Some(min_size) => @util.max_double(max_size, min_size)
        None => max_size
      }
    None => pair.0.definite_value(parent_size).unwrap_or(0.0)
  }
}

///|
/// `floor` / `ceil` 之后的重复次数再加一：负数和 NaN 当 0，太大时停在上限
/// （Rust 里 `as u32` 的饱和转换）
fn grid_saturating_add_u32(value : Int32) -> Int32 {
  if value >= 2147483647 {
    2147483647
  } else if value <= 0 {
    1
  } else {
    value + 1
  }
}

///|
/// 间距也当作固定尺寸的轨道
fn grid_gap_length(gap : Dimension) -> LengthPercentage {
  match gap {
    DimLength(value) => LengthPercentageLength(value)
    DimPercent(fraction) => LengthPercentagePercent(fraction)
    _ => LengthPercentageLength(0.0)
  }
}

///|
/// 建出一条轴上全部的轨道（显式的和隐式的），每条轨道后面跟一个间距，最前面还有
/// 一个间距。`auto-fit` 里没有网格项的轨道（和它后面的间距）折叠掉，最前、最后的
/// 两条线也折叠（Taffy `initialize_grid_tracks`）
fn grid_initialize_grid_tracks(
  tracks : Array[GridTrack],
  counts : TrackCounts,
  template : Array[Dimension],
  auto_tracks : Array[Dimension],
  gap : Dimension,
  auto_repetition_count : Int32,
  track_has_items : (Int32) -> Bool,
) -> Unit {
  let gap = grid_gap_length(gap)
  tracks.clear()
  tracks.push(GridTrack::gutter(gap))
  let auto_track_count = auto_tracks.length()

  // 显式网格前面的隐式轨道：从挨着显式网格的那条起，倒着轮着用自动轨道
  if counts.negative_implicit > 0 {
    if auto_track_count == 0 {
      grid_create_implicit_tracks(tracks, counts.negative_implicit, [], 0, gap)
    } else {
      let offset = auto_track_count -
        counts.negative_implicit % auto_track_count
      grid_create_implicit_tracks(
        tracks,
        counts.negative_implicit,
        auto_tracks,
        offset,
        gap,
      )
    }
  }
  let mut current_track_index = counts.negative_implicit
  let explicit_track_limit = counts.negative_implicit + counts.explicit
  if counts.explicit > 0 {
    for track_def in template {
      match track_def {
        DimRepeat(RepeatCount(count), repeat_tracks) => {
          let repeated_track_count = grid_min_int(
            grid_mul_sat(count, repeat_tracks.length()),
            grid_max_int(explicit_track_limit - current_track_index, 0),
          )
          for i in 0..<repeated_track_count {
            let pair = grid_track_sizing_pair(
              repeat_tracks[i % repeat_tracks.length()],
            )
            tracks.push(GridTrack::new(pair.0, pair.1))
            tracks.push(GridTrack::gutter(gap))
            current_track_index += 1
          }
        }
        DimRepeat(kind, repeat_tracks) => {
          let auto_repeated_track_count = grid_min_int(
            grid_mul_sat(repeat_tracks.length(), auto_repetition_count),
            grid_max_int(explicit_track_limit - current_track_index, 0),
          )
          let count = repeat_tracks.length()
          for i in 0..<auto_repeated_track_count {
            let pair = grid_track_sizing_pair(repeat_tracks[i % count])
            let track = GridTrack::new(pair.0, pair.1)
            let gutter = GridTrack::gutter(gap)
            // `auto-fit` 里没有网格项的轨道折叠掉
            if kind is RepeatAutoFit && !track_has_items(current_track_index) {
              track.collapse()
              gutter.collapse()
            }
            tracks.push(track)
            tracks.push(gutter)
            current_track_index += 1
          }
          // 自动重复在模板的最末尾时，它后面没有不折叠的轨道了：往前找到第一条
          // 不折叠的轨道为止，把经过的都折叠掉
          let is_last = current_track_index == counts.len()
          if kind is RepeatAutoFit && is_last {
            let mut j = tracks.length() - 1
            while j >= 0 {
              let previous_track = tracks[j]
              if previous_track.kind is GridTrackKindTrack &&
                !previous_track.is_collapsed {
                j = -1
              } else {
                previous_track.collapse()
                j -= 1
              }
            }
          }
        }
        _ =>
          if current_track_index < explicit_track_limit {
            let pair = grid_track_sizing_pair(track_def)
            tracks.push(GridTrack::new(pair.0, pair.1))
            tracks.push(GridTrack::gutter(gap))
            current_track_index += 1
          }
      }
    }
  }
  // 模板没生成够显式轨道数时（模板作废），差额也用自动轨道补上；然后是后面的隐式轨道
  let grid_area_tracks = counts.negative_implicit +
    counts.explicit -
    current_track_index
  grid_create_implicit_tracks(
    tracks,
    counts.positive_implicit + grid_area_tracks,
    auto_tracks,
    0,
    gap,
  )
  // 最前、最后的两条线折叠
  if tracks.length() > 0 {
    tracks[0].collapse()
    tracks[tracks.length() - 1].collapse()
  }
}

///|
/// 接着建 `count` 条隐式轨道，轨道尺寸函数从 `auto_tracks` 里轮着取（从 `offset` 起），
/// 没有自动轨道时都是 `auto`
fn grid_create_implicit_tracks(
  tracks : Array[GridTrack],
  count : Int32,
  auto_tracks : Array[Dimension],
  offset : Int32,
  gap : LengthPercentage,
) -> Unit {
  let auto_track_count = auto_tracks.length()
  for i in 0..<count {
    let track_def : Dimension = if auto_track_count == 0 {
      DimAuto
    } else {
      auto_tracks[(offset + i) % auto_track_count]
    }
    let pair = grid_track_sizing_pair(track_def)
    tracks.push(GridTrack::new(pair.0, pair.1))
    tracks.push(GridTrack::gutter(gap))
  }
}
