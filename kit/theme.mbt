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
/// `button.hover.background` 等），值是 `parse_color` 认识的写法。底色类的键
/// （见 `ThemeTokens`）还可以写成 `linear-gradient(135deg, blue-500, violet-500)`
/// 这样的渐变，见 `parse_background`；其余的键只认纯色。没给的颜色按
/// `ThemeColor::apply_config` 的规则推出来。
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
/// 主题令牌：一个颜色在主题里的两种形态。`color` 是代表色，文字、边框和
/// 需要纯色的运算都用它；`background` 是实际画底色用的背景，可以是渐变。
/// 纯色令牌的 `background` 就是 `color`，渐变令牌的 `color` 是渐变起点色标的
/// 颜色。
#derive(Eq, Debug)
pub(all) struct ThemeToken {
  color : @scene.Rgba
  background : @scene.Background
}

///|
pub fn ThemeToken::new(
  color : @scene.Rgba,
  background : @scene.Background,
) -> ThemeToken {
  { color, background, }
}

///|
/// 纯色令牌。
pub fn ThemeToken::solid(color : @scene.Rgba) -> ThemeToken {
  { color, background: Solid(color), }
}

///|
/// 令牌可以直接当背景用：`div.bg(theme.tokens.primary)`。
pub impl @scene.IntoBackground for ThemeToken with fn into_background(self) {
  self.background
}

///|
/// 解析主题里底色的写法：纯色，或者渐变（代表色取起点色标）。
fn parse_theme_token(value : String) -> ThemeToken? {
  guard parse_theme_color(value) is Some(color) else { return None }
  guard parse_background(value) is Some(background) else { return None }
  Some({ color, background, })
}

///|
/// 配置里 `key` 的令牌；没给或者写法不认识时为 `fallback`。
fn ThemeConfig::token(
  self : ThemeConfig,
  key : String,
  fallback : ThemeToken,
) -> ThemeToken {
  match self.colors.get(key).bind(parse_theme_token) {
    Some(token) => token
    None => fallback
  }
}

///|
/// 把 `color` 的不透明度钳到不超过 `max`，给出对应的令牌。背景优先取配置里
/// 原写法（`raw`）按 `max` 逐个色标钳出来的结果，这样渐变里过亮的色标不会
/// 超过 `max`；没有原写法时把 `background` 整体乘上 `max / alpha`。
fn clamp_token(
  raw : String?,
  color : @scene.Rgba,
  background : @scene.Background,
  max : Float,
) -> ThemeToken {
  let base = color.a
  let target = base.min(max)
  let color = { ..color, a: target, }
  let background = match
    raw.bind(value => parse_background_clamped(value, max)) {
    Some(clamped) => clamped
    None => background.opacity(if base > 0.0 { target / base } else { 1.0 })
  }
  { color, background, }
}

///|
/// 按默认主题推出来的全部颜色：从透明黑起，套上默认配置。
fn default_colors(mode : ThemeMode) -> ThemeColor {
  let colors = ThemeColor::zero()
  let config = match mode {
    Light => ThemeConfig::default_light()
    Dark => ThemeConfig::default_dark()
  }
  colors.apply_config(config, ThemeColor::zero()) |> ignore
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
/// 当前主题：颜色、字号、圆角和动画节奏。同一份颜色存两份：`colors` 是纯色，
/// `tokens` 是组件画底色用的令牌，令牌里的背景可以是渐变。要改颜色用
/// `Theme::update`，它改完让两份重新一致并让窗口重画；直接改字段只改到那一个
/// 字段，要自己调用 `Theme::refresh`。
pub(all) struct Theme {
  mut colors : ThemeColor
  mut tokens : ThemeTokens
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
    tokens: ThemeTokens::from_colors(ThemeColor::zero()),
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
  self.tokens = colors.apply_config(config, default_colors(config.mode))
  self.colors = colors
  self.mode = config.mode
}

///|
/// 编辑全局主题并让它的各份拷贝保持一致，然后让所有窗口重画（与 gpui-kit 的
/// `Theme::update` 相同）。
///
/// 主题把同样的颜色存了两份：`colors` 是纯色，`tokens` 是可以带渐变的底色
/// 令牌。直接改其中一份，另一份留在原处，所以侧边栏可能文字用新颜色画、底色
/// 却用旧令牌画。这是不会走样的写法：
///
/// ```mbt nocheck
/// Theme::update(app, theme => {
///   theme.colors.primary = my_primary
///   theme.radius = 8.0
/// })
/// ```
///
/// 闭包返回后：在 `colors` 上改过的颜色会换掉对应的令牌（丢掉令牌上的渐变——
/// 改的就是要那个纯色），只在令牌上改过的把它的代表色写回 `colors`，没改过的
/// 字段保留主题文件给的渐变。把字段设成它原来的值算没改：整体换一套调色板时，
/// 颜色没变的字段仍保留渐变，要换渐变就改令牌。
///
/// 在闭包里设 `mode` 会载入那个模式已登记的主题，和 `Theme::change` 一样；载入
/// 会换掉颜色，所以要改颜色请在切换模式之后另开一次 `update`。闭包里调用
/// `Theme::apply_config` 安装新配置时不会再载入一次覆盖闭包后面的编辑。
pub fn[R] Theme::update(app : @ui.App, edit : (Theme) -> R) -> R {
  Theme::edit(app, false, edit)
}

///|
/// `update` 和 `change` 共用的写入路径。`reload_mode` 为真时，即使模式没变也
/// 载入当前模式已登记的主题：换了 `light` 或 `dark` 再要这个模式的调用者，要
/// 的就是新主题生效。
fn[R] Theme::edit(app : @ui.App, reload_mode : Bool, edit : (Theme) -> R) -> R {
  let theme = Theme::global()
  let colors_before = theme.colors.copy()
  let tokens_before = theme.tokens.copy()
  let mode_before = theme.mode
  let light_before = theme.light
  let dark_before = theme.dark
  let result = edit(theme)
  theme.tokens.reconcile(theme.colors, colors_before, tokens_before)
  let mode_changed = theme.mode != mode_before
  let (config, config_before) = if theme.mode is Dark {
    (theme.dark, dark_before)
  } else {
    (theme.light, light_before)
  }
  // `apply_config` 会登记它安装的配置并切到那个配置的模式，所以和新配置一起
  // 到来的模式变化已经载入过了，再载入一次会把配置的圆角、字体和颜色盖回闭包
  // 后面的编辑上
  let installed_by_edit = mode_changed && !physical_equal(config, config_before)
  if (mode_changed || reload_mode) && !installed_by_edit {
    theme.apply_config(config)
  }
  app.refresh_windows()
  result
}

///|
/// 切到 `mode` 的主题，所有窗口重画。
pub fn Theme::change(mode : ThemeMode, app : @ui.App) -> Unit {
  Theme::edit(app, true, theme => theme.mode = mode)
}

///|
/// 所有窗口重画，不动主题本身；改完主题的非颜色字段（字号、圆角等）后调用。
/// 改颜色请用 `Theme::update`。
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
