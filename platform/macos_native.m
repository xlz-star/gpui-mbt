#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include <stdint.h>

// 改尺寸时窗口先变大，新尺寸的一帧要等下一次呈现才上屏。这段时间里露出的
// 区域显示图层底色：把视图图层和 CAMetalLayer 的底色设成窗口背景色，并让旧
// 帧贴在左上角而不是被拉伸，改尺寸时就不会闪黑边。
void gpui_mbt_macos_configure_layer(uint64_t ns_view, double r, double g,
                                    double b, double a) {
  NSView *view = (NSView *)(uintptr_t)ns_view;
  CALayer *root = view.layer;
  if (root == nil) {
    return;
  }
  CGColorRef color = CGColorCreateSRGB(r, g, b, a);
  root.backgroundColor = color;
  for (CALayer *layer in root.sublayers) {
    if ([layer isKindOfClass:[CAMetalLayer class]]) {
      layer.backgroundColor = color;
      layer.contentsGravity = kCAGravityTopLeft;
    }
  }
  CGColorRelease(color);
}

// 与窗口库的 `ControlFlow::WaitUntil` 同一时间基（CFAbsoluteTime，毫秒）。
double gpui_mbt_macos_now_ms(void) {
  return CFAbsoluteTimeGetCurrent() * 1000.0;
}