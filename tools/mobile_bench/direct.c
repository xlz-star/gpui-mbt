#include "GPUIBufferMoonBit.h"
#include <time.h>
#ifdef __OHOS__
#include <hilog/log.h>
#else
#include <android/log.h>
#endif

int64_t bench_now(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return (int64_t)t.tv_sec * 1000000000 + t.tv_nsec;
}

int32_t bench_c_increment(int32_t value) { return value + 1; }
int64_t bench_length(gpui_buffer_object_t source) {
  return (int64_t)gpui_buffer_length(gpui_buffer_unwrap(source));
}

// 测量结果只含 ASCII，格式化和记录均在计时区间以外。
void bench_log(moonbit_string_t line) {
  char text[256];
  size_t n = Moonbit_array_length(line);
  if (n >= sizeof(text)) n = sizeof(text) - 1;
  for (size_t i = 0; i < n; ++i) text[i] = (char)line[i];
  text[n] = 0;
#ifdef __OHOS__
  OH_LOG_Print(LOG_APP, LOG_INFO, 0, "GPUIBench", "%{public}s", text);
#else
  __android_log_write(ANDROID_LOG_INFO, "GPUIBench", text);
#endif
}
