///|
/// 一段动画：持续 `duration` 毫秒，进度（0 到 1）经 `easing` 映射后交给动画
/// 函数。默认只播放一次、线性。用法见 `with_animation`。
struct Animation {
  duration : Double
  oneshot : Bool
  easing : (Float) -> Float
}

///|
pub fn Animation::new(duration : Double) -> Animation {
  { duration, oneshot: true, easing: linear, }
}

///|
/// 循环播放：播完一遍从头再来。
pub fn Animation::repeat(self : Animation) -> Animation {
  { ..self, oneshot: false, }
}

///|
/// 设置缓动函数：把线性进度（0 到 1）映射成交给动画函数的进度。
pub fn Animation::with_easing(
  self : Animation,
  easing : (Float) -> Float,
) -> Animation {
  { ..self, easing, }
}

// ---- 缓动函数（与 GPUI 相同） ----

///|
/// 线性：进度原样交出。
pub fn linear(t : Float) -> Float {
  t
}

///|
/// 先慢后快（平方）。
pub fn quadratic(t : Float) -> Float {
  t * t
}

///|
/// 两头慢、中间快（分段二次）。
pub fn ease_in_out(t : Float) -> Float {
  if t < 0.5 {
    t * t * 2.0
  } else {
    let u = t * -2.0 + 2.0
    -(u * u) / 2.0 + 1.0
  }
}

///|
/// 先快后慢（五次）。
pub fn ease_out_quint(t : Float) -> Float {
  let u = -t + 1.0
  -(u * u * u * u * u) + 1.0
}

///|
/// 来回：前一半按 `easing` 从 0 走到 1，后一半原路返回。
pub fn bounce(easing : (Float) -> Float) -> (Float) -> Float {
  t => if t < 0.5 { easing(t * 2.0) } else { easing((-t + 1.0) * 2.0) }
}

///|
/// 在 `min` 和 `max` 之间来回（两头慢、中间快），配合 `repeat` 做呼吸效果。
pub fn pulsating_between(min : Float, max : Float) -> (Float) -> Float {
  let pulse = bounce(ease_in_out)
  t => min + (max - min) * pulse(t)
}

///|
/// 三次方先快后慢，适合进场。`Transition` 的默认缓动。
pub fn ease_out_cubic(t : Float) -> Float {
  let u = -clamp01(t) + 1.0
  -(u * u * u) + 1.0
}

///|
/// 三次方先慢后快，适合退场。
pub fn ease_in_cubic(t : Float) -> Float {
  let t = clamp01(t)
  t * t * t
}

///|
/// 三次方两头慢、中间快，适合位移。
pub fn ease_in_out_cubic(t : Float) -> Float {
  let t = clamp01(t)
  if t < 0.5 {
    4.0 * t * t * t
  } else {
    let u = t * -2.0 + 2.0
    -(u * u * u) / 2.0 + 1.0
  }
}

// ---- 动画元素 ----

///|
/// 动画播放到哪：当前段开始的时间（`App::now` 的时间基）和段的下标。
priv struct AnimationState {
  mut start : Double
  mut index : Int32
}

///|
/// 按全局元素编号取动画状态：本帧第一次用到时沿用上一帧的，没有就从 `now`
/// 开始。
fn Window::animation_state(
  self : Window,
  global_id : String,
  now : Double,
) -> AnimationState {
  match self.element_state(global_id) {
    Some(AnimationSlot(state)) => state
    _ => {
      let state = { start: now, index: 0, }
      self.set_element_state(global_id, AnimationSlot(state))
      state
    }
  }
}

///|
/// 减少动态效果时动画停在哪：遇到循环的段停在它的起点，否则停在最后一段的
/// 终点。
fn reduced(animations : Array[Animation]) -> (Int32, Float) {
  for i, animation in animations {
    if !animation.oneshot {
      return (i, (animation.easing)(0.0))
    }
  }
  let last = animations.length() - 1
  (last, (animations[last].easing)(1.0))
}

///|
/// 把动画推进到 `now`，返回（当前段，缓动后的进度，是否全部播完）。只播一次
/// 的段播完后，多出的时间算进下一段；循环的段一直停在这一段；时长不大于 0 的
/// 段当作立刻播完。
fn advance(
  animations : Array[Animation],
  state : AnimationState,
  now : Double,
) -> (Int32, Float, Bool) {
  let animation = animations[state.index]
  let elapsed = (now - state.start).max(0.0)
  if animation.duration > 0.0 {
    let progress = elapsed / animation.duration
    if progress < 1.0 {
      return (
        state.index,
        (animation.easing)(Float::from_double(progress)),
        false,
      )
    }
    if !animation.oneshot {
      let t = Float::from_double(progress - progress.floor())
      return (state.index, (animation.easing)(t), false)
    }
  }
  if state.index == animations.length() - 1 {
    return (state.index, (animation.easing)(1.0), true)
  }
  state.start += animation.duration.max(0.0)
  state.index += 1
  advance(animations, state, now)
}

///|
/// 带动画的元素：布局时按进度构建子元素，之后的阶段交给子元素。
priv struct AnimationElement {
  id : String
  animations : Array[Animation]
  build : (Int32, Float) -> AnyElement
  mut child : AnyElement?
}

///|
impl Element for AnimationElement with fn request_layout(self, window) {
  window.with_element_id(Some(self.id), () => {
    let (index, t) = if window.app.reduce_motion() {
      reduced(self.animations)
    } else {
      let now = window.app.now()
      let state = window.animation_state(window.global_element_id(), now)
      let (index, t, done) = advance(self.animations, state, now)
      if !done {
        window.request_animation_frame()
      }
      (index, t)
    }
    let child = (self.build)(index, t)
    self.child = Some(child)
    child.request_layout(window)
  })
}

///|
impl Element for AnimationElement with fn prepaint(self, bounds, window) {
  if self.child is Some(child) {
    // 子元素的布局节点就是本元素的节点，位置相同
    window.with_element_id(Some(self.id), () => {
      child.bounds = bounds
      child.element.prepaint(bounds, window)
    })
  }
}

///|
impl Element for AnimationElement with fn paint(self, _bounds, window) {
  if self.child is Some(child) {
    child.paint(window)
  }
}

///|
/// 给元素加动画：每帧按进度 `t`（经过缓动，0 到 1）调用 `animator(element, t)`，
/// 画出它返回的元素。`id` 接在父元素的编号路径后面，用来跨帧记住动画开始的
/// 时间；某一帧没有画到它，下次出现时从头播放。没播完时每帧请求重绘。
///
/// 接在构建链末尾使用，例如淡入：
/// `div().child("你好") |> with_animation("fade-in", Animation::new(300.0), (d, t) => d.opacity(t))`
pub fn[E : IntoElement] with_animation(
  element : E,
  id : String,
  animation : Animation,
  animator : (E, Float) -> E,
) -> AnyElement {
  with_animations(element, id, [animation], (element, _, t) => {
    animator(element, t)
  })
}

///|
/// 依次播放几段动画：只播一次的一段播完后接着播下一段，`animator` 多拿到当前
/// 段的下标。遇到循环播放的一段，会一直停在这一段。`animations` 为空时原样
/// 画出元素。
pub fn[E : IntoElement] with_animations(
  element : E,
  id : String,
  animations : Array[Animation],
  animator : (E, Int32, Float) -> E,
) -> AnyElement {
  if animations.is_empty() {
    return element.into_any()
  }
  AnyElement::new(AnimationElement::{
    id,
    animations,
    build: (index, t) => animator(element, index, t).into_any(),
    child: None,
  })
}
