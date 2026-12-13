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
/// 叶子测量缓存里一条的键拍平成这么多个数，连续存在 `Cache::measure_keys` 里：宽、高
/// 的已知尺寸各两个（有没有，值），宽、高的可用空间各两个（0 确定、1 最小内容、2 最大
/// 内容，确定的值），最后是量出来的宽、高。量出来的尺寸对象在 `Cache::measure_contents`
/// 的同一个位置。查找只读这些数，不碰对象（不用增减引用计数）。
let leaf_key_stride : Int32 = 10

///|
/// 可用空间那一维的种类：0 确定的值，1 最小内容，2 最大内容
fn leaf_space_kind(definite : Bool, space : AvailableSpace) -> Double {
  if definite {
    0.0
  } else {
    match space {
      AvailMinContent => 1.0
      _ => 2.0
    }
  }
}

///|
/// 测量叶子的尺寸缓存里找一条能沿用的（`ComputeSize` 才用缓存），按存入的先后查，
/// 返回第一条对得上的。可用空间不拼成 `Size`：每一维要么是确定的值（`*_definite` 为
/// 真，值是 `*_value`），要么是 `*_space`（最小内容、最大内容）。
///
/// 能不能沿用是 Taffy 的规则（数值要完全相同）：某一维的已知尺寸等于缓存量出来的
/// 尺寸时算相同；给了已知尺寸的那一维不比较可用空间。
///
/// 只对测量叶子放宽。测量函数的约定是：已知尺寸给了哪一维，量出来的就是它；另一维
/// 只取决于已知尺寸（文字给了宽度就只按这个宽度折行）。所以把缓存量出来的尺寸当
/// 已知尺寸再量一次结果不变，给了已知尺寸的那一维也不受可用空间影响。容器不满足
/// 这个约定：子节点拿到的可用空间、百分比和最大最小尺寸的夹取都会改变结果，所以
/// 容器的缓存（`cache_entry_matches`）精确比较。
fn find_leaf_measure_cache_parts(
  cache : Cache,
  known_dimensions : Size[Double?],
  width_definite : Bool,
  width_value : Double,
  width_space : AvailableSpace,
  height_definite : Bool,
  height_value : Double,
  height_space : AvailableSpace,
) -> Size[Double]? {
  let mut known_width_flag = 0.0
  let mut known_width = 0.0
  match known_dimensions.width {
    Some(v) => {
      known_width_flag = 1.0
      known_width = v
    }
    None => ()
  }
  let mut known_height_flag = 0.0
  let mut known_height = 0.0
  match known_dimensions.height {
    Some(v) => {
      known_height_flag = 1.0
      known_height = v
    }
    None => ()
  }
  let width_kind = leaf_space_kind(width_definite, width_space)
  let height_kind = leaf_space_kind(height_definite, height_space)
  let keys = cache.measure_keys
  let count = cache.measure_contents.length()
  for i in 0..<count {
    let base = i * leaf_key_stride
    if (
        (
          keys[base] == known_width_flag &&
          (known_width_flag == 0.0 || keys[base + 1] == known_width)
        ) ||
        (known_width_flag == 1.0 && known_width == keys[base + 8])
      ) &&
      (
        (
          keys[base + 2] == known_height_flag &&
          (known_height_flag == 0.0 || keys[base + 3] == known_height)
        ) ||
        (known_height_flag == 1.0 && known_height == keys[base + 9])
      ) &&
      (
        known_width_flag == 1.0 ||
        (
          keys[base + 4] == width_kind &&
          (width_kind != 0.0 || keys[base + 5] == width_value)
        )
      ) &&
      (
        known_height_flag == 1.0 ||
        (
          keys[base + 6] == height_kind &&
          (height_kind != 0.0 || keys[base + 7] == height_value)
        )
      ) {
      return Some(cache.measure_contents[i])
    }
  }
  None
}

///|
/// 记下一次叶子测量的结果，条目满了（`size_cache_capacity`）就换掉最旧的那条
fn store_leaf_measure_cache_parts(
  cache : Cache,
  known_dimensions : Size[Double?],
  width_definite : Bool,
  width_value : Double,
  width_space : AvailableSpace,
  height_definite : Bool,
  height_value : Double,
  height_space : AvailableSpace,
  measured : Size[Double],
) -> Unit {
  let mut known_width_flag = 0.0
  let mut known_width = 0.0
  match known_dimensions.width {
    Some(v) => {
      known_width_flag = 1.0
      known_width = v
    }
    None => ()
  }
  let mut known_height_flag = 0.0
  let mut known_height = 0.0
  match known_dimensions.height {
    Some(v) => {
      known_height_flag = 1.0
      known_height = v
    }
    None => ()
  }
  let width_kind = leaf_space_kind(width_definite, width_space)
  let height_kind = leaf_space_kind(height_definite, height_space)
  let space_width = if width_definite { width_value } else { 0.0 }
  let space_height = if height_definite { height_value } else { 0.0 }
  let keys = cache.measure_keys
  let contents = cache.measure_contents
  let count = contents.length()
  if count < size_cache_capacity {
    keys.push(known_width_flag)
    keys.push(known_width)
    keys.push(known_height_flag)
    keys.push(known_height)
    keys.push(width_kind)
    keys.push(space_width)
    keys.push(height_kind)
    keys.push(space_height)
    keys.push(measured.width)
    keys.push(measured.height)
    contents.push(measured)
  } else {
    let slot = cache.measure_next
    let base = slot * leaf_key_stride
    keys[base] = known_width_flag
    keys[base + 1] = known_width
    keys[base + 2] = known_height_flag
    keys[base + 3] = known_height
    keys[base + 4] = width_kind
    keys[base + 5] = space_width
    keys[base + 6] = height_kind
    keys[base + 7] = space_height
    keys[base + 8] = measured.width
    keys[base + 9] = measured.height
    contents[slot] = measured
    cache.measure_next = (slot + 1) % size_cache_capacity
  }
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
  if !self.measure_contents.is_empty() {
    self.measure_keys.clear()
    self.measure_contents.clear()
    self.measure_next = 0
  }
  if !self.container_measure_entries.is_empty() {
    self.container_measure_entries.clear()
    self.container_measure_hashes.clear()
    self.container_measure_next = 0
  }
}

///|
/// 尺寸请求的缓存按存入的先后查，返回第一条对得上的。`key_hash` 是这次输入的
/// `layout_input_cache_hash`：散列不同的条目一定对不上，不用逐项比较。散列另存在
/// `container_measure_hashes` 里，先扫它，只对散列相同的条目再逐项比较。
fn find_container_measure_cache(
  cache : Cache,
  inputs : LayoutInput,
  key_hash : Int64,
) -> NodeLayoutCacheEntry? {
  let hashes = cache.container_measure_hashes
  for i in 0..<hashes.length() {
    if hashes[i] == key_hash {
      let cached = cache.container_measure_entries[i]
      if layout_inputs_match(cached.inputs, inputs, true) {
        return Some(cached)
      }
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
