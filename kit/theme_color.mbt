// 由 gpui-kit 的 `theme/schema.rs`、`theme_color.rs` 生成（Apache-2.0），不要手改。
// 生成脚本：scripts/gen_kit_theme.py。

///|
/// 主题里的全部颜色。每个字段注释里是主题配置里对应的键，没给时按
/// `ThemeColor::apply_config` 里的规则从别的颜色推出来。
#derive(Eq, Debug)
pub(all) struct ThemeColor {
  /// 配置键 `accent.background`
  mut accent : @scene.Rgba
  /// 配置键 `accent.foreground`
  mut accent_foreground : @scene.Rgba
  /// 配置键 `accordion.background`
  mut accordion : @scene.Rgba
  /// 配置键 `background`
  mut background : @scene.Rgba
  /// 配置键 `border`
  mut border : @scene.Rgba
  /// 配置键 `button.background`
  mut button : @scene.Rgba
  /// 配置键 `button.active.background`
  mut button_active : @scene.Rgba
  /// 配置键 `button.foreground`
  mut button_foreground : @scene.Rgba
  /// 配置键 `button.hover.background`
  mut button_hover : @scene.Rgba
  /// 配置键 `button.danger.background`
  mut button_danger : @scene.Rgba
  /// 配置键 `button.danger.active.background`
  mut button_danger_active : @scene.Rgba
  /// 配置键 `button.danger.foreground`
  mut button_danger_foreground : @scene.Rgba
  /// 配置键 `button.danger.hover.background`
  mut button_danger_hover : @scene.Rgba
  /// 配置键 `button.info.background`
  mut button_info : @scene.Rgba
  /// 配置键 `button.info.active.background`
  mut button_info_active : @scene.Rgba
  /// 配置键 `button.info.foreground`
  mut button_info_foreground : @scene.Rgba
  /// 配置键 `button.info.hover.background`
  mut button_info_hover : @scene.Rgba
  /// 配置键 `button.primary.background`
  mut button_primary : @scene.Rgba
  /// 配置键 `button.primary.active.background`
  mut button_primary_active : @scene.Rgba
  /// 配置键 `button.primary.foreground`
  mut button_primary_foreground : @scene.Rgba
  /// 配置键 `button.primary.hover.background`
  mut button_primary_hover : @scene.Rgba
  /// 配置键 `button.secondary.background`
  mut button_secondary : @scene.Rgba
  /// 配置键 `button.secondary.active.background`
  mut button_secondary_active : @scene.Rgba
  /// 配置键 `button.secondary.foreground`
  mut button_secondary_foreground : @scene.Rgba
  /// 配置键 `button.secondary.hover.background`
  mut button_secondary_hover : @scene.Rgba
  /// 配置键 `button.success.background`
  mut button_success : @scene.Rgba
  /// 配置键 `button.success.active.background`
  mut button_success_active : @scene.Rgba
  /// 配置键 `button.success.foreground`
  mut button_success_foreground : @scene.Rgba
  /// 配置键 `button.success.hover.background`
  mut button_success_hover : @scene.Rgba
  /// 配置键 `button.warning.background`
  mut button_warning : @scene.Rgba
  /// 配置键 `button.warning.active.background`
  mut button_warning_active : @scene.Rgba
  /// 配置键 `button.warning.foreground`
  mut button_warning_foreground : @scene.Rgba
  /// 配置键 `button.warning.hover.background`
  mut button_warning_hover : @scene.Rgba
  /// 配置键 `group_box.background`
  mut group_box : @scene.Rgba
  /// 配置键 `group_box.foreground`
  mut group_box_foreground : @scene.Rgba
  /// 配置键 `caret`
  mut caret : @scene.Rgba
  /// 配置键 `chart.1`
  mut chart_1 : @scene.Rgba
  /// 配置键 `chart.2`
  mut chart_2 : @scene.Rgba
  /// 配置键 `chart.3`
  mut chart_3 : @scene.Rgba
  /// 配置键 `chart.4`
  mut chart_4 : @scene.Rgba
  /// 配置键 `chart.5`
  mut chart_5 : @scene.Rgba
  /// 配置键 `chart.bullish`
  mut chart_bullish : @scene.Rgba
  /// 配置键 `chart.bearish`
  mut chart_bearish : @scene.Rgba
  /// 配置键 `chart.grid`
  mut chart_grid : @scene.Rgba
  /// 配置键 `danger.background`
  mut danger : @scene.Rgba
  /// 配置键 `danger.active.background`
  mut danger_active : @scene.Rgba
  /// 配置键 `danger.foreground`
  mut danger_foreground : @scene.Rgba
  /// 配置键 `danger.hover.background`
  mut danger_hover : @scene.Rgba
  /// 配置键 `description_list.label.background`
  mut description_list_label : @scene.Rgba
  /// 配置键 `description_list.label.foreground`
  mut description_list_label_foreground : @scene.Rgba
  /// 配置键 `drag.border`
  mut drag_border : @scene.Rgba
  /// 配置键 `drop_target.background`
  mut drop_target : @scene.Rgba
  /// 配置键 `foreground`
  mut foreground : @scene.Rgba
  /// 配置键 `info.background`
  mut info : @scene.Rgba
  /// 配置键 `info.active.background`
  mut info_active : @scene.Rgba
  /// 配置键 `info.foreground`
  mut info_foreground : @scene.Rgba
  /// 配置键 `info.hover.background`
  mut info_hover : @scene.Rgba
  /// 配置键 `input.border`
  mut input : @scene.Rgba
  /// 配置键 `link`
  mut link : @scene.Rgba
  /// 配置键 `link.active`
  mut link_active : @scene.Rgba
  /// 配置键 `link.hover`
  mut link_hover : @scene.Rgba
  /// 配置键 `list.background`
  mut list : @scene.Rgba
  /// 配置键 `list.active.background`
  mut list_active : @scene.Rgba
  /// 配置键 `list.active.border`
  mut list_active_border : @scene.Rgba
  /// 配置键 `list.even.background`
  mut list_even : @scene.Rgba
  /// 配置键 `list.head.background`
  mut list_head : @scene.Rgba
  /// 配置键 `list.hover.background`
  mut list_hover : @scene.Rgba
  /// 配置键 `list.highlight.foreground`
  mut list_highlight_foreground : @scene.Rgba
  /// 配置键 `muted.background`
  mut muted : @scene.Rgba
  /// 配置键 `muted.foreground`
  mut muted_foreground : @scene.Rgba
  /// 配置键 `popover.background`
  mut popover : @scene.Rgba
  /// 配置键 `popover.foreground`
  mut popover_foreground : @scene.Rgba
  /// 配置键 `primary.background`
  mut primary : @scene.Rgba
  /// 配置键 `primary.active.background`
  mut primary_active : @scene.Rgba
  /// 配置键 `primary.foreground`
  mut primary_foreground : @scene.Rgba
  /// 配置键 `primary.hover.background`
  mut primary_hover : @scene.Rgba
  /// 配置键 `progress.bar.background`
  mut progress_bar : @scene.Rgba
  /// 配置键 `ring`
  mut ring : @scene.Rgba
  /// 配置键 `scrollbar.background`
  mut scrollbar : @scene.Rgba
  /// 配置键 `scrollbar.thumb.background`
  mut scrollbar_thumb : @scene.Rgba
  /// 配置键 `scrollbar.thumb.hover.background`
  mut scrollbar_thumb_hover : @scene.Rgba
  /// 配置键 `secondary.background`
  mut secondary : @scene.Rgba
  /// 配置键 `secondary.active.background`
  mut secondary_active : @scene.Rgba
  /// 配置键 `secondary.foreground`
  mut secondary_foreground : @scene.Rgba
  /// 配置键 `secondary.hover.background`
  mut secondary_hover : @scene.Rgba
  /// 配置键 `selection.background`
  mut selection : @scene.Rgba
  /// 配置键 `sidebar.background`
  mut sidebar : @scene.Rgba
  /// 配置键 `sidebar.accent.background`
  mut sidebar_accent : @scene.Rgba
  /// 配置键 `sidebar.accent.foreground`
  mut sidebar_accent_foreground : @scene.Rgba
  /// 配置键 `sidebar.border`
  mut sidebar_border : @scene.Rgba
  /// 配置键 `sidebar.foreground`
  mut sidebar_foreground : @scene.Rgba
  /// 配置键 `sidebar.primary.background`
  mut sidebar_primary : @scene.Rgba
  /// 配置键 `sidebar.primary.foreground`
  mut sidebar_primary_foreground : @scene.Rgba
  /// 配置键 `skeleton.background`
  mut skeleton : @scene.Rgba
  /// 配置键 `slider.background`
  mut slider_bar : @scene.Rgba
  /// 配置键 `slider.thumb.background`
  mut slider_thumb : @scene.Rgba
  /// 配置键 `success.background`
  mut success : @scene.Rgba
  /// 配置键 `success.foreground`
  mut success_foreground : @scene.Rgba
  /// 配置键 `success.hover.background`
  mut success_hover : @scene.Rgba
  /// 配置键 `success.active.background`
  mut success_active : @scene.Rgba
  /// 配置键 `switch.background`
  mut switch : @scene.Rgba
  /// 配置键 `switch.thumb.background`
  mut switch_thumb : @scene.Rgba
  /// 配置键 `tab.background`
  mut tab : @scene.Rgba
  /// 配置键 `tab.active.background`
  mut tab_active : @scene.Rgba
  /// 配置键 `tab.active.foreground`
  mut tab_active_foreground : @scene.Rgba
  /// 配置键 `tab_bar.background`
  mut tab_bar : @scene.Rgba
  /// 配置键 `tab_bar.segmented.background`
  mut tab_bar_segmented : @scene.Rgba
  /// 配置键 `tab.foreground`
  mut tab_foreground : @scene.Rgba
  /// 配置键 `table.background`
  mut table : @scene.Rgba
  /// 配置键 `table.active.background`
  mut table_active : @scene.Rgba
  /// 配置键 `table.active.border`
  mut table_active_border : @scene.Rgba
  /// 配置键 `table.even.background`
  mut table_even : @scene.Rgba
  /// 配置键 `table.head.background`
  mut table_head : @scene.Rgba
  /// 配置键 `table.head.foreground`
  mut table_head_foreground : @scene.Rgba
  /// 配置键 `table.foot.background`
  mut table_foot : @scene.Rgba
  /// 配置键 `table.foot.foreground`
  mut table_foot_foreground : @scene.Rgba
  /// 配置键 `table.hover.background`
  mut table_hover : @scene.Rgba
  /// 配置键 `table.row.border`
  mut table_row_border : @scene.Rgba
  /// 配置键 `title_bar.background`
  mut title_bar : @scene.Rgba
  /// 配置键 `title_bar.border`
  mut title_bar_border : @scene.Rgba
  /// 配置键 `status_bar.background`
  mut status_bar : @scene.Rgba
  /// 配置键 `status_bar.border`
  mut status_bar_border : @scene.Rgba
  /// 配置键 `warning.background`
  mut warning : @scene.Rgba
  /// 配置键 `warning.active.background`
  mut warning_active : @scene.Rgba
  /// 配置键 `warning.hover.background`
  mut warning_hover : @scene.Rgba
  /// 配置键 `warning.foreground`
  mut warning_foreground : @scene.Rgba
  /// 配置键 `overlay`
  mut overlay : @scene.Rgba
  /// 配置键 `window.border`
  mut window_border : @scene.Rgba
  /// 配置键 `base.red`
  mut red : @scene.Rgba
  /// 配置键 `base.red.light`
  mut red_light : @scene.Rgba
  /// 配置键 `base.green`
  mut green : @scene.Rgba
  /// 配置键 `base.green.light`
  mut green_light : @scene.Rgba
  /// 配置键 `base.blue`
  mut blue : @scene.Rgba
  /// 配置键 `base.blue.light`
  mut blue_light : @scene.Rgba
  /// 配置键 `base.yellow`
  mut yellow : @scene.Rgba
  /// 配置键 `base.yellow.light`
  mut yellow_light : @scene.Rgba
  /// 配置键 `base.magenta`
  mut magenta : @scene.Rgba
  /// 配置键 `base.magenta.light`
  mut magenta_light : @scene.Rgba
  /// 配置键 `base.cyan`
  mut cyan : @scene.Rgba
  /// 配置键 `base.cyan.light`
  mut cyan_light : @scene.Rgba
}

///|
/// 所有颜色都是透明黑，推导默认主题时的起点。
pub fn ThemeColor::zero() -> ThemeColor {
  {
    accent: @scene.transparent,
    accent_foreground: @scene.transparent,
    accordion: @scene.transparent,
    background: @scene.transparent,
    border: @scene.transparent,
    button: @scene.transparent,
    button_active: @scene.transparent,
    button_foreground: @scene.transparent,
    button_hover: @scene.transparent,
    button_danger: @scene.transparent,
    button_danger_active: @scene.transparent,
    button_danger_foreground: @scene.transparent,
    button_danger_hover: @scene.transparent,
    button_info: @scene.transparent,
    button_info_active: @scene.transparent,
    button_info_foreground: @scene.transparent,
    button_info_hover: @scene.transparent,
    button_primary: @scene.transparent,
    button_primary_active: @scene.transparent,
    button_primary_foreground: @scene.transparent,
    button_primary_hover: @scene.transparent,
    button_secondary: @scene.transparent,
    button_secondary_active: @scene.transparent,
    button_secondary_foreground: @scene.transparent,
    button_secondary_hover: @scene.transparent,
    button_success: @scene.transparent,
    button_success_active: @scene.transparent,
    button_success_foreground: @scene.transparent,
    button_success_hover: @scene.transparent,
    button_warning: @scene.transparent,
    button_warning_active: @scene.transparent,
    button_warning_foreground: @scene.transparent,
    button_warning_hover: @scene.transparent,
    group_box: @scene.transparent,
    group_box_foreground: @scene.transparent,
    caret: @scene.transparent,
    chart_1: @scene.transparent,
    chart_2: @scene.transparent,
    chart_3: @scene.transparent,
    chart_4: @scene.transparent,
    chart_5: @scene.transparent,
    chart_bullish: @scene.transparent,
    chart_bearish: @scene.transparent,
    chart_grid: @scene.transparent,
    danger: @scene.transparent,
    danger_active: @scene.transparent,
    danger_foreground: @scene.transparent,
    danger_hover: @scene.transparent,
    description_list_label: @scene.transparent,
    description_list_label_foreground: @scene.transparent,
    drag_border: @scene.transparent,
    drop_target: @scene.transparent,
    foreground: @scene.transparent,
    info: @scene.transparent,
    info_active: @scene.transparent,
    info_foreground: @scene.transparent,
    info_hover: @scene.transparent,
    input: @scene.transparent,
    link: @scene.transparent,
    link_active: @scene.transparent,
    link_hover: @scene.transparent,
    list: @scene.transparent,
    list_active: @scene.transparent,
    list_active_border: @scene.transparent,
    list_even: @scene.transparent,
    list_head: @scene.transparent,
    list_hover: @scene.transparent,
    list_highlight_foreground: @scene.transparent,
    muted: @scene.transparent,
    muted_foreground: @scene.transparent,
    popover: @scene.transparent,
    popover_foreground: @scene.transparent,
    primary: @scene.transparent,
    primary_active: @scene.transparent,
    primary_foreground: @scene.transparent,
    primary_hover: @scene.transparent,
    progress_bar: @scene.transparent,
    ring: @scene.transparent,
    scrollbar: @scene.transparent,
    scrollbar_thumb: @scene.transparent,
    scrollbar_thumb_hover: @scene.transparent,
    secondary: @scene.transparent,
    secondary_active: @scene.transparent,
    secondary_foreground: @scene.transparent,
    secondary_hover: @scene.transparent,
    selection: @scene.transparent,
    sidebar: @scene.transparent,
    sidebar_accent: @scene.transparent,
    sidebar_accent_foreground: @scene.transparent,
    sidebar_border: @scene.transparent,
    sidebar_foreground: @scene.transparent,
    sidebar_primary: @scene.transparent,
    sidebar_primary_foreground: @scene.transparent,
    skeleton: @scene.transparent,
    slider_bar: @scene.transparent,
    slider_thumb: @scene.transparent,
    success: @scene.transparent,
    success_foreground: @scene.transparent,
    success_hover: @scene.transparent,
    success_active: @scene.transparent,
    switch: @scene.transparent,
    switch_thumb: @scene.transparent,
    tab: @scene.transparent,
    tab_active: @scene.transparent,
    tab_active_foreground: @scene.transparent,
    tab_bar: @scene.transparent,
    tab_bar_segmented: @scene.transparent,
    tab_foreground: @scene.transparent,
    table: @scene.transparent,
    table_active: @scene.transparent,
    table_active_border: @scene.transparent,
    table_even: @scene.transparent,
    table_head: @scene.transparent,
    table_head_foreground: @scene.transparent,
    table_foot: @scene.transparent,
    table_foot_foreground: @scene.transparent,
    table_hover: @scene.transparent,
    table_row_border: @scene.transparent,
    title_bar: @scene.transparent,
    title_bar_border: @scene.transparent,
    status_bar: @scene.transparent,
    status_bar_border: @scene.transparent,
    warning: @scene.transparent,
    warning_active: @scene.transparent,
    warning_hover: @scene.transparent,
    warning_foreground: @scene.transparent,
    overlay: @scene.transparent,
    window_border: @scene.transparent,
    red: @scene.transparent,
    red_light: @scene.transparent,
    green: @scene.transparent,
    green_light: @scene.transparent,
    blue: @scene.transparent,
    blue_light: @scene.transparent,
    yellow: @scene.transparent,
    yellow_light: @scene.transparent,
    magenta: @scene.transparent,
    magenta_light: @scene.transparent,
    cyan: @scene.transparent,
    cyan_light: @scene.transparent,
  }
}

///|
/// 按 `config` 设置全部颜色：配置里有的用配置的，没有的按规则从已经定下的
/// 颜色推出来，没有规则的取 `defaults`。顺序和 gpui-kit 相同，后面的规则会
/// 用到前面刚定下的颜色。
pub fn ThemeColor::apply_config(
  self : ThemeColor,
  config : ThemeConfig,
  defaults : ThemeColor,
) -> Unit {
  let is_dark = config.mode is Dark
  let active_darken : Float = if is_dark { 0.2 } else { 0.1 }
  let hover_opacity : Float = 0.9
  let transparent = @scene.transparent
  self.background = config.color("background", defaults.background)
  self.red = config.color("base.red", defaults.red)
  self.red_light = config.color(
    "base.red.light",
    blend(self.background, self.red.opacity(0.8)),
  )
  self.green = config.color("base.green", defaults.green)
  self.green_light = config.color(
    "base.green.light",
    blend(self.background, self.green.opacity(0.8)),
  )
  self.blue = config.color("base.blue", defaults.blue)
  self.blue_light = config.color(
    "base.blue.light",
    blend(self.background, self.blue.opacity(0.8)),
  )
  self.magenta = config.color("base.magenta", defaults.magenta)
  self.magenta_light = config.color(
    "base.magenta.light",
    blend(self.background, self.magenta.opacity(0.8)),
  )
  self.yellow = config.color("base.yellow", defaults.yellow)
  self.yellow_light = config.color(
    "base.yellow.light",
    blend(self.background, self.yellow.opacity(0.8)),
  )
  self.cyan = config.color("base.cyan", defaults.cyan)
  self.cyan_light = config.color(
    "base.cyan.light",
    blend(self.background, self.cyan.opacity(0.8)),
  )
  self.border = config.color("border", defaults.border)
  self.foreground = config.color("foreground", defaults.foreground)
  self.input = config.color("input.border", self.border)
  self.muted = config.color("muted.background", defaults.muted)
  self.muted_foreground = config.color(
    "muted.foreground",
    blend(self.muted, self.foreground.opacity(0.7)),
  )
  let button_background = if is_dark {
    mix_oklab(self.input, transparent, 0.3)
  } else {
    self.background
  }
  self.button = config.color("button.background", button_background)
  self.button_foreground = config.color("button.foreground", self.foreground)
  self.button_hover = config.color(
    "button.hover.background",
    mix_oklab(self.input, transparent, 0.5),
  )
  self.button_active = config.color(
    "button.active.background",
    mix_oklab(self.input, transparent, 0.7),
  )
  self.primary = config.color("primary.background", defaults.primary)
  self.primary_foreground = config.color("primary.foreground", self.foreground)
  self.primary_hover = config.color(
    "primary.hover.background",
    blend(self.background, self.primary.opacity(hover_opacity)),
  )
  self.primary_active = config.color(
    "primary.active.background",
    darken(self.primary, active_darken),
  )
  self.button_primary = config.color("button.primary.background", self.primary)
  self.button_primary_foreground = config.color(
    "button.primary.foreground",
    self.primary_foreground,
  )
  self.button_primary_hover = config.color(
    "button.primary.hover.background",
    self.primary_hover,
  )
  self.button_primary_active = config.color(
    "button.primary.active.background",
    self.primary_active,
  )
  self.secondary = config.color("secondary.background", defaults.secondary)
  self.secondary_foreground = config.color(
    "secondary.foreground",
    self.foreground,
  )
  self.secondary_hover = config.color(
    "secondary.hover.background",
    blend(self.background, self.secondary.opacity(hover_opacity)),
  )
  self.secondary_active = config.color(
    "secondary.active.background",
    darken(self.secondary, active_darken),
  )
  self.button_secondary = config.color(
    "button.secondary.background",
    self.secondary,
  )
  self.button_secondary_foreground = config.color(
    "button.secondary.foreground",
    self.secondary_foreground,
  )
  self.button_secondary_hover = config.color(
    "button.secondary.hover.background",
    self.secondary_hover,
  )
  self.button_secondary_active = config.color(
    "button.secondary.active.background",
    self.secondary_active,
  )
  self.success = config.color("success.background", self.green)
  self.success_foreground = config.color(
    "success.foreground",
    self.primary_foreground,
  )
  self.success_hover = config.color(
    "success.hover.background",
    blend(self.background, self.success.opacity(hover_opacity)),
  )
  self.success_active = config.color(
    "success.active.background",
    darken(self.success, active_darken),
  )
  self.button_success = config.color(
    "button.success.background",
    mix_oklab(self.success, transparent, 0.2),
  )
  self.button_success_foreground = config.color(
    "button.success.foreground",
    self.success,
  )
  self.button_success_hover = config.color(
    "button.success.hover.background",
    mix_oklab(self.success, transparent, 0.3),
  )
  self.button_success_active = config.color(
    "button.success.active.background",
    mix_oklab(self.success, transparent, 0.4),
  )
  self.info = config.color("info.background", self.cyan)
  self.info_foreground = config.color(
    "info.foreground",
    self.primary_foreground,
  )
  self.info_hover = config.color(
    "info.hover.background",
    blend(self.background, self.info.opacity(hover_opacity)),
  )
  self.info_active = config.color(
    "info.active.background",
    darken(self.info, active_darken),
  )
  self.button_info = config.color(
    "button.info.background",
    mix_oklab(self.info, transparent, 0.2),
  )
  self.button_info_foreground = config.color(
    "button.info.foreground",
    self.info,
  )
  self.button_info_hover = config.color(
    "button.info.hover.background",
    mix_oklab(self.info, transparent, 0.3),
  )
  self.button_info_active = config.color(
    "button.info.active.background",
    mix_oklab(self.info, transparent, 0.4),
  )
  self.warning = config.color("warning.background", self.yellow)
  self.warning_foreground = config.color(
    "warning.foreground",
    self.primary_foreground,
  )
  self.warning_hover = config.color(
    "warning.hover.background",
    blend(self.background, self.warning.opacity(0.9)),
  )
  self.warning_active = config.color(
    "warning.active.background",
    blend(self.background, darken(self.warning, active_darken)),
  )
  self.button_warning = config.color(
    "button.warning.background",
    mix_oklab(self.warning, transparent, 0.2),
  )
  self.button_warning_foreground = config.color(
    "button.warning.foreground",
    self.warning,
  )
  self.button_warning_hover = config.color(
    "button.warning.hover.background",
    mix_oklab(self.warning, transparent, 0.3),
  )
  self.button_warning_active = config.color(
    "button.warning.active.background",
    mix_oklab(self.warning, transparent, 0.4),
  )
  self.accent = config.color("accent.background", self.secondary)
  self.accent_foreground = config.color("accent.foreground", self.foreground)
  self.accordion = config.color("accordion.background", self.background)
  self.group_box = config.color(
    "group_box.background",
    blend(
      self.background,
      self.secondary.opacity(if is_dark { 0.3 } else { 0.4 }),
    ),
  )
  self.group_box_foreground = config.color(
    "group_box.foreground",
    self.foreground,
  )
  self.caret = config.color("caret", self.primary)
  self.chart_1 = config.color("chart.1", lighten(self.blue, 0.4))
  self.chart_2 = config.color("chart.2", lighten(self.blue, 0.2))
  self.chart_3 = config.color("chart.3", self.blue)
  self.chart_4 = config.color("chart.4", darken(self.blue, 0.2))
  self.chart_5 = config.color("chart.5", darken(self.blue, 0.4))
  self.chart_bullish = config.color("chart.bullish", self.green)
  self.chart_bearish = config.color("chart.bearish", self.red)
  self.chart_grid = config.color("chart.grid", self.border.opacity(0.6))
  self.danger = config.color("danger.background", self.red)
  self.danger_active = config.color(
    "danger.active.background",
    darken(self.danger, active_darken),
  )
  self.danger_foreground = config.color(
    "danger.foreground",
    self.primary_foreground,
  )
  self.danger_hover = config.color(
    "danger.hover.background",
    blend(self.background, self.danger.opacity(0.9)),
  )
  self.button_danger = config.color(
    "button.danger.background",
    mix_oklab(self.danger, transparent, 0.2),
  )
  self.button_danger_foreground = config.color(
    "button.danger.foreground",
    self.danger,
  )
  self.button_danger_hover = config.color(
    "button.danger.hover.background",
    mix_oklab(self.danger, transparent, 0.3),
  )
  self.button_danger_active = config.color(
    "button.danger.active.background",
    mix_oklab(self.danger, transparent, 0.4),
  )
  self.description_list_label = config.color(
    "description_list.label.background",
    blend(self.background, self.border.opacity(0.2)),
  )
  self.description_list_label_foreground = config.color(
    "description_list.label.foreground",
    self.muted_foreground,
  )
  self.drag_border = config.color("drag.border", self.primary.opacity(0.65))
  self.drop_target = config.color(
    "drop_target.background",
    self.primary.opacity(0.2),
  )
  self.link = config.color("link", self.primary)
  self.link_active = config.color("link.active", self.link)
  self.link_hover = config.color("link.hover", self.link)
  self.list = config.color("list.background", self.background)
  self.list_active = config.color(
    "list.active.background",
    blend(self.background, self.primary.opacity(0.1)),
  )
  self.list_active_border = config.color(
    "list.active.border",
    blend(self.background, self.primary.opacity(0.6)),
  )
  self.list_even = config.color("list.even.background", self.list)
  self.list_head = config.color("list.head.background", self.list)
  self.list_hover = config.color(
    "list.hover.background",
    self.accent.opacity(0.6),
  )
  self.list_highlight_foreground = config.color(
    "list.highlight.foreground",
    self.blue,
  )
  self.popover = config.color("popover.background", self.background)
  self.popover_foreground = config.color("popover.foreground", self.foreground)
  self.progress_bar = config.color("progress.bar.background", self.primary)
  self.ring = config.color("ring", self.blue)
  self.scrollbar = config.color("scrollbar.background", self.background)
  self.scrollbar_thumb = config.color("scrollbar.thumb.background", self.accent)
  self.scrollbar_thumb_hover = config.color(
    "scrollbar.thumb.hover.background",
    self.scrollbar_thumb,
  )
  self.selection = config.color("selection.background", self.primary)
  self.sidebar = config.color(
    "sidebar.background",
    blend(self.background, self.border.opacity(0.15)),
  )
  self.sidebar_accent = config.color("sidebar.accent.background", self.accent)
  self.sidebar_accent_foreground = config.color(
    "sidebar.accent.foreground",
    self.accent_foreground,
  )
  self.sidebar_border = config.color("sidebar.border", self.border)
  self.sidebar_foreground = config.color("sidebar.foreground", self.foreground)
  self.sidebar_primary = config.color(
    "sidebar.primary.background",
    self.primary,
  )
  self.sidebar_primary_foreground = config.color(
    "sidebar.primary.foreground",
    self.primary_foreground,
  )
  self.skeleton = config.color("skeleton.background", self.secondary)
  self.slider_bar = config.color("slider.background", self.primary)
  self.slider_thumb = config.color(
    "slider.thumb.background",
    self.primary_foreground,
  )
  self.switch = config.color("switch.background", self.secondary_active)
  self.switch_thumb = config.color("switch.thumb.background", self.background)
  self.tab = config.color("tab.background", self.background)
  self.tab_active = config.color("tab.active.background", self.background)
  self.tab_active_foreground = config.color(
    "tab.active.foreground",
    self.foreground,
  )
  self.tab_bar = config.color("tab_bar.background", self.background)
  self.tab_bar_segmented = config.color(
    "tab_bar.segmented.background",
    self.secondary,
  )
  self.tab_foreground = config.color("tab.foreground", self.foreground)
  self.table = config.color("table.background", self.list)
  self.table_active = config.color("table.active.background", self.list_active)
  self.table_active_border = config.color(
    "table.active.border",
    self.list_active_border,
  )
  self.table_even = config.color("table.even.background", self.list_even)
  self.table_head = config.color("table.head.background", self.list_head)
  self.table_head_foreground = config.color(
    "table.head.foreground",
    self.muted_foreground,
  )
  self.table_foot = config.color("table.foot.background", self.list_head)
  self.table_foot_foreground = config.color(
    "table.foot.foreground",
    self.muted_foreground,
  )
  self.table_hover = config.color("table.hover.background", self.list_hover)
  self.table_row_border = config.color("table.row.border", self.border)
  self.title_bar = config.color("title_bar.background", self.background)
  self.title_bar_border = config.color("title_bar.border", self.border)
  self.status_bar = config.color("status_bar.background", self.title_bar)
  self.status_bar_border = config.color(
    "status_bar.border",
    self.title_bar_border,
  )
  self.overlay = config.color("overlay", defaults.overlay)
  self.window_border = config.color("window.border", self.border)
  // 选中的行、表格行和推出来的选区颜色保持半透明
  self.list_active = clamp_alpha(self.list_active, 0.2)
  self.table_active = clamp_alpha(self.table_active, 0.2)
  if config.colors.get("selection.background").bind(parse_color) is None {
    self.selection = clamp_alpha(self.selection, 0.3)
  }
}
