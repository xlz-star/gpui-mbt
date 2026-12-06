// 警示对话框，移植自 gpui-kit 的 `dialog/alert_dialog.rs`（Apache-2.0）：
// 打断用户、要求回应的重要提示。建在 `Dialog` 上，默认值更有主见：
//
// - 底栏的按钮居末端排列，默认只有“确定”；`confirm` 加上“取消”
// - 可以带图标、标题、描述，头部按“图标 + 文字”排版
// - 没有关闭按钮，点背景不会关闭
// - 回车确认、Escape 取消，和 `Dialog` 相同
//
// 两种用法：命令式 `open_alert_dialog(window, build)`，或者声明式——`trigger`
// 加 `content`，点触发元素时打开。

///|
/// 警示对话框。
///
/// ```
/// @kit.open_alert_dialog(window, (alert, _, _) => {
///   alert
///   .title("放弃修改？")
///   .description("有尚未保存的修改，离开后会丢失。")
///   .confirm()
///   .ok_text("放弃")
///   .ok_variant(Danger)
/// })
/// ```
pub struct AlertDialog {
  priv base : Dialog
  priv mut trigger : @ui.AnyElement?
  priv mut icon : @ui.AnyElement?
  priv mut title : @ui.AnyElement?
  priv mut description : @ui.AnyElement?
  priv children : Array[@ui.AnyElement]
}

///|
/// 新建警示对话框：不能点背景关闭，没有关闭按钮，底栏只有“确定”。
pub fn AlertDialog::new(app : @ui.App) -> AlertDialog {
  {
    base: Dialog::new(app).with_base_alert_dialog().close_button(false),
    trigger: None,
    icon: None,
    title: None,
    description: None,
    children: [],
  }
}

///|
/// 做成确认对话框：底栏有“确定”和“取消”两个按钮（默认只有“确定”）。
pub fn AlertDialog::confirm(self : AlertDialog) -> AlertDialog {
  self.base.button_props.show_cancel = Some(true)
  self
}

///|
/// 触发元素：设了它，警示对话框渲染成这个元素，点它才打开。声明式用法要同时
/// 用 `content` 给内容；`title`、`description`、`icon`、`button_props` 在有触发
/// 元素时不会用到。
pub fn[E : @ui.IntoElement] AlertDialog::trigger(
  self : AlertDialog,
  trigger : E,
) -> AlertDialog {
  self.trigger = Some(trigger.into_any())
  self
}

///|
/// 声明式的内容：在构建函数里用 `DialogHeader`、`DialogTitle`、
/// `DialogDescription`、`DialogFooter` 搭，一般和 `trigger` 一起用。
pub fn AlertDialog::content(
  self : AlertDialog,
  builder : DialogContentBuilder,
) -> AlertDialog {
  self.base.content = Some(builder)
  self
}

///|
/// 底栏。没设时按 `button_props` 搭一个默认的：“确定”，加上可选的“取消”。
pub fn[E : @ui.IntoElement] AlertDialog::footer(
  self : AlertDialog,
  footer : E,
) -> AlertDialog {
  self.base.footer = Some(footer.into_any())
  self
}

///|
fn AlertDialog::assert_no_trigger(self : AlertDialog, what : String) -> Unit {
  if self.trigger is Some(_) || self.base.content is Some(_) {
    abort(
      "设了触发元素之后不能再设\{what}：用 `content` 给对话框的内容",
    )
  }
}

///|
/// 图标，默认没有。
pub fn[E : @ui.IntoElement] AlertDialog::icon(
  self : AlertDialog,
  icon : E,
) -> AlertDialog {
  self.assert_no_trigger("图标")
  self.icon = Some(icon.into_any())
  self
}

///|
pub fn[E : @ui.IntoElement] AlertDialog::title(
  self : AlertDialog,
  title : E,
) -> AlertDialog {
  self.assert_no_trigger("标题")
  self.title = Some(title.into_any())
  self
}

///|
pub fn[E : @ui.IntoElement] AlertDialog::description(
  self : AlertDialog,
  description : E,
) -> AlertDialog {
  self.assert_no_trigger("描述")
  self.description = Some(description.into_any())
  self
}

///|
/// 正文，画在头部和底栏之间。
pub fn[E : @ui.IntoElement] AlertDialog::child(
  self : AlertDialog,
  child : E,
) -> AlertDialog {
  self.children.push(child.into_any())
  self
}

///|
/// 一次设好按钮的文字、样式和是否显示取消。只覆盖设置了的字段，`confirm`
/// 要的取消按钮、先前装上的回调都保留，所以和调用顺序无关。单个属性用
/// `ok_text`、`ok_variant`、`cancel_text`、`cancel_variant` 更直接。
pub fn AlertDialog::button_props(
  self : AlertDialog,
  button_props : DialogButtonProps,
) -> AlertDialog {
  self.assert_no_trigger("按钮配置")
  self.base.button_props.merge(button_props)
  self
}

///|
/// “确定”按钮的文字，默认“确定”。
pub fn AlertDialog::ok_text(self : AlertDialog, text : String) -> AlertDialog {
  self.base.button_props.ok_text = Some(text)
  self
}

///|
/// “确定”按钮的样式，默认 `Primary`；破坏性的操作用 `Danger`。
pub fn AlertDialog::ok_variant(
  self : AlertDialog,
  variant : ButtonVariant,
) -> AlertDialog {
  self.base.button_props.ok_variant = Some(variant)
  self
}

///|
/// “取消”按钮的文字，默认“取消”。
pub fn AlertDialog::cancel_text(
  self : AlertDialog,
  text : String,
) -> AlertDialog {
  self.base.button_props.cancel_text = Some(text)
  self
}

///|
/// “取消”按钮的样式，默认 `Default`。
pub fn AlertDialog::cancel_variant(
  self : AlertDialog,
  variant : ButtonVariant,
) -> AlertDialog {
  self.base.button_props.cancel_variant = Some(variant)
  self
}

///|
/// 宽度，默认和 `Dialog` 一样是 448 像素。
pub fn AlertDialog::width(self : AlertDialog, width : Float) -> AlertDialog {
  self.base.props.width = width
  self
}

///|
/// 是否显示“取消”按钮，默认不显示。
pub fn AlertDialog::show_cancel(
  self : AlertDialog,
  show_cancel : Bool,
) -> AlertDialog {
  self.base.button_props.show_cancel = Some(show_cancel)
  self
}

///|
/// 警示对话框不会因为点背景而关闭，这个设置不起作用。
#deprecated("警示对话框不会因为点背景而关闭，这是有意的")
pub fn AlertDialog::overlay_closable(
  self : AlertDialog,
  _overlay_closable : Bool,
) -> AlertDialog {
  self
}

///|
/// 关闭按钮，默认没有。
pub fn AlertDialog::close_button(
  self : AlertDialog,
  close_button : Bool,
) -> AlertDialog {
  self.base.props.close_button = close_button
  self
}

///|
/// 是否响应键盘：Escape 取消、回车确认，默认响应。
pub fn AlertDialog::keyboard(
  self : AlertDialog,
  keyboard : Bool,
) -> AlertDialog {
  self.base.props.keyboard = keyboard
  self
}

///|
/// 距窗口顶部的偏移。不设时和 `Dialog` 一样是窗口高度的十分之一，短的
/// 警示框因此会靠近高窗口的上沿；想放得靠下，给一个更大的偏移。
pub fn AlertDialog::margin_top(
  self : AlertDialog,
  margin_top : Float,
) -> AlertDialog {
  self.base.props.margin_top = Some(margin_top)
  self
}

///|
/// 在窗口里垂直居中，不管多高，代替 `margin_top`。
pub fn AlertDialog::centered(self : AlertDialog) -> AlertDialog {
  self.base.props.centered = true
  self
}

///|
/// 入场方式，默认 `SlideDown`，和 `Dialog::entrance` 共用表面、背景和减少动态
/// 效果的处理。
pub fn AlertDialog::entrance(
  self : AlertDialog,
  entrance : DialogEntrance,
) -> AlertDialog {
  self.base.props.entrance = entrance
  self
}

///|
/// 关闭之后的回调，在确认、取消的回调之后调用。
pub fn AlertDialog::on_close(
  self : AlertDialog,
  handler : DialogClosed,
) -> AlertDialog {
  self.base.button_props.on_close = Some(handler)
  self
}

///|
/// 确认的回调（回车、确定按钮），返回 `true` 才关闭。
pub fn AlertDialog::on_ok(
  self : AlertDialog,
  handler : DialogDecision,
) -> AlertDialog {
  self.base.button_props.on_ok = Some(handler)
  self
}

///|
/// 取消的回调（Escape、取消按钮），返回 `true` 才关闭。
pub fn AlertDialog::on_cancel(
  self : AlertDialog,
  handler : DialogDecision,
) -> AlertDialog {
  self.base.button_props.on_cancel = Some(handler)
  self
}

///|
/// 调整表面的样式，同 `Dialog::refine`。
pub fn AlertDialog::refine(
  self : AlertDialog,
  f : (@ui.Div) -> @ui.Div,
) -> AlertDialog {
  self.base.refine = Some(chain_refine(self.base.refine, f))
  self
}

///|
/// 打开时优先获得焦点的元素，默认是里面第一个停靠点（底栏的第一个按钮）。
pub fn AlertDialog::initial_focus(
  self : AlertDialog,
  handle : @ui.FocusHandle,
) -> AlertDialog {
  self.base.initial_focus = Some(handle)
  self
}

///|
/// 在不带样式的宿主外面搭出样式化的对话框表面：图标、标题、描述排成头部，
/// 没设底栏时按 `button_props` 搭默认底栏。
fn AlertDialog::build_surface(
  self : AlertDialog,
  window : @ui.Window,
  app : @ui.App,
) -> Dialog {
  let base = self.base
  let button_props = base.button_props
  if self.icon is Some(_) ||
    self.title is Some(_) ||
    self.description is Some(_) {
    // 图标在起点边：从右往左时在文字右边
    let row = h_flex().flex_row_dir(app).gap(8.0).items_start()
    if self.icon is Some(icon) {
      row.child(icon) |> ignore
    }
    let text = v_flex().flex_1().min_w(0.0).gap(4.0)
    if self.title is Some(title) {
      text.child(DialogTitle::new().child(title)) |> ignore
    }
    if self.description is Some(description) {
      text.child(DialogDescription::new().child(description)) |> ignore
    }
    row.child(text) |> ignore
    base.header(DialogHeader::new().child(row)) |> ignore
  }
  for child in self.children {
    base.child(child) |> ignore
  }
  if base.footer is None {
    // 没给底栏时的默认底栏：“确定”，加上可选的“取消”
    let footer = DialogFooter::new()
    if button_props.is_cancel_shown() {
      footer.child(button_props.render_cancel(window, app)) |> ignore
    }
    footer.child(button_props.render_ok(window, app)) |> ignore
    base.footer(footer) |> ignore
  }
  base
}

///|
pub impl @ui.IntoElement for AlertDialog with fn into_any(self) {
  @ui.component(self)
}

///|
/// 声明式用法渲染成触发元素；没有触发元素时直接渲染对话框表面。
pub impl @ui.RenderOnce for AlertDialog with fn render(self, window, app) {
  if self.trigger is Some(trigger) {
    let configure = self.base.config()
    return @ui.component(
      DialogTrigger::new(trigger).on_open((window, _) => {
        open_dialog(window, (dialog, _, _) => configure(dialog)) |> ignore
      }),
    )
  }
  @ui.component(self.build_surface(window, app))
}
