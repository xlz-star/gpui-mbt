# gpui-mbt

GPUI-style GPU-accelerated UI framework for MoonBit.

Current stage: M5 — text input. UI is written as a tree of elements
(`div`, text, components, views) with GPUI's three-phase element model
(request layout → prepaint → paint), laid out with flexbox by `chicle` and
painted into a `Scene`. State lives in entities owned by an `App`; views call
`cx.notify()` and only then is the element tree rebuilt and redrawn. Mouse
events are hit-tested against hitboxes (capture and bubble phases), keys go
through a focus path with actions and context-scoped key bindings.
`TextInput` is a single- or multi-line input (`multiline=true`, grows up to
`max_lines`) with grapheme-aware editing, selection, undo, clipboard and IME
preedit (marked text), fed by the focused element's `InputHandler`.
Text is shaped with `moon_cosmic` (SF + PingFang on macOS), wrapped with
UAX #14 line breaking and drawn from a glyph atlas. Rendering goes through
`wgpu-native` (`Milky2018/wgpu_mbt`) into a native macOS window
(`Milky2018/window`) or an offscreen texture.

```moonbit
impl @ui.Render for Counter with fn render(self, _window, cx) {
  @ui.div()
  .flex_row()
  .gap(8.0)
  .child("\{self.count}")
  .child(
    @ui.div()
    .id("inc")
    .px(12.0)
    .rounded(8.0)
    .bg(@scene.rgb(0x2563EBU))
    .hover(s => s.bg(@scene.rgb(0x1D4ED8U)))
    .on_click(cx.listener((this, _, _, cx) => {
      this.count += 1
      cx.notify()
    }))
    .child("+1"),
  )
  .into_any()
}
```

See [docs/TODO.md](docs/TODO.md) for the roadmap.

## Packages

- `scene`: geometry, colors, primitives (quad, shadow, monochrome sprite,
  polychrome sprite, image), scene-wide opacity, draw-order batching,
  recording and replaying primitives, the glyph atlas and the image registry
  (pure MoonBit).
- `ui`: `App`, entities, contexts and the effect queue; elements (`div`,
  `text`, `styled_text`, `svg`, `canvas`, `img`, `view`, `component`,
  `deferred`), cached views (`cached_view` replays the previous frame when
  nothing changed; hover, press and scroll only redraw the view they belong
  to), styles and opacity, animations (`with_animation`, easing functions),
  virtual lists (`uniform_list` for equal rows, `list` for rows measured on
  the fly), timers (`App::after`), input events, dragging, focus,
  actions and keymaps; `TextInput`, `InputHandler` and the app clipboard;
  `Window`, which lays out and paints an element tree into a `Scene` and
  dispatches events.
- `text`: font loading, shaping, rich text runs (per-run font family, weight,
  italic and color), line wrapping, layout caches, caret ↔ offset mapping,
  range bounds, underline / strikethrough, glyph rasterization into the atlas.
- `markdown`: Markdown documents that can be appended to while streaming
  (parsed with `moonbitstack/moonmd`, only the unsettled tail is re-parsed),
  rendered as an element tree: headings, rich paragraphs, lists, task lists,
  syntax-highlighted code blocks with a copy button, quotes, tables, inline
  images (local files, or any source the caller resolves), clickable file
  names in inline code; a whole document can be split into items for a
  virtualized `list`.
- `highlight`: syntax highlighting for 121 languages (via
  `bobzhang/codemirror-lang`): language detection from paths and Markdown
  fences, a small `Token` set with dark / light themes, and `Highlighter`,
  which tokenizes lazily up to the lines being shown.
- `vector`: `Path` builder and a raster cache that turns paths (via
  `moon_zeno`) and SVG icons (via `Milky2018/svg`) into atlas masks drawn as
  tinted sprites.
- `icons`: Lucide icons (`icon(Plus)`), a pinned subset embedded as SVG
  strings; ISC license in `icons/LICENSE`.
- `image`: decodes PNG, JPEG, GIF, BMP and WebP (via Wuffs, `vendor/wuffs`)
  into premultiplied RGBA with a mipmap chain for GPU sampling; decoding runs
  as a background job.
- `background`: C worker thread pool for background jobs, and message streams
  fed by C threads. Jobs and stream producers run only C; `App::spawn_background`
  and `App::listen` deliver results and messages on the main thread.
- `process`: child processes: writes stdin, reads stdout and stderr line by
  line on a C thread and delivers them as message streams.
- `gpu`: wgpu pipelines; `Renderer` draws a `Scene` to a window,
  `render_offscreen` draws it to RGBA bytes.
- `platform`: macOS event loop: runs an `App` in a window, forwards input and
  IME events, positions the IME candidate window, wires the system clipboard
  and redraws when the window is dirty.
- `vendor/chicle`: patched copy of `Milky2018/chicle` (workspace member, see
  docs/TODO.md).
- `vendor/window`: patched copy of `Milky2018/window` (`unmarkText` commits
  the marked text instead of dropping it; `ControlFlow::WaitUntil` arms a
  `CFRunLoopTimer` so timed redraws fire while the window is idle).
- `vendor/moon_cosmic`: patched copy of `Milky2018/moon_cosmic`
  (`Attrs::optical_size` drives the `opsz` axis in shaping and rasterization;
  word wrapping splits words at UAX #14 break opportunities; shaping runs are
  split where span attributes change, so bold and monospace spans get their
  own font).
- `vendor/wuffs`: unmodified Wuffs v0.4 single-file C release (see its
  README for version and checksum).
- `examples/showcase`: the demo views (component showcase, counter, todo)
  shared by the examples.
- `examples/hello_window`: shows the showcase in a window.
- `examples/counter`: the M4 counter demo (mouse, key bindings, Tab focus).
- `examples/todo`: the M5 todo demo (text input with pinyin IME, list, buttons).
- `examples/snapshot`: renders a view offscreen and writes a BMP.
- `examples/frame_bench`: per-frame element tree rebuild cost.
- `examples/agent_chat`: chat with ACP agents (`omp --mode acp`) running as
  child processes: dark three-column layout, threads grouped by project
  folder, optional git worktree per thread, collapsible work log per turn,
  changed-files card and a diff panel (turn / uncommitted / branch changes
  from git snapshots), model / mode / permission pickers, `/` commands and
  `@` file mentions, queued messages. Threads are saved to
  `~/.agent-chat/state.json` and restored on restart (`session/load`);
  agents of idle background threads exit and resume on demand.
- `examples/text_bench`: text layout and rasterization benchmark.

## Run

```bash
moon run examples/hello_window --target native
moon run examples/counter --target native
moon run examples/todo --target native
moon run examples/snapshot --target native -- out.bmp 2 [showcase|counter|todo]
moon run examples/frame_bench --target native --release
moon run examples/text_bench --target native --release
moon run examples/agent_chat --target native -- [dir...] [--prompt text]
moon test --target native
```

Requires macOS. The first build downloads the pinned `wgpu-native` static
library through the `wgpu_mbt` prebuild hook (needs Node.js).

The module is built as a workspace (`moon.work`) so that `vendor/chicle`,
`vendor/window` and `vendor/moon_cosmic` replace the registry versions; built
executables land under
`_build/native/<mode>/build/local/gpui-mbt/examples/`.

Set `GPUI_MBT_TRACE_LATENCY=1` to print input-to-present latency statistics
every 30 input frames.
