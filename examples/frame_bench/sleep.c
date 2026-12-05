#include <stdint.h>
#include <unistd.h>

// 让出 CPU 睡一会儿，模拟两帧之间等待刷新。
void gpui_frame_bench_sleep_us(int32_t us) { usleep((useconds_t)us); }
