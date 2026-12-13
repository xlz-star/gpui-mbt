#include <stddef.h>
#include <stdint.h>

// 原生句柄的空值和判空，各平台共用，不依赖任何平台头文件。
void *gpui_native_null(void) { return NULL; }

int32_t gpui_native_is_null(void *p) { return p == NULL; }
