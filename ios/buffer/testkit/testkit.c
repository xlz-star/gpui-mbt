// ios/buffer 的测试辅助：从 C 一侧创建、读取缓冲区，模拟应用自己的 Direct.c，并在
// 工作线程上使用原生缓冲区。只被 ios/buffer 的测试引用，不进入产品构建。

#include <stdatomic.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include "../GPUIBufferMoonBit.h"

// 框架的 native 测试也在桌面运行。只需要可等待结束的工作线程和稀疏虚拟内存。
#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <process.h>
#define WORKER unsigned __stdcall
typedef HANDLE Worker;
static Worker start_worker(unsigned (__stdcall *fn)(void *), void *arg) {
  Worker thread = (HANDLE)_beginthreadex(NULL, 0, fn, arg, 0, NULL);
  if (!thread) abort();
  return thread;
}
static void join_worker(Worker thread) {
  if (WaitForSingleObject(thread, INFINITE) != WAIT_OBJECT_0) abort();
  CloseHandle(thread);
}
#else
#include <pthread.h>
#include <sys/mman.h>
#define WORKER void *
typedef pthread_t Worker;
static Worker start_worker(void *(*fn)(void *), void *arg) {
  Worker thread;
  if (pthread_create(&thread, NULL, fn, arg)) abort();
  return thread;
}
static void join_worker(Worker thread) {
  if (pthread_join(thread, NULL)) abort();
}
#ifndef MAP_ANONYMOUS
#define MAP_ANONYMOUS MAP_ANON
#endif
#endif

// ---- 外部内存与释放记录 ----

static atomic_int released_count;
static atomic_int released_elsewhere;  // 不在创建线程上释放的次数
static _Thread_local int creator;
static atomic_intptr_t last_address;

static uint8_t pattern(int64_t i, int32_t seed) {
  return (uint8_t)(seed + i * 7);
}

static void note_release(void) {
  atomic_fetch_add(&released_count, 1);
  if (!creator) {
    atomic_fetch_add(&released_elsewhere, 1);
  }
}

static void release_malloc(void *context, const void *bytes, size_t length) {
  (void)context;
  (void)length;
  free((void *)bytes);
  note_release();
}

static void release_mapping(void *context, const void *bytes, size_t length) {
  (void)context;
#ifdef _WIN32
  if (!VirtualFree((void *)bytes, 0, MEM_RELEASE)) abort();
#else
  if (munmap((void *)bytes, length)) abort();
#endif
  note_release();
}

MOONBIT_FFI_EXPORT gpui_buffer_object_t gpui_buffer_test_external(int32_t length,
                                                                  int32_t seed) {
  creator = 1;
  uint8_t *data = (uint8_t *)malloc(length > 0 ? (size_t)length : 1);
  for (int32_t i = 0; i < length; i++) {
    data[i] = pattern(i, seed);
  }
  atomic_store(&last_address, (intptr_t)data);
  return gpui_buffer_wrap(
      gpui_buffer_create_external(data, (size_t)length, release_malloc, NULL));
}

MOONBIT_FFI_EXPORT gpui_buffer_object_t gpui_buffer_test_huge(int64_t length,
                                                              int64_t marker) {
  creator = 1;
#ifdef _WIN32
  uint8_t *data = VirtualAlloc(NULL, (size_t)length, MEM_RESERVE, PAGE_READWRITE);
  if (!data || !VirtualAlloc(data + marker - 2, 16, MEM_COMMIT, PAGE_READWRITE) ||
      !VirtualAlloc(data + length - 4, 4, MEM_COMMIT, PAGE_READWRITE)) abort();
#else
  uint8_t *data = (uint8_t *)mmap(NULL, (size_t)length, PROT_READ | PROT_WRITE,
                                  MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
  if (data == MAP_FAILED) {
    abort();
  }
#endif
  for (int i = 0; i < 8; i++) {
    data[marker + i] = (uint8_t)(i + 1);
  }
  return gpui_buffer_wrap(
      gpui_buffer_create_external(data, (size_t)length, release_mapping, NULL));
}

static const uint8_t static_bytes[6] = {10, 20, 30, 40, 50, 60};

MOONBIT_FFI_EXPORT gpui_buffer_object_t gpui_buffer_test_static(void) {
  return gpui_buffer_wrap(
      gpui_buffer_create_external(static_bytes, sizeof(static_bytes), NULL, NULL));
}

MOONBIT_FFI_EXPORT gpui_buffer_object_t gpui_buffer_test_external_empty(void) {
  creator = 1;
  return gpui_buffer_wrap(
      gpui_buffer_create_external(NULL, 0, release_malloc, NULL));
}

MOONBIT_FFI_EXPORT int32_t gpui_buffer_test_released(void) {
  return atomic_load(&released_count);
}

MOONBIT_FFI_EXPORT int32_t gpui_buffer_test_released_elsewhere(void) {
  return atomic_load(&released_elsewhere);
}

MOONBIT_FFI_EXPORT int64_t gpui_buffer_test_last_address(void) {
  return (int64_t)atomic_load(&last_address);
}

// ---- 模拟应用的 Direct.c ----

static int64_t sum_bytes(GPUIBuffer *buffer) {
  const uint8_t *p = (const uint8_t *)gpui_buffer_bytes(buffer);
  int64_t sum = 0;
  for (size_t i = 0; i < gpui_buffer_length(buffer); i++) {
    sum += p[i];
  }
  return sum;
}

// `#borrow` 参数：借用，不 decref。
MOONBIT_FFI_EXPORT int64_t gpui_buffer_test_address(gpui_buffer_object_t buffer) {
  return (int64_t)(intptr_t)gpui_buffer_bytes(gpui_buffer_unwrap(buffer));
}

MOONBIT_FFI_EXPORT int64_t gpui_buffer_test_sum(gpui_buffer_object_t buffer) {
  return sum_bytes(gpui_buffer_unwrap(buffer));
}

MOONBIT_FFI_EXPORT gpui_buffer_object_t gpui_buffer_test_share(gpui_buffer_object_t buffer) {
  return gpui_buffer_wrap(gpui_buffer_unwrap_retain(buffer));
}

// `#owned` 参数归被调用方所有，转手返回即把所有权还给 MoonBit。
MOONBIT_FFI_EXPORT gpui_buffer_object_t gpui_buffer_test_pass_through(
    gpui_buffer_object_t buffer) {
  return buffer;
}

MOONBIT_FFI_EXPORT gpui_buffer_object_t gpui_buffer_test_produce(void) {
  return gpui_buffer_wrap(gpui_buffer_create_copy("abc", 3));
}

// ---- 工作线程 ----

typedef struct {
  GPUIBuffer *buffer;
  int64_t sum;
} reader;

static WORKER reader_main(void *arg) {
  reader *r = (reader *)arg;
  r->sum = sum_bytes(r->buffer);
  gpui_buffer_release(r->buffer);  // 最后一份引用可能就在这里释放
  return 0;
}

// 在 MoonBit 放掉所有句柄之后，才让工作线程读取并释放唯一的原生引用。
MOONBIT_FFI_EXPORT int64_t gpui_buffer_test_reader_start(gpui_buffer_object_t buffer) {
  return (int64_t)(intptr_t)gpui_buffer_unwrap_retain(buffer);
}

MOONBIT_FFI_EXPORT int64_t gpui_buffer_test_reader_finish(int64_t token) {
  reader r = {(GPUIBuffer *)(intptr_t)token, 0};
  join_worker(start_worker(reader_main, &r));
  return r.sum;
}

typedef struct {
  GPUIBuffer *buffer;
  size_t length;
} producer;

static WORKER producer_main(void *arg) {
  producer *p = (producer *)arg;
  void *writable = NULL;
  p->buffer = gpui_buffer_create_uninitialized(p->length, &writable);
  for (size_t i = 0; i < p->length; i++) {
    ((uint8_t *)writable)[i] = pattern((int64_t)i, 1);
  }
  return 0;
}

// 工作线程写出缓冲区，主线程取回后包成 MoonBit 对象。
MOONBIT_FFI_EXPORT gpui_buffer_object_t gpui_buffer_test_produce_in_thread(int32_t length) {
  producer p = {NULL, (size_t)length};
  join_worker(start_worker(producer_main, &p));
  return gpui_buffer_wrap(p.buffer);
}

typedef struct {
  GPUIBuffer *buffer;
  int iterations;
  int bad;
} stress;

static WORKER stress_main(void *arg) {
  stress *s = (stress *)arg;
  const uint8_t *base = (const uint8_t *)gpui_buffer_bytes(s->buffer);
  for (int i = 0; i < s->iterations; i++) {
    GPUIBuffer *held = gpui_buffer_retain(s->buffer);
    size_t offset = (size_t)(i % 16);
    GPUIBuffer *slice = gpui_buffer_slice(held, offset, 8);
    GPUIBuffer *again = slice ? gpui_buffer_slice(slice, 1, 4) : NULL;
    if (again == NULL ||
        gpui_buffer_bytes(again) != (const void *)(base + offset + 1)) {
      s->bad++;
    }
    gpui_buffer_release(again);
    gpui_buffer_release(slice);
    gpui_buffer_release(held);
  }
  return 0;
}

// 多线程并发 retain / 切片 / release；返回出错次数。引用计数不平衡会在随后的
// 释放回调计数里暴露（多释放或漏释放）。
MOONBIT_FFI_EXPORT int32_t gpui_buffer_test_stress(gpui_buffer_object_t buffer,
                                                   int32_t threads,
                                                   int32_t iterations) {
  GPUIBuffer *native = gpui_buffer_unwrap_retain(buffer);
  stress *jobs = (stress *)calloc((size_t)threads, sizeof(stress));
  Worker *ids = (Worker *)calloc((size_t)threads, sizeof(Worker));
  for (int i = 0; i < threads; i++) {
    jobs[i].buffer = native;
    jobs[i].iterations = iterations;
    ids[i] = start_worker(stress_main, &jobs[i]);
  }
  int32_t bad = 0;
  for (int i = 0; i < threads; i++) {
    join_worker(ids[i]);
    bad += jobs[i].bad;
  }
  free(jobs);
  free(ids);
  gpui_buffer_release(native);
  return bad;
}

// ---- 纯 C 的边界检查：返回 0 表示全部通过，否则是第一个失败检查的编号 ----

static int c_released;
static const void *c_released_bytes;
static size_t c_released_length;
static void *c_released_context;

static void c_release(void *context, const void *bytes, size_t length) {
  c_released++;
  c_released_context = context;
  c_released_bytes = bytes;
  c_released_length = length;
}

#define CHECK(n, condition) \
  do {                      \
    if (!(condition)) {     \
      return (n);           \
    }                       \
  } while (0)

MOONBIT_FFI_EXPORT int32_t gpui_buffer_test_c_boundaries(void) {
  // 空缓冲区。
  GPUIBuffer *empty = gpui_buffer_create_copy(NULL, 0);
  CHECK(1, empty != NULL && gpui_buffer_length(empty) == 0);
  CHECK(2, gpui_buffer_bytes(empty) != NULL);
  CHECK(3, gpui_buffer_copy_range(empty, 0, NULL, 0));
  CHECK(4, !gpui_buffer_copy_range(empty, 1, NULL, 0));
  gpui_buffer_release(empty);
  CHECK(5, gpui_buffer_create_copy(NULL, 3) == NULL);

  // 复制范围的边界和溢出，失败时不写 dst。
  GPUIBuffer *abc = gpui_buffer_create_copy("abc", 3);
  CHECK(6, abc != NULL && gpui_buffer_length(abc) == 3);
  CHECK(7, ((uintptr_t)gpui_buffer_bytes(abc) % 16) == 0);
  char dst[4];
  memset(dst, 0x55, sizeof(dst));
  CHECK(8, gpui_buffer_copy_range(abc, 0, dst, 3) && memcmp(dst, "abc", 3) == 0);
  CHECK(9, gpui_buffer_copy_range(abc, 3, NULL, 0));
  CHECK(10, gpui_buffer_copy_range(abc, 1, dst, 2) && memcmp(dst, "bc", 2) == 0);
  memset(dst, 0x55, sizeof(dst));
  CHECK(11, !gpui_buffer_copy_range(abc, 0, dst, 4));
  CHECK(12, !gpui_buffer_copy_range(abc, 1, dst, SIZE_MAX));
  CHECK(13, !gpui_buffer_copy_range(abc, SIZE_MAX, dst, 1));
  CHECK(14, !gpui_buffer_copy_range(abc, SIZE_MAX, dst, 0));
  CHECK(15, !gpui_buffer_copy_range(abc, 4, dst, 0));
  CHECK(16, dst[0] == 0x55 && dst[3] == 0x55);

  // 切片边界和溢出。
  CHECK(17, gpui_buffer_slice(abc, 4, 0) == NULL);
  CHECK(18, gpui_buffer_slice(abc, 0, 4) == NULL);
  CHECK(19, gpui_buffer_slice(abc, SIZE_MAX, 2) == NULL);
  CHECK(20, gpui_buffer_slice(abc, 1, SIZE_MAX) == NULL);
  CHECK(21, gpui_buffer_slice(abc, 2, SIZE_MAX - 1) == NULL);
  GPUIBuffer *end = gpui_buffer_slice(abc, 3, 0);
  CHECK(22, end != NULL && gpui_buffer_length(end) == 0 && gpui_buffer_bytes(end) != NULL);
  gpui_buffer_release(end);
  GPUIBuffer *whole = gpui_buffer_slice(abc, 0, 3);
  CHECK(23, whole == abc);  // 覆盖整个缓冲区：同一个缓冲区，多一份引用
  gpui_buffer_release(whole);
  gpui_buffer_release(abc);

  // 外部内存：接管、只释放一次、参数原样交还；切片链条保持原内存。
  c_released = 0;
  int marker;
  static const uint8_t ext[4] = {1, 2, 3, 4};
  GPUIBuffer *external = gpui_buffer_create_external(ext, 4, c_release, &marker);
  CHECK(24, external != NULL && gpui_buffer_bytes(external) == ext && c_released == 0);
  GPUIBuffer *s1 = gpui_buffer_slice(external, 1, 3);
  GPUIBuffer *s2 = gpui_buffer_slice(s1, 1, 1);
  CHECK(25, s1 != NULL && s2 != NULL && gpui_buffer_bytes(s2) == ext + 2);
  gpui_buffer_release(external);
  gpui_buffer_release(s1);
  CHECK(26, c_released == 0 && ((const uint8_t *)gpui_buffer_bytes(s2))[0] == 3);
  gpui_buffer_release(s2);
  CHECK(27, c_released == 1 && c_released_context == &marker &&
                c_released_bytes == ext && c_released_length == 4);

  // 创建失败也已接管：先交还再返回 NULL。
  c_released = 0;
  CHECK(28, gpui_buffer_create_external(NULL, 4, c_release, &marker) == NULL);
  CHECK(29, c_released == 1 && c_released_context == &marker &&
                c_released_bytes == NULL && c_released_length == 4);
  c_released = 0;
  GPUIBuffer *null_empty = gpui_buffer_create_external(NULL, 0, c_release, &marker);
  CHECK(30, null_empty != NULL && gpui_buffer_length(null_empty) == 0 &&
                gpui_buffer_bytes(null_empty) != NULL);
  gpui_buffer_release(null_empty);
  CHECK(31, c_released == 1 && c_released_bytes == NULL && c_released_length == 0);
  GPUIBuffer *forever = gpui_buffer_create_external(ext, 4, NULL, NULL);
  CHECK(32, forever != NULL && gpui_buffer_bytes(forever) == ext);
  gpui_buffer_release(forever);

  // 可写缓冲区和内存不足。
  void *writable = (void *)0x1;
  GPUIBuffer *fresh = gpui_buffer_create_uninitialized(5, &writable);
  CHECK(33, fresh != NULL && writable == gpui_buffer_bytes(fresh) &&
                gpui_buffer_length(fresh) == 5);
  gpui_buffer_release(fresh);
  writable = (void *)0x1;
  CHECK(34, gpui_buffer_create_uninitialized(SIZE_MAX, &writable) == NULL &&
                writable == (void *)0x1);
  CHECK(35, gpui_buffer_create_copy("x", SIZE_MAX - 1) == NULL);

  // NULL 安全。
  CHECK(36, gpui_buffer_retain(NULL) == NULL);
  gpui_buffer_release(NULL);
  return 0;
}
