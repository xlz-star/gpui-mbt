// 线程状态：侧栏、命令面板、通知和分组都按它显示和判断。
//
// ACP 里没有 agent 向用户提问的协议（omp 在 ACP 模式下也没有 ask 工具，要问
// 就在回复里直接问），所以“等你回复”按最后一条回复判断：结尾几行里有以问号
// 结束的句子。要审批是 agent 发来了权限请求，还没回复。

///|
priv enum ThreadStatus {
  /// 还没发过消息（或者恢复的线程还没回放）
  New
  /// 正在建 worktree
  Preparing
  /// 正在启动 agent、建立或恢复会话
  Connecting
  /// 回复中，带上还在跑的子 agent 个数
  Running(Int32)
  /// 等用户审批
  NeedsApproval
  /// 回复结束，最后在问用户
  WaitingReply
  /// 回复结束
  Done
  /// 用户停止了回复
  Stopped
  /// agent 正常退出
  Exited
  /// 启动或通信失败、agent 异常退出
  Failed
}

///|
fn Chat::status_kind(self : Chat) -> ThreadStatus {
  if self.permission is Some(_) {
    return NeedsApproval
  }
  match self.phase {
    Preparing => Preparing
    Starting => Connecting
    Prompting => Running(self.subagent_counts().0)
    Exited(0) => Exited
    Exited(_) | Failed => Failed
    Ready | Idle => {
      let turns = self.transcript.turns()
      guard !turns.is_empty() else { return New }
      if self.last_stop == Some("cancelled") {
        return Stopped
      }
      match self.transcript.answer(turns.length() - 1) {
        Some(i) if asks_user(self.transcript.entries()[i].text) => WaitingReply
        _ => Done
      }
    }
  }
}

///|
/// 侧栏里的图标、颜色和文字。
fn ThreadStatus::look(
  self : ThreadStatus,
) -> (@icons.IconName, @scene.Rgba, String) {
  match self {
    New => (MessageSquare, text_subtle, "")
    Preparing => (LoaderCircle, text_subtle, "准备中")
    Connecting => (LoaderCircle, text_subtle, "连接中")
    Running(0) => (LoaderCircle, accent, "运行中")
    Running(n) => (LoaderCircle, accent, "运行中 · \{n} 个子 agent")
    NeedsApproval => (ShieldExclamationPoint, warning, "要审批")
    WaitingReply => (MessageCircleQuestionMark, warning, "等你回复")
    Done => (CircleCheck, success, "完成")
    Stopped => (CirclePause, text_subtle, "已停止")
    Exited => (Circle, text_subtle, "已退出")
    Failed => (CircleExclamationPoint, danger, "出错")
  }
}

///|
/// 回复的结尾几行里有以问号结束的句子（去掉行尾的 Markdown 标记和引号后）。
/// 只看最后 4 个非空行：问题后面常跟着选项列表或一句“回复之后我会……”。
fn asks_user(text : String) -> Bool {
  let lines = text.split("\n").to_array()
  let mut checked = 0
  for i = lines.length() - 1; i >= 0 && checked < 4; i = i - 1 {
    let line = lines[i].trim()
    if line.is_empty() {
      continue
    }
    checked += 1
    // 代码块里的问号不算
    if line.has_prefix("```") {
      return false
    }
    let chars = line.to_array()
    let mut end = chars.length()
    while end > 0 &&
          chars[end - 1]
          is ('*'
          | '_'
          | '`'
          | ')'
          | '）'
          | '"'
          | '\''
          | '”'
          | '’'
          | '」'
          | '』'
          | ' ') {
      end -= 1
    }
    if end > 0 && chars[end - 1] is ('?' | '？') {
      return true
    }
  }
  false
}
