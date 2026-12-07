// 输入流的边界位移引擎，移植自 gpui-kit 的 `overscroll.rs`（Apache-2.0）：滚动
// 区域自己的逻辑偏移一直在范围内，这里只管拉出边缘的那部分位移。拖过边缘时按
// 剩下的输入拉出来，松手或者惯性撞到边缘时带着速度抛出去，每一帧沿弹簧回来。
// gpui-kit 里输入框自己的滚动和 `ScrollBounce`（`scroll_bounce.mbt`）共用它，这里
// 只有 `ScrollBounce` 用。
//
// 和 gpui-kit 的不同：时间用应用时钟（毫秒），测试里可以换假时钟；平台只有
// macOS，不带阶段的精确滚动一律按 macOS 的规则处理（平滑滚动的鼠标到头就停）。

///|
/// 没有数据包的间隔超过它，一次手势就结束了（毫秒）。惯性每帧来一个数据包、自己
/// 没有阶段，有些精确滚动的设备也不报阶段，所以靠停顿认出这一流结束了。
/// `ScrollBounce` 等的也是这段时间。
let overscroll_gesture_gap : Double = 250.0

///|
/// 内容的速度里，撞到边缘或者手指松开时边缘带走的比例。在 `NSScrollView` 上量的，
/// 和 WebKit 橡皮筋的振幅相同：每秒 5000 像素的惯性把边缘抛出大约 45 像素，
/// 80 毫秒后回头。
let overscroll_carry : Float = 0.31

///|
/// 手指抬起以前这么久没有数据就是停住了：边缘松开时不带速度（毫秒）。
let overscroll_still : Double = 50.0

///|
/// 一流数据包里第一个数据包假定的时间间隔（秒）。
let overscroll_frame : Float = 1.0 / 60.0

///|
/// 往回多远读这一流的速度（毫秒）。数据包不带时间戳，一帧拖得长会一次交来好几个；
/// 按这段时间读，它们的距离仍然摊在它们花的时间上，不会一个个挤在一起、读出
/// 很大的速度。长列表一路惯性滚到顶上时最容易这样。
let overscroll_speed_span : Double = 50.0

///|
/// 一个数据包没用完的部分最多这么多还只是舍入。偏移大了以后 f32 存不下每一位小数，
/// 用完整个数据包的内容也会报多或者少一丝，那不是到了边缘。
let overscroll_rounding : Float = 0.01

///|
/// 输入流的边界位移引擎（gpui-kit 的 `Overscroll`），只给 `ScrollBounce` 用。
priv struct Overscroll {
  physics : BouncePhysics
  /// 上一次推进弹簧的时间（应用时钟，毫秒），没在回弹时为 `None`
  mut sampled_at : Double?
  mut last_packet_at : Double?
  /// 这一流数据包最近一次移动的时间，和它的速度（像素 / 秒）
  mut moved_at : Double?
  mut velocity : Float
  /// 最近 `overscroll_speed_span` 毫秒里移动过的数据包，加上它们之前的那一个
  /// （它标出这段时间从哪里开始）
  moves : Array[(Double, Float)]
  /// 手指放在触控板上，自按下以来还没有动过
  mut resting : Bool
  /// 这一次手势里边缘已经回答过剩下的输入：惯性撞上了它，或者手指松开时它已经被
  /// 拉出去。之后的惯性照样把内容从边缘滚回来，但不再推动边缘
  mut spent : Bool
  /// 这一流里触控板报过按下或者抬起，所以它不带阶段的数据包是惯性。平滑滚动的
  /// 鼠标在 macOS 上发出同样的数据包，但从来不会按下、抬起
  mut touched : Bool
}

///|
fn Overscroll::new() -> Overscroll {
  {
    physics: BouncePhysics::new(),
    sampled_at: None,
    last_packet_at: None,
    moved_at: None,
    velocity: 0.0,
    moves: [],
    resting: false,
    spent: false,
    touched: false,
  }
}

///|
fn Overscroll::set_motion(
  self : Overscroll,
  motion : ScrollBounceMotion,
) -> Unit {
  self.physics.set_motion(motion)
}

///|
/// 内容被画离滚动到的位置多远。
fn Overscroll::offset(self : Overscroll) -> Float {
  self.physics.offset()
}

///|
/// 新的一次手势开始：边缘又可以被拉出去。
fn Overscroll::start_gesture(self : Overscroll) -> Unit {
  self.spent = false
  self.touched = false
  self.velocity = 0.0
  self.moves.clear()
}

///|
/// 用移动过的数据包量这一流的速度：最近这段时间里走过的距离。
fn Overscroll::sample(self : Overscroll, dy : Float, now : Double) -> Unit {
  if dy == 0.0 {
    return
  }
  let moves = self.moves
  match moves.last() {
    Some((_, last)) if last * dy < 0.0 => moves.clear()
    _ => ()
  }
  moves.push((now, dy))
  // 最近的一个离开超过速度窗口的数据包；没有时是 0。它前面的都丢掉
  let mut start = 0
  for i = moves.length() - 1; i >= 0; i = i - 1 {
    let (at, _) = moves[i]
    if (now - at).max(0.0) > overscroll_speed_span {
      start = i
      break
    }
  }
  for i in 0..<(moves.length() - start) {
    moves[i] = moves[i + start]
  }
  for _ in 0..<start {
    moves.pop() |> ignore
  }
  let (first, _) = moves[0]
  let seconds = overscroll_seconds(now - first)
  // 窗口起点那个数据包只标出位置，不进速度
  let mut total : Float = 0.0
  let mut within : Float = 0.0
  for i, (_, moved) in moves {
    total += moved
    if i > 0 {
      within += moved
    }
  }
  self.velocity = if seconds > 0.0 && moves.length() > 1 {
    within / seconds
  } else {
    // 第一个数据包，或者一次交来了好几个
    total / overscroll_frame
  }
  self.moved_at = Some(now)
}

///|
/// 一个没有交给 `packet` 的数据包（比如横向的）：这一流还在继续，它带的按下、
/// 抬起照样把这一流标成触控板的。
fn Overscroll::touch_phase(
  self : Overscroll,
  phase : @ui.TouchPhase,
  now : Double,
) -> Unit {
  self.follow(now)
  if phase != Moved {
    self.touched = true
  }
}

///|
/// 停顿之后开始新的一次手势，手指还按在边缘上时不算。
fn Overscroll::follow(self : Overscroll, now : Double) -> Unit {
  let gap = match self.last_packet_at {
    Some(at) =>
      if (now - at).max(0.0) < overscroll_gesture_gap {
        true
      } else {
        false
      }
    None => false
  }
  self.last_packet_at = Some(now)
  // 手指放在触控板上不发数据包，不管按多久都还按着边缘，只有它自己的 `Ended`
  // 才松开。别的数据流停顿一下就结束了。
  if !gap && !self.physics.is_dragging() {
    self.start_gesture()
    self.moved_at = None
  }
}

///|
/// 处理纵向的一个数据包 `dy`，视口高 `extent`。`scroll` 按一个位移滚动内容，返回
/// 内容用掉了多少。返回边缘的位移有没有变化。
fn Overscroll::packet(
  self : Overscroll,
  dy : Float,
  phase : @ui.TouchPhase,
  extent : Float,
  now : Double,
  scroll : (Float) -> Float,
) -> Bool {
  let before = self.offset()
  let mut thrown = false
  self.follow(now)
  self.sample(dy, now)
  if phase != Moved {
    self.touched = true
  }
  if phase == Started {
    // 抓住边缘，正在回来的也抓在它现在的位置上
    self.physics.begin(extent)
    self.spent = false
    self.resting = dy == 0.0
  } else if dy != 0.0 {
    self.resting = false
  } else if self.resting && self.physics.is_dragging() {
    // 手指按下又抬起、没有移动，这一次手势被取消：GPUI 把取消报成一个位移为 0
    // 的 Moved，边缘就在按着的位置松开
    self.resting = false
    self.physics.let_go(0.0)
    self.spent = self.offset() != 0.0
    if self.spent {
      self.sampled_at = Some(now)
    }
    return self.physics.is_moving()
  }
  if self.physics.is_dragging() {
    // 已经拉出去的边缘先吃掉这个数据包；只有越过边缘回来的部分才滚动内容
    let rest = if self.offset() != 0.0 { self.physics.pull(dy) } else { dy }
    if rest != 0.0 {
      let unused = rest - scroll(rest)
      if unused.abs() > overscroll_rounding {
        self.physics.pull(unused) |> ignore
      }
    }
    if phase == Ended {
      let moving = match self.moved_at {
        Some(at) => (now - at).max(0.0) < overscroll_still
        None => false
      }
      // 只有停在末尾外面、被按着的边缘才带上手指的速度。在内容里松手，之后的
      // 惯性滚动内容，撞到边缘才抛出去
      let velocity = if moving && self.offset() != 0.0 {
        self.velocity
      } else {
        0.0
      }
      self.physics.let_go(velocity * overscroll_carry)
      thrown = true
      self.spent = self.offset() != 0.0
    }
  } else if self.spent || !self.touched {
    // 边缘回答过以后来的惯性：往内容里滚它照样滚，顶着边缘就没什么可动的了。
    // 平滑滚动的鼠标到边缘就停，和 NSScrollView 一样（macOS）
    scroll(dy) |> ignore
  } else {
    // 惯性，或者不带阶段的精确滚动：先滚动内容，撞到边缘时按它到来的速度抛
    // 出去，只一次
    let unused = dy - scroll(dy)
    if unused.abs() > overscroll_rounding {
      self.physics.let_go(self.velocity * overscroll_carry)
      thrown = true
      self.spent = true
    }
  }
  let changed = (thrown && self.physics.is_moving()) || self.offset() != before
  // 边缘开始动的时候起表，松开的时候再起一次（不管按了多久）；回弹途中来的数据包
  // 不能把上一帧以来的时间弄丢
  if thrown || (changed && self.sampled_at is None) {
    self.sampled_at = Some(now)
  }
  changed
}

///|
/// 把回弹推进到 `now`。返回还在不在动。
fn Overscroll::step(self : Overscroll, now : Double) -> Bool {
  let elapsed = match self.sampled_at {
    Some(at) => overscroll_seconds(now - at)
    None => 0.0
  }
  self.sampled_at = Some(now)
  let moving = self.physics.step(elapsed)
  if !moving {
    self.sampled_at = None
  }
  moving
}

///|
/// 立刻丢掉拉出去的位移，比如把回弹关掉的时候。
fn Overscroll::reset(self : Overscroll) -> Unit {
  self.physics.reset()
  self.sampled_at = None
  self.last_packet_at = None
  self.moved_at = None
  self.velocity = 0.0
  self.moves.clear()
  self.resting = false
  self.spent = false
  self.touched = false
}

///|
/// 应用时钟上的一段毫秒换算成秒。
fn overscroll_seconds(ms : Double) -> Float {
  Float::from_double(ms.max(0.0) / 1000.0)
}
