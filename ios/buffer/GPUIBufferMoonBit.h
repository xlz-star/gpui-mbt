#ifndef GPUI_BUFFER_MOONBIT_H
#define GPUI_BUFFER_MOONBIT_H

// MoonBit `@buffer.Buffer` 对象和 `GPUIBuffer` 之间的桥，只给 MoonBit 包的 C 桩使用
// （会包含 moonbit.h，Swift 桥接头只放 GPUIBuffer.h）。`@buffer.Buffer` 是个薄对象，
// 持有一份 `GPUIBuffer` 引用，MoonBit 释放对象时放掉。以下函数只能在运行
// MoonBit 的线程上调用；`GPUIBuffer *` 本身可交给任何线程。
//
//   // MoonBit
//   #borrow(buffer)
//   extern "C" fn app_consume(buffer : @buffer.Buffer) -> Int = "app_consume"
//   extern "C" fn app_produce() -> @buffer.Buffer = "app_produce"
//
//   // C：`#borrow` 参数不要 decref；返回值归 MoonBit。
//   int32_t app_consume(gpui_buffer_object_t buffer) {
//     return (int32_t)gpui_buffer_length(gpui_buffer_unwrap(buffer));
//   }
//   gpui_buffer_object_t app_produce(void) {
//     return gpui_buffer_wrap(gpui_buffer_create_copy("abc", 3));
//   }

#include "GPUIBuffer.h"
#include "moonbit.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef void *gpui_buffer_object_t;

// 包成 MoonBit 对象并接管调用者的一份引用（调用后不要再 release）。不能为 NULL。
MOONBIT_FFI_EXPORT gpui_buffer_object_t GPUI_BUFFER_NONNULL
gpui_buffer_wrap(GPUIBuffer *GPUI_BUFFER_NONNULL buffer);

// 同上，但额外 retain 一份，调用者仍负责 release 自己的引用。
MOONBIT_FFI_EXPORT gpui_buffer_object_t GPUI_BUFFER_NONNULL
gpui_buffer_wrap_retain(GPUIBuffer *GPUI_BUFFER_NONNULL buffer);

// 取出缓冲区，不增加引用，只在 `object` 存活（`#borrow` 参数为调用期间）有效。
MOONBIT_FFI_EXPORT GPUIBuffer *GPUI_BUFFER_NONNULL
gpui_buffer_unwrap(gpui_buffer_object_t GPUI_BUFFER_NONNULL object);

// 取出缓冲区并增加一份引用，可交给 Swift 或工作线程，用完 `gpui_buffer_release`。
MOONBIT_FFI_EXPORT GPUIBuffer *GPUI_BUFFER_NONNULL
gpui_buffer_unwrap_retain(gpui_buffer_object_t GPUI_BUFFER_NONNULL object);

#ifdef __cplusplus
}
#endif

#endif
