// 折叠面板，外观移植自 gpui-kit 的 `accordion.rs`（Apache-2.0）：每项一行
// 标题，点开后内容按主题的动画节奏展开（`motion_reveal`），箭头跟着旋转。
// 展开哪些项由调用方保存，点标题时调用 `on_toggle(下标, 是否展开)`。

///|
priv struct AccordionItem {
  title : String
  content : @ui.AnyElement
  disabled : Bool
}

///|
pub struct Accordion {
  priv id : String
  priv items : Array[AccordionItem]
  priv mut open : Array[Int32]
  priv mut size : Size
  priv mut bordered : Bool
  priv mut on_toggle : ((Int32, Bool, @ui.Window, @ui.App) -> Unit)?
}

///|
pub fn Accordion::new(id : String) -> Accordion {
  { id, items: [], open: [], size: Medium, bordered: true, on_toggle: None, }
}

///|
/// 加一项：标题和展开后的内容。
pub fn[E : @ui.IntoElement] Accordion::item(
  self : Accordion,
  title : String,
  content : E,
  disabled~ : Bool = false,
) -> Accordion {
  self.items.push({ title, content: content.into_any(), disabled, })
  self
}

///|
/// 展开的项的下标。
pub fn Accordion::open(self : Accordion, open : Array[Int32]) -> Accordion {
  self.open = open
  self
}

///|
pub fn Accordion::with_size(self : Accordion, size : Size) -> Accordion {
  self.size = size
  self
}

///|
pub fn Accordion::small(self : Accordion) -> Accordion {
  self.with_size(Small)
}

///|
/// 外框和项之间的分隔线，默认有。
pub fn Accordion::bordered(self : Accordion, bordered : Bool) -> Accordion {
  self.bordered = bordered
  self
}

///|
pub fn Accordion::on_toggle(
  self : Accordion,
  handler : (Int32, Bool, @ui.Window, @ui.App) -> Unit,
) -> Accordion {
  self.on_toggle = Some(handler)
  self
}

///|
pub impl @ui.IntoElement for Accordion with fn into_any(self) {
  @ui.component(self)
}

///|
pub impl @ui.RenderOnce for Accordion with fn render(self, window, _app) {
  let theme = Theme::global()
  let c = theme.colors
  let text_size = match self.size {
    XSmall => rem(0.75)
    Large => rem(1.0)
    _ => rem(0.875)
  }
  let (padding_x, padding_y) : (Float, Float) = match self.size {
    XSmall | Small => (rem(0.5), rem(0.375))
    Large => (rem(1.0), rem(0.75))
    _ => (rem(0.75), rem(0.5))
  }
  let root = v_flex()
    .id(self.id)
    .w_full()
    .text_size(text_size)
    .line_height(text_size * 1.5)
    .overflow_hidden()
    .rounded(theme.radius)
  if self.bordered {
    root.border(1.0).border_color(c.border) |> ignore
  }
  let transition = @ui.Transition::new(theme.motion.duration_normal).with_easing(
    theme.motion.easing_move,
  )
  for i, item in self.items {
    let is_open = self.open.contains(i)
    let progress = window.transition(
      "accordion-\{i}",
      if is_open {
        Float::from_double(1.0)
      } else {
        0.0
      },
      transition,
    )
    let header = h_flex()
      .id("header-\{i}")
      .w_full()
      .justify_between()
      .gap(rem(0.5))
      .px(padding_x)
      .py(padding_y)
      .bg(theme.tokens.accordion)
      .font_weight(500)
      .text_color(if item.disabled { c.muted_foreground } else { c.foreground })
      .child(@ui.div().flex_1().min_w(0.0).truncate().child(item.title))
      .child(
        @ui.div()
        .flex_none()
        .rotate(progress * Float::from_double(@math.PI))
        .child(
          @icons.icon(ChevronDown).size(rem(1.0)).text_color(c.muted_foreground),
        ),
      )
    if i > 0 && self.bordered {
      header.border_t(1.0).border_color(c.border) |> ignore
    }
    if !item.disabled {
      header.hover(s => s.bg(c.accent)) |> ignore
      if self.on_toggle is Some(on_toggle) {
        header.on_click((_, window, app) => on_toggle(i, !is_open, window, app))
        |> ignore
      }
    }
    root.child(header) |> ignore
    if progress > 0.0 {
      let body = @ui.div()
        .w_full()
        .px(padding_x)
        .py(padding_y)
        .text_color(c.foreground)
        .child(item.content)
      if self.bordered {
        body.border_t(1.0).border_color(c.border) |> ignore
      }
      root.child(@ui.motion_reveal("reveal-\{i}", progress, body.into_any()))
      |> ignore
    }
  }
  root.into_any()
}
