# gpui-mbt

GPUI-style GPU-accelerated UI framework for MoonBit.

Current stage: M2 — text. Mixed Latin/CJK text is shaped with `moon_cosmic`
(SF + PingFang system fonts on macOS), wrapped with UAX #14 line breaking,
rasterized into a glyph atlas and drawn as GPU sprites, alongside the M1 quad
and shadow primitives. Rendering goes through `wgpu-native`
(`Milky2018/wgpu_mbt`) into a native macOS window (`Milky2018/window`) or an
offscreen texture.

See [docs/TODO.md](docs/TODO.md) for the roadmap.

## Packages

- `scene`: geometry, colors, primitives (quad, shadow, monochrome sprite),
  draw-order batching and the glyph atlas (pure MoonBit).
- `text`: font loading, shaping, line wrapping, layout caches, glyph
  rasterization into the atlas.
- `gpu`: wgpu pipelines; `Renderer` draws a `Scene` to a window,
  `render_offscreen` draws it to RGBA bytes.
- `examples/showcase`: the demo scene shared by the examples.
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
