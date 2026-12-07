// 边界位移引擎（`overscroll.mbt`）的测试（白盒：直接驱动引擎），移植自 gpui-kit
// `overscroll.rs` 的测试。
// 时间用应用时钟的毫秒，`now` 从 1000 起。

///|
/// 还能朝末尾滚 `room` 像素的内容：`scroll` 移动它，返回用掉了多少。
fn overscroll_text(room : Ref[Float]) -> (Float) -> Float {
  d => {
    let used = d.max(-room.val)
    room.val = room.val + used
    used
  }
}

///|
test "引擎：一路滑过末尾，拉出去又弹回来" {
  let now = 1000.0
  let room : Ref[Float] = Ref(30.0)
  let overscroll = Overscroll::new()
  overscroll.packet(-10.0, Started, 400.0, now, overscroll_text(room)) |> ignore
  overscroll.packet(-100.0, Moved, 400.0, now, overscroll_text(room)) |> ignore
  // 文本用掉了剩下的 30 像素，其余的拉出边缘
  assert_eq(room.val, 0.0)
  let stretched = overscroll.offset()
  assert_true(stretched < 0.0 && stretched > -80.0)
  overscroll.packet(0.0, Ended, 400.0, now, overscroll_text(room)) |> ignore
  // 松手以后来的惯性只由弹簧回答
  assert_false(
    overscroll.packet(-40.0, Moved, 400.0, now, overscroll_text(room)),
  )
  let mut later = now
  while overscroll.step(later) {
    later = later + 16.0
  }
  assert_eq(overscroll.offset(), 0.0)
}

///|
test "引擎：往回拉时先收回拉出去的位移，再滚动内容" {
  let now = 1000.0
  let overscroll = Overscroll::new()
  let room : Ref[Float] = Ref(0.0)
  overscroll.packet(0.0, Started, 400.0, now, overscroll_text(room)) |> ignore
  overscroll.packet(-50.0, Moved, 400.0, now, overscroll_text(room)) |> ignore
  assert_true(overscroll.offset() < 0.0)
  // 反方向：前 50 像素收回边缘，后 20 像素把内容从末尾往回滚
  let scrolled : Ref[Float] = Ref(0.0)
  overscroll.packet(70.0, Moved, 400.0, now, d => {
    scrolled.val = scrolled.val + d
    d
  })
  |> ignore
  assert_eq(overscroll.offset(), 0.0)
  assert_eq(scrolled.val, 20.0)
}

///|
/// 以 `speed` 像素 / 秒、照 AppKit 的方式衰减的惯性撞向文本，返回每一帧边缘的
/// 位移。文本先还有 `room` 像素可滚；从第 `stall` 帧起，撞上以前的数据包一次交来，
/// 就像滚动文本的那几帧画得慢一样。
fn overscroll_fling_through(
  speed : Float,
  room~ : Float = 0.0,
  stall~ : Int32 = 0,
) -> Array[Float] {
  let start = 1000.0
  let frame = 16.667
  let overscroll = Overscroll::new()
  let room = Ref(room)
  let mut dy = -speed / 60.0
  // 手指在文本里面松开以后的惯性
  overscroll.packet(0.0, Ended, 300.0, start, overscroll_text(room)) |> ignore
  let held : Array[Float] = []
  let mut held_sum : Float = 0.0
  let path = []
  for n in 0..<120 {
    let at = start + frame * n.to_double()
    // 惯性在边缘停下来很久以后还在来
    if n < 100 {
      held.push(dy)
      held_sum += dy
      dy = dy * 0.95
      if stall == 0 || n < stall || room.val == 0.0 || -held_sum > room.val {
        for d in held {
          overscroll.packet(d, Moved, 300.0, at, overscroll_text(room))
          |> ignore
        }
        held.clear()
        held_sum = 0.0
      }
    }
    overscroll.step(at) |> ignore
    path.push(overscroll.offset())
  }
  path
}

///|
fn overscroll_fling(speed : Float) -> Array[Float] {
  overscroll_fling_through(speed)
}

///|
/// 一串位移里最远的那一个。
fn overscroll_peak(path : Array[Float]) -> Float {
  let mut peak : Float = 0.0
  for offset in path {
    peak = peak.min(offset)
  }
  peak
}

///|
test "引擎：惯性撞上边缘，抛出去的距离和 NSScrollView 一样" {
  // 在 NSScrollView 上量的：每秒 1500 像素的惯性大约 80 毫秒后到最远，约 14 像素，
  // 0.65 秒内回来
  let path = overscroll_fling(1500.0)
  let peak = overscroll_peak(path)
  assert_true(peak <= -12.0 && peak >= -16.0)
  let mut turned = 0
  for i, offset in path {
    if offset == peak {
      turned = i
      break
    }
  }
  assert_true(turned >= 4 && turned <= 6)
  assert_eq(path[50], 0.0)
  // 撞上以后还在来的惯性不会再抛它
  for i in (turned + 1)..<path.length() {
    assert_true(path[i] >= path[i - 1])
  }
  for offset in path[50:] {
    assert_eq(offset, 0.0)
  }
  // 快一倍抛出约两倍远
  let faster = overscroll_peak(overscroll_fling(3000.0))
  assert_true((faster / peak - 2.0).abs() < 0.15)
  // 再快也不过上限，Finder 里也是
  let hardest = overscroll_peak(overscroll_fling(20000.0))
  assert_true(hardest <= -34.0 && hardest >= -36.0)
}

///|
test "引擎：一次交来的数据包不会把边缘抛得更远" {
  let even = overscroll_peak(overscroll_fling_through(4000.0, room=500.0))
  let stalled = overscroll_peak(
    overscroll_fling_through(4000.0, room=500.0, stall=3),
  )
  assert_true(even < -10.0)
  // 按包读，这一串把它抛到了上限；按时间跨度读，只有更长的一段里更慢的衰减
  assert_true((stalled / even - 1.0).abs() < 0.25)
}

///|
test "引擎：按住没动就抬起，边缘在按着的地方松开" {
  let start = 1000.0
  let overscroll = Overscroll::new()
  let room : Ref[Float] = Ref(0.0)
  overscroll.packet(0.0, Ended, 400.0, start, overscroll_text(room)) |> ignore
  overscroll.packet(-80.0, Moved, 400.0, start, overscroll_text(room)) |> ignore
  let later = start + 30.0
  overscroll.step(later) |> ignore
  let held = overscroll.offset()
  // 按下，再抬起：GPUI 把 `MayBegin` 报成 `Started`，把取消报成位移为 0 的 `Moved`
  overscroll.packet(0.0, Started, 400.0, later, overscroll_text(room)) |> ignore
  assert_true(
    overscroll.packet(0.0, Moved, 400.0, later, overscroll_text(room)),
  )
  let mut at = later
  while overscroll.step(at) {
    at = at + 16.0
  }
  assert_true(held < 0.0)
  assert_eq(overscroll.offset(), 0.0)
}

///|
test "引擎：拉出来的距离照 NSScrollView 跟着走，最多 36 像素" {
  // 在 300 像素高的 NSScrollView 上量的：拖过末尾 100 像素拉出 7 像素；再往后
  // AppKit 按没有加速的位移拉伸，Finder 从不超过 36 像素
  let stretch = (travel : Float) => {
    let start = 1000.0
    let overscroll = Overscroll::new()
    let room : Ref[Float] = Ref(0.0)
    overscroll.packet(0.0, Started, 300.0, start, overscroll_text(room))
    |> ignore
    overscroll.packet(-travel, Moved, 300.0, start, overscroll_text(room))
    |> ignore
    -overscroll.offset()
  }
  assert_true(stretch(100.0) >= 6.5 && stretch(100.0) <= 8.0)
  assert_true(stretch(764.0) >= 28.0 && stretch(764.0) <= 34.0)
  assert_true(stretch(2400.0) >= 35.0 && stretch(2400.0) < 36.0)
  assert_true(stretch(100000.0) < 36.0)
}

///|
test "引擎：停住了再松手，边缘以全速回来" {
  // NSScrollView 松开停住 still 的拉伸，55 毫秒回到一半，立刻开始、不是缓缓起步
  let start = 1000.0
  let overscroll = Overscroll::new()
  let room : Ref[Float] = Ref(0.0)
  overscroll.packet(0.0, Started, 300.0, start, overscroll_text(room)) |> ignore
  overscroll.packet(-800.0, Moved, 300.0, start, overscroll_text(room))
  |> ignore
  let held = overscroll.offset()
  let lifted = start + 200.0
  overscroll.packet(0.0, Ended, 300.0, lifted, overscroll_text(room)) |> ignore
  overscroll.step(lifted + 8.0) |> ignore
  assert_true(overscroll.offset() / held < 0.92)
  overscroll.step(lifted + 55.0) |> ignore
  let half = overscroll.offset() / held
  assert_true(half >= 0.45 && half <= 0.55)
}

///|
/// 末尾在 `end` 像素处的内容，偏移是 f32，和滚动句柄一样。
fn overscroll_long_text(offset : Ref[Float], end : Float) -> (Float) -> Float {
  d => {
    let before = offset.val
    offset.val = (before + d).clamp(min=-end, max=0.0)
    offset.val - before
  }
}

///|
test "引擎：从很远的边缘拉回内容，接着滚内容" {
  let start = 1000.0
  let end : Float = 8902.5
  for returned_ms in 1..<=60 {
    let overscroll = Overscroll::new()
    let offset = Ref(-end)
    overscroll.packet(
      0.0,
      Started,
      600.0,
      start,
      overscroll_long_text(offset, end),
    )
    |> ignore
    overscroll.packet(
      -200.0,
      Moved,
      600.0,
      start,
      overscroll_long_text(offset, end),
    )
    |> ignore
    let lifted = start + 100.0
    overscroll.packet(
      0.0,
      Ended,
      600.0,
      lifted,
      overscroll_long_text(offset, end),
    )
    |> ignore
    // 回来的途中接住，再拖过边缘进到内容里
    let caught = lifted + returned_ms.to_double()
    overscroll.step(caught) |> ignore
    overscroll.packet(
      0.0,
      Started,
      600.0,
      caught,
      overscroll_long_text(offset, end),
    )
    |> ignore
    overscroll.packet(
      300.0,
      Moved,
      600.0,
      caught,
      overscroll_long_text(offset, end),
    )
    |> ignore
    let before = offset.val
    overscroll.packet(
      122.0,
      Moved,
      600.0,
      caught,
      overscroll_long_text(offset, end),
    )
    |> ignore
    assert_eq(overscroll.offset(), 0.0)
    assert_true((offset.val - before - 122.0).abs() < 0.01)
  }
}

///|
test "引擎：在中间甩开以后，下一次拖动归内容" {
  let start = 1000.0
  let frame = 16.0
  let overscroll = Overscroll::new()
  let room : Ref[Float] = Ref(10000.0)
  overscroll.packet(0.0, Started, 400.0, start, overscroll_text(room)) |> ignore
  for n in 1..<=6 {
    overscroll.packet(
      -70.0,
      Moved,
      400.0,
      start + frame * n.to_double(),
      overscroll_text(room),
    )
    |> ignore
  }
  let lifted = start + frame * 7.0
  overscroll.packet(0.0, Ended, 400.0, lifted, overscroll_text(room)) |> ignore
  overscroll.step(lifted + frame) |> ignore
  assert_eq(overscroll.offset(), 0.0)
  // 手指马上又按下，接着往下拖
  let before = room.val
  let again = lifted + frame * 2.0
  overscroll.packet(0.0, Started, 400.0, again, overscroll_text(room)) |> ignore
  overscroll.packet(-50.0, Moved, 400.0, again + frame, overscroll_text(room))
  |> ignore
  assert_eq(before - room.val, 50.0)
  assert_eq(overscroll.offset(), 0.0)
}

///|
test "引擎：停顿以后下一次甩动又抛出去" {
  let start = 1000.0
  let overscroll = Overscroll::new()
  let room : Ref[Float] = Ref(0.0)
  overscroll.packet(0.0, Ended, 400.0, start, overscroll_text(room)) |> ignore
  assert_true(
    overscroll.packet(-40.0, Moved, 400.0, start, overscroll_text(room)),
  )
  let mut at = start
  while overscroll.step(at) {
    at = at + 16.0
  }
  let later = at + overscroll_gesture_gap
  overscroll.packet(0.0, Ended, 400.0, later, overscroll_text(room)) |> ignore
  assert_true(
    overscroll.packet(-40.0, Moved, 400.0, later, overscroll_text(room)),
  )
}

///|
test "引擎：惯性往回滚时内容照常滚，边缘照常回来" {
  let start = 1000.0
  let overscroll = Overscroll::new()
  let room : Ref[Float] = Ref(0.0)
  overscroll.packet(0.0, Started, 400.0, start, overscroll_text(room)) |> ignore
  overscroll.packet(-800.0, Moved, 400.0, start, overscroll_text(room))
  |> ignore
  let lifted = start + 100.0
  overscroll.packet(0.0, Ended, 400.0, lifted, overscroll_text(room)) |> ignore
  let later = lifted + 16.0
  overscroll.step(later) |> ignore
  let before = overscroll.offset()
  assert_true(before < 0.0)
  overscroll.packet(20.0, Moved, 400.0, later, overscroll_text(room)) |> ignore
  assert_eq(room.val, 20.0)
  assert_eq(overscroll.offset(), before)
  overscroll.step(later + 16.0) |> ignore
  assert_true(overscroll.offset() > before && overscroll.offset() < 0.0)
}

///|
test "引擎：新的精确手势接手正在回来的边缘时不跳" {
  let start = 1000.0
  let overscroll = Overscroll::new()
  let room : Ref[Float] = Ref(0.0)
  overscroll.packet(0.0, Ended, 400.0, start, overscroll_text(room)) |> ignore
  overscroll.packet(-80.0, Moved, 400.0, start, overscroll_text(room)) |> ignore
  overscroll.step(start + 16.0) |> ignore
  let later = start + 200.0
  overscroll.step(later) |> ignore
  assert_true(overscroll.offset() < 0.0)
  let before = overscroll.offset()
  overscroll.packet(0.0, Started, 400.0, later, overscroll_text(room)) |> ignore
  assert_true((overscroll.offset() - before).abs() < 0.001)
  assert_true(
    overscroll.packet(-40.0, Moved, 400.0, later, overscroll_text(room)),
  )
  overscroll.step(later + 16.0) |> ignore
  assert_true(overscroll.offset() < before)
}

///|
test "引擎：平滑滚动的鼠标到边缘就停" {
  // 平滑滚动的鼠标驱动发出不带阶段、抬起之前也没有阶段的精确数据包；NSScrollView
  // 不回弹它们
  let start = 1000.0
  let overscroll = Overscroll::new()
  let room : Ref[Float] = Ref(30.0)
  for n in 0..<10 {
    let at = start + 8.0 * n.to_double()
    assert_false(
      overscroll.packet(-40.0, Moved, 400.0, at, overscroll_text(room)),
    )
  }
  assert_eq(room.val, 0.0)
  assert_eq(overscroll.offset(), 0.0)
}

///|
test "引擎：触控板抬起以后换到鼠标，同样到边缘就停" {
  let start = 1000.0
  let overscroll = Overscroll::new()
  let room : Ref[Float] = Ref(30.0)
  overscroll.packet(0.0, Ended, 400.0, start, overscroll_text(room)) |> ignore
  for n in 0..<10 {
    let at = start + overscroll_gesture_gap + 8.0 * n.to_double()
    assert_false(
      overscroll.packet(-40.0, Moved, 400.0, at, overscroll_text(room)),
    )
  }
  assert_eq(overscroll.offset(), 0.0)
}

///|
test "引擎：一开始斜着扫的手势照样回弹" {
  // 调用方留下斜扫的第一个数据包，但把它的阶段传进来；之后的数据包不带阶段
  let start = 1000.0
  let overscroll = Overscroll::new()
  let room : Ref[Float] = Ref(30.0)
  overscroll.touch_phase(Started, start)
  let mut stretched = false
  for n in 1..<=10 {
    let at = start + 8.0 * n.to_double()
    if overscroll.packet(-40.0, Moved, 400.0, at, overscroll_text(room)) {
      stretched = true
    }
  }
  assert_true(stretched)
}

///|
test "引擎：先横向扫过比停顿还长的时间，再竖向扫也回弹" {
  // 横向的数据包让这一流活得比一次停顿还久，第一个竖向数据包不算新手势
  let start = 1000.0
  let overscroll = Overscroll::new()
  let room : Ref[Float] = Ref(30.0)
  let lead = (2.0 * overscroll_gesture_gap / 8.0).to_int()
  overscroll.touch_phase(Started, start)
  for n in 1..<=lead {
    overscroll.touch_phase(Moved, start + 8.0 * n.to_double())
  }
  let mut stretched = false
  for n in 1..<=10 {
    let at = start + 8.0 * (lead + n).to_double()
    if overscroll.packet(-40.0, Moved, 400.0, at, overscroll_text(room)) {
      stretched = true
    }
  }
  assert_true(stretched)
}
