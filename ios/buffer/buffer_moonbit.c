// `@buffer.Buffer`：MoonBit 外部对象，载荷是一个持有一份引用的 `GPUIBuffer *`。
// 对象由 MoonBit 的非原子引用计数管理，只能在运行 MoonBit 的线程上使用。
// `gpui_buffer_mbt_*` 是 buffer.mbt 的 FFI 入口（`#borrow` 参数），范围已在
// MoonBit 一侧检查。

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#include "GPUIBufferMoonBit.h"

typedef struct {
  GPUIBuffer *buffer;
} gpui_buffer_payload;

static void gpui_buffer_object_finalize(void *payload) {
  gpui_buffer_release(((gpui_buffer_payload *)payload)->buffer);
}

static GPUIBuffer *gpui_buffer_get(gpui_buffer_object_t object) {
  return ((gpui_buffer_payload *)object)->buffer;
}

gpui_buffer_object_t gpui_buffer_wrap(GPUIBuffer *buffer) {
  if (buffer == NULL) {
    // 创建函数只在内存不足时返回 NULL，和 MoonBit 分配失败一样直接终止。
    fprintf(stderr, "gpui buffer: 内存不足\n");
    abort();
  }
  gpui_buffer_payload *payload = (gpui_buffer_payload *)moonbit_make_external_object(
      gpui_buffer_object_finalize, sizeof(gpui_buffer_payload));
  payload->buffer = buffer;
  return payload;
}

gpui_buffer_object_t gpui_buffer_wrap_retain(GPUIBuffer *buffer) {
  return gpui_buffer_wrap(gpui_buffer_retain(buffer));
}

GPUIBuffer *gpui_buffer_unwrap(gpui_buffer_object_t object) {
  return gpui_buffer_get(object);
}

GPUIBuffer *gpui_buffer_unwrap_retain(gpui_buffer_object_t object) {
  return gpui_buffer_retain(gpui_buffer_get(object));
}

MOONBIT_FFI_EXPORT gpui_buffer_object_t gpui_buffer_mbt_empty(void) {
  return gpui_buffer_wrap(gpui_buffer_create_copy(NULL, 0));
}

// 复制进原生内存：原生缓冲区可以跨线程，MoonBit 的 Bytes 不行。
MOONBIT_FFI_EXPORT gpui_buffer_object_t
gpui_buffer_mbt_from_bytes(moonbit_bytes_t bytes) {
  return gpui_buffer_wrap(
      gpui_buffer_create_copy(bytes, (size_t)Moonbit_array_length(bytes)));
}

MOONBIT_FFI_EXPORT int64_t gpui_buffer_mbt_length(gpui_buffer_object_t object) {
  return (int64_t)gpui_buffer_length(gpui_buffer_get(object));
}

MOONBIT_FFI_EXPORT moonbit_bytes_t gpui_buffer_mbt_read_bytes(
    gpui_buffer_object_t object, int64_t offset, int32_t length) {
  if (length == 0) {
    return moonbit_empty_int8_array;
  }
  moonbit_bytes_t out = moonbit_make_bytes_raw(length);
  gpui_buffer_copy_range(gpui_buffer_get(object), (size_t)offset, out,
                         (size_t)length);
  return out;
}

MOONBIT_FFI_EXPORT gpui_buffer_object_t gpui_buffer_mbt_slice(
    gpui_buffer_object_t object, int64_t offset, int64_t length) {
  return gpui_buffer_wrap(
      gpui_buffer_slice(gpui_buffer_get(object), (size_t)offset, (size_t)length));
}
