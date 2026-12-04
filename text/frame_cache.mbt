///|
/// 按帧轮换的缓存：本帧用到的条目留在 `current`；`finish_frame` 时
/// 上一帧之后再没用到的条目被丢弃。
priv struct FrameCache[K, V] {
  mut current : @hashmap.HashMap[K, V]
  mut previous : @hashmap.HashMap[K, V]
}

///|
fn[K : Hash + Eq, V] FrameCache::new() -> FrameCache[K, V] {
  { current: @hashmap.HashMap([]), previous: @hashmap.HashMap([]), }
}

///|
/// 取缓存值；本帧和上一帧都没有时调用 `compute` 生成。
fn[K : Hash + Eq, V] FrameCache::get_or_insert(
  self : FrameCache[K, V],
  key : K,
  compute : () -> V,
) -> V {
  if self.current.get(key) is Some(value) {
    return value
  }
  let value = match self.previous.get(key) {
    Some(value) => value
    None => compute()
  }
  self.current.set(key, value)
  value
}

///|
fn[K : Hash + Eq, V] FrameCache::finish_frame(self : FrameCache[K, V]) -> Unit {
  self.previous = self.current
  self.current = @hashmap.HashMap([])
}
