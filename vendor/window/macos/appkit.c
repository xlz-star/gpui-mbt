// MoonBit 的 native-stub 列表是跨系统共享的，仅在 Apple 平台按 Objective-C 编译。
#ifdef __APPLE__
#include "native_monitor.c"
#import "native_monitor_appkit.m"
#import "native_appkit_main_thread.m"
#import "native_appkit_callbacks.m"
#import "native_appkit_observers.m"
#import "native_appkit_window.m"
#import "native_appkit.m"
#endif
