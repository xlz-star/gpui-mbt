#include "buffer/GPUIBufferMoonBit.h"
#include <stdlib.h>
#include <time.h>

int64_t bench_now(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW); }
int32_t bench_c_increment(int32_t value) { return value + 1; }
int64_t bench_length(gpui_buffer_object_t source) {
    return (int64_t)gpui_buffer_length(gpui_buffer_unwrap(source));
}

// 仅基准进程使用。退出后 simctl 把完整的测量日志交回脚本。
void bench_finish(void) { exit(0); }
