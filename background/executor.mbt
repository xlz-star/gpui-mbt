///|
/// 后台任务。由其他包的 C 代码创建（`background.h` 的 `gpui_bg_job_new`），
/// 工作线程上只执行纯 C 函数，不执行任何 MoonBit 代码；结果写在任务自己的数据
/// 里，由创建它的包提供读取函数（例如 `@image.take`）。
///
/// 任务只能执行一次：提交给 `Executor` 或 `run_now` 之后不能再提交。
type Job

///|
#borrow(job)
extern "C" fn job_run_now(job : Job) = "gpui_bg_job_run_now"

///|
/// 在当前线程上立即执行任务，同步路径和测试用。
pub fn Job::run_now(self : Job) -> Unit {
  job_run_now(self)
}

///|
/// 结果通道在 C 端的句柄：MoonBit 释放它时丢弃排队中的任务和还没取走的结果。
priv type Channel

///|
extern "C" fn channel_new() -> Channel = "gpui_bg_channel_new"

///|
#borrow(channel, job)
extern "C" fn channel_submit(channel : Channel, job : Job) -> Int64 = "gpui_bg_submit"

///|
#borrow(channel)
extern "C" fn channel_cancel(channel : Channel, id : Int64) = "gpui_bg_cancel"

///|
#borrow(channel)
extern "C" fn channel_next(channel : Channel, block : Bool) -> Int64 = "gpui_bg_next"

///|
#borrow(channel)
extern "C" fn channel_take(channel : Channel) -> Job = "gpui_bg_take"

///|
#borrow(channel)
extern "C" fn channel_outstanding(channel : Channel) -> Int32 = "gpui_bg_outstanding"

///|
/// 后台任务的编号，在同一个 `Executor` 里唯一。
#derive(Eq, Hash, Debug)
pub struct TaskId(Int64)

///|
/// 后台执行器：把任务交给工作线程执行，在提交任务的线程上取回完成的任务。
///
/// 工作线程全进程共用（CPU 核数减一，最少 1 个、最多 4 个），第一次提交任务时
/// 启动；所有 `Executor` 的任务按提交顺序排队，多个任务同时执行，完成顺序不
/// 一定是提交顺序。每个 `Executor` 只能取回自己提交的任务。`Executor` 被释放时，
/// 它排队中的任务和还没取走的结果都被丢弃。
///
/// `Executor` 的方法只能在创建它的线程上调用。
struct Executor {
  channel : Channel
}

///|
pub fn Executor::new() -> Executor {
  { channel: channel_new(), }
}

///|
/// 提交任务，返回它的编号。之后 `job` 不能再提交或执行；任务完成后由
/// `try_next` / `wait_next` 交回。
pub fn Executor::spawn(self : Executor, job : Job) -> TaskId {
  TaskId(channel_submit(self.channel, job))
}

///|
/// 取消任务：还没开始的不再执行；正在执行的跑完后丢弃；已完成、还没取走的
/// 直接丢弃。对已经取走的任务没有效果。
pub fn Executor::cancel(self : Executor, task : TaskId) -> Unit {
  channel_cancel(self.channel, task.0)
}

///|
/// 取一个已完成的任务（按完成顺序），没有时返回 `None`，不等待。
pub fn Executor::try_next(self : Executor) -> (TaskId, Job)? {
  self.next(false)
}

///|
/// 取一个已完成的任务，还没有完成的就等待。没有未完成的任务时返回 `None`。
pub fn Executor::wait_next(self : Executor) -> (TaskId, Job)? {
  self.next(true)
}

///|
fn Executor::next(self : Executor, block : Bool) -> (TaskId, Job)? {
  let id = channel_next(self.channel, block)
  if id == 0L {
    None
  } else {
    Some((TaskId(id), channel_take(self.channel)))
  }
}

///|
/// 排队中和执行中、没有取消的任务数（不含已完成、还没取走的）。
pub fn Executor::outstanding(self : Executor) -> Int32 {
  channel_outstanding(self.channel)
}
