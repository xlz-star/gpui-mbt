///|
/// 文本系统基准：约 1 万个字形（8 千多个可见字形）的中英混排文本，分别测
/// 加载字体、首次排版、换一段新文本排版、命中缓存的排版、
/// 首次绘制（光栅化进图集）和再次绘制。
///
/// 用法：`moon run examples/text_bench --target native --release`
fn main {
  let style = @text.TextStyle::new(font_size=14.0)
  let scale : Float = 2.0
  let text = @text.TextSystem::new()
  let t = @bench.monotonic_clock_start()
  let files = text.load_system_fonts()
  report(
    "加载系统字体（\{files} 个文件，\{text.font_count()} 个字体）",
    t,
  )
  let t = @bench.monotonic_clock_start()
  let first = text.layout(sample(0), style, wrap_width=600.0)
  report(
    "首次排版（\{first.line_count()} 行，含字体回退等缓存的预热）",
    t,
  )
  // 每行文字都与上一段不同，moon_cosmic 的塑形缓存命中不了
  let content = sample(1000)
  let t = @bench.monotonic_clock_start()
  let layout = text.layout(content, style, wrap_width=600.0)
  report("换一段新文本排版（\{layout.line_count()} 行）", t)
  let t = @bench.monotonic_clock_start()
  for _ in 0..<100 {
    text.layout(content, style, wrap_width=600.0) |> ignore
  }
  report_avg("命中缓存的排版", t, 100)
  let t = @bench.monotonic_clock_start()
  let widths = [
    300.0, 350.0, 400.0, 450.0, 500.0, 550.0, 650.0, 700.0, 750.0, 800.0,
  ]
  for width in widths {
    text.layout(content, style, wrap_width=Float::from_double(width)) |> ignore
  }
  report_avg(
    "只改宽度重新折行（复用塑形结果）",
    t,
    widths.length(),
  )
  let atlas = @scene.Atlas::new()
  let scene = @scene.Scene::new()
  let t = @bench.monotonic_clock_start()
  text.paint(layout, scene, atlas, 0.0, 0.0, scale, @scene.rgb(0))
  report(
    "首次绘制（\{scene.sprites().length()} 个精灵，光栅化进 \{atlas.page_count()} 页图集）",
    t,
  )
  let t = @bench.monotonic_clock_start()
  for _ in 0..<20 {
    scene.clear()
    text.paint(layout, scene, atlas, 0.0, 0.0, scale, @scene.rgb(0))
  }
  report_avg("再次绘制（字形已在图集中）", t, 20)
}

///|
/// 300 行中英混排文本，行号从 `base` 开始。
fn sample(base : Int32) -> String {
  let content = StringBuilder()
  for i in 0..<300 {
    content.write_string(
      "The quick brown fox 敏捷的棕色狐狸跳过 \{base + i}\n",
    )
  }
  content.to_string()
}

///|
fn report(label : String, start : @bench.Timestamp) -> Unit {
  println("\{label}: \{ms(@bench.monotonic_clock_end(start))} ms")
}

///|
fn report_avg(label : String, start : @bench.Timestamp, times : Int32) -> Unit {
  let us = @bench.monotonic_clock_end(start) / times.to_double()
  println("\{label}: \{ms(us)} ms（\{times} 次平均）")
}

///|
/// 微秒转毫秒，保留两位小数。
fn ms(us : Double) -> String {
  ((us / 10.0).round() / 100.0).to_string()
}
