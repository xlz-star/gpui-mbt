#include <stdint.h>

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>

#ifndef CREATE_WAITABLE_TIMER_HIGH_RESOLUTION
#define CREATE_WAITABLE_TIMER_HIGH_RESOLUTION 0x00000002
#endif

// Sleep 的精度是系统时钟节拍（默认约 15.6 ms），8 ms 的等待会睡成 16 ms，帧率
// 就测偏了。优先用高精度定时器（Windows 10 1803 起），建不出来时退回 Sleep。
// 只在主线程调用，定时器句柄不加锁。
void gpui_frame_bench_sleep_us(int32_t us) {
  static HANDLE timer = NULL;
  static int tried = 0;
  if (us <= 0) {
    return;
  }
  if (!tried) {
    tried = 1;
    timer = CreateWaitableTimerExW(NULL, NULL,
                                   CREATE_WAITABLE_TIMER_HIGH_RESOLUTION,
                                   TIMER_ALL_ACCESS);
  }
  if (timer != NULL) {
    // 负数是相对时间，单位 100 ns
    LARGE_INTEGER due;
    due.QuadPart = -(LONGLONG)us * 10;
    if (SetWaitableTimer(timer, &due, 0, NULL, NULL, FALSE)) {
      WaitForSingleObject(timer, INFINITE);
      return;
    }
  }
  Sleep((DWORD)(((int64_t)us + 999) / 1000));
}

#else

#include <unistd.h>

// 让出 CPU 睡一会儿，模拟两帧之间等待刷新。
void gpui_frame_bench_sleep_us(int32_t us) { usleep((useconds_t)us); }

#endif
