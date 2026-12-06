// Tab 顺序表（`TabStopMap`）：移植 GPUI `tab_stop.rs` 的测试，再补上负数、重放和
// 过滤（焦点陷阱用）的情形。

///|
/// 这一帧登记过的停靠点个数（同一个句柄只算最近的一次）。
fn TabStopMap::tab_stop_count(self : TabStopMap) -> Int32 {
  self.ensure_sorted()
  let mut count = 0
  for _, position in self.by_id {
    if self.nodes[position].tab_stop {
      count += 1
    }
  }
  count
}

///|
fn tab_handle(app : App, tab_stop : Bool, tab_index : Int32) -> FocusHandle {
  app.focus_handle().tab_stop(tab_stop).tab_index(tab_index)
}

///|
fn tab_insert(map : TabStopMap, handle : FocusHandle) -> Unit {
  map.insert(handle.id, handle.tab_index, handle.tab_stop)
}

///|
test "tab_handles：按 tab_index 排，相同的按登记顺序，不是停靠点的跳过" {
  let app = App::new()
  let map = TabStopMap::new()
  let handles = [
    tab_handle(app, true, 0),
    tab_handle(app, true, 1),
    tab_handle(app, true, 1),
    app.focus_handle(),
    app.focus_handle().tab_index(2),
    tab_handle(app, true, 0),
    tab_handle(app, true, 2),
  ]
  for handle in handles {
    tab_insert(map, handle)
  }
  let expected = [handles[0], handles[5], handles[1], handles[2], handles[6]]
  let mut previous : Int32? = None
  let found = []
  for _ in 0..<expected.length() {
    let id = map.next(previous).unwrap()
    previous = Some(id)
    found.push(id)
  }
  assert_eq(found, expected.map(handle => handle.id))
  // 没有焦点：下一个取第一个，上一个取最后一个
  assert_eq(map.next(None), Some(expected[0].id))
  assert_eq(map.prev(None), Some(expected[4].id))
  assert_eq(map.next(Some(expected[0].id)), Some(expected[1].id))
  assert_eq(map.next(Some(expected[1].id)), Some(expected[2].id))
  assert_eq(map.next(Some(expected[2].id)), Some(expected[3].id))
  assert_eq(map.next(Some(expected[3].id)), Some(expected[4].id))
  assert_eq(map.next(Some(expected[4].id)), Some(expected[0].id))
  assert_eq(map.prev(None), Some(expected[4].id))
  assert_eq(map.prev(Some(expected[0].id)), Some(expected[4].id))
  assert_eq(map.prev(Some(expected[1].id)), Some(expected[0].id))
  assert_eq(map.prev(Some(expected[2].id)), Some(expected[1].id))
  assert_eq(map.prev(Some(expected[3].id)), Some(expected[2].id))
  assert_eq(map.prev(Some(expected[4].id)), Some(expected[3].id))
}

///|
test "tab_non_stop_filtering：从不是停靠点的节点出发也能找下一个，会跳过不是停靠点的" {
  let app = App::new()
  let map = TabStopMap::new()
  let non_stop_1 = tab_handle(app, false, 1)
  let stop_2 = tab_handle(app, true, 2)
  tab_insert(map, non_stop_1)
  tab_insert(map, stop_2)
  assert_eq(map.next(Some(non_stop_1.id)), Some(stop_2.id))
  let stop_0 = tab_handle(app, true, 0)
  let non_stop_0 = tab_handle(app, false, 0)
  tab_insert(map, stop_0)
  tab_insert(map, non_stop_0)
  assert_eq(map.next(Some(stop_0.id)), Some(stop_2.id))
}

///|
/// 按顺序往里加焦点句柄和组，再检查前进、后退各走一圈的顺序。
priv struct TabTest {
  app : App
  map : TabStopMap
  /// （期望的位置，句柄编号）
  expected : Array[(Int32, Int32)]
}

///|
fn TabTest::new() -> TabTest {
  { app: App::new(), map: TabStopMap::new(), expected: [], }
}

///|
fn TabTest::tab_non_stop(self : TabTest, index : Int32) -> TabTest {
  tab_insert(self.map, tab_handle(self.app, false, index))
  self
}

///|
fn TabTest::tab_stop(
  self : TabTest,
  index : Int32,
  expected : Int32,
) -> TabTest {
  let handle = tab_handle(self.app, true, index)
  tab_insert(self.map, handle)
  self.expected.push((expected, handle.id))
  self.expected.sort_by((a, b) => a.0.compare(b.0))
  self
}

///|
fn TabTest::tab_group(
  self : TabTest,
  tab_index : Int32,
  children : (TabTest) -> TabTest,
) -> TabTest {
  self.map.begin_group(tab_index)
  let _ = children(self)
  self.map.end_group()
  self
}

///|
fn TabTest::traverse(
  self : TabTest,
  step : (TabStopMap, Int32?) -> Int32?,
) -> Array[Int32] {
  let mut last : Int32? = None
  let found = []
  for _ in 0..<self.expected.length() {
    let id = step(self.map, last).unwrap()
    last = Some(id)
    found.push(id)
  }
  found
}

///|
fn TabTest::check(self : TabTest) -> Unit raise {
  let expected = self.expected.map(entry => entry.1)
  // 向前
  let forward = self.traverse((map, previous) => map.next(previous))
  assert_eq(forward, expected)
  // 最后一个再往前绕回第一个
  assert_eq(self.map.next(forward.last()), expected.get(0))
  // 向后
  let backward = self.traverse((map, previous) => map.prev(previous))
  let reversed = expected.rev()
  assert_eq(backward, reversed)
  // 第一个再往后绕回最后一个
  assert_eq(self.map.prev(backward.last()), reversed.get(0))
}

///|
test "insert_after_sorting：排过序之后再登记，下次查询重新排序" {
  let app = App::new()
  let map = TabStopMap::new()
  let second = tab_handle(app, true, 1)
  let first = tab_handle(app, true, 0)
  tab_insert(map, second)
  assert_eq(map.next(None), Some(second.id))
  tab_insert(map, first)
  assert_eq(map.next(None), Some(first.id))
  assert_eq(map.next(Some(first.id)), Some(second.id))
  assert_eq(map.prev(Some(first.id)), Some(second.id))
}

///|
test "with_disabled_tab_stop" {
  TabTest::new()
  .tab_stop(0, 0)
  .tab_non_stop(1)
  .tab_stop(2, 1)
  .tab_stop(3, 2)
  .check()
}

///|
test "with_multiple_disabled_tab_stops" {
  TabTest::new()
  .tab_non_stop(0)
  .tab_stop(1, 0)
  .tab_non_stop(3)
  .tab_stop(3, 1)
  .tab_non_stop(4)
  .check()
}

///|
test "tab_group_functionality" {
  TabTest::new()
  .tab_stop(0, 0)
  .tab_stop(0, 1)
  .tab_group(2, t => t.tab_stop(0, 2).tab_stop(1, 3))
  .tab_stop(3, 4)
  .tab_stop(4, 5)
  .check()
}

///|
test "sibling_groups" {
  TabTest::new()
  .tab_stop(0, 0)
  .tab_stop(1, 1)
  .tab_group(2, t => t.tab_stop(0, 2).tab_stop(1, 3))
  .tab_stop(3, 4)
  .tab_stop(4, 5)
  .tab_group(6, t => t.tab_stop(0, 6).tab_stop(1, 7))
  .tab_stop(7, 8)
  .tab_stop(8, 9)
  .check()
}

///|
test "nested_group" {
  TabTest::new()
  .tab_stop(0, 0)
  .tab_stop(1, 1)
  .tab_group(2, t => {
    t.tab_group(0, t => t.tab_stop(0, 2).tab_stop(1, 3)).tab_stop(1, 4)
  })
  .tab_stop(3, 5)
  .tab_stop(4, 6)
  .check()
}

///|
test "sibling_nested_groups" {
  TabTest::new()
  .tab_stop(0, 0)
  .tab_stop(1, 1)
  .tab_group(2, builder => {
    builder
    .tab_stop(0, 2)
    .tab_stop(2, 5)
    .tab_group(1, builder => builder.tab_stop(0, 3).tab_stop(1, 4))
    .tab_group(3, builder => builder.tab_stop(0, 6).tab_stop(1, 7))
  })
  .tab_stop(3, 8)
  .tab_stop(4, 9)
  .check()
}

///|
test "sibling_nested_groups_out_of_order" {
  TabTest::new()
  .tab_stop(9, 9)
  .tab_stop(8, 8)
  .tab_group(7, builder => {
    builder
    .tab_stop(0, 2)
    .tab_stop(2, 5)
    .tab_group(3, builder => builder.tab_stop(1, 7).tab_stop(0, 6))
    .tab_group(1, builder => builder.tab_stop(0, 3).tab_stop(1, 4))
  })
  .tab_stop(3, 0)
  .tab_stop(4, 1)
  .check()
}

///|
test "负的 tab_index 排在 0 之前，组里的负数排在组的开头" {
  TabTest::new()
  .tab_stop(0, 2)
  .tab_stop(-1, 1)
  .tab_stop(-5, 0)
  .tab_group(1, t => t.tab_stop(0, 4).tab_stop(-1, 3))
  .tab_stop(7, 5)
  .check()
}

///|
test "同一个 tab_index 的元素和组：元素在前，组里的接着它；同一个组位置里的元素按登记顺序" {
  // 路径 [2] 是个短前缀：排在 [2, 0] 之前
  TabTest::new().tab_group(2, t => t.tab_stop(0, 1)).tab_stop(2, 0).check()
}

///|
test "重放：缓存视图录下的一段登记，按重放时所在的组重新算路径" {
  let app = App::new()
  let recorded = TabStopMap::new()
  let a = tab_handle(app, true, 1)
  let b = tab_handle(app, true, 0)
  tab_insert(recorded, a)
  recorded.begin_group(4)
  tab_insert(recorded, b)
  recorded.end_group()
  let ops = recorded.history.copy()
  // 重放进外层的 tab_index 为 5 的组：a 的路径是 [5, 1]，b 的是 [5, 4, 0]
  let map = TabStopMap::new()
  let outer = tab_handle(app, true, 3)
  tab_insert(map, outer)
  map.begin_group(5)
  assert_eq(map.paint_index(), 2)
  map.replay(ops)
  map.end_group()
  let after = tab_handle(app, true, 9)
  tab_insert(map, after)
  // 顺序：outer [3]、组里的 a [5,1]、b [5,4,0]、after [9]
  assert_eq(map.next(None), Some(outer.id))
  assert_eq(map.next(Some(outer.id)), Some(a.id))
  assert_eq(map.next(Some(a.id)), Some(b.id))
  assert_eq(map.next(Some(b.id)), Some(after.id))
  assert_eq(map.next(Some(after.id)), Some(outer.id))
  // 登记历史包含重放的几步
  assert_eq(map.history.length(), 1 + 1 + 4 + 1 + 1)
}

///|
test "过滤：焦点陷阱只在里面的元素之间按同样的顺序循环；焦点在陷阱外的元素上从头取" {
  let app = App::new()
  let map = TabStopMap::new()
  let outside = tab_handle(app, true, 0)
  let a = tab_handle(app, true, 2)
  let b = tab_handle(app, true, 0)
  let c = tab_handle(app, true, 1)
  for handle in [outside, a, b, c] {
    tab_insert(map, handle)
  }
  let inside = id => id == a.id || id == b.id || id == c.id
  // 里面的顺序：b(0)、c(1)、a(2)
  assert_eq(map.next(None, accept=inside), Some(b.id))
  assert_eq(map.next(Some(b.id), accept=inside), Some(c.id))
  assert_eq(map.next(Some(c.id), accept=inside), Some(a.id))
  assert_eq(map.next(Some(a.id), accept=inside), Some(b.id))
  assert_eq(map.prev(Some(b.id), accept=inside), Some(a.id))
  assert_eq(map.prev(Some(a.id), accept=inside), Some(c.id))
  // 全局的顺序里 outside 在最前，陷阱里不算它
  assert_eq(map.next(Some(outside.id)), Some(b.id))
  assert_eq(map.tab_stop_count(), 4)
  // 里面一个停靠点都没有时没有候选
  assert_eq(map.next(None, accept=_ => false), None)
  assert_eq(map.prev(None, accept=_ => false), None)
}

///|
test "同一个句柄登记几次时取最近的一次；清空后重新登记" {
  let app = App::new()
  let map = TabStopMap::new()
  let a = tab_handle(app, true, 0)
  let b = tab_handle(app, true, 0)
  tab_insert(map, a)
  tab_insert(map, b)
  tab_insert(map, a)
  // 顺序是 a（第一次）、b、a（第二次）；a 的位置取最近的一次，也就是最后：往前是 b
  assert_eq(map.prev(Some(a.id)), Some(b.id))
  assert_eq(map.next(Some(b.id)), Some(a.id))
  map.clear()
  assert_eq(map.next(None), None)
  assert_eq(map.prev(None), None)
  assert_eq(map.paint_index(), 0)
}
