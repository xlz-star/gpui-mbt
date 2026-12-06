// 应用的布局方向，移植自 gpui-kit 的 `layout_direction.rs`（Apache-2.0）。
//
// 从右到左（RTL）的支持是整个应用的一个全局设置，不是每个组件上的开关：
// `LayoutDirection::global` 说明界面是从左往右读还是从右往左读，每个有水平方向
// 含义的组件——方向键导航、子菜单开在哪一边、逻辑内边距和边框——都从这里读。
//
// 平台层按系统首选语言（阿拉伯语、希伯来语、波斯语、乌尔都语……从右往左读）
// 设置初始值，见 `App::set_system_layout_direction`；应用自己按语言设置的话，用
// `LayoutDirection::set_global` 覆盖，它会重画所有窗口。测试里没有平台层，
// 一直是从左往右。
//
// 用逻辑方向的辅助方法（`Div::ps`、`pe`、`ms`、`me`、`border_s`、`border_e`、
// `rounded_s`、`rounded_e`、`inset_s`、`inset_e`、`flex_row_dir`、
// `justify_flex_start`、`justify_flex_end`，见 `logical_style.mbt`）写的布局会跟着
// 方向镜像；物理方向的方法（`pl`、`left`、`flex_row`、`justify_start` ……）含义
// 不变。

///|
/// 说从右往左读的语言，按 BCP 47 的语言子标签（小写）。
let rtl_languages : Array[String] = [
  "ar", "ckb", "dv", "fa", "he", "iw", "ks", "ps", "sd", "ug", "ur", "yi",
]

///|
/// 应用现在的布局方向，没设置过时是从左往右。
pub fn LayoutDirection::global(app : App) -> LayoutDirection {
  app.layout_direction
}

///|
/// 设置整个应用的布局方向并重画所有窗口；和现在一样时什么也不做。设置过之后，
/// 平台层不再按系统语言覆盖它。
pub fn LayoutDirection::set_global(self : LayoutDirection, app : App) -> Unit {
  app.layout_direction_owned = true
  if app.layout_direction == self {
    return
  }
  app.layout_direction = self
  app.refresh_windows()
}

///|
/// 平台层读到系统语言的方向时调用：应用自己设置过布局方向时不覆盖。
pub fn App::set_system_layout_direction(
  self : App,
  direction : LayoutDirection,
) -> Unit {
  if self.layout_direction_owned || self.layout_direction == direction {
    return
  }
  self.layout_direction = direction
  self.refresh_windows()
}

///|
/// 语言区域（`ar-EG`、`he`、`en_US`、`yi.UTF-8`）的方向：只看第一个 `-`、`_`、`.`
/// 之前的语言子标签，不区分大小写。
pub fn LayoutDirection::from_locale(locale : String) -> LayoutDirection {
  let language = StringBuilder()
  for c in locale {
    if c == '-' || c == '_' || c == '.' {
      break
    }
    language.write_char(c)
  }
  if rtl_languages.contains(language.to_string().to_lower()) {
    Rtl
  } else {
    Ltr
  }
}

///|
/// 逻辑上的“起点”是不是左边：从左往右时是，从右往左时是右边。
pub fn LayoutDirection::start_is_left(self : LayoutDirection) -> Bool {
  self == Ltr
}
