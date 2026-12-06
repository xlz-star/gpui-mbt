// 滑块的数值部分，移植自 gpui-kit 的 `slider.rs`（Apache-2.0）：值（单个或
// 一个范围）、值和位置的换算、取整到步长、按键移动。都是不依赖界面的纯函数，
// 方便单独测试。

///|
/// 值和滑钮位置的对应关系。
pub(all) enum ValueMapping {
  /// 位置和值成正比
  Linear
  /// 对数：每走相同的距离值乘上相同的倍数，适合频率这类跨好几个数量级的值。
  /// 要求 `min` 大于 0 且小于 `max`
  Logarithmic
  /// 自定义：`to_normalized` 把值换成 0 到 1 的位置，`from_normalized` 反过来。
  /// 输入输出越界或不是有限数时按范围夹住
  Custom(
    to_normalized~ : (Double) -> Double,
    from_normalized~ : (Double) -> Double,
  )
}

///|
pub fn ValueMapping::custom(
  to_normalized : (Double) -> Double,
  from_normalized : (Double) -> Double,
) -> ValueMapping {
  Custom(to_normalized~, from_normalized~)
}

///|
fn ValueMapping::is_logarithmic(self : ValueMapping) -> Bool {
  self is Logarithmic
}

///|
/// 滑块的值：一个滑钮是单个值，两个滑钮是 `起点..终点`。
#derive(Eq)
priv enum SliderValue {
  Single(Double)
  Range(Double, Double)
}

///|
fn SliderValue::start(self : SliderValue) -> Double {
  match self {
    Single(value) => value
    Range(start, _) => start
  }
}

///|
fn SliderValue::end(self : SliderValue) -> Double {
  match self {
    Single(value) => value
    Range(_, end) => end
  }
}

///|
fn SliderValue::is_range(self : SliderValue) -> Bool {
  self is Range(_, _)
}

///|
/// 起点滑钮不会越过终点滑钮。
fn SliderValue::set_start(self : SliderValue, value : Double) -> SliderValue {
  match self {
    Range(_, end) => Range(value.min(end), end)
    Single(_) => Single(value)
  }
}

///|
fn SliderValue::set_end(self : SliderValue, value : Double) -> SliderValue {
  match self {
    Range(start, _) => Range(start, value.max(start))
    Single(_) => Single(value)
  }
}

///|
/// 夹在 `min..max` 里。不用 `clamp`：构造过程中 `min` 可能暂时大于 `max`。
fn clamp_loose(value : Double, min : Double, max : Double) -> Double {
  value.min(max).max(min)
}

///|
fn is_finite(value : Double) -> Bool {
  !value.is_nan() && !value.is_inf()
}

///|
/// `step` 能不能把范围分成一步一步：正的有限数。
fn is_step(step : Double) -> Bool {
  step > 0.0 && is_finite(step)
}

///|
/// 从 `min` 数起、离 `value` 最近的一步，夹在范围里。`step` 不是正的有限数时值
/// 是连续的，原样返回。
fn snap_to_step(
  value : Double,
  min : Double,
  max : Double,
  step : Double,
) -> Double {
  if !is_step(step) {
    return value
  }
  clamp_loose(min + ((value - min) / step).round() * step, min, max)
}

///|
/// 方向键走一步的距离，也是连续滑块（`step` 不是正的有限数）里每步的大小：
/// 范围的百分之一。
fn accessibility_step(min : Double, max : Double, step : Double) -> Double {
  if is_step(step) {
    step
  } else {
    (max - min) / 100.0
  }
}

///|
/// 值能不能在 `min..=max` 里按步移动：值、边界是 NaN，`min` 大于 `max`，
/// 或者范围的起点超过终点，都不行。
fn steppable(value : SliderValue, min : Double, max : Double) -> Bool {
  let start = value.start()
  let end = value.end()
  min <= max &&
  !start.is_nan() &&
  !end.is_nan() &&
  (!value.is_range() || start <= end)
}

///|
/// 把 `value` 的终点（`start` 为真且是范围时是起点）改成 `target`，取整到步长，
/// 夹在 `min..=max` 里，不越过另一个滑钮。
fn thumb_value_at(
  value : SliderValue,
  start : Bool,
  target : Double,
  min : Double,
  max : Double,
  step : Double,
) -> SliderValue {
  let next = clamp_loose(snap_to_step(target, min, max, step), min, max)
  if start && value.is_range() {
    value.set_start(next)
  } else {
    value.set_end(next)
  }
}

///|
/// 把滑钮移动 `delta`，落在从 `min` 数起的步长格子上，停在另一个滑钮和范围两端
/// 之内。不能移动的值（见 `steppable`）原样返回。
fn step_thumb(
  value : SliderValue,
  start : Bool,
  delta : Double,
  min : Double,
  max : Double,
  step : Double,
) -> SliderValue {
  guard steppable(value, min, max) else { return value }
  let current = if start && value.is_range() {
    value.start()
  } else {
    value.end()
  }
  thumb_value_at(value, start, current + delta, min, max, step)
}

///|
/// 翻页键移动的步数。
let page_steps : Double = 10.0

///|
/// 一次按键让滑钮走多远：方向键一步，PageUp、PageDown 十步，Home、End 到两头。
/// 别的按键、带修饰键的按键是 `None`。横排的滑块在右到左的布局里往左增大。
fn key_delta(
  keystroke : @ui.Keystroke,
  axis : @ui.Axis,
  rtl : Bool,
  step : Double,
  range : Double,
) -> Double? {
  let m = keystroke.modifiers
  if m.control || m.alt || m.shift || m.platform {
    return None
  }
  let toward_end = if axis is Horizontal && rtl { -step } else { step }
  match keystroke.key {
    "right" => Some(toward_end)
    "left" => Some(-toward_end)
    "up" => Some(step)
    "down" => Some(-step)
    "pageup" => Some(step * page_steps)
    "pagedown" => Some(-step * page_steps)
    "home" => Some(-range)
    "end" => Some(range)
    _ => None
  }
}

///|
/// 滑块的取值范围和换算方式。
priv struct SliderScale {
  min : Double
  max : Double
  step : Double
  mapping : ValueMapping
}

///|
/// 0 到 1 的位置换成值。
fn SliderScale::percentage_to_value(
  self : SliderScale,
  percentage : Double,
) -> Double {
  match self.mapping {
    Linear => self.min + (self.max - self.min) * percentage
    Logarithmic => {
      // 位置是 0 时是 min，是 1 时是 max；夹一下免得浮点误差越界
      let base = self.max / self.min
      clamp_loose(@math.pow(base, percentage) * self.min, self.min, self.max)
    }
    Custom(from_normalized~, ..) => {
      let percentage = if is_finite(percentage) {
        percentage.clamp(min=0.0, max=1.0)
      } else {
        0.0
      }
      let value = from_normalized(percentage)
      if is_finite(value) {
        // 不用 `clamp`：构造过程中 `min` 可能暂时大于 `max`
        clamp_loose(value, self.min, self.max)
      } else {
        self.min
      }
    }
  }
}

///|
/// 值换成 0 到 1 的位置。
fn SliderScale::value_to_percentage(
  self : SliderScale,
  value : Double,
) -> Double {
  match self.mapping {
    Linear => {
      let range = self.max - self.min
      if range <= 0.0 {
        0.0
      } else {
        (value - self.min) / range
      }
    }
    Logarithmic => {
      let base = self.max / self.min
      (@math.ln(value / self.min) / @math.ln(base)).clamp(min=0.0, max=1.0)
    }
    Custom(to_normalized~, ..) => {
      let value = if is_finite(value) {
        clamp_loose(value, self.min, self.max)
      } else {
        self.min
      }
      let percentage = to_normalized(value)
      if is_finite(percentage) {
        percentage.clamp(min=0.0, max=1.0)
      } else {
        0.0
      }
    }
  }
}

///|
/// 滑钮的位置（0 到 1）：单个值时起点是 0，终点是值的位置。值超出范围时
/// 滑钮停在较近的一端，值本身不动。
fn SliderScale::percentages(
  self : SliderScale,
  value : SliderValue,
) -> (Double, Double) {
  match value {
    Single(v) =>
      (0.0, self.value_to_percentage(clamp_loose(v, self.min, self.max)))
    Range(a, b) =>
      (
        self.value_to_percentage(clamp_loose(a, self.min, self.max)),
        self.value_to_percentage(clamp_loose(b, self.min, self.max)),
      )
  }
}

///|
/// 指针在离最小一端 `along` 处、轨道总长 `total` 时的新值：`is_start` 移动范围的
/// 起点，否则移动终点；滑钮不越过另一个，值取整到步长。
fn SliderScale::value_at(
  self : SliderScale,
  value : SliderValue,
  along : Double,
  total : Double,
  is_start : Bool,
) -> SliderValue {
  let (start_p, end_p) = self.percentages(value)
  let percentage = along.clamp(min=0.0, max=total) / total
  let percentage = if is_start {
    percentage.clamp(min=0.0, max=end_p)
  } else {
    percentage.clamp(min=start_p, max=1.0)
  }
  let next = snap_to_step(
    self.percentage_to_value(percentage),
    self.min,
    self.max,
    self.step,
  )
  if is_start {
    value.set_start(next)
  } else {
    value.set_end(next)
  }
}

///|
/// 指针更靠近范围的起点滑钮还是终点滑钮。
fn SliderScale::is_nearer_start(
  self : SliderScale,
  value : SliderValue,
  along : Double,
  total : Double,
) -> Bool {
  let (start_p, end_p) = self.percentages(value)
  let center = ((end_p - start_p) / 2.0 + start_p) * total
  along < center
}
