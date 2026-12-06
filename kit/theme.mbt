// 主题，移植自 gpui-kit 的 `theme/mod.rs`、`schema.rs`、`motion.rs`
// （Apache-2.0）。和 gpui-kit 一样，一个应用一套主题：当前主题存在包里，
// 组件渲染时用 `Theme::global()` 读。

///|
#derive(Eq, Debug)
pub(all) enum ThemeMode {
  Light
  Dark
}

///|
pub fn ThemeMode::is_dark(self : ThemeMode) -> Bool {
  self is Dark
}

///|
/// 系统外观对应的主题模式。
pub fn ThemeMode::from_appearance(
  appearance : @ui.WindowAppearance,
) -> ThemeMode {
  match appearance {
    Light => Light
    Dark => Dark
  }
}

///|
/// 一套主题的配置：颜色按 gpui-kit 主题文件的键给出（`primary.background`、
/// `button.hover.background` 等），值是 `parse_color` 认识的写法。没给的颜色
/// 按 `ThemeColor::apply_config` 的规则推出来。
pub(all) struct ThemeConfig {
  name : String
  mode : ThemeMode
  colors : Map[String, String]
  radius : Float?
  radius_lg : Float?
  font_size : Float?
  font_family : String?
  mono_font_family : String?
  mono_font_size : Float?
  shadow : Bool?
}

///|
pub fn ThemeConfig::new(
  name : String,
  mode : ThemeMode,
  colors : Map[String, String],
  radius? : Float,
  radius_lg? : Float,
  font_size? : Float,
  font_family? : String,
  mono_font_family? : String,
  mono_font_size? : Float,
  shadow? : Bool,
) -> ThemeConfig {
  {
    name,
    mode,
    colors,
    radius,
    radius_lg,
    font_size,
    font_family,
    mono_font_family,
    mono_font_size,
    shadow,
  }
}

///|
/// 默认浅色主题（gpui-kit 的“Default Light”，shadcn 风格）。
pub fn ThemeConfig::default_light() -> ThemeConfig {
  ThemeConfig::new("Default Light", Light, default_light_colors())
}

///|
/// 默认深色主题（gpui-kit 的“Default Dark”）。
pub fn ThemeConfig::default_dark() -> ThemeConfig {
  ThemeConfig::new("Default Dark", Dark, default_dark_colors())
}

///|
/// 配置里 `key` 的颜色；没给或者写法不认识时为 `fallback`。
fn ThemeConfig::color(
  self : ThemeConfig,
  key : String,
  fallback : @scene.Rgba,
) -> @scene.Rgba {
  match self.colors.get(key).bind(parse_color) {
    Some(color) => color
    None => fallback
  }
}

///|
/// 按默认主题推出来的全部颜色：从透明黑起，套上默认配置。
fn default_colors(mode : ThemeMode) -> ThemeColor {
  let colors = ThemeColor::zero()
  let config = match mode {
    Light => ThemeConfig::default_light()
    Dark => ThemeConfig::default_dark()
  }
  colors.apply_config(config, ThemeColor::zero())
  colors
}

///|
/// 组件共用的动画节奏（与 gpui-kit 的 `MotionTokens` 相同），时长是毫秒。
pub(all) struct MotionTokens {
  duration_fast : Double
  duration_normal : Double
  duration_slow : Double
  easing_enter : @ui.Easing
  easing_exit : @ui.Easing
  easing_move : @ui.Easing
  spring_control : @ui.Spring
  spring_move : @ui.Spring
  /// 进场位移的距离（逻辑像素）
  distance_short : Float
  distance_medium : Float
}

///|
pub fn MotionTokens::new() -> MotionTokens {
  {
    duration_fast: 120.0,
    duration_normal: 180.0,
    duration_slow: 280.0,
    easing_enter: CubicBezier(0.16, 1.0, 0.3, 1.0),
    easing_exit: CubicBezier(0.4, 0.0, 1.0, 1.0),
    easing_move: CubicBezier(0.2, 0.0, 0.0, 1.0),
    spring_control: @ui.Spring::new(180.0),
    spring_move: @ui.Spring::new(280.0).with_damping(0.85).with_epsilon(0.1),
    distance_short: 4.0,
    distance_medium: 8.0,
  }
}

///|
/// 当前主题：颜色、字号、圆角和动画节奏。字段都可以改，改完调用
/// `Theme::refresh` 让窗口重画。
pub(all) struct Theme {
  mut colors : ThemeColor
  mut mode : ThemeMode
  mut light : ThemeConfig
  mut dark : ThemeConfig
  /// 界面字体，空串表示系统字体
  mut font_family : String
  /// 基准字号，默认 16
  mut font_size : Float
  mut mono_font_family : String
  mut mono_font_size : Float
  /// 一般元素的圆角，默认 6
  mut radius : Float
  /// 对话框、通知这类大元素的圆角，默认 8
  mut radius_lg : Float
  /// 弹层、按钮等是否画阴影
  mut shadow : Bool
  /// 获得焦点的控件是否在边框外画焦点环
  mut focus_ring : Bool
  mut motion : MotionTokens
}

///|
fn Theme::new(mode : ThemeMode) -> Theme {
  let theme : Theme = {
    colors: ThemeColor::zero(),
    mode,
    light: ThemeConfig::default_light(),
    dark: ThemeConfig::default_dark(),
    font_family: "",
    font_size: 16.0,
    mono_font_family: "Menlo",
    mono_font_size: 13.0,
    radius: 6.0,
    radius_lg: 8.0,
    shadow: true,
    focus_ring: true,
    motion: MotionTokens::new(),
  }
  theme.apply_config(if mode is Dark { theme.dark } else { theme.light })
  theme
}

///|
let current_theme : Ref[Theme?] = Ref(None)

///|
/// 当前主题；还没设置过时是默认浅色主题。
pub fn Theme::global() -> Theme {
  match current_theme.val {
    Some(theme) => theme
    None => {
      let theme = Theme::new(Light)
      current_theme.val = Some(theme)
      theme
    }
  }
}

///|
/// 套上一套配置：记成对应模式的主题并切到这个模式（与 gpui-kit 的
/// `Theme::apply_config` 相同）。没给的颜色以对应模式的默认主题为准推导。
pub fn Theme::apply_config(self : Theme, config : ThemeConfig) -> Unit {
  if config.mode is Dark {
    self.dark = config
  } else {
    self.light = config
  }
  if config.font_size is Some(size) {
    self.font_size = size
  }
  if config.font_family is Some(family) {
    self.font_family = family
  }
  if config.mono_font_family is Some(family) {
    self.mono_font_family = family
  }
  if config.mono_font_size is Some(size) {
    self.mono_font_size = size
  }
  if config.radius is Some(radius) {
    self.radius = radius
  }
  if config.radius_lg is Some(radius) {
    self.radius_lg = radius
  }
  if config.shadow is Some(shadow) {
    self.shadow = shadow
  }
  let colors = ThemeColor::zero()
  colors.apply_config(config, default_colors(config.mode))
  self.colors = colors
  self.mode = config.mode
}

///|
/// 切到 `mode` 的主题，所有窗口重画。
pub fn Theme::change(mode : ThemeMode, app : @ui.App) -> Unit {
  let theme = Theme::global()
  theme.apply_config(if mode is Dark { theme.dark } else { theme.light })
  app.refresh_windows()
}

///|
/// 改了主题的字段之后调用，所有窗口重画。
pub fn Theme::refresh(app : @ui.App) -> Unit {
  app.refresh_windows()
}

///|
/// 按窗口的系统外观切换浅色、深色主题。
pub fn Theme::sync_system_appearance(window : @ui.Window) -> Unit {
  Theme::change(ThemeMode::from_appearance(window.appearance()), window.app())
}

///|
/// 跟随系统外观：现在同步一次，之后系统外观变了就切换。
pub fn Theme::follow_system(window : @ui.Window) -> @ui.Subscription {
  Theme::sync_system_appearance(window)
  window.observe_appearance((appearance, window, _) => {
    Theme::change(ThemeMode::from_appearance(appearance), window.app())
  })
}

///|
pub fn Theme::is_dark(self : Theme) -> Bool {
  self.mode is Dark
}

///|
/// 尽量圆（正方形成圆、长方形成胶囊）的圆角；主题把圆角设成 0 时也是 0，
/// 不要在主题管的元素上直接用很大的固定圆角。
pub fn Theme::radius_full(self : Theme) -> Float {
  if self.radius == 0.0 {
    0.0
  } else {
    9999.0
  }
}
