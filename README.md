# gpui-mbt

GPUI-style GPU-accelerated UI framework for MoonBit.

Current stage: M0 — native macOS window (`Milky2018/window`) presenting through
`wgpu-native` (`Milky2018/wgpu_mbt`).

## Packages

- `gpu`: wgpu device + window surface; configure, resize, clear and present.
- `examples/hello_window`: opens a window and clears it; left click cycles the
  background color.

## Run

```bash
moon run examples/hello_window --target native
```

Requires macOS. The first build downloads the pinned `wgpu-native` static
library through the `wgpu_mbt` prebuild hook (needs Node.js).
