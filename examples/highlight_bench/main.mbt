///|
/// 语法高亮基准：1 万行 MoonBit / TypeScript / Python 源码，分别测整篇高亮、
/// `Highlighter` 只看前 60 行、再看一遍（命中缓存）、跳到第 5000 行和最后一行。
///
/// 用法：`moon run examples/highlight_bench --target native --release`
fn main {
  bench_language("moonbit", moonbit_line)
  bench_language("typescript", typescript_line)
  bench_language("python", python_line)
}

///|
fn moonbit_line(i : Int32) -> String {
  match i % 5 {
    0 => "///| 第 \{i} 个函数"
    1 => "fn compute_\{i}(x : Int, name : String) -> Int {"
    2 => "  let text = \"你好 \\{name} 😀\" // 注释 \{i}"
    3 => "  if x > \{i} { x * 2 + 1 } else { x - \{i} }"
    _ => "}"
  }
}

///|
fn typescript_line(i : Int32) -> String {
  match i % 5 {
    0 => "/** 第 \{i} 个函数 */"
    1 =>
      "export async function compute\{i}(x: number, name: string): Promise<number> {"
    2 => "  const text = `你好 ${name} 😀`; // 注释 \{i}"
    3 => "  return x > \{i} ? x * 2 + 1 : x - \{i}"
    _ => "}"
  }
}

///|
fn python_line(i : Int32) -> String {
  match i % 5 {
    0 => "# 第 \{i} 个函数"
    1 => "def compute_\{i}(x: int, name: str) -> int:"
    2 => "    text = f\"你好 {name} 😀\"  # 注释 \{i}"
    3 => "    return x * 2 + 1 if x > \{i} else x - \{i}"
    _ => ""
  }
}

///|
/// 微秒换成保留两位小数的毫秒。
fn ms(microseconds : Double) -> String {
  ((microseconds / 10.0).round() / 100.0).to_string()
}

///|
fn bench_language(language : String, line : (Int32) -> String) -> Unit {
  let builder = StringBuilder()
  for i in 0..<10000 {
    builder.write_string(line(i))
    builder.write_char('\n')
  }
  let source = builder.to_string()
  let t = @bench.monotonic_clock_start()
  let lines = @highlight.tokenize(language, source).unwrap()
  let whole = @bench.monotonic_clock_end(t)
  let t = @bench.monotonic_clock_start()
  let highlighter = @highlight.Highlighter::new(language, source).unwrap()
  for i in 0..<60 {
    highlighter.tokens(i) |> ignore
  }
  let head = @bench.monotonic_clock_end(t)
  let t = @bench.monotonic_clock_start()
  for i in 0..<60 {
    highlighter.tokens(i) |> ignore
  }
  let cached = @bench.monotonic_clock_end(t)
  let t = @bench.monotonic_clock_start()
  highlighter.tokens(5000) |> ignore
  let middle = @bench.monotonic_clock_end(t)
  let t = @bench.monotonic_clock_start()
  highlighter.tokens(9999) |> ignore
  let tail = @bench.monotonic_clock_end(t)
  println(
    "\{language}（\{lines.length()} 行）：整篇 \{ms(whole)} ms；Highlighter 前 60 行 \{ms(head)} ms，再看一遍 \{ms(cached)} ms，跳到第 5000 行 \{ms(middle)} ms，再跳到最后一行 \{ms(tail)} ms",
  )
}
