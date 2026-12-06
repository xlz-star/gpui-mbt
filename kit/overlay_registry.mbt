// 打开着的弹层登记，对应 gpui-kit `GlobalState` 里的 deferred popover 登记。
// 弹出框、菜单、下拉选择这类弹层打开时登记一次，关闭时撤销。外层弹层靠它
// 判断“按下的位置是不是落在它里面再打开的弹层上”：弹层的内容画在外层的范围
// 之外，按下它时对外层来说是“点外面”，但并不该关掉外层。
//
// gpui-kit 的登记随状态一起释放（状态被丢掉时登记跟着没了）。MoonBit 没有
// 析构，所以登记和“有没有画出来”绑在一起：每个登记记着最近一次画出来时窗口
// 的帧号（`Window::frame_count`），弹层打开期间每帧渲染、预绘制时刷新（`touch`）。
// 最近一帧没刷新的登记就是弹层已经不在树里了（比如它的触发元素被移走、整块
// 面板被关掉），查询时把它丢掉。所以查询要在事件处理里（两帧之间）调用；一帧
// 画到一半时，排在后面、这一帧还没轮到刷新的弹层会被当成不在。

///|
priv struct PopupEntry {
  seq : Int32
  window : @ui.Window
  /// 最近一次画出来时窗口的帧号
  mut stamp : Int32
}

///|
/// 打开着的弹层的登记，先登记的在前。
let open_popups : Array[PopupEntry] = []

///|
let next_popup_seq : Ref[Int32] = Ref(0)

///|
/// 最近一帧里还画着：登记之后到下一帧开始之前都算在。
fn PopupEntry::alive(self : PopupEntry) -> Bool {
  self.stamp == self.window.frame_count()
}

///|
/// 丢掉最近一帧没画出来的登记。
fn sweep_popups() -> Unit {
  if open_popups.any(entry => !entry.alive()) {
    let kept = open_popups.filter(entry => entry.alive())
    open_popups.clear()
    open_popups.append(kept)
  }
}

///|
/// 一个弹层的登记凭证，`register_popup` 给出，弹层关闭时 `PopupToken::close`。
pub struct PopupToken {
  priv seq : Int32
}

///|
/// 登记一个刚打开的弹层，`window` 是它画在哪个窗口里。弹层每帧画出来时要
/// `PopupToken::touch`，否则下一帧起就被当成已经不在了。
pub fn register_popup(window : @ui.Window) -> PopupToken {
  next_popup_seq.val += 1
  open_popups.push({
    seq: next_popup_seq.val,
    window,
    stamp: window.frame_count(),
  })
  { seq: next_popup_seq.val, }
}

///|
/// 弹层这一帧还在：刷新登记里的帧号。
pub fn PopupToken::touch(self : PopupToken) -> Unit {
  for entry in open_popups {
    if entry.seq == self.seq {
      entry.stamp = entry.window.frame_count()
    }
  }
}

///|
/// 撤销登记。重复撤销没有影响。
pub fn PopupToken::close(self : PopupToken) -> Unit {
  let kept = open_popups.filter(entry => entry.seq != self.seq)
  open_popups.clear()
  open_popups.append(kept)
}

///|
/// 这个弹层还登记着：没有撤销，并且最近一帧还画着。
pub fn PopupToken::is_open(self : PopupToken) -> Bool {
  sweep_popups()
  open_popups.any(entry => entry.seq == self.seq)
}

///|
/// 在它之后打开、还没关闭的弹层：它里面再打开的下拉、菜单就是这样的。
pub fn PopupToken::has_popup_after(self : PopupToken) -> Bool {
  sweep_popups()
  open_popups.any(entry => entry.seq > self.seq)
}

///|
/// 现在有没有打开着的弹层。
pub fn is_in_popup_context() -> Bool {
  sweep_popups()
  !open_popups.is_empty()
}
