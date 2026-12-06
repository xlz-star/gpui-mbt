// 与 CSS 动画一致的时间轴：延迟（可以为负）、播放次数和方向，移植自 gpui-kit
// 的 `gpui_base::motion::Timing`（Apache-2.0）。时间都是毫秒。

///|
/// 播放次数。
#derive(Eq, Debug)
pub(all) enum IterationCount {
  Finite(Int32)
  Infinite
}

///|
/// 播放方向。
#derive(Eq, Debug)
pub(all) enum PlaybackDirection {
  Normal
  Reverse
  /// 奇数次（从 0 数）反向
  Alternate
  /// 偶数次反向
  AlternateReverse
}

///|
/// 时间轴所处的阶段。
#derive(Eq, Debug)
pub(all) enum MotionPhase {
  /// 还在延迟里
  Before
  Active
  /// 已经播完
  After
}

///|
/// 时间轴在某一时刻的采样。
#derive(Eq, Debug)
pub(all) struct TimingSample {
  phase : MotionPhase
  /// 按方向翻转、再经过缓动的进度
  directed_progress : Float
  /// 第几次播放，从 0 数
  iteration : Int32
  active : Bool
  finished : Bool
}

///|
/// 时间轴：`duration` 毫秒一次，默认播放一次、正向、线性、没有延迟。
pub struct Timing {
  delay : Double
  duration : Double
  iterations : IterationCount
  direction : PlaybackDirection
  easing : Easing
}

///|
pub fn Timing::new(duration : Double) -> Timing {
  {
    delay: 0.0,
    duration,
    iterations: Finite(1),
    direction: Normal,
    easing: Linear,
  }
}

///|
/// 延迟 `delay` 毫秒后开始；为负时一开始就处在播放中途。
pub fn Timing::with_delay(self : Timing, delay : Double) -> Timing {
  { ..self, delay, }
}

///|
pub fn Timing::with_iterations(
  self : Timing,
  iterations : IterationCount,
) -> Timing {
  { ..self, iterations, }
}

///|
pub fn Timing::with_direction(
  self : Timing,
  direction : PlaybackDirection,
) -> Timing {
  { ..self, direction, }
}

///|
pub fn Timing::with_easing(self : Timing, easing : Easing) -> Timing {
  { ..self, easing, }
}

///|
/// 开始后过了 `elapsed` 毫秒时的采样。
pub fn Timing::sample(self : Timing, elapsed : Double) -> TimingSample {
  guard active_elapsed(self.delay, elapsed) is Some(active) else {
    return {
      phase: Before,
      directed_progress: self.easing.sample(self.directed(0, 0.0)),
      iteration: 0,
      active: false,
      finished: false,
    }
  }
  let finite = match self.iterations {
    Finite(count) => Some(count)
    Infinite => None
  }
  if self.duration <= 0.0 || finite == Some(0) {
    return self.after_sample(finite.unwrap_or(1))
  }
  if finite is Some(count) && active >= self.duration * count.to_double() {
    return self.after_sample(count)
  }
  let iterations = (active / self.duration).floor()
  let progress = (active - iterations * self.duration) / self.duration
  let iteration = iterations.to_int()
  {
    phase: Active,
    directed_progress: self.easing.sample(
      self.directed(iteration, Float::from_double(progress)),
    ),
    iteration,
    active: true,
    finished: false,
  }
}

///|
fn Timing::after_sample(self : Timing, count : Int32) -> TimingSample {
  let iteration = (count - 1).max(0)
  {
    phase: After,
    directed_progress: self.easing.sample(self.directed(iteration, 1.0)),
    iteration,
    active: false,
    finished: true,
  }
}

///|
fn Timing::directed(
  self : Timing,
  iteration : Int32,
  progress : Float,
) -> Float {
  let reverse = match self.direction {
    Normal => false
    Reverse => true
    Alternate => iteration % 2 == 1
    AlternateReverse => iteration % 2 == 0
  }
  if reverse {
    1.0 - progress
  } else {
    progress
  }
}

///|
/// 开始后过了 `elapsed` 毫秒时，去掉延迟后已经播放的时间；还在延迟里时为
/// `None`。负的延迟算作已经播放了那么久。
fn active_elapsed(delay : Double, elapsed : Double) -> Double? {
  if delay >= 0.0 {
    if elapsed < delay {
      None
    } else {
      Some(elapsed - delay)
    }
  } else {
    Some((elapsed - delay).max(0.0))
  }
}
