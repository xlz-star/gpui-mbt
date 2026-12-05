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

// 后台任务完成时由工作线程调用，唤醒主线程的事件循环。不能用窗口库的
// `EventLoopProxy::wake_up`：它会执行 MoonBit 代码，只能在主线程调用。
// 这里只发信号给一个什么也不做的 run loop source，事件循环醒来处理完它，
// 进入等待前照常调用 `about_to_wait`，在那里取后台任务的结果。
extern void gpui_bg_set_waker(void (*waker)(void));

static CFRunLoopSourceRef gpui_mbt_wake_source = NULL;

static void gpui_mbt_wake_perform(void *info) { (void)info; }

static void gpui_mbt_wake_main(void) {
  CFRunLoopSourceSignal(gpui_mbt_wake_source);
  CFRunLoopWakeUp(CFRunLoopGetMain());
}

void gpui_mbt_macos_install_background_waker(void) {
  if (gpui_mbt_wake_source != NULL) {
    return;
  }
  CFRunLoopSourceContext context = {0};
  context.perform = gpui_mbt_wake_perform;
  gpui_mbt_wake_source = CFRunLoopSourceCreate(kCFAllocatorDefault, 0, &context);
  CFRunLoopAddSource(CFRunLoopGetMain(), gpui_mbt_wake_source, kCFRunLoopCommonModes);
  gpui_bg_set_waker(gpui_mbt_wake_main);
}