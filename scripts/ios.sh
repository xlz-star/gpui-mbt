#!/bin/sh
# 用法：scripts/ios.sh [run|simulator|device] [MoonBit 可执行包路径]
set -eu
cd "$(dirname "$0")/.."
action=${1:-simulator}
package=${2:-examples/ios_todo}
minimum=16.0
case "$action" in
  run|simulator) sdk=iphonesimulator; target=arm64-apple-ios$minimum-simulator ;;
  device) sdk=iphoneos; target=arm64-apple-ios$minimum ;;
  *) echo "用法：$0 [run|simulator|device] [包路径]" >&2; exit 2 ;;
esac
name=$(basename "$package")
bundle=${BUNDLE_ID:-dev.gpui-mbt.$(echo "$name" | tr _ -)}
out="$PWD/_build/ios/$sdk"
app="$out/$name.app"
export GPUI_MBT_IOS=1
export SDKROOT="$(xcrun --sdk "$sdk" --show-sdk-path)"
export GPUI_IOS_TARGET="$target"
export GPUI_CLANG="$(xcrun --sdk "$sdk" --find clang)"
export MOON_AR="$(xcrun --sdk "$sdk" --find ar)"
# Moon 的 C 运行时、依赖包的桩和最终链接都必须使用同一个 SDK。
mkdir -p "$out/src"
export MOON_CC="$out/clang"
cat > "$MOON_CC" <<'EOF'
#!/bin/sh
for arg in "$@"; do
  case "$arg" in
    */lib/runtime/*.c) set -- -I"$(dirname "$0")/src/scripts/ios-runtime" "$@"; break ;;
  esac
done
exec "$GPUI_CLANG" -target "$GPUI_IOS_TARGET" -isysroot "$SDKROOT" "$@"
EOF
chmod +x "$MOON_CC"
# build.js 会写 internal/host/target.mbt。为每个 SDK 保留独立的增量构建目录，
# 避免与桌面编译、编辑器检查或另一种 SDK 争用同一个文件。
rsync -a --delete --exclude='/.git' --exclude='/dist' --exclude='/_build' --exclude='target/' \
  --exclude='/.mooncakes' --exclude='/internal/host/target.mbt' ./ "$out/src/"
cd "$out/src"
moon build --release --target native "$package"
exe="$PWD/_build/native/release/build/$package/$name.exe"
mkdir -p "$app"
cp "$exe" "$app/$name"
cat > "$app/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>$bundle</string>
  <key>CFBundleExecutable</key><string>$name</string>
  <key>CFBundleName</key><string>$name</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>MinimumOSVersion</key><string>$minimum</string>
  <key>LSRequiresIPhoneOS</key><true/>
  <key>CADisableMinimumFrameDurationOnPhone</key><true/>
  <key>UIDeviceFamily</key><array><integer>1</integer><integer>2</integer></array>
  <key>UILaunchScreen</key><dict/>
  <key>UIApplicationSceneManifest</key><dict>
    <key>UIApplicationSupportsMultipleScenes</key><false/>
    <key>UISceneConfigurations</key><dict>
      <key>UIWindowSceneSessionRoleApplication</key><array><dict>
        <key>UISceneConfigurationName</key><string>GPUI</string>
        <key>UISceneDelegateClassName</key><string>GPUIWindowSceneDelegate</string>
      </dict></array>
    </dict>
  </dict>
  <key>UISupportedInterfaceOrientations</key><array>
    <string>UIInterfaceOrientationPortrait</string>
    <string>UIInterfaceOrientationPortraitUpsideDown</string>
    <string>UIInterfaceOrientationLandscapeLeft</string>
    <string>UIInterfaceOrientationLandscapeRight</string>
  </array>
</dict></plist>
EOF
plutil -lint "$app/Info.plist"
if [ "$sdk" = iphonesimulator ]; then
  codesign --force --sign - "$app"
fi
echo "已生成 $app"
if [ "$action" = run ]; then
  device=${SIMULATOR_UDID:-booted}
  xcrun simctl install "$device" "$app"
  xcrun simctl launch --terminate-running-process "$device" "$bundle"
fi
