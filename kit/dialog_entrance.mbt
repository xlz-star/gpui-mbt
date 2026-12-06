// 对话框的入场、退场方式，移植自 gpui-kit 的 `dialog/entrance.rs`
// （Apache-2.0）。入场的位移在 `Positioner` 定好位置之后才知道最终的落点，
// 所以位移不改布局：`FadeSlide` 在 `Positioner::on_position` 里改元素的变换，
// 绘制、命中都跟着走。

///|
/// 对话框和警示对话框共用的入场方式。关闭时按同样的方式退出：表面和背景
/// 一起倒着播放。减少动态效果时每一种都直接显示最终状态，`None` 开关都只用
/// 一帧。
#derive(Eq, Debug)
pub(all) enum DialogEntrance {
  /// 从窗口顶部滑下来，同时淡入（gpui-kit 最初的入场方式，默认）
  SlideDown
  /// 原地淡入，不移动
  Fade
  /// 淡入的同时，从落点上方一点点落下来。位移取主题的短距离
  /// （`MotionTokens::distance_short`），而且不超过表面上方剩下的空间
  FadeSlide
  /// 表面和背景立刻出现，没有入场动画
  None
}

///|
pub impl Default for DialogEntrance with fn default() {
  SlideDown
}

///|
/// `SlideDown` 的时长，毫秒（gpui-kit 的 `ANIMATION_DURATION`）。
pub let dialog_animation_duration : Double = 250.0

///|
/// 入场（和退场）要播多久，毫秒；0 表示一帧搞定。减少动态效果、`None`、主题
/// 里的时长为 0 时都没有东西可播。
fn DialogEntrance::duration(self : DialogEntrance, app : @ui.App) -> Double {
  if app.reduce_motion() {
    return 0.0
  }
  match self {
    None => 0.0
    SlideDown => dialog_animation_duration
    Fade | FadeSlide => Theme::global().motion.duration_normal
  }
}

///|
/// 入场和退场共用的过渡。两个方向用同一条曲线：中途反向时换曲线的话，会在
/// 反向的那一刻从另一个位置重新取样。
fn DialogEntrance::transition(
  self : DialogEntrance,
  app : @ui.App,
) -> @ui.Transition {
  let transition = @ui.Transition::new(self.duration(app))
  if self is SlideDown {
    transition.with_easing(CubicBezier(1.0 / 3.0, 0.72, 2.0 / 3.0, 1.0))
  } else {
    let easing = Theme::global().motion.easing_enter
    transition.with_easing(
      Custom(delta => easing.sample(delta).clamp(min=0.0, max=1.0)),
    )
  }
}

///|
/// 每一帧里一个对话框的入场进度，由根层采样后交给 `Dialog`。
priv struct DialogMotion {
  /// 0（看不见）到 1（完全显示）
  visibility : Float
  closing : Bool
}
