// 组件库的初始化：登记组件的按键绑定（对应 gpui-kit 的 `init`，应用启动
// 时调用一次）。绑定都带组件自己的 `key_context`，离焦点越近越优先，不会
// 截走应用在外层绑定的同名按键。

///|
/// 按钮被键盘按下：获得焦点时按回车或空格。
let press : @ui.Action = @ui.action("kit::Press")

///|
/// 复选框、单选框、开关被键盘切换：获得焦点时按空格。
let toggle : @ui.Action = @ui.action("kit::Toggle")

///|
/// 滑块往大的方向走一步：右方向键、上方向键。
let increase : @ui.Action = @ui.action("kit::Increase")

///|
/// 滑块往小的方向走一步：左方向键、下方向键。
let decrease : @ui.Action = @ui.action("kit::Decrease")

///|
/// 选中下一项：单选组、标签栏里的右方向键、下方向键。
let select_next : @ui.Action = @ui.action("kit::SelectNext")

///|
/// 选中上一项：单选组、标签栏里的左方向键、上方向键。
let select_prev : @ui.Action = @ui.action("kit::SelectPrev")

///|
/// 登记组件库的按键绑定。应用启动时、打开窗口前调用一次；不调用时组件照常
/// 显示、响应鼠标，但不能用键盘操作。
pub fn setup(app : @ui.App) -> Unit {
  app.bind_keys([
    @ui.KeyBinding::new("enter", press, context="KitButton"),
    @ui.KeyBinding::new("space", press, context="KitButton"),
    @ui.KeyBinding::new("space", toggle, context="KitToggle"),
    @ui.KeyBinding::new("right", increase, context="KitSlider"),
    @ui.KeyBinding::new("up", increase, context="KitSlider"),
    @ui.KeyBinding::new("left", decrease, context="KitSlider"),
    @ui.KeyBinding::new("down", decrease, context="KitSlider"),
    @ui.KeyBinding::new("right", select_next, context="KitRadioGroup"),
    @ui.KeyBinding::new("down", select_next, context="KitRadioGroup"),
    @ui.KeyBinding::new("left", select_prev, context="KitRadioGroup"),
    @ui.KeyBinding::new("up", select_prev, context="KitRadioGroup"),
    @ui.KeyBinding::new("right", select_next, context="KitTabBar"),
    @ui.KeyBinding::new("left", select_prev, context="KitTabBar"),
  ])
}
