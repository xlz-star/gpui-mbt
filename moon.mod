name = "xlz-star/gpui-mbt"

version = "0.4.1"

readme = "README.md"

repository = "https://github.com/xlz-star/gpui-mbt"

license = "Apache-2.0"

keywords = [
  "gui",
  "ui",
  "gpu",
  "wgpu",
  "macos",
  "windows",
  "linux",
  "ios",
  "android",
  "harmonyos",
]

description = "GPUI-style GPU-accelerated UI framework for MoonBit (macOS, Windows, Linux, iOS, Android, HarmonyOS NEXT)"

preferred_target = "native"

import {
  "Milky2018/windowing@0.1.2",
  "Milky2018/wgpu_mbt@0.16.2",
  "Milky2018/moon_swash@0.1.16",
  "Milky2018/moon_zeno@0.1.6",
  "Milky2018/moon_skrifa@0.2.0",
  "Milky2018/svg@0.6.0",
  "moonbitstack/moonimage@0.2.1",
  "moonbitlang/x@0.5.9",
  "moonbit-community/clipboard@0.1.14",
  "moonbit-community/unicode-segmentation@0.8.1",
  "moonbit-community/unicode-data@0.8.1",
  "moonbit-community/yaml@0.0.10",
  "moonbitstack/moonmd@0.2.1",
  "moonbit-community/piediff@0.1.2",
  "bobzhang/codemirror-lang@0.1.1",
}

// 平台后端和原生库链接参数由 build.js 选择。

options(
  "--moonbit-unstable-prebuild": "build.js",
)
