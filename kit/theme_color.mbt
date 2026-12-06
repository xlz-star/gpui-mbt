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
/// 复制一份：`ThemeColor` 是引用类型，要留快照时用它。
pub fn ThemeColor::copy(self : ThemeColor) -> ThemeColor {
  {
    accent: self.accent,
    accent_foreground: self.accent_foreground,
    accordion: self.accordion,
    background: self.background,
    border: self.border,
    button: self.button,
    button_active: self.button_active,
    button_foreground: self.button_foreground,
    button_hover: self.button_hover,
    button_danger: self.button_danger,
    button_danger_active: self.button_danger_active,
    button_danger_foreground: self.button_danger_foreground,
    button_danger_hover: self.button_danger_hover,
    button_info: self.button_info,
    button_info_active: self.button_info_active,
    button_info_foreground: self.button_info_foreground,
    button_info_hover: self.button_info_hover,
    button_primary: self.button_primary,
    button_primary_active: self.button_primary_active,
    button_primary_foreground: self.button_primary_foreground,
    button_primary_hover: self.button_primary_hover,
    button_secondary: self.button_secondary,
    button_secondary_active: self.button_secondary_active,
    button_secondary_foreground: self.button_secondary_foreground,
    button_secondary_hover: self.button_secondary_hover,
    button_success: self.button_success,
    button_success_active: self.button_success_active,
    button_success_foreground: self.button_success_foreground,
    button_success_hover: self.button_success_hover,
    button_warning: self.button_warning,
    button_warning_active: self.button_warning_active,
    button_warning_foreground: self.button_warning_foreground,
    button_warning_hover: self.button_warning_hover,
    group_box: self.group_box,
    group_box_foreground: self.group_box_foreground,
    caret: self.caret,
    chart_1: self.chart_1,
    chart_2: self.chart_2,
    chart_3: self.chart_3,
    chart_4: self.chart_4,
    chart_5: self.chart_5,
    chart_bullish: self.chart_bullish,
    chart_bearish: self.chart_bearish,
    chart_grid: self.chart_grid,
    danger: self.danger,
    danger_active: self.danger_active,
    danger_foreground: self.danger_foreground,
    danger_hover: self.danger_hover,
    description_list_label: self.description_list_label,
    description_list_label_foreground: self.description_list_label_foreground,
    drag_border: self.drag_border,
    drop_target: self.drop_target,
    foreground: self.foreground,
    info: self.info,
    info_active: self.info_active,
    info_foreground: self.info_foreground,
    info_hover: self.info_hover,
    input: self.input,
    link: self.link,
    link_active: self.link_active,
    link_hover: self.link_hover,
    list: self.list,
    list_active: self.list_active,
    list_active_border: self.list_active_border,
    list_even: self.list_even,
    list_head: self.list_head,
    list_hover: self.list_hover,
    list_highlight_foreground: self.list_highlight_foreground,
    muted: self.muted,
    muted_foreground: self.muted_foreground,
    popover: self.popover,
    popover_foreground: self.popover_foreground,
    primary: self.primary,
    primary_active: self.primary_active,
    primary_foreground: self.primary_foreground,
    primary_hover: self.primary_hover,
    progress_bar: self.progress_bar,
    ring: self.ring,
    scrollbar: self.scrollbar,
    scrollbar_thumb: self.scrollbar_thumb,
    scrollbar_thumb_hover: self.scrollbar_thumb_hover,
    secondary: self.secondary,
    secondary_active: self.secondary_active,
    secondary_foreground: self.secondary_foreground,
    secondary_hover: self.secondary_hover,
    selection: self.selection,
    sidebar: self.sidebar,
    sidebar_accent: self.sidebar_accent,
    sidebar_accent_foreground: self.sidebar_accent_foreground,
    sidebar_border: self.sidebar_border,
    sidebar_foreground: self.sidebar_foreground,
    sidebar_primary: self.sidebar_primary,
    sidebar_primary_foreground: self.sidebar_primary_foreground,
    skeleton: self.skeleton,
    slider_bar: self.slider_bar,
    slider_thumb: self.slider_thumb,
    success: self.success,
    success_foreground: self.success_foreground,
    success_hover: self.success_hover,
    success_active: self.success_active,
    switch: self.switch,
    switch_thumb: self.switch_thumb,
    tab: self.tab,
    tab_active: self.tab_active,
    tab_active_foreground: self.tab_active_foreground,
    tab_bar: self.tab_bar,
    tab_bar_segmented: self.tab_bar_segmented,
    tab_foreground: self.tab_foreground,
    table: self.table,
    table_active: self.table_active,
    table_active_border: self.table_active_border,
    table_even: self.table_even,
    table_head: self.table_head,
    table_head_foreground: self.table_head_foreground,
    table_foot: self.table_foot,
    table_foot_foreground: self.table_foot_foreground,
    table_hover: self.table_hover,
    table_row_border: self.table_row_border,
    title_bar: self.title_bar,
    title_bar_border: self.title_bar_border,
    status_bar: self.status_bar,
    status_bar_border: self.status_bar_border,
    warning: self.warning,
    warning_active: self.warning_active,
    warning_hover: self.warning_hover,
    warning_foreground: self.warning_foreground,
    overlay: self.overlay,
    window_border: self.window_border,
    red: self.red,
    red_light: self.red_light,
    green: self.green,
    green_light: self.green_light,
    blue: self.blue,
    blue_light: self.blue_light,
    yellow: self.yellow,
    yellow_light: self.yellow_light,
    magenta: self.magenta,
    magenta_light: self.magenta_light,
    cyan: self.cyan,
    cyan_light: self.cyan_light,
  }
}

///|
/// 主题令牌：和 `ThemeColor` 同样的字段，每个字段是 `ThemeToken`——代表色加
/// 实际用来画的背景，背景可以是渐变。组件画底色时读令牌，画文字、边框等纯色时
/// 读 `ThemeColor`；主题文件里只有底色类的键可以写成渐变，`ThemeColor` 里对应的
/// 字段始终是代表色（渐变的起点色）。
#derive(Eq, Debug)
pub(all) struct ThemeTokens {
  mut accent : ThemeToken
  mut accent_foreground : ThemeToken
  mut accordion : ThemeToken
  mut background : ThemeToken
  mut border : ThemeToken
  mut button : ThemeToken
  mut button_active : ThemeToken
  mut button_foreground : ThemeToken
  mut button_hover : ThemeToken
  mut button_danger : ThemeToken
  mut button_danger_active : ThemeToken
  mut button_danger_foreground : ThemeToken
  mut button_danger_hover : ThemeToken
  mut button_info : ThemeToken
  mut button_info_active : ThemeToken
  mut button_info_foreground : ThemeToken
  mut button_info_hover : ThemeToken
  mut button_primary : ThemeToken
  mut button_primary_active : ThemeToken
  mut button_primary_foreground : ThemeToken
  mut button_primary_hover : ThemeToken
  mut button_secondary : ThemeToken
  mut button_secondary_active : ThemeToken
  mut button_secondary_foreground : ThemeToken
  mut button_secondary_hover : ThemeToken
  mut button_success : ThemeToken
  mut button_success_active : ThemeToken
  mut button_success_foreground : ThemeToken
  mut button_success_hover : ThemeToken
  mut button_warning : ThemeToken
  mut button_warning_active : ThemeToken
  mut button_warning_foreground : ThemeToken
  mut button_warning_hover : ThemeToken
  mut group_box : ThemeToken
  mut group_box_foreground : ThemeToken
  mut caret : ThemeToken
  mut chart_1 : ThemeToken
  mut chart_2 : ThemeToken
  mut chart_3 : ThemeToken
  mut chart_4 : ThemeToken
  mut chart_5 : ThemeToken
  mut chart_bullish : ThemeToken
  mut chart_bearish : ThemeToken
  mut chart_grid : ThemeToken
  mut danger : ThemeToken
  mut danger_active : ThemeToken
  mut danger_foreground : ThemeToken
  mut danger_hover : ThemeToken
  mut description_list_label : ThemeToken
  mut description_list_label_foreground : ThemeToken
  mut drag_border : ThemeToken
  mut drop_target : ThemeToken
  mut foreground : ThemeToken
  mut info : ThemeToken
  mut info_active : ThemeToken
  mut info_foreground : ThemeToken
  mut info_hover : ThemeToken
  mut input : ThemeToken
  mut link : ThemeToken
  mut link_active : ThemeToken
  mut link_hover : ThemeToken
  mut list : ThemeToken
  mut list_active : ThemeToken
  mut list_active_border : ThemeToken
  mut list_even : ThemeToken
  mut list_head : ThemeToken
  mut list_hover : ThemeToken
  mut list_highlight_foreground : ThemeToken
  mut muted : ThemeToken
  mut muted_foreground : ThemeToken
  mut popover : ThemeToken
  mut popover_foreground : ThemeToken
  mut primary : ThemeToken
  mut primary_active : ThemeToken
  mut primary_foreground : ThemeToken
  mut primary_hover : ThemeToken
  mut progress_bar : ThemeToken
  mut ring : ThemeToken
  mut scrollbar : ThemeToken
  mut scrollbar_thumb : ThemeToken
  mut scrollbar_thumb_hover : ThemeToken
  mut secondary : ThemeToken
  mut secondary_active : ThemeToken
  mut secondary_foreground : ThemeToken
  mut secondary_hover : ThemeToken
  mut selection : ThemeToken
  mut sidebar : ThemeToken
  mut sidebar_accent : ThemeToken
  mut sidebar_accent_foreground : ThemeToken
  mut sidebar_border : ThemeToken
  mut sidebar_foreground : ThemeToken
  mut sidebar_primary : ThemeToken
  mut sidebar_primary_foreground : ThemeToken
  mut skeleton : ThemeToken
  mut slider_bar : ThemeToken
  mut slider_thumb : ThemeToken
  mut success : ThemeToken
  mut success_foreground : ThemeToken
  mut success_hover : ThemeToken
  mut success_active : ThemeToken
  mut switch : ThemeToken
  mut switch_thumb : ThemeToken
  mut tab : ThemeToken
  mut tab_active : ThemeToken
  mut tab_active_foreground : ThemeToken
  mut tab_bar : ThemeToken
  mut tab_bar_segmented : ThemeToken
  mut tab_foreground : ThemeToken
  mut table : ThemeToken
  mut table_active : ThemeToken
  mut table_active_border : ThemeToken
  mut table_even : ThemeToken
  mut table_head : ThemeToken
  mut table_head_foreground : ThemeToken
  mut table_foot : ThemeToken
  mut table_foot_foreground : ThemeToken
  mut table_hover : ThemeToken
  mut table_row_border : ThemeToken
  mut title_bar : ThemeToken
  mut title_bar_border : ThemeToken
  mut status_bar : ThemeToken
  mut status_bar_border : ThemeToken
  mut warning : ThemeToken
  mut warning_active : ThemeToken
  mut warning_hover : ThemeToken
  mut warning_foreground : ThemeToken
  mut overlay : ThemeToken
  mut window_border : ThemeToken
  mut red : ThemeToken
  mut red_light : ThemeToken
  mut green : ThemeToken
  mut green_light : ThemeToken
  mut blue : ThemeToken
  mut blue_light : ThemeToken
  mut yellow : ThemeToken
  mut yellow_light : ThemeToken
  mut magenta : ThemeToken
  mut magenta_light : ThemeToken
  mut cyan : ThemeToken
  mut cyan_light : ThemeToken
}

///|
/// 每个字段都是对应颜色的纯色令牌。
pub fn ThemeTokens::from_colors(colors : ThemeColor) -> ThemeTokens {
  {
    accent: ThemeToken::solid(colors.accent),
    accent_foreground: ThemeToken::solid(colors.accent_foreground),
    accordion: ThemeToken::solid(colors.accordion),
    background: ThemeToken::solid(colors.background),
    border: ThemeToken::solid(colors.border),
    button: ThemeToken::solid(colors.button),
    button_active: ThemeToken::solid(colors.button_active),
    button_foreground: ThemeToken::solid(colors.button_foreground),
    button_hover: ThemeToken::solid(colors.button_hover),
    button_danger: ThemeToken::solid(colors.button_danger),
    button_danger_active: ThemeToken::solid(colors.button_danger_active),
    button_danger_foreground: ThemeToken::solid(colors.button_danger_foreground),
    button_danger_hover: ThemeToken::solid(colors.button_danger_hover),
    button_info: ThemeToken::solid(colors.button_info),
    button_info_active: ThemeToken::solid(colors.button_info_active),
    button_info_foreground: ThemeToken::solid(colors.button_info_foreground),
    button_info_hover: ThemeToken::solid(colors.button_info_hover),
    button_primary: ThemeToken::solid(colors.button_primary),
    button_primary_active: ThemeToken::solid(colors.button_primary_active),
    button_primary_foreground: ThemeToken::solid(
      colors.button_primary_foreground,
    ),
    button_primary_hover: ThemeToken::solid(colors.button_primary_hover),
    button_secondary: ThemeToken::solid(colors.button_secondary),
    button_secondary_active: ThemeToken::solid(colors.button_secondary_active),
    button_secondary_foreground: ThemeToken::solid(
      colors.button_secondary_foreground,
    ),
    button_secondary_hover: ThemeToken::solid(colors.button_secondary_hover),
    button_success: ThemeToken::solid(colors.button_success),
    button_success_active: ThemeToken::solid(colors.button_success_active),
    button_success_foreground: ThemeToken::solid(
      colors.button_success_foreground,
    ),
    button_success_hover: ThemeToken::solid(colors.button_success_hover),
    button_warning: ThemeToken::solid(colors.button_warning),
    button_warning_active: ThemeToken::solid(colors.button_warning_active),
    button_warning_foreground: ThemeToken::solid(
      colors.button_warning_foreground,
    ),
    button_warning_hover: ThemeToken::solid(colors.button_warning_hover),
    group_box: ThemeToken::solid(colors.group_box),
    group_box_foreground: ThemeToken::solid(colors.group_box_foreground),
    caret: ThemeToken::solid(colors.caret),
    chart_1: ThemeToken::solid(colors.chart_1),
    chart_2: ThemeToken::solid(colors.chart_2),
    chart_3: ThemeToken::solid(colors.chart_3),
    chart_4: ThemeToken::solid(colors.chart_4),
    chart_5: ThemeToken::solid(colors.chart_5),
    chart_bullish: ThemeToken::solid(colors.chart_bullish),
    chart_bearish: ThemeToken::solid(colors.chart_bearish),
    chart_grid: ThemeToken::solid(colors.chart_grid),
    danger: ThemeToken::solid(colors.danger),
    danger_active: ThemeToken::solid(colors.danger_active),
    danger_foreground: ThemeToken::solid(colors.danger_foreground),
    danger_hover: ThemeToken::solid(colors.danger_hover),
    description_list_label: ThemeToken::solid(colors.description_list_label),
    description_list_label_foreground: ThemeToken::solid(
      colors.description_list_label_foreground,
    ),
    drag_border: ThemeToken::solid(colors.drag_border),
    drop_target: ThemeToken::solid(colors.drop_target),
    foreground: ThemeToken::solid(colors.foreground),
    info: ThemeToken::solid(colors.info),
    info_active: ThemeToken::solid(colors.info_active),
    info_foreground: ThemeToken::solid(colors.info_foreground),
    info_hover: ThemeToken::solid(colors.info_hover),
    input: ThemeToken::solid(colors.input),
    link: ThemeToken::solid(colors.link),
    link_active: ThemeToken::solid(colors.link_active),
    link_hover: ThemeToken::solid(colors.link_hover),
    list: ThemeToken::solid(colors.list),
    list_active: ThemeToken::solid(colors.list_active),
    list_active_border: ThemeToken::solid(colors.list_active_border),
    list_even: ThemeToken::solid(colors.list_even),
    list_head: ThemeToken::solid(colors.list_head),
    list_hover: ThemeToken::solid(colors.list_hover),
    list_highlight_foreground: ThemeToken::solid(
      colors.list_highlight_foreground,
    ),
    muted: ThemeToken::solid(colors.muted),
    muted_foreground: ThemeToken::solid(colors.muted_foreground),
    popover: ThemeToken::solid(colors.popover),
    popover_foreground: ThemeToken::solid(colors.popover_foreground),
    primary: ThemeToken::solid(colors.primary),
    primary_active: ThemeToken::solid(colors.primary_active),
    primary_foreground: ThemeToken::solid(colors.primary_foreground),
    primary_hover: ThemeToken::solid(colors.primary_hover),
    progress_bar: ThemeToken::solid(colors.progress_bar),
    ring: ThemeToken::solid(colors.ring),
    scrollbar: ThemeToken::solid(colors.scrollbar),
    scrollbar_thumb: ThemeToken::solid(colors.scrollbar_thumb),
    scrollbar_thumb_hover: ThemeToken::solid(colors.scrollbar_thumb_hover),
    secondary: ThemeToken::solid(colors.secondary),
    secondary_active: ThemeToken::solid(colors.secondary_active),
    secondary_foreground: ThemeToken::solid(colors.secondary_foreground),
    secondary_hover: ThemeToken::solid(colors.secondary_hover),
    selection: ThemeToken::solid(colors.selection),
    sidebar: ThemeToken::solid(colors.sidebar),
    sidebar_accent: ThemeToken::solid(colors.sidebar_accent),
    sidebar_accent_foreground: ThemeToken::solid(
      colors.sidebar_accent_foreground,
    ),
    sidebar_border: ThemeToken::solid(colors.sidebar_border),
    sidebar_foreground: ThemeToken::solid(colors.sidebar_foreground),
    sidebar_primary: ThemeToken::solid(colors.sidebar_primary),
    sidebar_primary_foreground: ThemeToken::solid(
      colors.sidebar_primary_foreground,
    ),
    skeleton: ThemeToken::solid(colors.skeleton),
    slider_bar: ThemeToken::solid(colors.slider_bar),
    slider_thumb: ThemeToken::solid(colors.slider_thumb),
    success: ThemeToken::solid(colors.success),
    success_foreground: ThemeToken::solid(colors.success_foreground),
    success_hover: ThemeToken::solid(colors.success_hover),
    success_active: ThemeToken::solid(colors.success_active),
    switch: ThemeToken::solid(colors.switch),
    switch_thumb: ThemeToken::solid(colors.switch_thumb),
    tab: ThemeToken::solid(colors.tab),
    tab_active: ThemeToken::solid(colors.tab_active),
    tab_active_foreground: ThemeToken::solid(colors.tab_active_foreground),
    tab_bar: ThemeToken::solid(colors.tab_bar),
    tab_bar_segmented: ThemeToken::solid(colors.tab_bar_segmented),
    tab_foreground: ThemeToken::solid(colors.tab_foreground),
    table: ThemeToken::solid(colors.table),
    table_active: ThemeToken::solid(colors.table_active),
    table_active_border: ThemeToken::solid(colors.table_active_border),
    table_even: ThemeToken::solid(colors.table_even),
    table_head: ThemeToken::solid(colors.table_head),
    table_head_foreground: ThemeToken::solid(colors.table_head_foreground),
    table_foot: ThemeToken::solid(colors.table_foot),
    table_foot_foreground: ThemeToken::solid(colors.table_foot_foreground),
    table_hover: ThemeToken::solid(colors.table_hover),
    table_row_border: ThemeToken::solid(colors.table_row_border),
    title_bar: ThemeToken::solid(colors.title_bar),
    title_bar_border: ThemeToken::solid(colors.title_bar_border),
    status_bar: ThemeToken::solid(colors.status_bar),
    status_bar_border: ThemeToken::solid(colors.status_bar_border),
    warning: ThemeToken::solid(colors.warning),
    warning_active: ThemeToken::solid(colors.warning_active),
    warning_hover: ThemeToken::solid(colors.warning_hover),
    warning_foreground: ThemeToken::solid(colors.warning_foreground),
    overlay: ThemeToken::solid(colors.overlay),
    window_border: ThemeToken::solid(colors.window_border),
    red: ThemeToken::solid(colors.red),
    red_light: ThemeToken::solid(colors.red_light),
    green: ThemeToken::solid(colors.green),
    green_light: ThemeToken::solid(colors.green_light),
    blue: ThemeToken::solid(colors.blue),
    blue_light: ThemeToken::solid(colors.blue_light),
    yellow: ThemeToken::solid(colors.yellow),
    yellow_light: ThemeToken::solid(colors.yellow_light),
    magenta: ThemeToken::solid(colors.magenta),
    magenta_light: ThemeToken::solid(colors.magenta_light),
    cyan: ThemeToken::solid(colors.cyan),
    cyan_light: ThemeToken::solid(colors.cyan_light),
  }
}

///|
/// 复制一份：`ThemeTokens` 是引用类型，要留快照时用它。
pub fn ThemeTokens::copy(self : ThemeTokens) -> ThemeTokens {
  {
    accent: self.accent,
    accent_foreground: self.accent_foreground,
    accordion: self.accordion,
    background: self.background,
    border: self.border,
    button: self.button,
    button_active: self.button_active,
    button_foreground: self.button_foreground,
    button_hover: self.button_hover,
    button_danger: self.button_danger,
    button_danger_active: self.button_danger_active,
    button_danger_foreground: self.button_danger_foreground,
    button_danger_hover: self.button_danger_hover,
    button_info: self.button_info,
    button_info_active: self.button_info_active,
    button_info_foreground: self.button_info_foreground,
    button_info_hover: self.button_info_hover,
    button_primary: self.button_primary,
    button_primary_active: self.button_primary_active,
    button_primary_foreground: self.button_primary_foreground,
    button_primary_hover: self.button_primary_hover,
    button_secondary: self.button_secondary,
    button_secondary_active: self.button_secondary_active,
    button_secondary_foreground: self.button_secondary_foreground,
    button_secondary_hover: self.button_secondary_hover,
    button_success: self.button_success,
    button_success_active: self.button_success_active,
    button_success_foreground: self.button_success_foreground,
    button_success_hover: self.button_success_hover,
    button_warning: self.button_warning,
    button_warning_active: self.button_warning_active,
    button_warning_foreground: self.button_warning_foreground,
    button_warning_hover: self.button_warning_hover,
    group_box: self.group_box,
    group_box_foreground: self.group_box_foreground,
    caret: self.caret,
    chart_1: self.chart_1,
    chart_2: self.chart_2,
    chart_3: self.chart_3,
    chart_4: self.chart_4,
    chart_5: self.chart_5,
    chart_bullish: self.chart_bullish,
    chart_bearish: self.chart_bearish,
    chart_grid: self.chart_grid,
    danger: self.danger,
    danger_active: self.danger_active,
    danger_foreground: self.danger_foreground,
    danger_hover: self.danger_hover,
    description_list_label: self.description_list_label,
    description_list_label_foreground: self.description_list_label_foreground,
    drag_border: self.drag_border,
    drop_target: self.drop_target,
    foreground: self.foreground,
    info: self.info,
    info_active: self.info_active,
    info_foreground: self.info_foreground,
    info_hover: self.info_hover,
    input: self.input,
    link: self.link,
    link_active: self.link_active,
    link_hover: self.link_hover,
    list: self.list,
    list_active: self.list_active,
    list_active_border: self.list_active_border,
    list_even: self.list_even,
    list_head: self.list_head,
    list_hover: self.list_hover,
    list_highlight_foreground: self.list_highlight_foreground,
    muted: self.muted,
    muted_foreground: self.muted_foreground,
    popover: self.popover,
    popover_foreground: self.popover_foreground,
    primary: self.primary,
    primary_active: self.primary_active,
    primary_foreground: self.primary_foreground,
    primary_hover: self.primary_hover,
    progress_bar: self.progress_bar,
    ring: self.ring,
    scrollbar: self.scrollbar,
    scrollbar_thumb: self.scrollbar_thumb,
    scrollbar_thumb_hover: self.scrollbar_thumb_hover,
    secondary: self.secondary,
    secondary_active: self.secondary_active,
    secondary_foreground: self.secondary_foreground,
    secondary_hover: self.secondary_hover,
    selection: self.selection,
    sidebar: self.sidebar,
    sidebar_accent: self.sidebar_accent,
    sidebar_accent_foreground: self.sidebar_accent_foreground,
    sidebar_border: self.sidebar_border,
    sidebar_foreground: self.sidebar_foreground,
    sidebar_primary: self.sidebar_primary,
    sidebar_primary_foreground: self.sidebar_primary_foreground,
    skeleton: self.skeleton,
    slider_bar: self.slider_bar,
    slider_thumb: self.slider_thumb,
    success: self.success,
    success_foreground: self.success_foreground,
    success_hover: self.success_hover,
    success_active: self.success_active,
    switch: self.switch,
    switch_thumb: self.switch_thumb,
    tab: self.tab,
    tab_active: self.tab_active,
    tab_active_foreground: self.tab_active_foreground,
    tab_bar: self.tab_bar,
    tab_bar_segmented: self.tab_bar_segmented,
    tab_foreground: self.tab_foreground,
    table: self.table,
    table_active: self.table_active,
    table_active_border: self.table_active_border,
    table_even: self.table_even,
    table_head: self.table_head,
    table_head_foreground: self.table_head_foreground,
    table_foot: self.table_foot,
    table_foot_foreground: self.table_foot_foreground,
    table_hover: self.table_hover,
    table_row_border: self.table_row_border,
    title_bar: self.title_bar,
    title_bar_border: self.title_bar_border,
    status_bar: self.status_bar,
    status_bar_border: self.status_bar_border,
    warning: self.warning,
    warning_active: self.warning_active,
    warning_hover: self.warning_hover,
    warning_foreground: self.warning_foreground,
    overlay: self.overlay,
    window_border: self.window_border,
    red: self.red,
    red_light: self.red_light,
    green: self.green,
    green_light: self.green_light,
    blue: self.blue,
    blue_light: self.blue_light,
    yellow: self.yellow,
    yellow_light: self.yellow_light,
    magenta: self.magenta,
    magenta_light: self.magenta_light,
    cyan: self.cyan,
    cyan_light: self.cyan_light,
  }
}

///|
/// 编辑之后让令牌和 `colors` 重新一一对应，参数是编辑前两者的样子。
///
/// 在 `colors` 上改过的字段以它为准：令牌对不上这个颜色时，令牌变成这个纯色，
/// 丢掉它原有的渐变（调用者要的就是这个纯色）。只在令牌上改过的字段把它的代表色
/// 写回 `colors`。两边都被设成同一个颜色的字段（应用主题配置就是这样）保留令牌，
/// 所以主题文件里的渐变不会丢；没改过的字段也保留。
pub fn ThemeTokens::reconcile(
  self : ThemeTokens,
  colors : ThemeColor,
  colors_before : ThemeColor,
  tokens_before : ThemeTokens,
) -> Unit {
  if colors.accent != colors_before.accent {
    if self.accent.color != colors.accent {
      self.accent = ThemeToken::solid(colors.accent)
    }
  } else if self.accent != tokens_before.accent {
    colors.accent = self.accent.color
  }
  if colors.accent_foreground != colors_before.accent_foreground {
    if self.accent_foreground.color != colors.accent_foreground {
      self.accent_foreground = ThemeToken::solid(colors.accent_foreground)
    }
  } else if self.accent_foreground != tokens_before.accent_foreground {
    colors.accent_foreground = self.accent_foreground.color
  }
  if colors.accordion != colors_before.accordion {
    if self.accordion.color != colors.accordion {
      self.accordion = ThemeToken::solid(colors.accordion)
    }
  } else if self.accordion != tokens_before.accordion {
    colors.accordion = self.accordion.color
  }
  if colors.background != colors_before.background {
    if self.background.color != colors.background {
      self.background = ThemeToken::solid(colors.background)
    }
  } else if self.background != tokens_before.background {
    colors.background = self.background.color
  }
  if colors.border != colors_before.border {
    if self.border.color != colors.border {
      self.border = ThemeToken::solid(colors.border)
    }
  } else if self.border != tokens_before.border {
    colors.border = self.border.color
  }
  if colors.button != colors_before.button {
    if self.button.color != colors.button {
      self.button = ThemeToken::solid(colors.button)
    }
  } else if self.button != tokens_before.button {
    colors.button = self.button.color
  }
  if colors.button_active != colors_before.button_active {
    if self.button_active.color != colors.button_active {
      self.button_active = ThemeToken::solid(colors.button_active)
    }
  } else if self.button_active != tokens_before.button_active {
    colors.button_active = self.button_active.color
  }
  if colors.button_foreground != colors_before.button_foreground {
    if self.button_foreground.color != colors.button_foreground {
      self.button_foreground = ThemeToken::solid(colors.button_foreground)
    }
  } else if self.button_foreground != tokens_before.button_foreground {
    colors.button_foreground = self.button_foreground.color
  }
  if colors.button_hover != colors_before.button_hover {
    if self.button_hover.color != colors.button_hover {
      self.button_hover = ThemeToken::solid(colors.button_hover)
    }
  } else if self.button_hover != tokens_before.button_hover {
    colors.button_hover = self.button_hover.color
  }
  if colors.button_danger != colors_before.button_danger {
    if self.button_danger.color != colors.button_danger {
      self.button_danger = ThemeToken::solid(colors.button_danger)
    }
  } else if self.button_danger != tokens_before.button_danger {
    colors.button_danger = self.button_danger.color
  }
  if colors.button_danger_active != colors_before.button_danger_active {
    if self.button_danger_active.color != colors.button_danger_active {
      self.button_danger_active = ThemeToken::solid(colors.button_danger_active)
    }
  } else if self.button_danger_active != tokens_before.button_danger_active {
    colors.button_danger_active = self.button_danger_active.color
  }
  if colors.button_danger_foreground != colors_before.button_danger_foreground {
    if self.button_danger_foreground.color != colors.button_danger_foreground {
      self.button_danger_foreground = ThemeToken::solid(
        colors.button_danger_foreground,
      )
    }
  } else if self.button_danger_foreground !=
    tokens_before.button_danger_foreground {
    colors.button_danger_foreground = self.button_danger_foreground.color
  }
  if colors.button_danger_hover != colors_before.button_danger_hover {
    if self.button_danger_hover.color != colors.button_danger_hover {
      self.button_danger_hover = ThemeToken::solid(colors.button_danger_hover)
    }
  } else if self.button_danger_hover != tokens_before.button_danger_hover {
    colors.button_danger_hover = self.button_danger_hover.color
  }
  if colors.button_info != colors_before.button_info {
    if self.button_info.color != colors.button_info {
      self.button_info = ThemeToken::solid(colors.button_info)
    }
  } else if self.button_info != tokens_before.button_info {
    colors.button_info = self.button_info.color
  }
  if colors.button_info_active != colors_before.button_info_active {
    if self.button_info_active.color != colors.button_info_active {
      self.button_info_active = ThemeToken::solid(colors.button_info_active)
    }
  } else if self.button_info_active != tokens_before.button_info_active {
    colors.button_info_active = self.button_info_active.color
  }
  if colors.button_info_foreground != colors_before.button_info_foreground {
    if self.button_info_foreground.color != colors.button_info_foreground {
      self.button_info_foreground = ThemeToken::solid(
        colors.button_info_foreground,
      )
    }
  } else if self.button_info_foreground != tokens_before.button_info_foreground {
    colors.button_info_foreground = self.button_info_foreground.color
  }
  if colors.button_info_hover != colors_before.button_info_hover {
    if self.button_info_hover.color != colors.button_info_hover {
      self.button_info_hover = ThemeToken::solid(colors.button_info_hover)
    }
  } else if self.button_info_hover != tokens_before.button_info_hover {
    colors.button_info_hover = self.button_info_hover.color
  }
  if colors.button_primary != colors_before.button_primary {
    if self.button_primary.color != colors.button_primary {
      self.button_primary = ThemeToken::solid(colors.button_primary)
    }
  } else if self.button_primary != tokens_before.button_primary {
    colors.button_primary = self.button_primary.color
  }
  if colors.button_primary_active != colors_before.button_primary_active {
    if self.button_primary_active.color != colors.button_primary_active {
      self.button_primary_active = ThemeToken::solid(
        colors.button_primary_active,
      )
    }
  } else if self.button_primary_active != tokens_before.button_primary_active {
    colors.button_primary_active = self.button_primary_active.color
  }
  if colors.button_primary_foreground != colors_before.button_primary_foreground {
    if self.button_primary_foreground.color != colors.button_primary_foreground {
      self.button_primary_foreground = ThemeToken::solid(
        colors.button_primary_foreground,
      )
    }
  } else if self.button_primary_foreground !=
    tokens_before.button_primary_foreground {
    colors.button_primary_foreground = self.button_primary_foreground.color
  }
  if colors.button_primary_hover != colors_before.button_primary_hover {
    if self.button_primary_hover.color != colors.button_primary_hover {
      self.button_primary_hover = ThemeToken::solid(colors.button_primary_hover)
    }
  } else if self.button_primary_hover != tokens_before.button_primary_hover {
    colors.button_primary_hover = self.button_primary_hover.color
  }
  if colors.button_secondary != colors_before.button_secondary {
    if self.button_secondary.color != colors.button_secondary {
      self.button_secondary = ThemeToken::solid(colors.button_secondary)
    }
  } else if self.button_secondary != tokens_before.button_secondary {
    colors.button_secondary = self.button_secondary.color
  }
  if colors.button_secondary_active != colors_before.button_secondary_active {
    if self.button_secondary_active.color != colors.button_secondary_active {
      self.button_secondary_active = ThemeToken::solid(
        colors.button_secondary_active,
      )
    }
  } else if self.button_secondary_active !=
    tokens_before.button_secondary_active {
    colors.button_secondary_active = self.button_secondary_active.color
  }
  if colors.button_secondary_foreground !=
    colors_before.button_secondary_foreground {
    if self.button_secondary_foreground.color !=
      colors.button_secondary_foreground {
      self.button_secondary_foreground = ThemeToken::solid(
        colors.button_secondary_foreground,
      )
    }
  } else if self.button_secondary_foreground !=
    tokens_before.button_secondary_foreground {
    colors.button_secondary_foreground = self.button_secondary_foreground.color
  }
  if colors.button_secondary_hover != colors_before.button_secondary_hover {
    if self.button_secondary_hover.color != colors.button_secondary_hover {
      self.button_secondary_hover = ThemeToken::solid(
        colors.button_secondary_hover,
      )
    }
  } else if self.button_secondary_hover != tokens_before.button_secondary_hover {
    colors.button_secondary_hover = self.button_secondary_hover.color
  }
  if colors.button_success != colors_before.button_success {
    if self.button_success.color != colors.button_success {
      self.button_success = ThemeToken::solid(colors.button_success)
    }
  } else if self.button_success != tokens_before.button_success {
    colors.button_success = self.button_success.color
  }
  if colors.button_success_active != colors_before.button_success_active {
    if self.button_success_active.color != colors.button_success_active {
      self.button_success_active = ThemeToken::solid(
        colors.button_success_active,
      )
    }
  } else if self.button_success_active != tokens_before.button_success_active {
    colors.button_success_active = self.button_success_active.color
  }
  if colors.button_success_foreground != colors_before.button_success_foreground {
    if self.button_success_foreground.color != colors.button_success_foreground {
      self.button_success_foreground = ThemeToken::solid(
        colors.button_success_foreground,
      )
    }
  } else if self.button_success_foreground !=
    tokens_before.button_success_foreground {
    colors.button_success_foreground = self.button_success_foreground.color
  }
  if colors.button_success_hover != colors_before.button_success_hover {
    if self.button_success_hover.color != colors.button_success_hover {
      self.button_success_hover = ThemeToken::solid(colors.button_success_hover)
    }
  } else if self.button_success_hover != tokens_before.button_success_hover {
    colors.button_success_hover = self.button_success_hover.color
  }
  if colors.button_warning != colors_before.button_warning {
    if self.button_warning.color != colors.button_warning {
      self.button_warning = ThemeToken::solid(colors.button_warning)
    }
  } else if self.button_warning != tokens_before.button_warning {
    colors.button_warning = self.button_warning.color
  }
  if colors.button_warning_active != colors_before.button_warning_active {
    if self.button_warning_active.color != colors.button_warning_active {
      self.button_warning_active = ThemeToken::solid(
        colors.button_warning_active,
      )
    }
  } else if self.button_warning_active != tokens_before.button_warning_active {
    colors.button_warning_active = self.button_warning_active.color
  }
  if colors.button_warning_foreground != colors_before.button_warning_foreground {
    if self.button_warning_foreground.color != colors.button_warning_foreground {
      self.button_warning_foreground = ThemeToken::solid(
        colors.button_warning_foreground,
      )
    }
  } else if self.button_warning_foreground !=
    tokens_before.button_warning_foreground {
    colors.button_warning_foreground = self.button_warning_foreground.color
  }
  if colors.button_warning_hover != colors_before.button_warning_hover {
    if self.button_warning_hover.color != colors.button_warning_hover {
      self.button_warning_hover = ThemeToken::solid(colors.button_warning_hover)
    }
  } else if self.button_warning_hover != tokens_before.button_warning_hover {
    colors.button_warning_hover = self.button_warning_hover.color
  }
  if colors.group_box != colors_before.group_box {
    if self.group_box.color != colors.group_box {
      self.group_box = ThemeToken::solid(colors.group_box)
    }
  } else if self.group_box != tokens_before.group_box {
    colors.group_box = self.group_box.color
  }
  if colors.group_box_foreground != colors_before.group_box_foreground {
    if self.group_box_foreground.color != colors.group_box_foreground {
      self.group_box_foreground = ThemeToken::solid(colors.group_box_foreground)
    }
  } else if self.group_box_foreground != tokens_before.group_box_foreground {
    colors.group_box_foreground = self.group_box_foreground.color
  }
  if colors.caret != colors_before.caret {
    if self.caret.color != colors.caret {
      self.caret = ThemeToken::solid(colors.caret)
    }
  } else if self.caret != tokens_before.caret {
    colors.caret = self.caret.color
  }
  if colors.chart_1 != colors_before.chart_1 {
    if self.chart_1.color != colors.chart_1 {
      self.chart_1 = ThemeToken::solid(colors.chart_1)
    }
  } else if self.chart_1 != tokens_before.chart_1 {
    colors.chart_1 = self.chart_1.color
  }
  if colors.chart_2 != colors_before.chart_2 {
    if self.chart_2.color != colors.chart_2 {
      self.chart_2 = ThemeToken::solid(colors.chart_2)
    }
  } else if self.chart_2 != tokens_before.chart_2 {
    colors.chart_2 = self.chart_2.color
  }
  if colors.chart_3 != colors_before.chart_3 {
    if self.chart_3.color != colors.chart_3 {
      self.chart_3 = ThemeToken::solid(colors.chart_3)
    }
  } else if self.chart_3 != tokens_before.chart_3 {
    colors.chart_3 = self.chart_3.color
  }
  if colors.chart_4 != colors_before.chart_4 {
    if self.chart_4.color != colors.chart_4 {
      self.chart_4 = ThemeToken::solid(colors.chart_4)
    }
  } else if self.chart_4 != tokens_before.chart_4 {
    colors.chart_4 = self.chart_4.color
  }
  if colors.chart_5 != colors_before.chart_5 {
    if self.chart_5.color != colors.chart_5 {
      self.chart_5 = ThemeToken::solid(colors.chart_5)
    }
  } else if self.chart_5 != tokens_before.chart_5 {
    colors.chart_5 = self.chart_5.color
  }
  if colors.chart_bullish != colors_before.chart_bullish {
    if self.chart_bullish.color != colors.chart_bullish {
      self.chart_bullish = ThemeToken::solid(colors.chart_bullish)
    }
  } else if self.chart_bullish != tokens_before.chart_bullish {
    colors.chart_bullish = self.chart_bullish.color
  }
  if colors.chart_bearish != colors_before.chart_bearish {
    if self.chart_bearish.color != colors.chart_bearish {
      self.chart_bearish = ThemeToken::solid(colors.chart_bearish)
    }
  } else if self.chart_bearish != tokens_before.chart_bearish {
    colors.chart_bearish = self.chart_bearish.color
  }
  if colors.chart_grid != colors_before.chart_grid {
    if self.chart_grid.color != colors.chart_grid {
      self.chart_grid = ThemeToken::solid(colors.chart_grid)
    }
  } else if self.chart_grid != tokens_before.chart_grid {
    colors.chart_grid = self.chart_grid.color
  }
  if colors.danger != colors_before.danger {
    if self.danger.color != colors.danger {
      self.danger = ThemeToken::solid(colors.danger)
    }
  } else if self.danger != tokens_before.danger {
    colors.danger = self.danger.color
  }
  if colors.danger_active != colors_before.danger_active {
    if self.danger_active.color != colors.danger_active {
      self.danger_active = ThemeToken::solid(colors.danger_active)
    }
  } else if self.danger_active != tokens_before.danger_active {
    colors.danger_active = self.danger_active.color
  }
  if colors.danger_foreground != colors_before.danger_foreground {
    if self.danger_foreground.color != colors.danger_foreground {
      self.danger_foreground = ThemeToken::solid(colors.danger_foreground)
    }
  } else if self.danger_foreground != tokens_before.danger_foreground {
    colors.danger_foreground = self.danger_foreground.color
  }
  if colors.danger_hover != colors_before.danger_hover {
    if self.danger_hover.color != colors.danger_hover {
      self.danger_hover = ThemeToken::solid(colors.danger_hover)
    }
  } else if self.danger_hover != tokens_before.danger_hover {
    colors.danger_hover = self.danger_hover.color
  }
  if colors.description_list_label != colors_before.description_list_label {
    if self.description_list_label.color != colors.description_list_label {
      self.description_list_label = ThemeToken::solid(
        colors.description_list_label,
      )
    }
  } else if self.description_list_label != tokens_before.description_list_label {
    colors.description_list_label = self.description_list_label.color
  }
  if colors.description_list_label_foreground !=
    colors_before.description_list_label_foreground {
    if self.description_list_label_foreground.color !=
      colors.description_list_label_foreground {
      self.description_list_label_foreground = ThemeToken::solid(
        colors.description_list_label_foreground,
      )
    }
  } else if self.description_list_label_foreground !=
    tokens_before.description_list_label_foreground {
    colors.description_list_label_foreground = self.description_list_label_foreground.color
  }
  if colors.drag_border != colors_before.drag_border {
    if self.drag_border.color != colors.drag_border {
      self.drag_border = ThemeToken::solid(colors.drag_border)
    }
  } else if self.drag_border != tokens_before.drag_border {
    colors.drag_border = self.drag_border.color
  }
  if colors.drop_target != colors_before.drop_target {
    if self.drop_target.color != colors.drop_target {
      self.drop_target = ThemeToken::solid(colors.drop_target)
    }
  } else if self.drop_target != tokens_before.drop_target {
    colors.drop_target = self.drop_target.color
  }
  if colors.foreground != colors_before.foreground {
    if self.foreground.color != colors.foreground {
      self.foreground = ThemeToken::solid(colors.foreground)
    }
  } else if self.foreground != tokens_before.foreground {
    colors.foreground = self.foreground.color
  }
  if colors.info != colors_before.info {
    if self.info.color != colors.info {
      self.info = ThemeToken::solid(colors.info)
    }
  } else if self.info != tokens_before.info {
    colors.info = self.info.color
  }
  if colors.info_active != colors_before.info_active {
    if self.info_active.color != colors.info_active {
      self.info_active = ThemeToken::solid(colors.info_active)
    }
  } else if self.info_active != tokens_before.info_active {
    colors.info_active = self.info_active.color
  }
  if colors.info_foreground != colors_before.info_foreground {
    if self.info_foreground.color != colors.info_foreground {
      self.info_foreground = ThemeToken::solid(colors.info_foreground)
    }
  } else if self.info_foreground != tokens_before.info_foreground {
    colors.info_foreground = self.info_foreground.color
  }
  if colors.info_hover != colors_before.info_hover {
    if self.info_hover.color != colors.info_hover {
      self.info_hover = ThemeToken::solid(colors.info_hover)
    }
  } else if self.info_hover != tokens_before.info_hover {
    colors.info_hover = self.info_hover.color
  }
  if colors.input != colors_before.input {
    if self.input.color != colors.input {
      self.input = ThemeToken::solid(colors.input)
    }
  } else if self.input != tokens_before.input {
    colors.input = self.input.color
  }
  if colors.link != colors_before.link {
    if self.link.color != colors.link {
      self.link = ThemeToken::solid(colors.link)
    }
  } else if self.link != tokens_before.link {
    colors.link = self.link.color
  }
  if colors.link_active != colors_before.link_active {
    if self.link_active.color != colors.link_active {
      self.link_active = ThemeToken::solid(colors.link_active)
    }
  } else if self.link_active != tokens_before.link_active {
    colors.link_active = self.link_active.color
  }
  if colors.link_hover != colors_before.link_hover {
    if self.link_hover.color != colors.link_hover {
      self.link_hover = ThemeToken::solid(colors.link_hover)
    }
  } else if self.link_hover != tokens_before.link_hover {
    colors.link_hover = self.link_hover.color
  }
  if colors.list != colors_before.list {
    if self.list.color != colors.list {
      self.list = ThemeToken::solid(colors.list)
    }
  } else if self.list != tokens_before.list {
    colors.list = self.list.color
  }
  if colors.list_active != colors_before.list_active {
    if self.list_active.color != colors.list_active {
      self.list_active = ThemeToken::solid(colors.list_active)
    }
  } else if self.list_active != tokens_before.list_active {
    colors.list_active = self.list_active.color
  }
  if colors.list_active_border != colors_before.list_active_border {
    if self.list_active_border.color != colors.list_active_border {
      self.list_active_border = ThemeToken::solid(colors.list_active_border)
    }
  } else if self.list_active_border != tokens_before.list_active_border {
    colors.list_active_border = self.list_active_border.color
  }
  if colors.list_even != colors_before.list_even {
    if self.list_even.color != colors.list_even {
      self.list_even = ThemeToken::solid(colors.list_even)
    }
  } else if self.list_even != tokens_before.list_even {
    colors.list_even = self.list_even.color
  }
  if colors.list_head != colors_before.list_head {
    if self.list_head.color != colors.list_head {
      self.list_head = ThemeToken::solid(colors.list_head)
    }
  } else if self.list_head != tokens_before.list_head {
    colors.list_head = self.list_head.color
  }
  if colors.list_hover != colors_before.list_hover {
    if self.list_hover.color != colors.list_hover {
      self.list_hover = ThemeToken::solid(colors.list_hover)
    }
  } else if self.list_hover != tokens_before.list_hover {
    colors.list_hover = self.list_hover.color
  }
  if colors.list_highlight_foreground != colors_before.list_highlight_foreground {
    if self.list_highlight_foreground.color != colors.list_highlight_foreground {
      self.list_highlight_foreground = ThemeToken::solid(
        colors.list_highlight_foreground,
      )
    }
  } else if self.list_highlight_foreground !=
    tokens_before.list_highlight_foreground {
    colors.list_highlight_foreground = self.list_highlight_foreground.color
  }
  if colors.muted != colors_before.muted {
    if self.muted.color != colors.muted {
      self.muted = ThemeToken::solid(colors.muted)
    }
  } else if self.muted != tokens_before.muted {
    colors.muted = self.muted.color
  }
  if colors.muted_foreground != colors_before.muted_foreground {
    if self.muted_foreground.color != colors.muted_foreground {
      self.muted_foreground = ThemeToken::solid(colors.muted_foreground)
    }
  } else if self.muted_foreground != tokens_before.muted_foreground {
    colors.muted_foreground = self.muted_foreground.color
  }
  if colors.popover != colors_before.popover {
    if self.popover.color != colors.popover {
      self.popover = ThemeToken::solid(colors.popover)
    }
  } else if self.popover != tokens_before.popover {
    colors.popover = self.popover.color
  }
  if colors.popover_foreground != colors_before.popover_foreground {
    if self.popover_foreground.color != colors.popover_foreground {
      self.popover_foreground = ThemeToken::solid(colors.popover_foreground)
    }
  } else if self.popover_foreground != tokens_before.popover_foreground {
    colors.popover_foreground = self.popover_foreground.color
  }
  if colors.primary != colors_before.primary {
    if self.primary.color != colors.primary {
      self.primary = ThemeToken::solid(colors.primary)
    }
  } else if self.primary != tokens_before.primary {
    colors.primary = self.primary.color
  }
  if colors.primary_active != colors_before.primary_active {
    if self.primary_active.color != colors.primary_active {
      self.primary_active = ThemeToken::solid(colors.primary_active)
    }
  } else if self.primary_active != tokens_before.primary_active {
    colors.primary_active = self.primary_active.color
  }
  if colors.primary_foreground != colors_before.primary_foreground {
    if self.primary_foreground.color != colors.primary_foreground {
      self.primary_foreground = ThemeToken::solid(colors.primary_foreground)
    }
  } else if self.primary_foreground != tokens_before.primary_foreground {
    colors.primary_foreground = self.primary_foreground.color
  }
  if colors.primary_hover != colors_before.primary_hover {
    if self.primary_hover.color != colors.primary_hover {
      self.primary_hover = ThemeToken::solid(colors.primary_hover)
    }
  } else if self.primary_hover != tokens_before.primary_hover {
    colors.primary_hover = self.primary_hover.color
  }
  if colors.progress_bar != colors_before.progress_bar {
    if self.progress_bar.color != colors.progress_bar {
      self.progress_bar = ThemeToken::solid(colors.progress_bar)
    }
  } else if self.progress_bar != tokens_before.progress_bar {
    colors.progress_bar = self.progress_bar.color
  }
  if colors.ring != colors_before.ring {
    if self.ring.color != colors.ring {
      self.ring = ThemeToken::solid(colors.ring)
    }
  } else if self.ring != tokens_before.ring {
    colors.ring = self.ring.color
  }
  if colors.scrollbar != colors_before.scrollbar {
    if self.scrollbar.color != colors.scrollbar {
      self.scrollbar = ThemeToken::solid(colors.scrollbar)
    }
  } else if self.scrollbar != tokens_before.scrollbar {
    colors.scrollbar = self.scrollbar.color
  }
  if colors.scrollbar_thumb != colors_before.scrollbar_thumb {
    if self.scrollbar_thumb.color != colors.scrollbar_thumb {
      self.scrollbar_thumb = ThemeToken::solid(colors.scrollbar_thumb)
    }
  } else if self.scrollbar_thumb != tokens_before.scrollbar_thumb {
    colors.scrollbar_thumb = self.scrollbar_thumb.color
  }
  if colors.scrollbar_thumb_hover != colors_before.scrollbar_thumb_hover {
    if self.scrollbar_thumb_hover.color != colors.scrollbar_thumb_hover {
      self.scrollbar_thumb_hover = ThemeToken::solid(
        colors.scrollbar_thumb_hover,
      )
    }
  } else if self.scrollbar_thumb_hover != tokens_before.scrollbar_thumb_hover {
    colors.scrollbar_thumb_hover = self.scrollbar_thumb_hover.color
  }
  if colors.secondary != colors_before.secondary {
    if self.secondary.color != colors.secondary {
      self.secondary = ThemeToken::solid(colors.secondary)
    }
  } else if self.secondary != tokens_before.secondary {
    colors.secondary = self.secondary.color
  }
  if colors.secondary_active != colors_before.secondary_active {
    if self.secondary_active.color != colors.secondary_active {
      self.secondary_active = ThemeToken::solid(colors.secondary_active)
    }
  } else if self.secondary_active != tokens_before.secondary_active {
    colors.secondary_active = self.secondary_active.color
  }
  if colors.secondary_foreground != colors_before.secondary_foreground {
    if self.secondary_foreground.color != colors.secondary_foreground {
      self.secondary_foreground = ThemeToken::solid(colors.secondary_foreground)
    }
  } else if self.secondary_foreground != tokens_before.secondary_foreground {
    colors.secondary_foreground = self.secondary_foreground.color
  }
  if colors.secondary_hover != colors_before.secondary_hover {
    if self.secondary_hover.color != colors.secondary_hover {
      self.secondary_hover = ThemeToken::solid(colors.secondary_hover)
    }
  } else if self.secondary_hover != tokens_before.secondary_hover {
    colors.secondary_hover = self.secondary_hover.color
  }
  if colors.selection != colors_before.selection {
    if self.selection.color != colors.selection {
      self.selection = ThemeToken::solid(colors.selection)
    }
  } else if self.selection != tokens_before.selection {
    colors.selection = self.selection.color
  }
  if colors.sidebar != colors_before.sidebar {
    if self.sidebar.color != colors.sidebar {
      self.sidebar = ThemeToken::solid(colors.sidebar)
    }
  } else if self.sidebar != tokens_before.sidebar {
    colors.sidebar = self.sidebar.color
  }
  if colors.sidebar_accent != colors_before.sidebar_accent {
    if self.sidebar_accent.color != colors.sidebar_accent {
      self.sidebar_accent = ThemeToken::solid(colors.sidebar_accent)
    }
  } else if self.sidebar_accent != tokens_before.sidebar_accent {
    colors.sidebar_accent = self.sidebar_accent.color
  }
  if colors.sidebar_accent_foreground != colors_before.sidebar_accent_foreground {
    if self.sidebar_accent_foreground.color != colors.sidebar_accent_foreground {
      self.sidebar_accent_foreground = ThemeToken::solid(
        colors.sidebar_accent_foreground,
      )
    }
  } else if self.sidebar_accent_foreground !=
    tokens_before.sidebar_accent_foreground {
    colors.sidebar_accent_foreground = self.sidebar_accent_foreground.color
  }
  if colors.sidebar_border != colors_before.sidebar_border {
    if self.sidebar_border.color != colors.sidebar_border {
      self.sidebar_border = ThemeToken::solid(colors.sidebar_border)
    }
  } else if self.sidebar_border != tokens_before.sidebar_border {
    colors.sidebar_border = self.sidebar_border.color
  }
  if colors.sidebar_foreground != colors_before.sidebar_foreground {
    if self.sidebar_foreground.color != colors.sidebar_foreground {
      self.sidebar_foreground = ThemeToken::solid(colors.sidebar_foreground)
    }
  } else if self.sidebar_foreground != tokens_before.sidebar_foreground {
    colors.sidebar_foreground = self.sidebar_foreground.color
  }
  if colors.sidebar_primary != colors_before.sidebar_primary {
    if self.sidebar_primary.color != colors.sidebar_primary {
      self.sidebar_primary = ThemeToken::solid(colors.sidebar_primary)
    }
  } else if self.sidebar_primary != tokens_before.sidebar_primary {
    colors.sidebar_primary = self.sidebar_primary.color
  }
  if colors.sidebar_primary_foreground !=
    colors_before.sidebar_primary_foreground {
    if self.sidebar_primary_foreground.color !=
      colors.sidebar_primary_foreground {
      self.sidebar_primary_foreground = ThemeToken::solid(
        colors.sidebar_primary_foreground,
      )
    }
  } else if self.sidebar_primary_foreground !=
    tokens_before.sidebar_primary_foreground {
    colors.sidebar_primary_foreground = self.sidebar_primary_foreground.color
  }
  if colors.skeleton != colors_before.skeleton {
    if self.skeleton.color != colors.skeleton {
      self.skeleton = ThemeToken::solid(colors.skeleton)
    }
  } else if self.skeleton != tokens_before.skeleton {
    colors.skeleton = self.skeleton.color
  }
  if colors.slider_bar != colors_before.slider_bar {
    if self.slider_bar.color != colors.slider_bar {
      self.slider_bar = ThemeToken::solid(colors.slider_bar)
    }
  } else if self.slider_bar != tokens_before.slider_bar {
    colors.slider_bar = self.slider_bar.color
  }
  if colors.slider_thumb != colors_before.slider_thumb {
    if self.slider_thumb.color != colors.slider_thumb {
      self.slider_thumb = ThemeToken::solid(colors.slider_thumb)
    }
  } else if self.slider_thumb != tokens_before.slider_thumb {
    colors.slider_thumb = self.slider_thumb.color
  }
  if colors.success != colors_before.success {
    if self.success.color != colors.success {
      self.success = ThemeToken::solid(colors.success)
    }
  } else if self.success != tokens_before.success {
    colors.success = self.success.color
  }
  if colors.success_foreground != colors_before.success_foreground {
    if self.success_foreground.color != colors.success_foreground {
      self.success_foreground = ThemeToken::solid(colors.success_foreground)
    }
  } else if self.success_foreground != tokens_before.success_foreground {
    colors.success_foreground = self.success_foreground.color
  }
  if colors.success_hover != colors_before.success_hover {
    if self.success_hover.color != colors.success_hover {
      self.success_hover = ThemeToken::solid(colors.success_hover)
    }
  } else if self.success_hover != tokens_before.success_hover {
    colors.success_hover = self.success_hover.color
  }
  if colors.success_active != colors_before.success_active {
    if self.success_active.color != colors.success_active {
      self.success_active = ThemeToken::solid(colors.success_active)
    }
  } else if self.success_active != tokens_before.success_active {
    colors.success_active = self.success_active.color
  }
  if colors.switch != colors_before.switch {
    if self.switch.color != colors.switch {
      self.switch = ThemeToken::solid(colors.switch)
    }
  } else if self.switch != tokens_before.switch {
    colors.switch = self.switch.color
  }
  if colors.switch_thumb != colors_before.switch_thumb {
    if self.switch_thumb.color != colors.switch_thumb {
      self.switch_thumb = ThemeToken::solid(colors.switch_thumb)
    }
  } else if self.switch_thumb != tokens_before.switch_thumb {
    colors.switch_thumb = self.switch_thumb.color
  }
  if colors.tab != colors_before.tab {
    if self.tab.color != colors.tab {
      self.tab = ThemeToken::solid(colors.tab)
    }
  } else if self.tab != tokens_before.tab {
    colors.tab = self.tab.color
  }
  if colors.tab_active != colors_before.tab_active {
    if self.tab_active.color != colors.tab_active {
      self.tab_active = ThemeToken::solid(colors.tab_active)
    }
  } else if self.tab_active != tokens_before.tab_active {
    colors.tab_active = self.tab_active.color
  }
  if colors.tab_active_foreground != colors_before.tab_active_foreground {
    if self.tab_active_foreground.color != colors.tab_active_foreground {
      self.tab_active_foreground = ThemeToken::solid(
        colors.tab_active_foreground,
      )
    }
  } else if self.tab_active_foreground != tokens_before.tab_active_foreground {
    colors.tab_active_foreground = self.tab_active_foreground.color
  }
  if colors.tab_bar != colors_before.tab_bar {
    if self.tab_bar.color != colors.tab_bar {
      self.tab_bar = ThemeToken::solid(colors.tab_bar)
    }
  } else if self.tab_bar != tokens_before.tab_bar {
    colors.tab_bar = self.tab_bar.color
  }
  if colors.tab_bar_segmented != colors_before.tab_bar_segmented {
    if self.tab_bar_segmented.color != colors.tab_bar_segmented {
      self.tab_bar_segmented = ThemeToken::solid(colors.tab_bar_segmented)
    }
  } else if self.tab_bar_segmented != tokens_before.tab_bar_segmented {
    colors.tab_bar_segmented = self.tab_bar_segmented.color
  }
  if colors.tab_foreground != colors_before.tab_foreground {
    if self.tab_foreground.color != colors.tab_foreground {
      self.tab_foreground = ThemeToken::solid(colors.tab_foreground)
    }
  } else if self.tab_foreground != tokens_before.tab_foreground {
    colors.tab_foreground = self.tab_foreground.color
  }
  if colors.table != colors_before.table {
    if self.table.color != colors.table {
      self.table = ThemeToken::solid(colors.table)
    }
  } else if self.table != tokens_before.table {
    colors.table = self.table.color
  }
  if colors.table_active != colors_before.table_active {
    if self.table_active.color != colors.table_active {
      self.table_active = ThemeToken::solid(colors.table_active)
    }
  } else if self.table_active != tokens_before.table_active {
    colors.table_active = self.table_active.color
  }
  if colors.table_active_border != colors_before.table_active_border {
    if self.table_active_border.color != colors.table_active_border {
      self.table_active_border = ThemeToken::solid(colors.table_active_border)
    }
  } else if self.table_active_border != tokens_before.table_active_border {
    colors.table_active_border = self.table_active_border.color
  }
  if colors.table_even != colors_before.table_even {
    if self.table_even.color != colors.table_even {
      self.table_even = ThemeToken::solid(colors.table_even)
    }
  } else if self.table_even != tokens_before.table_even {
    colors.table_even = self.table_even.color
  }
  if colors.table_head != colors_before.table_head {
    if self.table_head.color != colors.table_head {
      self.table_head = ThemeToken::solid(colors.table_head)
    }
  } else if self.table_head != tokens_before.table_head {
    colors.table_head = self.table_head.color
  }
  if colors.table_head_foreground != colors_before.table_head_foreground {
    if self.table_head_foreground.color != colors.table_head_foreground {
      self.table_head_foreground = ThemeToken::solid(
        colors.table_head_foreground,
      )
    }
  } else if self.table_head_foreground != tokens_before.table_head_foreground {
    colors.table_head_foreground = self.table_head_foreground.color
  }
  if colors.table_foot != colors_before.table_foot {
    if self.table_foot.color != colors.table_foot {
      self.table_foot = ThemeToken::solid(colors.table_foot)
    }
  } else if self.table_foot != tokens_before.table_foot {
    colors.table_foot = self.table_foot.color
  }
  if colors.table_foot_foreground != colors_before.table_foot_foreground {
    if self.table_foot_foreground.color != colors.table_foot_foreground {
      self.table_foot_foreground = ThemeToken::solid(
        colors.table_foot_foreground,
      )
    }
  } else if self.table_foot_foreground != tokens_before.table_foot_foreground {
    colors.table_foot_foreground = self.table_foot_foreground.color
  }
  if colors.table_hover != colors_before.table_hover {
    if self.table_hover.color != colors.table_hover {
      self.table_hover = ThemeToken::solid(colors.table_hover)
    }
  } else if self.table_hover != tokens_before.table_hover {
    colors.table_hover = self.table_hover.color
  }
  if colors.table_row_border != colors_before.table_row_border {
    if self.table_row_border.color != colors.table_row_border {
      self.table_row_border = ThemeToken::solid(colors.table_row_border)
    }
  } else if self.table_row_border != tokens_before.table_row_border {
    colors.table_row_border = self.table_row_border.color
  }
  if colors.title_bar != colors_before.title_bar {
    if self.title_bar.color != colors.title_bar {
      self.title_bar = ThemeToken::solid(colors.title_bar)
    }
  } else if self.title_bar != tokens_before.title_bar {
    colors.title_bar = self.title_bar.color
  }
  if colors.title_bar_border != colors_before.title_bar_border {
    if self.title_bar_border.color != colors.title_bar_border {
      self.title_bar_border = ThemeToken::solid(colors.title_bar_border)
    }
  } else if self.title_bar_border != tokens_before.title_bar_border {
    colors.title_bar_border = self.title_bar_border.color
  }
  if colors.status_bar != colors_before.status_bar {
    if self.status_bar.color != colors.status_bar {
      self.status_bar = ThemeToken::solid(colors.status_bar)
    }
  } else if self.status_bar != tokens_before.status_bar {
    colors.status_bar = self.status_bar.color
  }
  if colors.status_bar_border != colors_before.status_bar_border {
    if self.status_bar_border.color != colors.status_bar_border {
      self.status_bar_border = ThemeToken::solid(colors.status_bar_border)
    }
  } else if self.status_bar_border != tokens_before.status_bar_border {
    colors.status_bar_border = self.status_bar_border.color
  }
  if colors.warning != colors_before.warning {
    if self.warning.color != colors.warning {
      self.warning = ThemeToken::solid(colors.warning)
    }
  } else if self.warning != tokens_before.warning {
    colors.warning = self.warning.color
  }
  if colors.warning_active != colors_before.warning_active {
    if self.warning_active.color != colors.warning_active {
      self.warning_active = ThemeToken::solid(colors.warning_active)
    }
  } else if self.warning_active != tokens_before.warning_active {
    colors.warning_active = self.warning_active.color
  }
  if colors.warning_hover != colors_before.warning_hover {
    if self.warning_hover.color != colors.warning_hover {
      self.warning_hover = ThemeToken::solid(colors.warning_hover)
    }
  } else if self.warning_hover != tokens_before.warning_hover {
    colors.warning_hover = self.warning_hover.color
  }
  if colors.warning_foreground != colors_before.warning_foreground {
    if self.warning_foreground.color != colors.warning_foreground {
      self.warning_foreground = ThemeToken::solid(colors.warning_foreground)
    }
  } else if self.warning_foreground != tokens_before.warning_foreground {
    colors.warning_foreground = self.warning_foreground.color
  }
  if colors.overlay != colors_before.overlay {
    if self.overlay.color != colors.overlay {
      self.overlay = ThemeToken::solid(colors.overlay)
    }
  } else if self.overlay != tokens_before.overlay {
    colors.overlay = self.overlay.color
  }
  if colors.window_border != colors_before.window_border {
    if self.window_border.color != colors.window_border {
      self.window_border = ThemeToken::solid(colors.window_border)
    }
  } else if self.window_border != tokens_before.window_border {
    colors.window_border = self.window_border.color
  }
  if colors.red != colors_before.red {
    if self.red.color != colors.red {
      self.red = ThemeToken::solid(colors.red)
    }
  } else if self.red != tokens_before.red {
    colors.red = self.red.color
  }
  if colors.red_light != colors_before.red_light {
    if self.red_light.color != colors.red_light {
      self.red_light = ThemeToken::solid(colors.red_light)
    }
  } else if self.red_light != tokens_before.red_light {
    colors.red_light = self.red_light.color
  }
  if colors.green != colors_before.green {
    if self.green.color != colors.green {
      self.green = ThemeToken::solid(colors.green)
    }
  } else if self.green != tokens_before.green {
    colors.green = self.green.color
  }
  if colors.green_light != colors_before.green_light {
    if self.green_light.color != colors.green_light {
      self.green_light = ThemeToken::solid(colors.green_light)
    }
  } else if self.green_light != tokens_before.green_light {
    colors.green_light = self.green_light.color
  }
  if colors.blue != colors_before.blue {
    if self.blue.color != colors.blue {
      self.blue = ThemeToken::solid(colors.blue)
    }
  } else if self.blue != tokens_before.blue {
    colors.blue = self.blue.color
  }
  if colors.blue_light != colors_before.blue_light {
    if self.blue_light.color != colors.blue_light {
      self.blue_light = ThemeToken::solid(colors.blue_light)
    }
  } else if self.blue_light != tokens_before.blue_light {
    colors.blue_light = self.blue_light.color
  }
  if colors.yellow != colors_before.yellow {
    if self.yellow.color != colors.yellow {
      self.yellow = ThemeToken::solid(colors.yellow)
    }
  } else if self.yellow != tokens_before.yellow {
    colors.yellow = self.yellow.color
  }
  if colors.yellow_light != colors_before.yellow_light {
    if self.yellow_light.color != colors.yellow_light {
      self.yellow_light = ThemeToken::solid(colors.yellow_light)
    }
  } else if self.yellow_light != tokens_before.yellow_light {
    colors.yellow_light = self.yellow_light.color
  }
  if colors.magenta != colors_before.magenta {
    if self.magenta.color != colors.magenta {
      self.magenta = ThemeToken::solid(colors.magenta)
    }
  } else if self.magenta != tokens_before.magenta {
    colors.magenta = self.magenta.color
  }
  if colors.magenta_light != colors_before.magenta_light {
    if self.magenta_light.color != colors.magenta_light {
      self.magenta_light = ThemeToken::solid(colors.magenta_light)
    }
  } else if self.magenta_light != tokens_before.magenta_light {
    colors.magenta_light = self.magenta_light.color
  }
  if colors.cyan != colors_before.cyan {
    if self.cyan.color != colors.cyan {
      self.cyan = ThemeToken::solid(colors.cyan)
    }
  } else if self.cyan != tokens_before.cyan {
    colors.cyan = self.cyan.color
  }
  if colors.cyan_light != colors_before.cyan_light {
    if self.cyan_light.color != colors.cyan_light {
      self.cyan_light = ThemeToken::solid(colors.cyan_light)
    }
  } else if self.cyan_light != tokens_before.cyan_light {
    colors.cyan_light = self.cyan_light.color
  }
}

///|
/// 按 `config` 设置全部颜色，并返回对应的令牌：配置里有的用配置的，没有的按规则
/// 从已经定下的颜色推出来，没有规则的取 `defaults`。顺序和 gpui-kit 相同，后面的
/// 规则会用到前面刚定下的颜色。
///
/// 底色类的键可以写成 `linear-gradient(...)`：令牌记下渐变，`self` 里只记起点色。
/// 其余的键只认纯色。底色类字段的回退值是 `tokens.x` 时沿用那个令牌（包括它的
/// 渐变），否则是回退颜色的纯色令牌。
pub fn ThemeColor::apply_config(
  self : ThemeColor,
  config : ThemeConfig,
  defaults : ThemeColor,
) -> ThemeTokens {
  let is_dark = config.mode is Dark
  let active_darken : Float = if is_dark { 0.2 } else { 0.1 }
  let hover_opacity : Float = 0.9
  let transparent = @scene.transparent
  let tokens = ThemeTokens::from_colors(defaults)
  tokens.background = config.token(
    "background",
    ThemeToken::solid(defaults.background),
  )
  self.background = tokens.background.color
  self.red = config.color("base.red", defaults.red)
  tokens.red = ThemeToken::solid(self.red)
  self.red_light = config.color(
    "base.red.light",
    blend(self.background, self.red.opacity(0.8)),
  )
  tokens.red_light = ThemeToken::solid(self.red_light)
  self.green = config.color("base.green", defaults.green)
  tokens.green = ThemeToken::solid(self.green)
  self.green_light = config.color(
    "base.green.light",
    blend(self.background, self.green.opacity(0.8)),
  )
  tokens.green_light = ThemeToken::solid(self.green_light)
  self.blue = config.color("base.blue", defaults.blue)
  tokens.blue = ThemeToken::solid(self.blue)
  self.blue_light = config.color(
    "base.blue.light",
    blend(self.background, self.blue.opacity(0.8)),
  )
  tokens.blue_light = ThemeToken::solid(self.blue_light)
  self.magenta = config.color("base.magenta", defaults.magenta)
  tokens.magenta = ThemeToken::solid(self.magenta)
  self.magenta_light = config.color(
    "base.magenta.light",
    blend(self.background, self.magenta.opacity(0.8)),
  )
  tokens.magenta_light = ThemeToken::solid(self.magenta_light)
  self.yellow = config.color("base.yellow", defaults.yellow)
  tokens.yellow = ThemeToken::solid(self.yellow)
  self.yellow_light = config.color(
    "base.yellow.light",
    blend(self.background, self.yellow.opacity(0.8)),
  )
  tokens.yellow_light = ThemeToken::solid(self.yellow_light)
  self.cyan = config.color("base.cyan", defaults.cyan)
  tokens.cyan = ThemeToken::solid(self.cyan)
  self.cyan_light = config.color(
    "base.cyan.light",
    blend(self.background, self.cyan.opacity(0.8)),
  )
  tokens.cyan_light = ThemeToken::solid(self.cyan_light)
  self.border = config.color("border", defaults.border)
  tokens.border = ThemeToken::solid(self.border)
  self.foreground = config.color("foreground", defaults.foreground)
  tokens.foreground = ThemeToken::solid(self.foreground)
  self.input = config.color("input.border", self.border)
  tokens.input = ThemeToken::solid(self.input)
  tokens.muted = config.token(
    "muted.background",
    ThemeToken::solid(defaults.muted),
  )
  self.muted = tokens.muted.color
  self.muted_foreground = config.color(
    "muted.foreground",
    blend(self.muted, self.foreground.opacity(0.7)),
  )
  tokens.muted_foreground = ThemeToken::solid(self.muted_foreground)
  let button_background = if is_dark {
    mix_oklab(self.input, transparent, 0.3)
  } else {
    self.background
  }
  tokens.button = config.token(
    "button.background",
    ThemeToken::solid(button_background),
  )
  self.button = tokens.button.color
  self.button_foreground = config.color("button.foreground", self.foreground)
  tokens.button_foreground = ThemeToken::solid(self.button_foreground)
  tokens.button_hover = config.token(
    "button.hover.background",
    ThemeToken::solid(mix_oklab(self.input, transparent, 0.5)),
  )
  self.button_hover = tokens.button_hover.color
  tokens.button_active = config.token(
    "button.active.background",
    ThemeToken::solid(mix_oklab(self.input, transparent, 0.7)),
  )
  self.button_active = tokens.button_active.color
  tokens.primary = config.token(
    "primary.background",
    ThemeToken::solid(defaults.primary),
  )
  self.primary = tokens.primary.color
  self.primary_foreground = config.color("primary.foreground", self.foreground)
  tokens.primary_foreground = ThemeToken::solid(self.primary_foreground)
  tokens.primary_hover = config.token(
    "primary.hover.background",
    ThemeToken::solid(
      blend(self.background, self.primary.opacity(hover_opacity)),
    ),
  )
  self.primary_hover = tokens.primary_hover.color
  tokens.primary_active = config.token(
    "primary.active.background",
    ThemeToken::solid(darken(self.primary, active_darken)),
  )
  self.primary_active = tokens.primary_active.color
  tokens.button_primary = config.token(
    "button.primary.background",
    tokens.primary,
  )
  self.button_primary = tokens.button_primary.color
  self.button_primary_foreground = config.color(
    "button.primary.foreground",
    self.primary_foreground,
  )
  tokens.button_primary_foreground = ThemeToken::solid(
    self.button_primary_foreground,
  )
  tokens.button_primary_hover = config.token(
    "button.primary.hover.background",
    tokens.primary_hover,
  )
  self.button_primary_hover = tokens.button_primary_hover.color
  tokens.button_primary_active = config.token(
    "button.primary.active.background",
    tokens.primary_active,
  )
  self.button_primary_active = tokens.button_primary_active.color
  tokens.secondary = config.token(
    "secondary.background",
    ThemeToken::solid(defaults.secondary),
  )
  self.secondary = tokens.secondary.color
  self.secondary_foreground = config.color(
    "secondary.foreground",
    self.foreground,
  )
  tokens.secondary_foreground = ThemeToken::solid(self.secondary_foreground)
  tokens.secondary_hover = config.token(
    "secondary.hover.background",
    ThemeToken::solid(
      blend(self.background, self.secondary.opacity(hover_opacity)),
    ),
  )
  self.secondary_hover = tokens.secondary_hover.color
  tokens.secondary_active = config.token(
    "secondary.active.background",
    ThemeToken::solid(darken(self.secondary, active_darken)),
  )
  self.secondary_active = tokens.secondary_active.color
  tokens.button_secondary = config.token(
    "button.secondary.background",
    tokens.secondary,
  )
  self.button_secondary = tokens.button_secondary.color
  self.button_secondary_foreground = config.color(
    "button.secondary.foreground",
    self.secondary_foreground,
  )
  tokens.button_secondary_foreground = ThemeToken::solid(
    self.button_secondary_foreground,
  )
  tokens.button_secondary_hover = config.token(
    "button.secondary.hover.background",
    tokens.secondary_hover,
  )
  self.button_secondary_hover = tokens.button_secondary_hover.color
  tokens.button_secondary_active = config.token(
    "button.secondary.active.background",
    tokens.secondary_active,
  )
  self.button_secondary_active = tokens.button_secondary_active.color
  tokens.success = config.token(
    "success.background",
    ThemeToken::solid(self.green),
  )
  self.success = tokens.success.color
  self.success_foreground = config.color(
    "success.foreground",
    self.primary_foreground,
  )
  tokens.success_foreground = ThemeToken::solid(self.success_foreground)
  tokens.success_hover = config.token(
    "success.hover.background",
    ThemeToken::solid(
      blend(self.background, self.success.opacity(hover_opacity)),
    ),
  )
  self.success_hover = tokens.success_hover.color
  tokens.success_active = config.token(
    "success.active.background",
    ThemeToken::solid(darken(self.success, active_darken)),
  )
  self.success_active = tokens.success_active.color
  tokens.button_success = config.token(
    "button.success.background",
    ThemeToken::solid(mix_oklab(self.success, transparent, 0.2)),
  )
  self.button_success = tokens.button_success.color
  self.button_success_foreground = config.color(
    "button.success.foreground",
    self.success,
  )
  tokens.button_success_foreground = ThemeToken::solid(
    self.button_success_foreground,
  )
  tokens.button_success_hover = config.token(
    "button.success.hover.background",
    ThemeToken::solid(mix_oklab(self.success, transparent, 0.3)),
  )
  self.button_success_hover = tokens.button_success_hover.color
  tokens.button_success_active = config.token(
    "button.success.active.background",
    ThemeToken::solid(mix_oklab(self.success, transparent, 0.4)),
  )
  self.button_success_active = tokens.button_success_active.color
  tokens.info = config.token("info.background", ThemeToken::solid(self.cyan))
  self.info = tokens.info.color
  self.info_foreground = config.color(
    "info.foreground",
    self.primary_foreground,
  )
  tokens.info_foreground = ThemeToken::solid(self.info_foreground)
  tokens.info_hover = config.token(
    "info.hover.background",
    ThemeToken::solid(blend(self.background, self.info.opacity(hover_opacity))),
  )
  self.info_hover = tokens.info_hover.color
  tokens.info_active = config.token(
    "info.active.background",
    ThemeToken::solid(darken(self.info, active_darken)),
  )
  self.info_active = tokens.info_active.color
  tokens.button_info = config.token(
    "button.info.background",
    ThemeToken::solid(mix_oklab(self.info, transparent, 0.2)),
  )
  self.button_info = tokens.button_info.color
  self.button_info_foreground = config.color(
    "button.info.foreground",
    self.info,
  )
  tokens.button_info_foreground = ThemeToken::solid(self.button_info_foreground)
  tokens.button_info_hover = config.token(
    "button.info.hover.background",
    ThemeToken::solid(mix_oklab(self.info, transparent, 0.3)),
  )
  self.button_info_hover = tokens.button_info_hover.color
  tokens.button_info_active = config.token(
    "button.info.active.background",
    ThemeToken::solid(mix_oklab(self.info, transparent, 0.4)),
  )
  self.button_info_active = tokens.button_info_active.color
  tokens.warning = config.token(
    "warning.background",
    ThemeToken::solid(self.yellow),
  )
  self.warning = tokens.warning.color
  self.warning_foreground = config.color(
    "warning.foreground",
    self.primary_foreground,
  )
  tokens.warning_foreground = ThemeToken::solid(self.warning_foreground)
  tokens.warning_hover = config.token(
    "warning.hover.background",
    ThemeToken::solid(blend(self.background, self.warning.opacity(0.9))),
  )
  self.warning_hover = tokens.warning_hover.color
  tokens.warning_active = config.token(
    "warning.active.background",
    ThemeToken::solid(
      blend(self.background, darken(self.warning, active_darken)),
    ),
  )
  self.warning_active = tokens.warning_active.color
  tokens.button_warning = config.token(
    "button.warning.background",
    ThemeToken::solid(mix_oklab(self.warning, transparent, 0.2)),
  )
  self.button_warning = tokens.button_warning.color
  self.button_warning_foreground = config.color(
    "button.warning.foreground",
    self.warning,
  )
  tokens.button_warning_foreground = ThemeToken::solid(
    self.button_warning_foreground,
  )
  tokens.button_warning_hover = config.token(
    "button.warning.hover.background",
    ThemeToken::solid(mix_oklab(self.warning, transparent, 0.3)),
  )
  self.button_warning_hover = tokens.button_warning_hover.color
  tokens.button_warning_active = config.token(
    "button.warning.active.background",
    ThemeToken::solid(mix_oklab(self.warning, transparent, 0.4)),
  )
  self.button_warning_active = tokens.button_warning_active.color
  tokens.accent = config.token("accent.background", tokens.secondary)
  self.accent = tokens.accent.color
  self.accent_foreground = config.color("accent.foreground", self.foreground)
  tokens.accent_foreground = ThemeToken::solid(self.accent_foreground)
  tokens.accordion = config.token("accordion.background", tokens.background)
  self.accordion = tokens.accordion.color
  tokens.group_box = config.token(
    "group_box.background",
    ThemeToken::solid(
      blend(
        self.background,
        self.secondary.opacity(if is_dark { 0.3 } else { 0.4 }),
      ),
    ),
  )
  self.group_box = tokens.group_box.color
  self.group_box_foreground = config.color(
    "group_box.foreground",
    self.foreground,
  )
  tokens.group_box_foreground = ThemeToken::solid(self.group_box_foreground)
  self.caret = config.color("caret", self.primary)
  tokens.caret = ThemeToken::solid(self.caret)
  self.chart_1 = config.color("chart.1", lighten(self.blue, 0.4))
  tokens.chart_1 = ThemeToken::solid(self.chart_1)
  self.chart_2 = config.color("chart.2", lighten(self.blue, 0.2))
  tokens.chart_2 = ThemeToken::solid(self.chart_2)
  self.chart_3 = config.color("chart.3", self.blue)
  tokens.chart_3 = ThemeToken::solid(self.chart_3)
  self.chart_4 = config.color("chart.4", darken(self.blue, 0.2))
  tokens.chart_4 = ThemeToken::solid(self.chart_4)
  self.chart_5 = config.color("chart.5", darken(self.blue, 0.4))
  tokens.chart_5 = ThemeToken::solid(self.chart_5)
  self.chart_bullish = config.color("chart.bullish", self.green)
  tokens.chart_bullish = ThemeToken::solid(self.chart_bullish)
  self.chart_bearish = config.color("chart.bearish", self.red)
  tokens.chart_bearish = ThemeToken::solid(self.chart_bearish)
  self.chart_grid = config.color("chart.grid", self.border.opacity(0.6))
  tokens.chart_grid = ThemeToken::solid(self.chart_grid)
  tokens.danger = config.token("danger.background", ThemeToken::solid(self.red))
  self.danger = tokens.danger.color
  tokens.danger_active = config.token(
    "danger.active.background",
    ThemeToken::solid(darken(self.danger, active_darken)),
  )
  self.danger_active = tokens.danger_active.color
  self.danger_foreground = config.color(
    "danger.foreground",
    self.primary_foreground,
  )
  tokens.danger_foreground = ThemeToken::solid(self.danger_foreground)
  tokens.danger_hover = config.token(
    "danger.hover.background",
    ThemeToken::solid(blend(self.background, self.danger.opacity(0.9))),
  )
  self.danger_hover = tokens.danger_hover.color
  tokens.button_danger = config.token(
    "button.danger.background",
    ThemeToken::solid(mix_oklab(self.danger, transparent, 0.2)),
  )
  self.button_danger = tokens.button_danger.color
  self.button_danger_foreground = config.color(
    "button.danger.foreground",
    self.danger,
  )
  tokens.button_danger_foreground = ThemeToken::solid(
    self.button_danger_foreground,
  )
  tokens.button_danger_hover = config.token(
    "button.danger.hover.background",
    ThemeToken::solid(mix_oklab(self.danger, transparent, 0.3)),
  )
  self.button_danger_hover = tokens.button_danger_hover.color
  tokens.button_danger_active = config.token(
    "button.danger.active.background",
    ThemeToken::solid(mix_oklab(self.danger, transparent, 0.4)),
  )
  self.button_danger_active = tokens.button_danger_active.color
  tokens.description_list_label = config.token(
    "description_list.label.background",
    ThemeToken::solid(blend(self.background, self.border.opacity(0.2))),
  )
  self.description_list_label = tokens.description_list_label.color
  self.description_list_label_foreground = config.color(
    "description_list.label.foreground",
    self.muted_foreground,
  )
  tokens.description_list_label_foreground = ThemeToken::solid(
    self.description_list_label_foreground,
  )
  self.drag_border = config.color("drag.border", self.primary.opacity(0.65))
  tokens.drag_border = ThemeToken::solid(self.drag_border)
  tokens.drop_target = config.token(
    "drop_target.background",
    ThemeToken::solid(self.primary.opacity(0.2)),
  )
  self.drop_target = tokens.drop_target.color
  self.link = config.color("link", self.primary)
  tokens.link = ThemeToken::solid(self.link)
  self.link_active = config.color("link.active", self.link)
  tokens.link_active = ThemeToken::solid(self.link_active)
  self.link_hover = config.color("link.hover", self.link)
  tokens.link_hover = ThemeToken::solid(self.link_hover)
  tokens.list = config.token("list.background", tokens.background)
  self.list = tokens.list.color
  tokens.list_active = config.token(
    "list.active.background",
    ThemeToken::solid(blend(self.background, self.primary.opacity(0.1))),
  )
  self.list_active = tokens.list_active.color
  self.list_active_border = config.color(
    "list.active.border",
    blend(self.background, self.primary.opacity(0.6)),
  )
  tokens.list_active_border = ThemeToken::solid(self.list_active_border)
  tokens.list_even = config.token("list.even.background", tokens.list)
  self.list_even = tokens.list_even.color
  tokens.list_head = config.token("list.head.background", tokens.list)
  self.list_head = tokens.list_head.color
  tokens.list_hover = config.token(
    "list.hover.background",
    ThemeToken::solid(self.accent.opacity(0.6)),
  )
  self.list_hover = tokens.list_hover.color
  self.list_highlight_foreground = config.color(
    "list.highlight.foreground",
    self.blue,
  )
  tokens.list_highlight_foreground = ThemeToken::solid(
    self.list_highlight_foreground,
  )
  tokens.popover = config.token("popover.background", tokens.background)
  self.popover = tokens.popover.color
  self.popover_foreground = config.color("popover.foreground", self.foreground)
  tokens.popover_foreground = ThemeToken::solid(self.popover_foreground)
  tokens.progress_bar = config.token("progress.bar.background", tokens.primary)
  self.progress_bar = tokens.progress_bar.color
  self.ring = config.color("ring", self.blue)
  tokens.ring = ThemeToken::solid(self.ring)
  tokens.scrollbar = config.token("scrollbar.background", tokens.background)
  self.scrollbar = tokens.scrollbar.color
  tokens.scrollbar_thumb = config.token(
    "scrollbar.thumb.background",
    tokens.accent,
  )
  self.scrollbar_thumb = tokens.scrollbar_thumb.color
  tokens.scrollbar_thumb_hover = config.token(
    "scrollbar.thumb.hover.background",
    tokens.scrollbar_thumb,
  )
  self.scrollbar_thumb_hover = tokens.scrollbar_thumb_hover.color
  tokens.selection = config.token("selection.background", tokens.primary)
  self.selection = tokens.selection.color
  tokens.sidebar = config.token(
    "sidebar.background",
    ThemeToken::solid(blend(self.background, self.border.opacity(0.15))),
  )
  self.sidebar = tokens.sidebar.color
  tokens.sidebar_accent = config.token(
    "sidebar.accent.background",
    tokens.accent,
  )
  self.sidebar_accent = tokens.sidebar_accent.color
  self.sidebar_accent_foreground = config.color(
    "sidebar.accent.foreground",
    self.accent_foreground,
  )
  tokens.sidebar_accent_foreground = ThemeToken::solid(
    self.sidebar_accent_foreground,
  )
  self.sidebar_border = config.color("sidebar.border", self.border)
  tokens.sidebar_border = ThemeToken::solid(self.sidebar_border)
  self.sidebar_foreground = config.color("sidebar.foreground", self.foreground)
  tokens.sidebar_foreground = ThemeToken::solid(self.sidebar_foreground)
  tokens.sidebar_primary = config.token(
    "sidebar.primary.background",
    tokens.primary,
  )
  self.sidebar_primary = tokens.sidebar_primary.color
  self.sidebar_primary_foreground = config.color(
    "sidebar.primary.foreground",
    self.primary_foreground,
  )
  tokens.sidebar_primary_foreground = ThemeToken::solid(
    self.sidebar_primary_foreground,
  )
  tokens.skeleton = config.token("skeleton.background", tokens.secondary)
  self.skeleton = tokens.skeleton.color
  tokens.slider_bar = config.token("slider.background", tokens.primary)
  self.slider_bar = tokens.slider_bar.color
  tokens.slider_thumb = config.token(
    "slider.thumb.background",
    ThemeToken::solid(self.primary_foreground),
  )
  self.slider_thumb = tokens.slider_thumb.color
  tokens.switch = config.token("switch.background", tokens.secondary_active)
  self.switch = tokens.switch.color
  tokens.switch_thumb = config.token(
    "switch.thumb.background",
    tokens.background,
  )
  self.switch_thumb = tokens.switch_thumb.color
  tokens.tab = config.token("tab.background", tokens.background)
  self.tab = tokens.tab.color
  tokens.tab_active = config.token("tab.active.background", tokens.background)
  self.tab_active = tokens.tab_active.color
  self.tab_active_foreground = config.color(
    "tab.active.foreground",
    self.foreground,
  )
  tokens.tab_active_foreground = ThemeToken::solid(self.tab_active_foreground)
  tokens.tab_bar = config.token("tab_bar.background", tokens.background)
  self.tab_bar = tokens.tab_bar.color
  tokens.tab_bar_segmented = config.token(
    "tab_bar.segmented.background",
    tokens.secondary,
  )
  self.tab_bar_segmented = tokens.tab_bar_segmented.color
  self.tab_foreground = config.color("tab.foreground", self.foreground)
  tokens.tab_foreground = ThemeToken::solid(self.tab_foreground)
  tokens.table = config.token("table.background", tokens.list)
  self.table = tokens.table.color
  tokens.table_active = config.token(
    "table.active.background",
    tokens.list_active,
  )
  self.table_active = tokens.table_active.color
  self.table_active_border = config.color(
    "table.active.border",
    self.list_active_border,
  )
  tokens.table_active_border = ThemeToken::solid(self.table_active_border)
  tokens.table_even = config.token("table.even.background", tokens.list_even)
  self.table_even = tokens.table_even.color
  tokens.table_head = config.token("table.head.background", tokens.list_head)
  self.table_head = tokens.table_head.color
  self.table_head_foreground = config.color(
    "table.head.foreground",
    self.muted_foreground,
  )
  tokens.table_head_foreground = ThemeToken::solid(self.table_head_foreground)
  tokens.table_foot = config.token("table.foot.background", tokens.list_head)
  self.table_foot = tokens.table_foot.color
  self.table_foot_foreground = config.color(
    "table.foot.foreground",
    self.muted_foreground,
  )
  tokens.table_foot_foreground = ThemeToken::solid(self.table_foot_foreground)
  tokens.table_hover = config.token("table.hover.background", tokens.list_hover)
  self.table_hover = tokens.table_hover.color
  self.table_row_border = config.color("table.row.border", self.border)
  tokens.table_row_border = ThemeToken::solid(self.table_row_border)
  tokens.title_bar = config.token("title_bar.background", tokens.background)
  self.title_bar = tokens.title_bar.color
  self.title_bar_border = config.color("title_bar.border", self.border)
  tokens.title_bar_border = ThemeToken::solid(self.title_bar_border)
  tokens.status_bar = config.token("status_bar.background", tokens.title_bar)
  self.status_bar = tokens.status_bar.color
  self.status_bar_border = config.color(
    "status_bar.border",
    self.title_bar_border,
  )
  tokens.status_bar_border = ThemeToken::solid(self.status_bar_border)
  tokens.overlay = config.token("overlay", ThemeToken::solid(defaults.overlay))
  self.overlay = tokens.overlay.color
  self.window_border = config.color("window.border", self.border)
  tokens.window_border = ThemeToken::solid(self.window_border)
  // 选中的行、表格行和推出来的选区颜色保持半透明；渐变的每个色标各自钳，
  // 主题自己给的选区底色原样使用
  let list_active = clamp_token(
    config.colors.get("list.active.background"),
    self.list_active,
    tokens.list_active.background,
    0.2,
  )
  self.list_active = list_active.color
  tokens.list_active = list_active
  let table_active = clamp_token(
    config.colors.get("table.active.background"),
    self.table_active,
    tokens.table_active.background,
    0.2,
  )
  self.table_active = table_active.color
  tokens.table_active = table_active
  if config.colors.get("selection.background").bind(parse_theme_token) is None {
    let selection = clamp_token(
      None,
      self.selection,
      tokens.selection.background,
      0.3,
    )
    self.selection = selection.color
    tokens.selection = selection
  }
  tokens
}
