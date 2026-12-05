///|
/// 和 omp 对话的聊天窗口：omp 以 ACP 模式（`omp --mode acp`）作为子进程运行。
///
/// 用法：`moon run examples/agent_chat --target native -- [工作目录] [--prompt 文字]`
/// 工作目录默认是当前目录；给了 `--prompt` 时，会话建立后自动发出这条消息。
fn main {
  let app = @ui.App::new()
  if app.text_system().load_system_fonts() == 0 {
    println("gpui-mbt: 没有找到系统字体，文字不会显示")
  }
  @chat.bind_keys(app)
  let here = @env.current_dir().unwrap_or("/")
  let mut cwd = here
  let mut prompt : String? = None
  let args = @env.args()
  let mut i = 1
  while i < args.length() {
    if args[i] == "--prompt" && i + 1 < args.length() {
      prompt = Some(args[i + 1])
      i += 2
      continue
    }
    // ACP 要求工作目录是绝对路径
    cwd = if args[i].has_prefix("/") { args[i] } else { "\{here}/\{args[i]}" }
    i += 1
  }
  let options = @platform.WindowOptions::new(
    title="Agent Chat",
    width=1200.0,
    height=780.0,
    background=@chat.background,
  )
  @platform.run(app, options, (window, app) => {
    window.set_root(
      app.new_entity(cx => {
        @chat.Workspace::new(cx, ["omp", "--mode", "acp"], cwd, prompt?)
      }),
    )
  })
}
