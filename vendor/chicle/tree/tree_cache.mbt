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
) -> Size[Double]? {
  if !(run_mode is ComputeSize) {
    return None
  }
  for entry in cache.measure_entries {
    if leaf_cache_entry_matches(entry, known_dimensions, available_space) {
      return Some(entry.content)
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
  inputs : LayoutInput,
  run_mode : RunMode,
  is_layout_root : Bool,
) -> NodeLayoutCacheEntry? {
  if !(run_mode is PerformLayout) {
    return None
  }
  match cache.final_layout_entry {
    Some(entry) =>
      if entry.is_layout_root == is_layout_root &&
        layout_inputs_match(entry.inputs, inputs, false) {
        Some(entry)
      } else {
        None
      }
    None => None
  }
}

///|
/// 一条缓存在 `known_dimensions` x `available_space` 的请求下能不能沿用：已知尺寸和
/// 可用空间都要和保存时完全相同。
///
/// 不放宽。尺寸给定的方向上，节点自己的尺寸不受可用空间影响，但子节点和测量函数
/// 拿到的仍是它，结果照样可能不同；按内容量出的尺寸再当作已知尺寸排一遍，结果
/// 也可能不同（最大尺寸、最小尺寸对两种情况的夹取不一样）；差一点点也不行，沿用
/// 的布局是按另一个数值算出来的，取整到哪一边跟着变。
fn cache_entry_matches(
  entry_known_dimensions : Size[Double?],
  entry_available_space : Size[AvailableSpace],
  known_dimensions : Size[Double?],
  available_space : Size[AvailableSpace],
) -> Bool {
  known_dimension_equal(known_dimensions.width, entry_known_dimensions.width) &&
  known_dimension_equal(known_dimensions.height, entry_known_dimensions.height) &&
  available_space_exact_equal(
    entry_available_space.width,
    available_space.width,
  ) &&
  available_space_exact_equal(
    entry_available_space.height,
    available_space.height,
  )
}

///|
/// 测量叶子的尺寸缓存能不能沿用（Taffy 的规则，数值要完全相同）：某一维的已知尺寸
/// 等于缓存量出来的尺寸时算相同；给了已知尺寸的那一维不比较可用空间。
///
/// 只对测量叶子放宽。测量函数的约定是：已知尺寸给了哪一维，量出来的就是它；另一维
/// 只取决于已知尺寸（文字给了宽度就只按这个宽度折行）。所以把缓存量出来的尺寸当
/// 已知尺寸再量一次结果不变，给了已知尺寸的那一维也不受可用空间影响。容器不满足
/// 这个约定：子节点拿到的可用空间、百分比和最大最小尺寸的夹取都会改变结果，所以
/// 容器的缓存（`cache_entry_matches`）精确比较。
fn leaf_cache_entry_matches(
  entry : CacheEntry[Size[Double]],
  known_dimensions : Size[Double?],
  available_space : Size[AvailableSpace],
) -> Bool {
  leaf_known_dimension_matches(
    known_dimensions.width,
    entry.known_dimensions.width,
    entry.content.width,
  ) &&
  leaf_known_dimension_matches(
    known_dimensions.height,
    entry.known_dimensions.height,
    entry.content.height,
  ) &&
  (
    known_dimensions.width is Some(_) ||
    available_space_exact_equal(
      entry.available_space.width,
      available_space.width,
    )
  ) &&
  (
    known_dimensions.height is Some(_) ||
    available_space_exact_equal(
      entry.available_space.height,
      available_space.height,
    )
  )
}

///|
fn leaf_known_dimension_matches(
  known : Double?,
  entry_known : Double?,
  cached : Double,
) -> Bool {
  known_dimension_equal(known, entry_known) ||
  (match known {
    Some(x) => x == cached
    None => false
  })
}

///|
fn known_dimension_equal(a : Double?, b : Double?) -> Bool {
  match (a, b) {
    (None, None) => true
    (Some(x), Some(y)) => x == y
    _ => false
  }
}

///|
fn available_space_exact_equal(a : AvailableSpace, b : AvailableSpace) -> Bool {
  match (a, b) {
    (AvailDefinite(x), AvailDefinite(y)) => x == y
    (AvailMinContent, AvailMinContent) => true
    (AvailMaxContent, AvailMaxContent) => true
    _ => false
  }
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
/// 尺寸请求的缓存按存入的先后查，返回第一条对得上的。`key_hash` 是这次输入的
/// `layout_input_cache_hash`：散列不同的条目一定对不上，不用逐项比较。
fn find_container_measure_cache(
  cache : Cache,
  inputs : LayoutInput,
  key_hash : Int64,
) -> NodeLayoutCacheEntry? {
  for cached in cache.container_measure_entries {
    if cached.key_hash == key_hash &&
      layout_inputs_match(cached.inputs, inputs, true) {
      return Some(cached)
    }
  }
  None
}

///|
/// 尺寸请求缓存的预筛值：已知尺寸、可用空间和求法拼成的散列。`layout_inputs_match`
/// 认为能共用的两次输入，散列一定相同：数值按 `==` 比较，所以 `0.0` 和 `-0.0` 算成
/// 同一个；父节点的尺寸按近似相等比较、求的方向有“两个方向都求过的哪个都能用”的
/// 规则，都不进散列。散列相同仍要逐项比较。
fn layout_input_cache_hash(inputs : LayoutInput) -> Int64 {
  let mut hash = cache_hash_known(inputs.known_dimensions.width)
  hash = hash * 31L + cache_hash_known(inputs.known_dimensions.height)
  hash = hash * 31L + cache_hash_space(inputs.available_space.width)
  hash = hash * 31L + cache_hash_space(inputs.available_space.height)
  hash * 31L + (if inputs.sizing_mode is ContentSize { 1L } else { 2L })
}

///|
fn cache_hash_value(value : Double) -> Int64 {
  if value == 0.0 {
    0L
  } else {
    value.reinterpret_as_int64()
  }
}

///|
fn cache_hash_known(value : Double?) -> Int64 {
  match value {
    Some(v) => cache_hash_value(v)
    None => 3L
  }
}

///|
fn cache_hash_space(space : AvailableSpace) -> Int64 {
  match space {
    AvailDefinite(v) => cache_hash_value(v)
    AvailMinContent => 5L
    AvailMaxContent => 7L
  }
}

///|
fn store_container_measure_cache(
  cache : Cache,
  entry : NodeLayoutCacheEntry,
) -> Unit {
  cache.container_measure_next = push_bounded(
    cache.container_measure_entries,
    cache.container_measure_next,
    entry,
  )
}
