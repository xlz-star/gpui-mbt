// 原生只读缓冲区的实现（纯 C，不依赖 moonbit.h）。接口和线程约定见 GPUIBuffer.h。
//
// 一个缓冲区有三种来源，共用同一个结构：
//   拷贝：内容紧跟在结构体后面，一次分配，随结构体一起 free；
//   外部：引用别人的内存，最后一份引用释放时调用 `release`；
//   切片：指向最初缓冲区内容里的一段，持有对最初缓冲区的引用。
// 引用计数是原子的；创建之后结构体里除计数外的字段不再改变，读取不需要加锁，
// 也没有任何按帧或定时的工作。

#include <stdalign.h>
#include <stdatomic.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include "GPUIBuffer.h"

struct GPUIBuffer {
  atomic_size_t refs;
  const uint8_t *data;
  size_t length;
  GPUIBufferRelease release;
  void *context;
  // 切片持有的最初缓冲区（不是中间的切片）。其余来源为 NULL。
  GPUIBuffer *root;
  // 拷贝来源的内容。16 字节对齐，和 malloc 返回的地址一起保证内容也是 16 字节对齐。
  alignas(16) uint8_t inline_data[];
};

// 空缓冲区的内容地址：保证 `gpui_buffer_bytes` 不返回 NULL。
static const uint8_t gpui_buffer_empty_byte = 0;

static GPUIBuffer *gpui_buffer_alloc(size_t inline_length) {
  size_t header = offsetof(GPUIBuffer, inline_data);
  if (inline_length > SIZE_MAX - header) {
    return NULL;
  }
  GPUIBuffer *buffer = (GPUIBuffer *)malloc(header + inline_length);
  if (buffer == NULL) {
    return NULL;
  }
  atomic_init(&buffer->refs, 1);
  buffer->release = NULL;
  buffer->context = NULL;
  buffer->root = NULL;
  buffer->length = inline_length;
  buffer->data = inline_length == 0 ? &gpui_buffer_empty_byte : buffer->inline_data;
  return buffer;
}

GPUIBuffer *gpui_buffer_create_uninitialized(size_t length, void **writable) {
  GPUIBuffer *buffer = gpui_buffer_alloc(length);
  if (buffer != NULL) {
    *writable = buffer->inline_data;
  }
  return buffer;
}

GPUIBuffer *gpui_buffer_create_copy(const void *bytes, size_t length) {
  if (bytes == NULL && length != 0) {
    return NULL;
  }
  GPUIBuffer *buffer = gpui_buffer_alloc(length);
  if (buffer != NULL && length != 0) {
    memcpy(buffer->inline_data, bytes, length);
  }
  return buffer;
}

GPUIBuffer *gpui_buffer_create_external(const void *bytes, size_t length,
                                        GPUIBufferRelease release,
                                        void *context) {
  GPUIBuffer *buffer = NULL;
  if (bytes != NULL || length == 0) {
    buffer = gpui_buffer_alloc(0);
  }
  if (buffer == NULL) {
    // 已经接管了内存，失败时也要交还。
    if (release != NULL) {
      release(context, bytes, length);
    }
    return NULL;
  }
  buffer->data = bytes != NULL ? (const uint8_t *)bytes : &gpui_buffer_empty_byte;
  buffer->length = length;
  buffer->release = release;
  buffer->context = context;
  return buffer;
}

GPUIBuffer *gpui_buffer_slice(GPUIBuffer *buffer, size_t offset, size_t length) {
  if (offset > buffer->length || length > buffer->length - offset) {
    return NULL;
  }
  if (offset == 0 && length == buffer->length) {
    return gpui_buffer_retain(buffer);
  }
  GPUIBuffer *slice = gpui_buffer_alloc(0);
  if (slice == NULL) {
    return NULL;
  }
  GPUIBuffer *root = buffer->root != NULL ? buffer->root : buffer;
  slice->root = gpui_buffer_retain(root);
  slice->data = buffer->data + offset;
  slice->length = length;
  return slice;
}

GPUIBuffer *gpui_buffer_retain(GPUIBuffer *buffer) {
  if (buffer != NULL) {
    // 增加引用不需要同步：调用者已经持有一份，对象不会在此刻消失。
    atomic_fetch_add_explicit(&buffer->refs, 1, memory_order_relaxed);
  }
  return buffer;
}

void gpui_buffer_release(GPUIBuffer *buffer) {
  if (buffer == NULL) {
    return;
  }
  // release 序保证本线程对内容的读取先于释放；最后一个释放者用 acquire 栅栏
  // 看到其他线程此前的全部读写，才能安全 free 或交还内存。
  if (atomic_fetch_sub_explicit(&buffer->refs, 1, memory_order_release) != 1) {
    return;
  }
  atomic_thread_fence(memory_order_acquire);
  // 先取出字段再 free，回调里不会看到半释放的结构体。
  GPUIBufferRelease release = buffer->release;
  void *context = buffer->context;
  const uint8_t *data = buffer->data;
  size_t length = buffer->length;
  GPUIBuffer *root = buffer->root;
  free(buffer);
  if (release != NULL) {
    // 空缓冲区的内容地址是内部占位，交还时还原成创建时传入的 NULL。
    release(context, data == &gpui_buffer_empty_byte ? NULL : data, length);
  }
  gpui_buffer_release(root);
}

size_t gpui_buffer_length(const GPUIBuffer *buffer) { return buffer->length; }

const void *gpui_buffer_bytes(const GPUIBuffer *buffer) { return buffer->data; }

bool gpui_buffer_copy_range(const GPUIBuffer *buffer, size_t offset, void *dst,
                            size_t length) {
  if (offset > buffer->length || length > buffer->length - offset) {
    return false;
  }
  if (length != 0) {
    memcpy(dst, buffer->data + offset, length);
  }
  return true;
}
