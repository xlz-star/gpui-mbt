// 按 id 记住的数值动画，移植自 gpui-kit 的 `gpui_base::motion`（Apache-2.0）。
//
// 与 `with_animation`（从头到尾播一段固定的动画）不同，这里的动画追着一个
// 目标值走：每次渲染把当前的目标交进去，拿回这一帧该画的值。目标在中途变了，
// 就从当前值接着走，不会跳回起点。状态按 id 记在窗口里（同一父元素下 id
// 必须唯一），某一帧没用到就丢弃；动画没停时自动请求下一帧。
//
// 在视图的 `render` 里调用：
//
// ```
// let x = window.spring("indicator", if self.on { 120.0 } else { 0.0 },
//   @ui.Spring::new(420.0).with_damping(0.68))
// div().absolute().left(x)
// ```

///|
/// 能做动画的值：拆成若干个 `Double` 分量，按分量插值和模拟弹簧。分量的个数
/// 对同一类型必须固定。
pub(open) trait Animatable {
  fn to_components(Self) -> Array[Double]
  fn from_components(Array[Double]) -> Self
}

///|
pub impl Animatable for Float with fn to_components(self) {
  [self.to_double()]
}

///|
pub impl Animatable for Float with fn from_components(c) {
  Float::from_double(c[0])
}

///|
pub impl Animatable for Double with fn to_components(self) {
  [self]
}

///|
pub impl Animatable for Double with fn from_components(c) {
  c[0]
}

///|
pub impl Animatable for Point with fn to_components(self) {
  [self.x.to_double(), self.y.to_double()]
}

///|
pub impl Animatable for Point with fn from_components(c) {
  { x: Float::from_double(c[0]), y: Float::from_double(c[1]), }
}

///|
pub impl Animatable for @scene.Bounds with fn to_components(self) {
  [
    self.x.to_double(),
    self.y.to_double(),
    self.width.to_double(),
    self.height.to_double(),
  ]
}

///|
pub impl Animatable for @scene.Bounds with fn from_components(c) {
  @scene.Bounds::new(
    Float::from_double(c[0]),
    Float::from_double(c[1]),
    Float::from_double(c[2]),
    Float::from_double(c[3]),
  )
}

///|
/// 颜色按 RGBA 四个通道分别插值。
pub impl Animatable for @scene.Rgba with fn to_components(self) {
  [
    self.r.to_double(),
    self.g.to_double(),
    self.b.to_double(),
    self.a.to_double(),
  ]
}

///|
pub impl Animatable for @scene.Rgba with fn from_components(c) {
  {
    r: Float::from_double(c[0]),
    g: Float::from_double(c[1]),
    b: Float::from_double(c[2]),
    a: Float::from_double(c[3]),
  }
}

///|
/// 在 `from` 和 `to` 之间按 `progress`（0 到 1，可以超出）逐分量线性插值。
pub fn[T : Animatable] interpolate(from : T, to : T, progress : Float) -> T {
  T::from_components(
    lerp_components(from.to_components(), to.to_components(), progress),
  )
}

///|
fn lerp_components(
  from : Array[Double],
  to : Array[Double],
  progress : Float,
) -> Array[Double] {
  let t = progress.to_double()
  from.mapi((i, a) => a + (to[i] - a) * t)
}

///|
/// 平移、缩放、旋转和不透明度的组合，作为一个值一起做动画。用
/// `Div::motion_transform` 画到元素上。
#derive(Eq, Debug)
pub(all) struct MotionTransform {
  translate_x : Float
  translate_y : Float
  scale_x : Float
  scale_y : Float
  /// 顺时针旋转的弧度
  rotation : Float
  opacity : Float
}

///|
/// 不做任何变换。
pub fn MotionTransform::identity() -> MotionTransform {
  {
    translate_x: 0.0,
    translate_y: 0.0,
    scale_x: 1.0,
    scale_y: 1.0,
    rotation: 0.0,
    opacity: 1.0,
  }
}

///|
pub impl Default for MotionTransform with fn default() {
  MotionTransform::identity()
}

///|
/// 对应的仿射变换（以原点为中心）：先缩放，再旋转，最后平移。不含不透明度。
pub fn MotionTransform::to_transform(
  self : MotionTransform,
) -> @scene.Transform {
  @scene.Transform::scale(self.scale_x, self.scale_y)
  .then(@scene.Transform::rotate(self.rotation))
  .then(@scene.Transform::translate(self.translate_x, self.translate_y))
}

///|
pub impl Animatable for MotionTransform with fn to_components(self) {
  [
    self.translate_x.to_double(),
    self.translate_y.to_double(),
    self.scale_x.to_double(),
    self.scale_y.to_double(),
    self.rotation.to_double(),
    self.opacity.to_double(),
  ]
}

///|
pub impl Animatable for MotionTransform with fn from_components(c) {
  {
    translate_x: Float::from_double(c[0]),
    translate_y: Float::from_double(c[1]),
    scale_x: Float::from_double(c[2]),
    scale_y: Float::from_double(c[3]),
    rotation: Float::from_double(c[4]),
    opacity: Float::from_double(c[5]),
  }
}

// ---- 状态和过渡策略 ----

///|
/// 动画这一帧的状态。
#derive(Eq, Debug)
pub(all) enum MotionStatus {
  /// 停在目标上，没有在动
  Idle
  /// 还在延迟里
  Delayed
  Running
  /// 刚好在这一帧到达目标
  Finished
}

///|
/// 采样结果：这一帧的值和状态。
#derive(Eq, Debug)
pub(all) struct MotionValue[T] {
  value : T
  status : MotionStatus
}

///|
/// 系统要求减少动态效果时，过渡怎么处理。
#derive(Eq, Debug)
pub(all) enum ReducedMotion {
  /// 直接到达目标（默认），适合位移
  Finish
  /// 照常播放，只适合淡入淡出这类不涉及位移的效果
  Continue
}

///|
/// 过渡策略（类似 CSS transition）：时长、延迟和缓动，不决定画在哪个属性上。
/// 默认缓动是 `ease_out_cubic`。
pub struct Transition {
  duration : Double
  delay : Double
  easing : Easing
  reduced_motion : ReducedMotion
}

///|
/// 时长 `duration` 毫秒的过渡。
pub fn Transition::new(duration : Double) -> Transition {
  {
    duration,
    delay: 0.0,
    easing: Custom(ease_out_cubic),
    reduced_motion: Finish,
  }
}

///|
/// 只改这个过渡在减少动态效果时的行为；应用的设置和其它动画不受影响。
/// `Presence` 不看它，减少动态效果时总是直接到达。
pub fn Transition::with_reduced_motion(
  self : Transition,
  behavior : ReducedMotion,
) -> Transition {
  { ..self, reduced_motion: behavior, }
}

///|
/// 延迟 `delay` 毫秒后开始；为负时一开始就处在中途。
pub fn Transition::with_delay(self : Transition, delay : Double) -> Transition {
  { ..self, delay, }
}

///|
pub fn Transition::with_easing(
  self : Transition,
  easing : Easing,
) -> Transition {
  { ..self, easing, }
}

///|
pub fn Transition::duration(self : Transition) -> Double {
  self.duration
}

///|
/// 开始后 `elapsed` 毫秒、时长按 `duration` 算时的线性进度和状态。
fn Transition::progress(
  self : Transition,
  elapsed : Double,
  duration : Double,
) -> (Float, MotionStatus) {
  guard active_elapsed(self.delay, elapsed) is Some(active) else {
    return (0.0, Delayed)
  }
  if duration <= 0.0 || active >= duration {
    return (1.0, Finished)
  }
  (Float::from_double(active / duration), Running)
}

///|
/// 按自身时长算，开始后多久第一次报告 `Finished`。
fn Transition::finishes_after(self : Transition) -> Double {
  (self.delay + self.duration).max(0.0)
}

// ---- 数值过渡 ----

///|
/// 一个数值过渡的状态，值按分量存。
priv struct ValueTransition {
  mut from : Array[Double]
  /// 正在进行的过渡逻辑上的起点（反向缩短之前），即 CSS 所说的
  /// reversing-adjusted start value
  mut reversing_adjusted_start : Array[Double]
  /// 正在进行的过渡开始时的策略，换目标前一直用它
  mut policy : Transition
  mut target : Array[Double]
  mut started_at : Double
  mut reversing_factor : Float
  mut duration : Double
}

///|
/// 停在 `target` 上的过渡。
fn ValueTransition::new(
  target : Array[Double],
  policy : Transition,
  now : Double,
) -> ValueTransition {
  {
    from: target,
    reversing_adjusted_start: target,
    policy,
    target,
    started_at: now,
    reversing_factor: 1.0,
    duration: policy.duration,
  }
}

///|
/// 朝 `target` 采样一次，必要时改写状态。换了目标时从此刻的值接着走；正在
/// 进行的过渡被送回它的起点时算反向，时长按已走的比例缩短（与 CSS 相同）。
fn ValueTransition::sample(
  self : ValueTransition,
  target : Array[Double],
  policy : Transition,
  now : Double,
  reduced_motion : Bool,
) -> (Array[Double], MotionStatus) {
  if (reduced_motion && policy.reduced_motion == Finish) ||
    policy.duration <= 0.0 {
    if self.from != target || self.target != target {
      self.from = target
      self.reversing_adjusted_start = target
      self.policy = policy
      self.target = target
      self.started_at = now
      self.reversing_factor = 1.0
      self.duration = policy.duration
    }
    return (target, Finished)
  }
  // 最常见的情况：停在目标上
  if self.target == target && self.from == self.target {
    return (target, Idle)
  }
  let elapsed = (now - self.started_at).max(0.0)
  let (progress, status) = self.policy.progress(elapsed, self.duration)
  let eased = self.policy.easing.sample(progress)
  let sampled = lerp_components(self.from, self.target, eased)
  if self.target == target {
    return (sampled, status)
  }
  // 与 CSS 相同：只有进行中的过渡被送回它逻辑上的起点才算反向
  let reversing = status is (Running | Delayed) &&
    target == self.reversing_adjusted_start
  let reversing_factor : Float = if reversing {
    clamp01(
      (eased * self.reversing_factor + (1.0 - self.reversing_factor)).abs(),
    )
  } else {
    1.0
  }
  let duration = policy.duration * reversing_factor.to_double()
  // 反向时负的延迟按同样的比例缩短
  let active_policy = if reversing && policy.delay < 0.0 {
    { ..policy, delay: policy.delay * reversing_factor.to_double(), }
  } else {
    policy
  }
  self.reversing_adjusted_start = if reversing { self.target } else { sampled }
  self.policy = active_policy
  self.from = sampled
  self.target = target
  self.started_at = now
  self.reversing_factor = reversing_factor
  self.duration = duration
  let (initial, initial_status) = active_policy.progress(0.0, duration)
  (
    lerp_components(sampled, target, active_policy.easing.sample(initial)),
    initial_status,
  )
}

///|
/// 朝 `target` 过渡的当前值，见 `Window::transition_with_status`。
pub fn[T : Animatable] Window::transition(
  self : Window,
  id : String,
  target : T,
  policy : Transition,
) -> T {
  self.transition_with_status(id, target, policy).value
}

///|
/// 朝 `target` 做类似 CSS transition 的过渡，返回这一帧的值和状态。
///
/// 状态按 `id` 记住。第一次直接取目标值；之后目标变了，就从此刻的值按
/// `policy` 走向新目标。延迟或进行中时请求下一帧。在 `render` 里调用，
/// 并且只要元素还在就每帧都调用（即使暂时看不见），否则状态会被丢弃。
pub fn[T : Animatable] Window::transition_with_status(
  self : Window,
  id : String,
  target : T,
  policy : Transition,
) -> MotionValue[T] {
  let key = self.state_key(id, "transition")
  let now = self.app.now()
  let goal = target.to_components()
  let state = match self.element_state(key) {
    Some(TransitionSlot(state)) if state.target.length() == goal.length() =>
      state
    _ => {
      let state = ValueTransition::new(goal, policy, now)
      self.set_element_state(key, TransitionSlot(state))
      state
    }
  }
  let (value, status) = state.sample(
    goal,
    policy,
    now,
    self.app.reduce_motion(),
  )
  if status is (Delayed | Running) {
    self.request_animation_frame()
  }
  {
    value: if physical_equal(value, goal) {
      target
    } else {
      T::from_components(value)
    },
    status,
  }
}

///|
/// 由调用方持有的数值过渡状态，不跟元素走：虚拟列表里滚出去又滚回来的行，
/// 把它和行数据存在一起就能接着过渡。第一次采样直接取目标值，之后与
/// `Window::transition_with_status` 的算法相同。
/// 一个状态只用于同一种值；换了分量个数不同的值时从头开始。
pub struct TransitionState {
  priv mut inner : ValueTransition?
}

///|
pub fn TransitionState::new() -> TransitionState {
  { inner: None, }
}

///|
/// 朝 `target` 采样，延迟或进行中时请求下一帧。在渲染时调用；元素没画出来
/// 期间目标变了的，下次采样时开始过渡。
pub fn[T : Animatable] TransitionState::sample(
  self : TransitionState,
  target : T,
  policy : Transition,
  window : Window,
) -> MotionValue[T] {
  let now = window.app.now()
  let goal = target.to_components()
  let state = match self.inner {
    Some(state) if state.target.length() == goal.length() => state
    _ => {
      let state = ValueTransition::new(goal, policy, now)
      self.inner = Some(state)
      state
    }
  }
  let (value, status) = state.sample(
    goal,
    policy,
    now,
    window.app.reduce_motion(),
  )
  if status is (Delayed | Running) {
    window.request_animation_frame()
  }
  {
    value: if physical_equal(value, goal) {
      target
    } else {
      T::from_components(value)
    },
    status,
  }
}

// ---- 弹簧 ----

///|
/// 弹簧参数不合法。
#derive(Eq, Debug)
pub(all) suberror SpringError {
  /// 阻尼比不是有限的非负数
  InvalidDamping
  /// 容差不是有限的正数
  InvalidEpsilon
}

///|
/// 弹簧策略，见 `Window::spring`。
///
/// 和过渡不同，弹簧换目标时保留速度：中途反向的值会先减速再掉头，而不是
/// 以新曲线的初速度突然折返。适合选中指示条这类可能连续换目标的位置。
pub struct Spring {
  response : Double
  damping : Double
  epsilon : Double
  travel : Bool
}

///|
/// 约 `response` 毫秒到达目标、不过冲的弹簧。
///
/// `response` 不是过渡那种时长：弹簧没有确定的终点，这是无阻尼时振荡一周的
/// 周期，是动起来的快慢尺度；剩下不到百分之一的距离会继续收敛，直到进入
/// `with_epsilon` 的容差。为 0 时直接取目标值。
pub fn Spring::new(response : Double) -> Spring {
  { response, damping: 1.0, epsilon: default_spring_epsilon, travel: true, }
}

///|
/// 默认的收敛容差（与 GPUI 相同），适合 0 到 1 的值。
let default_spring_epsilon : Double = 0.001

///|
/// 阻尼比，默认 1（不过冲）。小于 1 时越过目标再回来，大于 1 时慢慢靠近。
/// 高度、不透明度这类受周围几何约束的值保持默认。不合法时中止程序，参数
/// 来自配置或用户输入时用 `try_with_damping`。
pub fn Spring::with_damping(self : Spring, ratio : Double) -> Spring {
  self.try_with_damping(ratio) catch {
    _ => abort("spring damping must be finite and non-negative")
  }
}

///|
pub fn Spring::try_with_damping(
  self : Spring,
  ratio : Double,
) -> Spring raise SpringError {
  if ratio.is_nan() || ratio.is_inf() || ratio < 0.0 {
    raise InvalidDamping
  }
  { ..self, damping: ratio, }
}

///|
/// 是否走向目标；为 `false` 时直接取目标值。拖动中的值不能落后于指针，
/// 拖动期间关掉，松开后再打开，就从松开时的值接着走。
pub fn Spring::with_travel(self : Spring, travel : Bool) -> Spring {
  { ..self, travel, }
}

///|
/// 收敛容差，单位与目标值相同。像素值可以放宽到 0.1 左右，更早停下、少画
/// 几帧亚像素的移动。不合法时中止程序，参数不可信时用 `try_with_epsilon`。
pub fn Spring::with_epsilon(self : Spring, epsilon : Double) -> Spring {
  self.try_with_epsilon(epsilon) catch {
    _ => abort("spring epsilon must be finite and greater than zero")
  }
}

///|
pub fn Spring::try_with_epsilon(
  self : Spring,
  epsilon : Double,
) -> Spring raise SpringError {
  if epsilon.is_nan() || epsilon.is_inf() || epsilon <= 0.0 {
    raise InvalidEpsilon
  }
  { ..self, epsilon, }
}

///|
pub fn Spring::epsilon(self : Spring) -> Double {
  self.epsilon
}

///|
/// 对应的物理参数；`response` 必须大于 0。
pub fn Spring::config(self : Spring) -> SpringConfig {
  let frequency = 2.0 * @math.PI / (self.response / 1000.0)
  SpringConfig::new(frequency * frequency, 2.0 * self.damping * frequency, 1.0)
}

///|
/// 阻尼谐振子的物理参数（移植自 gpui-ce 的 `SpringConfig`，Apache-2.0）：
/// 刚度 k、粘滞阻尼系数 c 和质量 m。时间单位是秒。
#derive(Eq, Debug)
pub(all) struct SpringConfig {
  stiffness : Double
  damping : Double
  mass : Double
}

///|
pub fn SpringConfig::new(
  stiffness : Double,
  damping : Double,
  mass : Double,
) -> SpringConfig {
  { stiffness, damping, mass, }
}

///|
/// 弹簧此刻的位置和速度（每秒）。
#derive(Eq, Debug)
pub(all) struct SpringState {
  position : Double
  velocity : Double
}

///|
/// 固有角频率 ω₀ 和阻尼比 ζ。
pub fn SpringConfig::canonical(self : SpringConfig) -> (Double, Double) {
  (
    (self.stiffness / self.mass).sqrt(),
    self.damping / (2.0 * (self.stiffness * self.mass).sqrt()),
  )
}

///|
let critical_damping_tolerance : Double = 1.0e-4

///|
/// 目标在 `delta_time` 秒内不动时，弹簧走到哪里。解析解，与帧率无关，并且
/// 保留速度：中途换目标不会重新开始。
pub fn SpringConfig::step(
  self : SpringConfig,
  state : SpringState,
  target : Double,
  delta_time : Double,
) -> SpringState {
  let (p00, p01, p10, p11) = self.propagator(delta_time)
  let displacement = state.position - target
  {
    position: target + p00 * displacement + p01 * state.velocity,
    velocity: p10 * displacement + p11 * state.velocity,
  }
}

///|
/// 目标不动时的状态转移矩阵（按行展开）：欠阻尼、过阻尼、临界阻尼各用对应
/// 的解析式。
pub fn SpringConfig::propagator(
  self : SpringConfig,
  delta_time : Double,
) -> (Double, Double, Double, Double) {
  let (omega, zeta) = self.canonical()
  if zeta < 1.0 - critical_damping_tolerance {
    let decay = zeta * omega
    let damped = omega * (1.0 - zeta * zeta).sqrt()
    let e = @math.exp(-decay * delta_time)
    let sine = @math.sin(damped * delta_time)
    let cosine = @math.cos(damped * delta_time)
    let sine_over = sine / damped
    (
      e * (cosine + decay * sine_over),
      e * sine_over,
      -e * omega * omega * sine_over,
      e * (cosine - decay * sine_over),
    )
  } else if zeta > 1.0 + critical_damping_tolerance {
    let root = (zeta * zeta - 1.0).sqrt()
    let root_sum = zeta + root
    let slow = -omega / root_sum
    let fast = -omega * root_sum
    let denominator = slow - fast
    let slow_e = @math.exp(slow * delta_time)
    let fast_e = @math.exp(fast * delta_time)
    (
      (-fast * slow_e + slow * fast_e) / denominator,
      (slow_e - fast_e) / denominator,
      slow * fast * (fast_e - slow_e) / denominator,
      (slow * slow_e - fast * fast_e) / denominator,
    )
  } else {
    let e = @math.exp(-omega * delta_time)
    (
      e * (1.0 + omega * delta_time),
      e * delta_time,
      -e * omega * omega * delta_time,
      e * (1.0 - omega * delta_time),
    )
  }
}

///|
/// 位移和速度是否都进入容差：速度和 `epsilon * ω₀` 比较。
pub fn SpringConfig::is_settled(
  self : SpringConfig,
  state : SpringState,
  target : Double,
  epsilon : Double,
) -> Bool {
  let (omega, _) = self.canonical()
  !epsilon.is_nan() &&
  !epsilon.is_inf() &&
  epsilon >= 0.0 &&
  (state.position - target).abs() <= epsilon &&
  state.velocity.abs() <= epsilon * omega
}

///|
/// 一个弹簧的状态，每个分量一组位置和速度。
priv struct SpringTransition {
  mut states : Array[SpringState]
  mut target : Array[Double]
  mut updated_at : Double
}

///|
fn SpringTransition::settle(
  self : SpringTransition,
  target : Array[Double],
  now : Double,
) -> Unit {
  self.states = target.map(position => { position, velocity: 0.0, })
  self.target = target
  self.updated_at = now
}

///|
/// 弹簧朝 `target` 运动的当前值。
///
/// 状态按 `id` 记住。第一次直接取目标值；之后目标变了，保留此刻的位置和
/// 速度转向新目标，所以被打断的弹簧是拐弯而不是重来。没停下时请求下一帧。
/// 多分量的值每个分量各是一个弹簧，全部收敛才算停下。在 `render` 里调用，
/// 元素还在时每帧都调用。
pub fn[T : Animatable] Window::spring(
  self : Window,
  id : String,
  target : T,
  policy : Spring,
) -> T {
  let key = self.state_key(id, "spring")
  let now = self.app.now()
  let goal = target.to_components()
  let state = match self.element_state(key) {
    Some(SpringSlot(state)) if state.target.length() == goal.length() => state
    _ => {
      let state = { states: [], target: goal, updated_at: now, }
      state.settle(goal, now)
      self.set_element_state(key, SpringSlot(state))
      state
    }
  }
  // 最常见的情况：停在目标上，不用推进也不用请求下一帧
  let mut at_rest = true
  for i, s in state.states {
    if s.position != goal[i] || s.velocity != 0.0 {
      at_rest = false
      break
    }
  }
  if at_rest {
    return target
  }
  if self.app.reduce_motion() || !policy.travel || policy.response <= 0.0 {
    state.settle(goal, now)
    return target
  }
  // 先按上一个目标推进刚过去的这段时间，再换成新目标
  let elapsed = (now - state.updated_at).max(0.0) / 1000.0
  let config = policy.config()
  let stepped = state.states.mapi((i, s) => {
    config.step(s, state.target[i], elapsed)
  })
  let mut settled = true
  for i, s in stepped {
    if !config.is_settled(s, goal[i], policy.epsilon) {
      settled = false
      break
    }
  }
  if settled {
    state.settle(goal, now)
    return target
  }
  state.states = stepped
  state.target = goal
  state.updated_at = now
  self.request_animation_frame()
  T::from_components(stepped.map(s => s.position))
}

// ---- 关键帧 ----

///|
/// 关键帧：`offset`（0 到 1）处的值，以及从这一帧到下一帧用的缓动（默认线性）。
pub struct Keyframe[T] {
  offset : Float
  value : T
  easing : Easing
}

///|
pub fn[T] Keyframe::new(offset : Float, value : T) -> Keyframe[T] {
  { offset, value, easing: Linear, }
}

///|
/// 从这一帧到下一帧用的缓动。
pub fn[T] Keyframe::with_easing(
  self : Keyframe[T],
  easing : Easing,
) -> Keyframe[T] {
  { ..self, easing, }
}

///|
/// 关键帧不合法。
#derive(Eq, Debug)
pub(all) suberror KeyframeError {
  TooFewFrames
  OffsetNotFinite
  OffsetOutOfRange
  OffsetsNotMonotonic
  /// 第一帧不在 0 或最后一帧不在 1
  MissingEndpoint
}

///|
/// 校验过的一组关键帧。
pub struct Keyframes[T] {
  frames : Array[Keyframe[T]]
}

///|
/// 至少两帧，位置是 0 到 1 之间的有限值、不倒退，首帧在 0、末帧在 1。
pub fn[T] Keyframes::new(
  frames : Array[Keyframe[T]],
) -> Keyframes[T] raise KeyframeError {
  if frames.length() < 2 {
    raise TooFewFrames
  }
  for frame in frames {
    if !is_finite(frame.offset) {
      raise OffsetNotFinite
    }
  }
  for frame in frames {
    if frame.offset < 0.0 || frame.offset > 1.0 {
      raise OffsetOutOfRange
    }
  }
  for i in 1..<frames.length() {
    if frames[i - 1].offset > frames[i].offset {
      raise OffsetsNotMonotonic
    }
  }
  if frames[0].offset != 0.0 || frames[frames.length() - 1].offset != 1.0 {
    raise MissingEndpoint
  }
  { frames: frames.copy(), }
}

///|
/// 进度 `progress`（钳到 0 到 1）处的值：找到所在的两帧，按前一帧的缓动插值。
pub fn[T : Animatable] Keyframes::sample(
  self : Keyframes[T],
  progress : Float,
) -> T {
  let progress = clamp01(progress)
  let frames = self.frames
  // 第一个位置大于 `progress` 的帧
  let mut low = 0
  let mut high = frames.length()
  while low < high {
    let mid = (low + high) / 2
    if frames[mid].offset <= progress {
      low = mid + 1
    } else {
      high = mid
    }
  }
  if low == 0 {
    return frames[0].value
  }
  if low == frames.length() {
    return frames[frames.length() - 1].value
  }
  let from = frames[low - 1]
  let to = frames[low]
  if from.offset == to.offset {
    return to.value
  }
  let segment = (progress - from.offset) / (to.offset - from.offset)
  interpolate(from.value, to.value, from.easing.sample(segment))
}

///|
pub fn[T] Keyframes::length(self : Keyframes[T]) -> Int32 {
  self.frames.length()
}

///|
/// 切换点不合法。
#derive(Eq, Debug)
pub(all) suberror DiscreteError {
  InvalidSwitchPoint
}

///|
/// 不能插值的值：进度到 `switch_at`（默认 0.5）时从 `from` 换成 `to`。
pub struct Discrete[T] {
  from : T
  to : T
  switch_at : Float
}

///|
pub fn[T] Discrete::new(from : T, to : T) -> Discrete[T] {
  { from, to, switch_at: 0.5, }
}

///|
pub fn[T] Discrete::switch_at(
  self : Discrete[T],
  progress : Float,
) -> Discrete[T] raise DiscreteError {
  if !is_finite(progress) || progress < 0.0 || progress > 1.0 {
    raise InvalidSwitchPoint
  }
  { ..self, switch_at: progress, }
}

///|
pub fn[T] Discrete::sample(self : Discrete[T], progress : Float) -> T {
  if progress < self.switch_at {
    self.from
  } else {
    self.to
  }
}

///|
/// 按 `timing` 播放关键帧，返回这一帧的值；延迟或播放中时请求下一帧。
///
/// `id` 记住开始的时间，同一个 id 重新渲染时接着播，不会因为每次重建
/// `keyframes` 和 `timing` 而重来。要重播就在 id 里带上应用自己维护的代数，
/// 例如 `"notice-enter-\{generation}"`。减少动态效果时直接取终点。
pub fn[T : Animatable] Window::animate_keyframes(
  self : Window,
  id : String,
  keyframes : Keyframes[T],
  timing : Timing,
) -> MotionValue[T] {
  let key = self.state_key(id, "keyframes")
  let now = self.app.now()
  let started_at = match self.element_state(key) {
    Some(KeyframesSlot(start)) => start
    _ => {
      self.set_element_state(key, KeyframesSlot(now))
      now
    }
  }
  if self.app.reduce_motion() {
    return { value: keyframes.sample(1.0), status: Finished, }
  }
  let sample = timing.sample((now - started_at).max(0.0))
  let status : MotionStatus = match sample.phase {
    Before => Delayed
    Active => Running
    After => Finished
  }
  if status is (Delayed | Running) {
    self.request_animation_frame()
  }
  { value: keyframes.sample(sample.directed_progress), status, }
}
