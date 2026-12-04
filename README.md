# gpui-mbt

GPUI-style GPU-accelerated UI framework for MoonBit.

Current stage: M1 — `Scene` with quad and shadow primitives (rounded corners,
per-side borders, blurred shadows, content-mask clipping) rendered through
`wgpu-native` (`Milky2018/wgpu_mbt`) into a native macOS window
(`Milky2018/window`) or an offscreen texture.

See [docs/TODO.md](docs/TODO.md) for the roadmap.

## Packages

- `scene`: geometry, colors, primitives and draw-order batching (pure MoonBit).
- `gpu`: wgpu pipelines; `Renderer` draws a `Scene` to a window,
  `render_offscreen` draws it to RGBA bytes.
- `examples/showcase`: the demo scene shared by the examples.
- `examples/hello_window`: shows the demo scene in a window.
- `examples/snapshot`: renders the demo scene offscreen and writes a BMP.

## Run

```bash
moon run examples/hello_window --target native
moon run examples/snapshot --target native -- out.bmp 2
moon test --target native
```

Requires macOS. The first build downloads the pinned `wgpu-native` static
library through the `wgpu_mbt` prebuild hook (needs Node.js).
