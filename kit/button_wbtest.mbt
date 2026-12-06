// 按钮各样式的底色：移植自 gpui-kit 的 `button.rs` 里按令牌渐变取色的测试。
// 白盒测试，直接看 `ButtonVariant::normal` 等返回的样式。

///|
fn wb_apply(colors : Array[(String, String)]) -> Unit {
  let map : Map[String, String] = Map([])
  for entry in colors {
    let (key, value) = entry
    map[key] = value
  }
  Theme::global().apply_config(ThemeConfig::new("Gradient", Light, map))
}

///|
fn wb_reset() -> Unit {
  let theme = Theme::global()
  theme.apply_config(ThemeConfig::default_dark())
  theme.apply_config(ThemeConfig::default_light())
}

///|
fn wb_color(source : String) -> @scene.Rgba {
  match parse_color(source) {
    Some(color) => color
    None => abort("认不出颜色 \{source}")
  }
}

///|
test "按钮：填充样式的底色、悬停、按下直接取令牌里的渐变" {
  wb_apply([
    ("button.primary.background", "linear-gradient(135deg, #4F46E5, #06B6D4)"),
    (
      "button.primary.hover.background", "linear-gradient(145deg, #4338CA, #0891B2)",
    ),
    (
      "button.primary.active.background", "linear-gradient(155deg, #3730A3, #0E7490)",
    ),
  ])
  defer wb_reset()
  let tokens = Theme::global().tokens
  assert_eq(
    ButtonVariant::Primary.normal(false).bg,
    tokens.button_primary.background,
  )
  assert_eq(
    ButtonVariant::Primary.hovered(false).bg,
    tokens.button_primary_hover.background,
  )
  assert_eq(
    ButtonVariant::Primary.active(false).bg,
    tokens.button_primary_active.background,
  )
  assert_eq(
    ButtonVariant::Primary.selected(false).bg,
    tokens.button_primary_active.background,
  )
  assert_true(
    ButtonVariant::Primary.normal(false).bg is LinearGradient(angle=135.0, ..),
  )
  assert_true(
    ButtonVariant::Primary.hovered(false).bg is LinearGradient(angle=145.0, ..),
  )
  assert_true(
    ButtonVariant::Primary.active(false).bg is LinearGradient(angle=155.0, ..),
  )
  // 描边、文字等纯色不受渐变影响
  assert_eq(
    ButtonVariant::Primary.normal(false).border,
    Theme::global().colors.primary,
  )
}

///|
test "按钮：描边样式保留渐变原有的深浅，按状态乘 10%、20%、40%" {
  wb_apply([
    ("primary.background", "linear-gradient(180deg, #111827, #020617)"),
    ("primary.hover.background", "linear-gradient(180deg, #1F2937, #111827)"),
    ("primary.active.background", "linear-gradient(180deg, #020617, #000000)"),
  ])
  defer wb_reset()
  let tokens = Theme::global().tokens
  assert_eq(
    ButtonVariant::Primary.normal(true).bg,
    tokens.primary.background.opacity(0.1),
  )
  assert_eq(
    ButtonVariant::Primary.hovered(true).bg,
    tokens.primary_hover.background.opacity(0.2),
  )
  assert_eq(
    ButtonVariant::Primary.active(true).bg,
    tokens.primary_active.background.opacity(0.4),
  )
}

///|
test "按钮：描边按钮用语义色令牌，填充按钮用按钮令牌，两者互不串" {
  wb_apply([
    ("primary.background", "linear-gradient(180deg, #111827, #020617)"),
    ("button.primary.background", "linear-gradient(180deg, #FFFFFF, #E5E7EB)"),
    ("danger.background", "linear-gradient(180deg, #EF4444, #DC2626)"),
    ("danger.hover.background", "linear-gradient(180deg, #F87171, #EF4444)"),
    ("danger.active.background", "linear-gradient(180deg, #DC2626, #B91C1C)"),
    ("button.danger.background", "linear-gradient(180deg, #FEF2F2, #FEE2E2)"),
  ])
  defer wb_reset()
  let tokens = Theme::global().tokens
  assert_eq(
    ButtonVariant::Primary.normal(true).bg,
    tokens.primary.background.opacity(0.1),
  )
  assert_eq(
    ButtonVariant::Danger.normal(true).bg,
    tokens.danger.background.opacity(0.1),
  )
  assert_eq(
    ButtonVariant::Danger.hovered(true).bg,
    tokens.danger_hover.background.opacity(0.2),
  )
  assert_eq(
    ButtonVariant::Danger.active(true).bg,
    tokens.danger_active.background.opacity(0.4),
  )
  assert_eq(
    ButtonVariant::Primary.normal(false).bg,
    tokens.button_primary.background,
  )
  assert_eq(
    ButtonVariant::Danger.normal(false).bg,
    @scene.linear_gradient(
      180.0,
      @scene.linear_color_stop(wb_color("#FEF2F2"), 0.0),
      @scene.linear_color_stop(wb_color("#FEE2E2"), 1.0),
    ),
  )
}

///|
test "按钮：描边按钮选中沿用按下的底色，文字回到常态颜色" {
  let theme = Theme::global()
  wb_reset()
  let active = ButtonVariant::Danger.active(true)
  let selected = ButtonVariant::Danger.selected(true)
  assert_eq(selected.bg, active.bg)
  assert_eq(selected.border, active.border)
  assert_eq(selected.fg, theme.colors.danger)
  assert_true(selected.bg != theme.tokens.danger_active.background)
}

///|
test "按钮：禁用的描边按钮保留语义底色（按 10% 再 50%），不是按钮令牌的 15%" {
  wb_apply([
    ("primary.background", "linear-gradient(180deg, #111827, #020617)"),
    ("button.primary.background", "linear-gradient(180deg, #FFFFFF, #E5E7EB)"),
    ("danger.background", "linear-gradient(180deg, #EF4444, #DC2626)"),
    ("button.danger.background", "linear-gradient(180deg, #E5E7EB, #D1D5DB)"),
  ])
  defer wb_reset()
  let theme = Theme::global()
  let tokens = theme.tokens
  assert_eq(
    ButtonVariant::Primary.disabled(true).bg,
    tokens.primary.background.opacity(0.1).opacity(0.5),
  )
  assert_eq(
    ButtonVariant::Danger.disabled(true).bg,
    tokens.danger.background.opacity(0.1).opacity(0.5),
  )
  assert_true(
    ButtonVariant::Danger.disabled(true).bg !=
    Solid(theme.input_background().opacity(0.5)),
  )
  assert_true(
    ButtonVariant::Danger.disabled(true).bg !=
    tokens.button_danger.background.opacity(0.15),
  )
  // 填充样式禁用：令牌渐变按 15%，次要按钮按 150%（每个色标不超过不透明）
  assert_eq(
    ButtonVariant::Danger.disabled(false).bg,
    tokens.button_danger.background.opacity(0.15),
  )
  assert_eq(
    ButtonVariant::Secondary.disabled(false).bg,
    clamp_background_opacity(tokens.button_secondary.background, 1.5),
  )
}

///|
test "按钮：自定义样式的悬停文字颜色可覆盖、缺省回到常态文字颜色" {
  wb_reset()
  let fg = @scene.rgb(0x0000FFU)
  let hover_fg = @scene.rgb(0xFF0000U)
  let without_override = ButtonVariant::Custom(
    ButtonCustomVariant::new(foreground=fg),
  )
  assert_eq(without_override.normal(false).fg, fg)
  assert_eq(without_override.hovered(false).fg, fg)
  assert_eq(without_override.hovered(true).fg, fg)
  let with_override = ButtonVariant::Custom(
    ButtonCustomVariant::new(foreground=fg, hover_foreground=hover_fg),
  )
  assert_eq(with_override.normal(false).fg, fg)
  assert_eq(with_override.hovered(false).fg, hover_fg)
  assert_eq(with_override.hovered(true).fg, hover_fg)
  assert_eq(with_override.active(false).fg, fg)
}
