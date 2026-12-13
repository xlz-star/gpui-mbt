#ifndef GPUI_BUFFER_H
#define GPUI_BUFFER_H

// 原生只读缓冲区：C / Swift 持有的不可变字节块，带原子引用计数，可零拷贝地在
// MoonBit、主线程和工作线程之间传递。纯 C，可以直接放进 Swift 桥接头；需要读写
// MoonBit 的 `@buffer.Buffer` 对象时改用 `GPUIBufferMoonBit.h`。
//
// 创建函数返回的指针带着调用者的一份引用，用完 `gpui_buffer_release`。内容创建后
// 不再改变，除 `gpui_buffer_create_uninitialized` 的可写指针外，所有函数都能在任意
// 线程调用。最后一份引用在哪个线程释放，`release` 回调就在哪个线程运行，回调
// 必须线程安全，不能访问 MoonBit 对象。工作线程只持有 `GPUIBuffer *`，不要碰
// MoonBit 对象（引用计数非原子）。

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#if defined(__clang__)
#define GPUI_BUFFER_NONNULL _Nonnull
#define GPUI_BUFFER_NULLABLE _Nullable
#else
#define GPUI_BUFFER_NONNULL
#define GPUI_BUFFER_NULLABLE
#endif

#ifdef __cplusplus
extern "C" {
#endif

typedef struct GPUIBuffer GPUIBuffer;

// 外部内存的释放回调：最后一份引用释放时调用一次，参数是创建时传入的值。
typedef void (*GPUIBufferRelease)(void *GPUI_BUFFER_NULLABLE context,
                                  const void *GPUI_BUFFER_NULLABLE bytes,
                                  size_t length);

// 复制 `bytes` 进缓冲区自己的内存。`length` 为 0 时 `bytes` 可以是 NULL。
// 内存不足返回 NULL。
GPUIBuffer *GPUI_BUFFER_NULLABLE
gpui_buffer_create_copy(const void *GPUI_BUFFER_NULLABLE bytes, size_t length);

// 分配 `length` 字节未初始化的内存并通过 `writable` 返回可写指针，给解码器直接
// 写入。只在缓冲区共享出去之前可写。内存不足返回 NULL。
GPUIBuffer *GPUI_BUFFER_NULLABLE gpui_buffer_create_uninitialized(
    size_t length, void *GPUI_BUFFER_NULLABLE *GPUI_BUFFER_NONNULL writable);

// 零拷贝引用已有内存：`bytes` 在最后一份引用释放前必须有效且不被修改，之后调用
// `release(context, bytes, length)`。`release` 为 NULL 表示内存永久有效。
// 无论成败都已接管：创建失败（内存不足，或 `bytes` 为 NULL 而 `length` 不为 0）
// 时先调用 `release` 再返回 NULL。
GPUIBuffer *GPUI_BUFFER_NULLABLE gpui_buffer_create_external(
    const void *GPUI_BUFFER_NULLABLE bytes, size_t length,
    GPUIBufferRelease GPUI_BUFFER_NULLABLE release,
    void *GPUI_BUFFER_NULLABLE context);

// 零拷贝子视图 `[offset, offset + length)`，持有原缓冲区的一份引用。越界或内存
// 不足返回 NULL。
GPUIBuffer *GPUI_BUFFER_NULLABLE gpui_buffer_slice(
    GPUIBuffer *GPUI_BUFFER_NONNULL buffer, size_t offset, size_t length);

// 增加一份引用并返回同一个指针；NULL 什么也不做。
GPUIBuffer *GPUI_BUFFER_NULLABLE
gpui_buffer_retain(GPUIBuffer *GPUI_BUFFER_NULLABLE buffer);

// 放掉一份引用；NULL 什么也不做。
void gpui_buffer_release(GPUIBuffer *GPUI_BUFFER_NULLABLE buffer);

size_t gpui_buffer_length(const GPUIBuffer *GPUI_BUFFER_NONNULL buffer);

// 内容起始地址，只读，无对齐保证，持有引用期间有效；空缓冲区也返回有效地址。
const void *GPUI_BUFFER_NONNULL
gpui_buffer_bytes(const GPUIBuffer *GPUI_BUFFER_NONNULL buffer);

// 局部复制 `[offset, offset + length)` 到 `dst`；越界返回 false 且不写 `dst`。
bool gpui_buffer_copy_range(const GPUIBuffer *GPUI_BUFFER_NONNULL buffer,
                            size_t offset, void *GPUI_BUFFER_NULLABLE dst,
                            size_t length);

#ifdef __cplusplus
}
#endif

#endif
