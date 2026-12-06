// 与 CSS 一致的缓动曲线，移植自 gpui-kit 的 `gpui_base::motion::Easing`
// （Apache-2.0）。`Transition`、`Timing` 和关键帧都用它把线性进度映射成
// 缓动后的进度。

///|
/// 分段缓动（CSS `steps()`）在哪里跳变。
#derive(Eq, Debug)
pub(all) enum StepPosition {
  /// 一开始就跳到第一级
  JumpStart
  /// 每段结束时才跳（CSS 默认）
  JumpEnd
  /// 起点和终点都停留一段，中间跳 `count - 1` 次
  JumpNone
  /// 起点和终点都跳，共 `count + 1` 次
  JumpBoth
}

///|
/// CSS `linear()` 曲线上的一点：输出值和可选的输入位置。省略的位置在两侧
/// 给出位置的点之间均匀分布。
#derive(Eq, Debug)
pub(all) struct LinearStop {
  output : Float
  input : Float?
}

///|
/// 不指定输入位置的点。
pub fn LinearStop::new(output : Float) -> LinearStop {
  { output, input: None, }
}

///|
/// 输入进度为 `input` 时输出 `output` 的点。
pub fn LinearStop::at(output : Float, input : Float) -> LinearStop {
  { output, input: Some(input), }
}

///|
/// 缓动参数不合法。
#derive(Eq, Debug)
pub(all) suberror EasingError {
  /// 贝塞尔控制点不是有限值，或 x 不在 0 到 1 之间
  InvalidBezierControlPoint
  /// 分段数为 0，或 `JumpNone` 只有一段
  InvalidStepCount
  /// `linear()` 的点少于两个、不是有限值，或输入位置不在 0 到 1 之间、倒退
  InvalidLinearStops
}

///|
/// 缓动曲线：把 0 到 1 的线性进度映射成缓动后的进度。
///
/// 关键字曲线与 CSS 的同名关键字相同。`CubicBezier` 的 y 控制点可以超出
/// 0 到 1，用来做回拉和过冲；`LinearStops` 和 `Custom` 同样可能超出。驱动
/// 不透明度、颜色这类有范围的属性时自己钳位。
pub(all) enum Easing {
  Linear
  Ease
  EaseIn
  /// `Transition` 以外的默认值
  EaseOut
  EaseInOut
  /// CSS `cubic-bezier(x1, y1, x2, y2)`，用 `Easing::cubic_bezier` 校验后构造
  CubicBezier(Float, Float, Float, Float)
  /// CSS `steps(count, position)`，用 `Easing::steps` 校验后构造
  Steps(Int32, StepPosition)
  /// CSS `linear()`：按输入位置排好的 (输入, 输出) 点，用
  /// `Easing::linear_stops` 构造
  LinearStops(Array[(Float, Float)])
  /// 任意函数
  Custom((Float) -> Float)
}

///|
pub impl Default for Easing with fn default() {
  EaseOut
}

///|
/// 校验后构造 CSS `cubic-bezier()`：控制点必须是有限值，x 在 0 到 1 之间。
pub fn Easing::cubic_bezier(
  x1 : Float,
  y1 : Float,
  x2 : Float,
  y2 : Float,
) -> Easing raise EasingError {
  if !is_finite(x1) ||
    !is_finite(x2) ||
    !is_finite(y1) ||
    !is_finite(y2) ||
    x1 < 0.0 ||
    x1 > 1.0 ||
    x2 < 0.0 ||
    x2 > 1.0 {
    raise InvalidBezierControlPoint
  }
  CubicBezier(x1, y1, x2, y2)
}

///|
/// 校验后构造 CSS `steps()`：`count` 至少为 1，`JumpNone` 至少为 2。
pub fn Easing::steps(
  count : Int32,
  position : StepPosition,
) -> Easing raise EasingError {
  if count < 1 || (position == JumpNone && count == 1) {
    raise InvalidStepCount
  }
  Steps(count, position)
}

///|
/// 构造 CSS `linear()`：至少两个点。首尾没给位置时分别取 0 和 1，中间没给
/// 位置的点在两侧给出位置的点之间均匀分布；位置必须在 0 到 1 之间且不倒退。
pub fn Easing::linear_stops(
  stops : Array[LinearStop],
) -> Easing raise EasingError {
  if stops.length() < 2 {
    raise InvalidLinearStops
  }
  for stop in stops {
    if !is_finite(stop.output) || (stop.input is Some(v) && !is_finite(v)) {
      raise InvalidLinearStops
    }
  }
  let inputs : Array[Float?] = stops.map(stop => stop.input)
  let last = inputs.length() - 1
  if inputs[0] is None {
    inputs[0] = Some(0.0)
  }
  if inputs[last] is None {
    inputs[last] = Some(1.0)
  }
  let mut anchor = 0
  while anchor < last {
    let mut next = anchor + 1
    while inputs[next] is None {
      next += 1
    }
    // 两端都已有位置：首尾在上面补过，`next` 停在有位置的点上
    let from = inputs[anchor].unwrap_or(0.0)
    let to = inputs[next].unwrap_or(1.0)
    if from < 0.0 || from > 1.0 || to < 0.0 || to > 1.0 || to < from {
      raise InvalidLinearStops
    }
    let span = Float::from_int(next - anchor)
    for i in (anchor + 1)..<next {
      inputs[i] = Some(from + (to - from) * Float::from_int(i - anchor) / span)
    }
    anchor = next
  }
  LinearStops(stops.mapi((i, stop) => (inputs[i].unwrap_or(0.0), stop.output)))
}

///|
/// 把钳到 0 到 1 的线性进度映射成缓动后的进度。
///
/// 直接构造、没经过校验的退化曲线（没有点的 `LinearStops`、不跳变的
/// `Steps`）按 `Linear` 处理。
pub fn Easing::sample(self : Easing, progress : Float) -> Float {
  let progress = clamp01(progress)
  match self {
    Linear => progress
    Ease => clamp01(cubic_bezier_at(0.25, 0.1, 0.25, 1.0, progress))
    EaseIn => clamp01(cubic_bezier_at(0.42, 0.0, 1.0, 1.0, progress))
    EaseOut => clamp01(cubic_bezier_at(0.0, 0.0, 0.58, 1.0, progress))
    EaseInOut => clamp01(cubic_bezier_at(0.42, 0.0, 0.58, 1.0, progress))
    CubicBezier(x1, y1, x2, y2) => cubic_bezier_at(x1, y1, x2, y2, progress)
    Steps(count, position) => {
      let count = Float::from_int(count)
      let (jumps, offset) : (Float, Float) = match position {
        JumpStart => (count, 1.0)
        JumpEnd => (count, 0.0)
        JumpNone => (count - 1.0, 0.0)
        JumpBoth => (count + 1.0, 1.0)
      }
      if jumps <= 0.0 {
        return progress
      }
      ((progress * count).floor() + offset).max(0.0).min(jumps) / jumps
    }
    LinearStops(stops) => {
      if stops.is_empty() {
        return progress
      }
      // 第一个输入位置大于 `progress` 的点
      let mut low = 0
      let mut high = stops.length()
      while low < high {
        let mid = (low + high) / 2
        if stops[mid].0 <= progress {
          low = mid + 1
        } else {
          high = mid
        }
      }
      if low == 0 {
        return stops[0].1
      }
      if low == stops.length() {
        return stops[stops.length() - 1].1
      }
      let (x0, y0) = stops[low - 1]
      let (x1, y1) = stops[low]
      if x0 == x1 {
        y1
      } else {
        y0 + (y1 - y0) * ((progress - x0) / (x1 - x0))
      }
    }
    Custom(f) => f(progress)
  }
}

///|
/// 单位三次贝塞尔曲线（端点 (0, 0) 和 (1, 1)）在横坐标 `t` 处的纵坐标：先解
/// `x(s) = t` 求出曲线参数 `s` 再取 `y(s)`，与 CSS 相同。输出不钳位。
fn cubic_bezier_at(
  x1 : Float,
  y1 : Float,
  x2 : Float,
  y2 : Float,
  t : Float,
) -> Float {
  let x1 = x1.to_double()
  let y1 = y1.to_double()
  let x2 = x2.to_double()
  let y2 = y2.to_double()
  let cx = 3.0 * x1
  let cy = 3.0 * y1
  let bx = 3.0 * (x2 - x1) - cx
  let by = 3.0 * (y2 - y1) - cy
  let ax = 1.0 - cx - bx
  let ay = 1.0 - cy - by
  let sample_x = (s : Double) => ((ax * s + bx) * s + cx) * s
  let sample_y = (s : Double) => {
    Float::from_double(((ay * s + by) * s + cy) * s)
  }
  let slope_x = (s : Double) => (3.0 * ax * s + 2.0 * bx) * s + cx
  let t = clamp01(t).to_double()
  // 先用牛顿法，斜率太小时退回二分
  let mut s = t
  for _ in 0..<8 {
    let error = sample_x(s) - t
    if error.abs() < 1.0e-6 {
      return sample_y(s)
    }
    let slope = slope_x(s)
    if slope.abs() < 1.0e-6 {
      break
    }
    s = (s - error / slope).max(0.0).min(1.0)
  }
  let mut low = 0.0
  let mut high = 1.0
  s = t
  for _ in 0..<32 {
    let x = sample_x(s)
    if (x - t).abs() < 1.0e-6 {
      break
    }
    if x < t {
      low = s
    } else {
      high = s
    }
    s = (low + high) / 2.0
  }
  sample_y(s)
}

///|
fn clamp01(t : Float) -> Float {
  t.max(0.0).min(1.0)
}

///|
fn is_finite(x : Float) -> Bool {
  let d = x.to_double()
  !d.is_nan() && !d.is_inf()
}
