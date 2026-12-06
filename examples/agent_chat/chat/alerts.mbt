// 系统通知：应用不在前台时，一轮回复结束、要审批、出错各发一条，并让 Dock 图标
// 跳一下。用户自己停止的回复不通知。

///|
/// 应用不在前台时发系统通知（标题是线程标题）并让 Dock 图标跳一下。
fn Chat::alert(self : Chat, body : String, cx : @ui.Context[Chat]) -> Unit {
  let app = cx.app()
  guard app.active_window() is None else { return }
  app.show_notification(self.title(), body)
  app.request_attention()
}

///|
/// 一轮回复结束时通知的正文：回复的第一句；回复在问用户时是“等你回复：”加最后
/// 一句（问题一般在结尾）。
fn Chat::turn_summary(self : Chat) -> String {
  let turns = self.transcript.turns()
  guard !turns.is_empty() &&
    self.transcript.answer(turns.length() - 1) is Some(i) else {
    return "回复完成"
  }
  let text = self.transcript.entries()[i].text
  if asks_user(text) {
    return "等你回复：\{excerpt_line(text, last=true)}"
  }
  match excerpt_line(text) {
    "" => "回复完成"
    line => line
  }
}

///|
/// 通知正文用的一行：回复里第一行（`last` 为真时最后一行）有字的文字，去掉开头
/// 的 Markdown 标记（标题、引用、列表），跳过代码块；超过 80 个字时截断。
fn excerpt_line(text : String, last~ : Bool = false) -> String {
  let mut found = ""
  let mut in_code = false
  for raw in text.split("\n") {
    let trimmed = raw.trim()
    if trimmed.has_prefix("```") {
      in_code = !in_code
      continue
    }
    if in_code {
      continue
    }
    let line = trimmed.trim_start(chars="#>*-+ ").to_owned()
    if line.is_empty() {
      continue
    }
    found = line
    if !last {
      break
    }
  }
  first_line(found, 80)
}
