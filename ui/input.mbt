///|
/// 窗口中的点，单位是逻辑像素。
#derive(Eq, Debug)
pub(all) struct Point {
  x : Float
  y : Float
}

///|
/// 修饰键状态。`platform` 在 macOS 上是 Command 键。
#derive(Eq, Hash, Debug)
pub(all) struct Modifiers {
  control : Bool
  alt : Bool
  shift : Bool
  platform : Bool
}

///|
pub fn Modifiers::none() -> Modifiers {
  { control: false, alt: false, shift: false, platform: false, }
}

///|
#derive(Eq, Debug)
pub(all) enum MouseButton {
  Left
  Right
  Middle
  Other
}

///|
#derive(Eq, Debug)
pub(all) struct MouseDownEvent {
  button : MouseButton
  position : Point
  modifiers : Modifiers
}

///|
#derive(Eq, Debug)
pub(all) struct MouseUpEvent {
  button : MouseButton
  position : Point
  modifiers : Modifiers
}

///|
#derive(Eq, Debug)
pub(all) struct MouseMoveEvent {
  position : Point
  modifiers : Modifiers
}

///|
/// 滚轮事件。`delta_y` 为正表示内容应该向下移动（向上翻），单位是逻辑像素。
#derive(Eq, Debug)
pub(all) struct ScrollWheelEvent {
  position : Point
  delta_x : Float
  delta_y : Float
  modifiers : Modifiers
}

///|
/// 同一元素上先按下、再在元素内松开左键时产生。
#derive(Eq, Debug)
pub(all) struct ClickEvent {
  position : Point
  modifiers : Modifiers
}

///|
#derive(Eq, Debug)
pub(all) enum MouseEvent {
  Down(MouseDownEvent)
  Up(MouseUpEvent)
  Move(MouseMoveEvent)
  ScrollWheel(ScrollWheelEvent)
}

///|
pub fn MouseEvent::position(self : MouseEvent) -> Point {
  match self {
    Down(e) => e.position
    Up(e) => e.position
    Move(e) => e.position
    ScrollWheel(e) => e.position
  }
}

///|
/// 位置经 `inverse` 换成局部坐标的同一事件（滚动量不变）。
fn MouseEvent::to_local(
  self : MouseEvent,
  inverse : @scene.Transform,
) -> MouseEvent {
  let map = (p : Point) => {
    let (x, y) = inverse.apply(p.x, p.y)
    { x, y, }
  }
  match self {
    Down(e) => Down({ ..e, position: map(e.position), })
    Up(e) => Up({ ..e, position: map(e.position), })
    Move(e) => Move({ ..e, position: map(e.position), })
    ScrollWheel(e) => ScrollWheel({ ..e, position: map(e.position), })
  }
}

///|
/// 事件分发阶段：先从外到内捕获，再从内到外冒泡。
#derive(Eq, Debug)
pub(all) enum DispatchPhase {
  Capture
  Bubble
}

///|
/// 一次按键。`key` 是不受 Shift 影响的键名（小写字母、符号或 `enter`、`tab`、
/// `escape`、`backspace`、`delete`、`space`、`left`、`right`、`up`、`down`、
/// `home`、`end`、`pageup`、`pagedown`），`key_char` 是这次按键实际输入的字符。
#derive(Eq, Debug)
pub(all) struct Keystroke {
  modifiers : Modifiers
  key : String
  key_char : String?
}

///|
/// 解析 `cmd-shift-a` 这样的按键描述。修饰键写法：`ctrl` / `control`、
/// `alt` / `option`、`shift`、`cmd` / `super` / `platform`。
/// 绑定是写在代码里的常量，写错属于程序缺陷，直接中止。
pub fn Keystroke::parse(source : String) -> Keystroke {
  let parts = source.split("-").map(p => p.to_owned()).to_array()
  // 按键本身是 `-` 时，末尾会拆出两个空串
  let key = if parts.length() >= 2 && parts[parts.length() - 1].is_empty() {
    parts.pop() |> ignore
    parts.pop() |> ignore
    "-"
  } else {
    parts.pop().unwrap_or("")
  }
  guard !key.is_empty() else { abort("按键描述缺少按键：\{source}") }
  let mut control = false
  let mut alt = false
  let mut shift = false
  let mut platform = false
  for part in parts {
    match part {
      "ctrl" | "control" => control = true
      "alt" | "option" => alt = true
      "shift" => shift = true
      "cmd" | "super" | "platform" => platform = true
      _ =>
        abort("按键描述里有不认识的修饰键 `\{part}`：\{source}")
    }
  }
  { modifiers: { control, alt, shift, platform, }, key, key_char: None, }
}

///|
/// 绑定 `self` 是否匹配实际按键 `event`：键名和修饰键都相同，
/// 或者绑定写的就是输入出来的字符（如 `+`），此时忽略 Shift。
pub fn Keystroke::matches(self : Keystroke, event : Keystroke) -> Bool {
  if self.key == event.key && self.modifiers == event.modifiers {
    return true
  }
  // 按输入字符匹配只用于 Shift 打出来的符号（`=` 键打出 `+`），此时忽略 Shift；
  // 字符就是按键本身时（`cmd-z` 的 `z`）必须连 Shift 一起精确匹配，否则
  // `cmd-z` 会被 `cmd-shift-z` 的绑定截走
  match event.key_char {
    Some(ch) =>
      ch != event.key &&
      ch == self.key &&
      self.modifiers.control == event.modifiers.control &&
      self.modifiers.alt == event.modifiers.alt &&
      self.modifiers.platform == event.modifiers.platform
    None => false
  }
}

///|
#derive(Eq, Debug)
pub(all) struct KeyDownEvent {
  keystroke : Keystroke
  /// 按住不放产生的重复按键
  is_held : Bool
}

///|
/// 动作：按名字区分，例如 `counter::increment`。由按键绑定或代码触发，
/// 沿焦点路径从内到外交给第一个注册了该动作的元素处理。
#derive(Eq, Hash, Debug)
pub(all) struct Action {
  name : String
}

///|
pub fn action(name : String) -> Action {
  { name, }
}

///|
/// 按键绑定：`context` 不为空时，只有焦点路径上有同名 `key_context` 的元素才生效。
#derive(Eq, Debug)
pub(all) struct KeyBinding {
  keystroke : Keystroke
  action : Action
  context : String?
}

///|
pub fn KeyBinding::new(
  keys : String,
  action : Action,
  context? : String,
) -> KeyBinding {
  { keystroke: Keystroke::parse(keys), action, context, }
}

///|
/// 鼠标光标样式。
#derive(Eq, Debug)
pub(all) enum CursorStyle {
  Arrow
  Pointer
  Text
  /// 左右拖动改宽度（竖直分隔条）
  ResizeColumn
  /// 上下拖动改高度（水平分隔条）
  ResizeRow
}

///|
/// 拖动事件，见 `Div::on_drag`。
#derive(Eq, Debug)
pub(all) enum DragEvent {
  /// 左键在元素上按下，参数是按下的位置
  Start(Point)
  /// 按住左键移动（移出元素也算）
  Move(start~ : Point, position~ : Point)
  /// 松开左键
  End
}

///|
/// 从系统拖进窗口的文件，由平台层通过 `Window::dispatch_file_drop` 送入。
/// 命名和 GPUI 的 `FileDropEvent` 一致。
#derive(Eq, Debug)
pub(all) enum FileDropEvent {
  /// 拖着文件进入窗口：被拖的全部路径和当前位置
  Entered(paths~ : Array[String], position~ : Point)
  /// 文件在窗口里移动
  Pending(position~ : Point)
  /// 在窗口里松手：放下的全部路径和位置
  Submit(paths~ : Array[String], position~ : Point)
  /// 拖着文件离开窗口，或拖放被取消
  Exited
}

///|
/// 文件放到元素上，见 `Div::on_drop`。
#derive(Eq, Debug)
pub(all) struct DropEvent {
  /// 放下的文件（目录）的绝对路径
  paths : Array[String]
  position : Point
}
