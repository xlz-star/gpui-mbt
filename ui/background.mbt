///|
/// 后台任务的句柄，用来取消任务。
pub struct BackgroundTask {
  priv app : App
  priv id : @background.TaskId
}

///|
/// 取消任务：任务被丢弃，回调不会调用。已经交付的任务不受影响。
pub fn BackgroundTask::cancel(self : BackgroundTask) -> Unit {
  if self.app.background_callbacks.contains(self.id) &&
    self.app.background is Some(executor) {
    self.app.background_callbacks.remove(self.id)
    executor.cancel(self.id)
  }
}

///|
/// 还没交付：排队中、执行中，或已完成但回调还没调用。
pub fn BackgroundTask::is_pending(self : BackgroundTask) -> Bool {
  self.app.background_callbacks.contains(self.id)
}

///|
/// 把 `job` 交给后台线程执行，完成后在主线程的一次更新中调用
/// `on_done(job, app)`，用创建任务的包提供的函数取结果（例如 `@image.take`）。
///
/// 任务由 C 代码创建，工作线程上不执行 MoonBit 代码，见 `@background.Job`。
/// 窗口程序里由平台层在事件循环空闲前交付；离屏渲染和测试里用
/// `wait_background` 等待。
pub fn App::spawn_background(
  self : App,
  job : @background.Job,
  on_done : (@background.Job, App) -> Unit,
) -> BackgroundTask {
  let executor = match self.background {
    Some(executor) => executor
    None => {
      let executor = @background.Executor::new()
      self.background = Some(executor)
      executor
    }
  }
  let id = executor.spawn(job)
  self.background_callbacks.set(id, on_done)
  { app: self, id, }
}

///|
/// 同 `App::spawn_background`，回调在本实体的更新中调用；实体已经释放时
/// 丢弃结果。
pub fn[T] Context::spawn_background(
  self : Context[T],
  job : @background.Job,
  on_done : (T, @background.Job, Context[T]) -> Unit,
) -> BackgroundTask {
  let this = self.weak_entity()
  self.app.spawn_background(job, (job, app) => {
    if this.upgrade() is Some(this) {
      this.update(app, (state, cx) => on_done(state, job, cx))
    }
  })
}

///|
fn App::deliver_background(
  self : App,
  id : @background.TaskId,
  job : @background.Job,
) -> Bool {
  guard self.background_callbacks.get(id) is Some(on_done) else { return false }
  self.background_callbacks.remove(id)
  self.update(() => on_done(job, self))
  true
}

///|
/// 把已经完成的后台任务交给回调，返回交付了几个。不等待；平台层在事件循环
/// 空闲前调用。
pub fn App::poll_background(self : App) -> Int32 {
  guard self.background is Some(executor) else { return 0 }
  let mut delivered = 0
  while executor.try_next() is Some((id, job)) {
    if self.deliver_background(id, job) {
      delivered += 1
    }
  }
  delivered
}

///|
/// 等所有后台任务完成并交付，回调里新提交的任务也会等。会阻塞调用线程：
/// 离屏渲染和测试用，窗口程序里用 `poll_background`。
pub fn App::wait_background(self : App) -> Unit {
  guard self.background is Some(executor) else { return }
  while executor.wait_next() is Some((id, job)) {
    self.deliver_background(id, job) |> ignore
  }
}
