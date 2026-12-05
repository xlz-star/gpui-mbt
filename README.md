# gpui-mbt

GPUI-style GPU-accelerated UI framework for MoonBit.

Current stage: M3 — elements and layout. UI is written as a tree of elements
(`div`, text, components, views) with GPUI's three-phase element model
(request layout → prepaint → paint), laid out with flexbox by `chicle` and
painted into a `Scene`. Text is shaped with `moon_cosmic` (SF + PingFang on
macOS), wrapped with UAX #14 line breaking and drawn from a glyph atlas.
Rendering goes through `wgpu-native` (`Milky2018/wgpu_mbt`) into a native macOS
window (`Milky2018/window`) or an offscreen texture.

```moonbit
@ui.div()
.flex_row()
.items_center()
.gap(8.0)
.p(12.0)
.rounded(8.0)
.bg(@scene.rgb(0x2563EBU))
.text_color(@scene.rgb(0xFFFFFFU))
.child("新建项目")
```

See [docs/TODO.md](docs/TODO.md) for the roadmap.

## Packages

- `scene`: geometry, colors, primitives (quad, shadow, monochrome sprite),
  draw-order batching and the glyph atlas (pure MoonBit).
- `ui`: elements (`div`, `text`, `view`, `component`), styles, and `Window`,
  which lays out and paints an element tree into a `Scene`.
- `text`: font loading, shaping, line wrapping, layout caches, glyph
  rasterization into the atlas.
- `gpu`: wgpu pipelines; `Renderer` draws a `Scene` to a window,
  `render_offscreen` draws it to RGBA bytes.
- `examples/showcase`: the demo view shared by the examples.
- `examples/hello_window`: shows the demo scene in a window.
- `examples/snapshot`: renders the demo scene offscreen and writes a BMP.
- `examples/text_bench`: text layout and rasterization benchmark.

## Run

```bash
moon run examples/hello_window --target native
moon run examples/snapshot --target native -- out.bmp 2
moon run examples/text_bench --target native --release
moon test --target native
```

Requires macOS. The first build downloads the pinned `wgpu-native` static
library through the `wgpu_mbt` prebuild hook (needs Node.js).
