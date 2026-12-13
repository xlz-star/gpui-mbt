// MoonBit native 目前只内置 platform="windows"，不能区分 macOS 和 Linux。
// 让编译器在链接前消去另一套窗口和渲染入口，应用无需传平台参数。
const fs = require("fs");
const path = require("path");

function readModuleName() {
  const source = fs.readFileSync(path.join(__dirname, "moon.mod"), "utf8");
  const match = source.match(/^name\s*=\s*"([^"]+)"/m);
  if (match === null) {
    throw new Error("moon.mod 里没有 name");
  }
  return match[1];
}

// 把 HLSL 编译为内嵌的 DXBC，应用启动时无需加载着色器编译器。
function d3d11Shaders() {
  const { execFileSync } = require("child_process");
  const source = path.join(__dirname, "gpu/d3d11.hlsl");
  const hash = require("crypto").createHash("sha256").update(fs.readFileSync(source)).digest("hex");
  // Moon 在 Windows 传入扩展长度路径。cl 的 /I 不能识别转为正斜杠的 //?/ 前缀。
  const root = process.env.MOON_BUILD_DIR || path.join(__dirname, "_build");
  const dir = path.join(root, `dxbc-${hash.slice(0, 16)}`);
  fs.mkdirSync(dir, { recursive: true });
  for (const kind of ["quad", "shadow", "sprite", "poly_sprite", "image", "path_sprite"]) {
    for (const stage of ["vs", "ps"]) {
      const entry = `${stage === "vs" ? "vs" : "fs"}_${kind}`;
      const output = path.join(dir, `${entry}.h`);
      if (fs.existsSync(output)) continue;
      const tmp = `${output}.${process.pid}`;
      execFileSync("fxc.exe", ["/nologo", "/O3", "/Qstrip_reflect", "/T", `${stage}_5_0`,
        "/E", entry, "/Vn", entry, "/Fh", tmp, source]);
      fs.renameSync(tmp, output);
    }
  }
  return dir.replace(/^\\\\\?\\UNC\\/, "\\\\").replace(/^\\\\\?\\/, "").replaceAll("\\", "/");
}

const mac = process.platform === "darwin";
const win = process.platform === "win32";
if (!mac && !win && process.platform !== "linux") {
  throw new Error(`不支持的桌面平台 ${process.platform}`);
}

const target = path.join(__dirname, "internal/host/target.mbt");
const source = `///|\npub const MACOS : Bool = ${mac}\n\n///|\npub const WINDOWS : Bool = ${win}\n`;
// 本地检查由 dev_build 生成。依赖包要在扫描时就带上此文件（见 internal/host/.moonignore），
// 这里在编译前把发布机的平台替换为构建机的平台。
if (!fs.existsSync(target) || fs.readFileSync(target, "utf8") !== source) {
  fs.writeFileSync(target, source);
}
if (process.argv[2] === "--target") process.exit(0);

const name = readModuleName();
const link_configs = [];
function link(pkg, flags) {
  link_configs.push({ package: `${name}/${pkg}`, link_flags: flags });
}
const vars = {
  NATIVE_FLAGS: win ? "/utf-8 /std:c11 /experimental:c11atomics" : "",
  // moon 将 stub 参数放到源文件之后，Clang 的 -x 只影响后续输入。
  OBJC_FLAGS: mac ? "-ObjC" : "",
};
vars.GPU_FLAGS = vars.OBJC_FLAGS;
vars.PLATFORM_FLAGS = mac ? vars.OBJC_FLAGS : vars.NATIVE_FLAGS;
if (mac) {
  link("gpu", "-framework Metal -framework QuartzCore -framework AppKit -framework Foundation");
  link("vendor/window/macos", "-Wl,-dead_strip -framework AppKit -framework Foundation -framework CoreGraphics -framework CoreVideo -framework ApplicationServices");
} else if (win) {
  vars.GPU_FLAGS = `${vars.NATIVE_FLAGS} /I"${d3d11Shaders()}"`;
  link("gpu", "d3d11.lib dxgi.lib dxguid.lib");
  const root = process.env.SDL3_DIR?.replaceAll("\\", "/");
  const arch = process.arch === "arm64" ? "arm64" : "x64";
  if (root) vars.PLATFORM_FLAGS += ` /I"${root}/include"`;
  const sdl = root ? `"${root}/lib/${arch}/SDL3.lib"` : "SDL3.lib";
  link("platform", `${sdl} user32.lib shell32.lib gdi32.lib ole32.lib windowscodecs.lib`);
} else {
  link("platform", "-lSDL3 -ldl");
  link("text", "-lfontconfig");
  link("background", "-pthread");
}
console.log(JSON.stringify({ vars, link_configs }));
