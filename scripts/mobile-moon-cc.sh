#!/bin/sh
# Moon 的可执行包生成 int main(int, char **)。由移动端宿主加载 .so 后调用它。
set -eu
compile=0
output=0
for arg in "$@"; do
  case "$arg" in
    -c) compile=1 ;;
    -o) output=1 ;;
    "$GPUI_MOBILE_BUILD"/*.c) set -- -Dmain=gpui_moon_main "$@" ;;
  esac
done
if [ "$compile" = 1 ]; then
  set -- -I"${GPUI_MOBILE_BUILD%/*}/ws/gpui/ios/buffer" -fPIC -ffunction-sections -fdata-sections -fvisibility=hidden "$@"
elif [ "$output" = 1 ]; then
  set -- -shared -Wl,-soname,libgpui.so -Wl,-z,defs -Wl,-z,max-page-size=16384 \
    -Wl,--gc-sections "$@" -lm
fi
if [ "${GPUI_MBT_OHOS:-}" = 1 ]; then
  set -- --target="$GPUI_OHOS_TRIPLE" --sysroot="$GPUI_OHOS_SYSROOT" "$@"
fi
exec "$GPUI_MOBILE_CC" "$@"
