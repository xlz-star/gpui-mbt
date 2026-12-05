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
/// Size-only entries kept per node. Flex and block layout probe a child under
/// many constraint combinations in one pass (min/max-content, then each
/// candidate width the parent tries); one entry per constraint category made
/// those probes evict each other, and every miss re-laid out the subtree.
let size_cache_capacity : Int32 = 32

///|
/// Appends `entry`, replacing the oldest one once the cache is full.
fn[T] push_bounded(entries : Array[T], next : Int32, entry : T) -> Int32 {
  if entries.length() < size_cache_capacity {
    entries.push(entry)
    return next
  }
  entries[next] = entry
  (next + 1) % size_cache_capacity
}

///|
fn find_leaf_measure_cache(
  cache : Cache,
  known_dimensions : Size[Double?],
  available_space : Size[AvailableSpace],
  run_mode : RunMode,
) -> LayoutOutput? {
  if !(run_mode is ComputeSize) {
    return None
  }
  for entry in cache.measure_entries {
    if cache_entry_matches(
        entry.known_dimensions,
        entry.available_space,
        entry.content,
        known_dimensions,
        available_space,
      ) {
      return Some(LayoutOutput::from_outer_size(entry.content))
    }
  }
  None
}

///|
fn store_leaf_measure_cache(
  cache : Cache,
  known_dimensions : Size[Double?],
  available_space : Size[AvailableSpace],
  run_mode : RunMode,
  measured : Size[Double],
) -> Unit {
  if !(run_mode is ComputeSize) {
    return
  }
  cache.measure_next = push_bounded(cache.measure_entries, cache.measure_next, {
    known_dimensions,
    available_space,
    content: measured,
  })
}

///|
fn find_node_layout_cache(
  cache : Cache,
  known_dimensions : Size[Double?],
  available_space : Size[AvailableSpace],
  run_mode : RunMode,
) -> NodeLayoutCacheEntry? {
  if !(run_mode is PerformLayout) {
    return None
  }
  match cache.final_layout_entry {
    Some(entry) =>
      if cache_entry_matches(
          entry.known_dimensions,
          entry.available_space,
          entry.content.outer_size(),
          known_dimensions,
          available_space,
        ) {
        Some(entry)
      } else {
        None
      }
    None => None
  }
}

///|
fn cache_entry_matches(
  entry_known_dimensions : Size[Double?],
  entry_available_space : Size[AvailableSpace],
  cached_size : Size[Double],
  known_dimensions : Size[Double?],
  available_space : Size[AvailableSpace],
) -> Bool {
  (
    @util.optional_double_equal(
      known_dimensions.width,
      entry_known_dimensions.width,
    ) ||
    @util.optional_double_equal(known_dimensions.width, Some(cached_size.width))
  ) &&
  (
    @util.optional_double_equal(
      known_dimensions.height,
      entry_known_dimensions.height,
    ) ||
    @util.optional_double_equal(
      known_dimensions.height,
      Some(cached_size.height),
    )
  ) &&
  (
    known_dimensions.width is Some(_) ||
    @util.available_space_equal(
      entry_available_space.width,
      available_space.width,
    )
  ) &&
  (
    known_dimensions.height is Some(_) ||
    @util.available_space_equal(
      entry_available_space.height,
      available_space.height,
    )
  )
}

///|
fn store_node_layout_cache(
  cache : Cache,
  run_mode : RunMode,
  entry : NodeLayoutCacheEntry,
) -> Unit {
  if !(run_mode is PerformLayout) {
    return
  }
  cache.final_layout_entry = Some(entry)
}

///|
fn Cache::clear(self : Cache) -> Unit {
  self.final_layout_entry = None
  self.measure_entries.clear()
  self.measure_next = 0
  self.container_measure_entries.clear()
  self.container_measure_next = 0
}

///|
fn find_container_measure_cache(
  cache : Cache,
  known_dimensions : Size[Double?],
  available_space : Size[AvailableSpace],
) -> ContainerMeasureCacheEntry? {
  for cached in cache.container_measure_entries {
    if cache_entry_matches(
        cached.entry.known_dimensions,
        cached.entry.available_space,
        cached.entry.content.outer_size(),
        known_dimensions,
        available_space,
      ) {
      return Some(cached)
    }
  }
  None
}

///|
fn store_container_measure_cache(
  cache : Cache,
  entry : NodeLayoutCacheEntry,
  origin : Point[Double],
) -> Unit {
  cache.container_measure_next = push_bounded(
    cache.container_measure_entries,
    cache.container_measure_next,
    { entry, origin, },
  )
}

///|
