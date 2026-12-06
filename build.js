// 预构建脚本：给 vendor/window/macos 加上 AppKit 等系统框架的链接参数，依赖它的
// 可执行文件链接时带上。脚本取自 Milky2018/window 0.6.2 的 build.js，包名改成
// 本模块里的路径。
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

const macosFrameworkFlags =
  "-framework AppKit -framework Foundation -framework CoreGraphics -framework CoreVideo -framework ApplicationServices";

console.log(
  JSON.stringify({
    link_configs: [
      {
        package: `${readModuleName()}/vendor/window/macos`,
        link_flags: macosFrameworkFlags,
      },
    ],
  }),
);
