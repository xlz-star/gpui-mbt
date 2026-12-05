#ifndef GPUI_MBT_BACKGROUND_H
#define GPUI_MBT_BACKGROUND_H

// 后台任务的 C 接口，给其他包的 C 代码创建任务、读取结果用。
//
// 工作线程上只执行 `run`：它必须是纯 C 代码，不能调用 MoonBit 函数，也不能读写
// MoonBit 对象（MoonBit 的引用计数不是原子操作）。输入在创建任务时复制进 C
// 内存，结果写进 `data`，主线程取回任务后再转成 MoonBit 对象。

// 新建任务，返回 MoonBit 的 `@background.Job` 对象。只能在主线程上调用。
//
// `destroy` 释放 `data`：任务对象被 MoonBit 释放、任务被取消、或结果被丢弃时
// 调用，可能在主线程，也可能在工作线程上，所以同样只能是纯 C 代码。
void *gpui_bg_job_new(void (*run)(void *data), void (*destroy)(void *data),
                      void *data);

// `gpui_bg_job_new` 返回的、或 `Executor` 交回的任务对象的 `data`。任务已经
// 提交、还没交回时返回 NULL。只能在主线程上调用。
void *gpui_bg_job_data(void *job);

// 登记有任务完成时唤醒主线程事件循环的函数，在工作线程上调用，只能是纯 C 函数。
void gpui_bg_set_waker(void (*waker)(void));

#endif
