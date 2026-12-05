///|
/// 每帧重建元素树的开销：反复绘制演示视图（约 200 个元素、20 行可滚动列表），
/// 分别测完整一帧（构建元素树 + 布局 + 预绘制 + 绘制）、每帧改窗口宽度（整树
/// 重新布局）和没有变化时跳过的情况。
///
/// 用法：`moon run examples/frame_bench --target native --release`
fn main {
  let app = @ui.App::new()
  app.text_system().load_system_fonts() |> ignore
  let window = @ui.Window::new(app)
  let showcase = app.new_entity(_ => @showcase.Showcase::new())
  window.set_root(showcase)
  let width = @showcase.width
  let height = @showcase.height
  let scale : Float = 2.0
  // 第一帧：排版所有文字、把字形放进图集
  let t = @bench.monotonic_clock_start()
  window.render_root(width, height, scale) |> ignore
  report(
    "第一帧（含文字排版和光栅化）",
    @bench.monotonic_clock_end(t),
  )
  let scene = window.scene()
  println(
    "  场景：\{scene.quads().length()} 个矩形，\{scene.shadows().length()} 个阴影，\{scene.sprites().length()} 个字形",
  )
  let frames = 200
  let t = @bench.monotonic_clock_start()
  for _ in 0..<frames {
    showcase.notify(app)
    window.render_root(width, height, scale) |> ignore
  }
  report(
    "重建一帧（文字命中缓存）",
    @bench.monotonic_clock_end(t) / frames.to_double(),
  )
  let t = @bench.monotonic_clock_start()
  for i in 0..<frames {
    // 每帧宽度都不同，尺寸缓存无法命中
    let w = width - Float::from_int(i) * 0.5
    window.render_root(w, height, scale) |> ignore
  }
  report(
    "每帧改窗口宽度（整树重新布局）",
    @bench.monotonic_clock_end(t) / frames.to_double(),
  )
  let t = @bench.monotonic_clock_start()
  for _ in 0..<frames {
    window.render_root(width, height, scale) |> ignore
  }
  report(
    "没有变化的帧（跳过重建）",
    @bench.monotonic_clock_end(t) / frames.to_double(),
  )
}

///|
fn report(label : String, us : Double) -> Unit {
  println("\{label}: \{((us / 10.0).round() / 100.0).to_string()} ms")
}
