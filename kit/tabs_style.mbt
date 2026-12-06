// 标签的外观：六种样式的尺寸、颜色和折叠夹样式的几何，移植自 gpui-kit 的
// `tab/tab.rs`（Apache-2.0）。

///|
/// 标签栏的样式。
#derive(Eq, Debug)
pub(all) enum TabVariant {
  /// 浏览器式：选中的标签有底色和左右边框，和下面的内容连成一体
  Tab
  Outline
  Pill
  /// 分段控件：灰底的槽里，选中的一格凸起
  Segmented
  Underline
  /// 文件夹的索引标签，和浏览器的标签页一样：选中的标签从标签栏里升起，上面是
  /// 圆角，下面两侧的曲线和下方内容相连
  Folder
}

///|
/// 折叠夹样式的相邻标签之间的空隙，里面放分隔线。
let folder_tab_gap : Float = 4.0

///|
/// 折叠夹样式的几何。
priv struct FolderTabMetrics {
  /// 标签上方的留白。内容比标签的中心高这么多，这样在整个标签栏里是居中的
  top_padding : Float
  /// 上面两个角、以及选中标签和下方内容之间曲线的半径
  radius : Float
  padding_x : Float
  separator_height : Float
}

///|
fn FolderTabMetrics::new(size : Size) -> FolderTabMetrics {
  let theme = Theme::global()
  let (top_padding, padding_x, separator_height, radius) : (
    Float,
    Float,
    Float,
    Float,
  ) = match size {
    XSmall => (2.0, 8.0, 12.0, theme.radius)
    Small => (4.0, 8.0, 12.0, theme.radius)
    Large => (8.0, 16.0, 16.0, theme.radius_lg)
    _ => (4.0, 12.0, 16.0, theme.radius_lg)
  }
  {
    top_padding,
    // 曲线超过高度的三分之一，就会伸到邻居悬停的底色下面去
    radius: radius.min(TabVariant::Folder.height(size) / 3.0),
    padding_x,
    separator_height,
  }
}

///|
/// 一个标签在某个状态下的外观。
priv struct TabStyle {
  fg : @scene.Rgba
  bg : @scene.Background
  inner_bg : @scene.Background
  border_color : @scene.Rgba
  borders : @scene.Edges
  shadow : Bool
}

///|
fn edges_none() -> @scene.Edges {
  @scene.Edges::all(0.0)
}

///|
fn edges_x(width : Float) -> @scene.Edges {
  { top: 0.0, right: width, bottom: 0.0, left: width, }
}

///|
fn edges_bottom(width : Float) -> @scene.Edges {
  { top: 0.0, right: 0.0, bottom: width, left: 0.0, }
}

///|
fn TabVariant::height(self : TabVariant, size : Size) -> Float {
  let underline = self is Underline
  match size {
    XSmall => if underline { 26.0 } else { 20.0 }
    Small => if underline { 30.0 } else { 24.0 }
    Large => if underline { 44.0 } else { 36.0 }
    _ => if underline { 36.0 } else { 32.0 }
  }
}

///|
fn TabVariant::inner_height(self : TabVariant, size : Size) -> Float {
  match size {
    XSmall =>
      match self {
        Tab | Outline | Pill => 18.0
        Segmented | Folder => 16.0
        Underline => 20.0
      }
    Small =>
      match self {
        Tab | Outline | Pill => 22.0
        Segmented | Folder => 18.0
        Underline => 22.0
      }
    Large =>
      match self {
        Tab | Outline | Pill => 36.0
        Segmented | Folder => 28.0
        Underline => 32.0
      }
    _ =>
      match self {
        Tab => 30.0
        Outline | Pill => 26.0
        Segmented | Folder => 24.0
        Underline => 26.0
      }
  }
}

///|
/// 文字左右的内边距（Dock 的标签栏用 12）。下划线和折叠夹样式不加：下划线
/// 靠标签栏的间距，折叠夹由标签自己留。
fn TabVariant::padding_x(self : TabVariant, size : Size) -> Float {
  if self is (Underline | Folder) {
    return 0.0
  }
  match size {
    XSmall => 8.0
    Small => 10.0
    Large => 16.0
    _ => 12.0
  }
}

///|
/// 下划线样式里内层上下的留白（上，下）。
fn TabVariant::inner_margins(self : TabVariant, size : Size) -> (Float, Float) {
  if !(self is Underline) {
    return (0.0, 0.0)
  }
  match size {
    XSmall => (1.0, 2.0)
    Small => (2.0, 3.0)
    Large => (5.0, 6.0)
    _ => (3.0, 4.0)
  }
}

///|
fn TabVariant::normal(self : TabVariant) -> TabStyle {
  let c = Theme::global().colors
  let clear = @scene.transparent
  let clear_bg : @scene.Background = Solid(clear)
  let base = {
    fg: c.tab_foreground,
    bg: clear_bg,
    inner_bg: clear_bg,
    border_color: clear,
    borders: edges_none(),
    shadow: false,
  }
  match self {
    Tab => { ..base, borders: edges_x(1.0), }
    Outline =>
      { ..base, borders: @scene.Edges::all(1.0), border_color: c.border, }
    Pill => { ..base, fg: c.foreground, }
    Segmented | Folder => base
    Underline => { ..base, borders: edges_bottom(2.0), }
  }
}

///|
fn TabVariant::hovered(self : TabVariant, selected : Bool) -> TabStyle {
  let c = Theme::global().colors
  let t = Theme::global().tokens
  let normal = self.normal()
  match self {
    Tab => { ..normal, fg: c.tab_active_foreground, }
    Outline =>
      {
        ..normal,
        fg: c.secondary_foreground,
        bg: t.secondary_hover.background,
        border_color: c.border,
      }
    Pill =>
      { ..normal, fg: c.secondary_foreground, bg: t.secondary.background, }
    Segmented =>
      {
        ..normal,
        fg: c.tab_active_foreground,
        inner_bg: if selected {
          t.background.background
        } else {
          @scene.Background::Solid(@scene.transparent)
        },
      }
    Underline => { ..normal, fg: c.tab_active_foreground, }
    // 悬停的底色是个缩进的圆角层，见 `Tab::build`
    Folder => { ..normal, fg: c.tab_active_foreground, }
  }
}

///|
fn TabVariant::selected_style(self : TabVariant) -> TabStyle {
  let c = Theme::global().colors
  let t = Theme::global().tokens
  let normal = self.normal()
  match self {
    Tab =>
      {
        ..normal,
        fg: c.tab_active_foreground,
        bg: t.tab_active.background,
        border_color: c.border,
      }
    Outline => { ..normal, fg: c.primary, border_color: c.primary, }
    Pill => { ..normal, fg: c.primary_foreground, bg: t.primary.background, }
    Segmented =>
      {
        ..normal,
        fg: c.tab_active_foreground,
        inner_bg: t.background.background,
        shadow: true,
      }
    Underline =>
      { ..normal, fg: c.tab_active_foreground, border_color: c.primary, }
    // 形状由 `folder_tab_shape` 画
    Folder => { ..normal, fg: c.tab_active_foreground, }
  }
}

///|
fn TabVariant::disabled_style(self : TabVariant, selected : Bool) -> TabStyle {
  let c = Theme::global().colors
  let t = Theme::global().tokens
  let normal = self.normal()
  let clear = @scene.transparent
  match self {
    Tab =>
      {
        ..normal,
        fg: c.muted_foreground,
        border_color: if selected {
          c.border
        } else {
          clear
        },
      }
    Outline =>
      {
        ..normal,
        fg: c.muted_foreground,
        border_color: if selected {
          c.primary
        } else {
          c.border
        },
      }
    Pill =>
      if selected {
        {
          ..normal,
          fg: c.primary_foreground.opacity(0.5),
          bg: Solid(c.primary.opacity(0.5)),
        }
      } else {
        { ..normal, fg: c.muted_foreground, }
      }
    Segmented =>
      {
        ..normal,
        fg: c.muted_foreground,
        bg: t.tab_bar.background,
        inner_bg: if selected {
          t.background.background
        } else {
          @scene.Background::Solid(clear)
        },
      }
    Underline =>
      {
        ..normal,
        fg: c.muted_foreground,
        border_color: if selected {
          c.border
        } else {
          clear
        },
      }
    Folder => { ..normal, fg: c.muted_foreground, }
  }
}

///|
/// 标签栏本身的圆角：只有分段控件有。
fn TabVariant::bar_radius(self : TabVariant, size : Size) -> Float {
  guard self is Segmented else { return 0.0 }
  let theme = Theme::global()
  match size {
    XSmall | Small => theme.radius
    _ => theme.radius_lg
  }
}

///|
fn TabVariant::radius(self : TabVariant, size : Size) -> Float {
  match self {
    Outline | Pill => Theme::global().radius_full()
    Segmented => self.bar_radius(size)
    _ => 0.0
  }
}

///|
/// 选中的那一格离标签栏边缘的缩进，在标签栏自己的圆角上减去，两条曲线才同心。
/// 方形的标签栏没有可缩的，不小于 0。
fn TabVariant::inner_radius(self : TabVariant, size : Size) -> Float {
  guard self is Segmented else { return 0.0 }
  let inset : Float = if size is Large { 3.0 } else { 2.0 }
  (self.bar_radius(size) - inset).max(0.0)
}

///|
/// 标签的绘制伸到自己两侧之外多远。
fn TabVariant::overhang(self : TabVariant, size : Size) -> Float {
  match self {
    Folder => FolderTabMetrics::new(size).radius
    _ => 0.0
  }
}

///|
/// 选中的折叠夹标签：上面是圆角，下面向两侧弯出去和下方内容相连，仿 Chrome
/// 的标签页路径。`bounds` 是标签自己的位置往两侧各扩 `metrics.radius`。
fn folder_tab_shape(
  window : @ui.Window,
  bounds : @scene.Bounds,
  metrics : FolderTabMetrics,
  background : @scene.Background,
) -> Unit {
  let curve = metrics.radius
  let width = bounds.width
  let height = bounds.height
  let tab_left = curve
  let tab_right = width - curve
  // 和 Chrome 一样，窄标签的顶边至少留三分之一是平的
  let radius = ((width - curve * 2.0) / 3.0).clamp(min=0.0, max=curve)
  let path = @vector.Path::new()
  path.move_to(0.0, height) |> ignore
  quarter_circle_to(
    path,
    (0.0, height),
    (tab_left, height),
    (tab_left, height - curve),
  )
  path.line_to(tab_left, radius) |> ignore
  quarter_circle_to(
    path,
    (tab_left, radius),
    (tab_left, 0.0),
    (tab_left + radius, 0.0),
  )
  path.line_to(tab_right - radius, 0.0) |> ignore
  quarter_circle_to(
    path,
    (tab_right - radius, 0.0),
    (tab_right, 0.0),
    (tab_right, radius),
  )
  path.line_to(tab_right, height - curve) |> ignore
  quarter_circle_to(
    path,
    (tab_right, height - curve),
    (tab_right, height),
    (width, height),
  )
  path.close() |> ignore
  window.paint_path(path, bounds.x, bounds.y, background)
}

///|
/// 加一段四分之一圆弧，从 `from` 到 `to`，两端的切线交于 `corner`。
fn quarter_circle_to(
  path : @vector.Path,
  from : (Float, Float),
  corner : (Float, Float),
  to : (Float, Float),
) -> Unit {
  // 让三次贝塞尔曲线成为四分之一圆的控制点距离
  let k : Float = 0.5522848
  let (fx, fy) = from
  let (cx, cy) = corner
  let (tx, ty) = to
  path.cubic_to(
    fx + (cx - fx) * k,
    fy + (cy - fy) * k,
    tx + (cx - tx) * k,
    ty + (cy - ty) * k,
    tx,
    ty,
  )
  |> ignore
}
