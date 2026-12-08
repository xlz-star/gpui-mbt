// chicle 侧的运行器：标准输入一行一条用例的 JSON（写法见 tools/taffy_conformance/src/model.rs），
// 读到 EOF 后按输入顺序每条输出一行 {"nodes": [[x, y, w, h, cw, ch], ...]}，出错时是
// {"error": "..."}。Taffy 一侧是 tools/taffy_conformance（Rust）。解析、建树、文字测量和比较
// 在子包 harness 里，测试包 tests/taffy_conformance 用的是同一份。
//
// 用法：
//   taffy_conformance < cases.jsonl
//   moon build --target native vendor/chicle/cmd/taffy_conformance
// 通常不用手敲，tools/taffy_conformance/conformance.sh 会构建并调用它。

///|
extern "C" fn getchar() -> Int32 = "getchar"

///|
/// 读标准输入的一行；到 EOF 时返回 `None`。
fn read_line() -> String? {
  let mut c = getchar()
  if c < 0 {
    return None
  }
  let buf = StringBuilder()
  while c >= 0 && c != '\n'.to_int() {
    if c != '\r'.to_int() {
      buf.write_char(c.unsafe_to_char())
    }
    c = getchar()
  }
  Some(buf.to_string())
}

///|
/// 算一条用例，输出一行 JSON。
pub fn run_line(line : String) -> String {
  let result : Result[Json, String] = try {
    let nodes = @harness.layout_case(@harness.parse_case(@json.parse(line)))
    let rows = []
    for n in nodes {
      rows.push(
        Json::array([
          Json::number(n.x),
          Json::number(n.y),
          Json::number(n.w),
          Json::number(n.h),
          Json::number(n.cw),
          Json::number(n.ch),
        ]),
      )
    }
    Ok(Json::object({ "nodes": Json::array(rows) }))
  } catch {
    @harness.CaseError::InvalidCase(message) => Err(message)
    _ => Err("布局计算失败")
  }
  match result {
    Ok(json) => json.stringify()
    Err(message) => Json::object({ "error": Json::string(message) }).stringify()
  }
}

///|
fn main {
  while true {
    match read_line() {
      None => break
      Some(line) => if line.trim() != "" { println(run_line(line)) }
    }
  }
}
