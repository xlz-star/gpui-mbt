///|
// Port target: winit-reference/winit-appkit/src/observer.rs

///|
const MAIN_RUN_LOOP_ACTIVITY_BEFORE_WAITING : Int32 = 1

///|
const MAIN_RUN_LOOP_ACTIVITY_AFTER_WAITING : Int32 = 2

///|
const MAIN_RUN_LOOP_CALLBACK_BEFORE_WAITING : Int32 = 3

///|
const MAIN_RUN_LOOP_CALLBACK_AFTER_WAITING : Int32 = 4

///|
const MAIN_RUN_LOOP_ORDER_LOWEST : Int32 = 2147483647

///|
const MAIN_RUN_LOOP_ORDER_HIGHEST : Int32 = -2147483647 - 1

///|
fn create_main_run_loop_observer(
  activity_kind : Int32,
  callback_kind : Int32,
  order : Int32,
) -> MainRunLoopObserver {
  native_main_run_loop_add_observer(
    fn(callback, kind) { callback(kind) },
    native_callback_lifecycle,
    activity_kind,
    callback_kind,
    order,
  )
}

///|
fn create_before_waiting_observer() -> MainRunLoopObserver {
  create_main_run_loop_observer(
    MAIN_RUN_LOOP_ACTIVITY_BEFORE_WAITING,
    MAIN_RUN_LOOP_CALLBACK_BEFORE_WAITING,
    MAIN_RUN_LOOP_ORDER_LOWEST,
  )
}

///|
fn create_after_waiting_observer() -> MainRunLoopObserver {
  create_main_run_loop_observer(
    MAIN_RUN_LOOP_ACTIVITY_AFTER_WAITING,
    MAIN_RUN_LOOP_CALLBACK_AFTER_WAITING,
    MAIN_RUN_LOOP_ORDER_HIGHEST,
  )
}

///|
fn native_main_run_loop_remove_observer(
  observer_handle : MainRunLoopObserver,
) -> Unit {
  appkit_main_run_loop_remove_observer(observer_handle)
}

///|
fn release_main_run_loop_observer(
  observer_handle : MainRunLoopObserver?,
) -> Unit {
  match observer_handle {
    Some(observer_handle) =>
      native_main_run_loop_remove_observer(observer_handle)
    None => ()
  }
}

///|
priv struct EventLoopWaker {
  mut next_fire_date_ms : Int64?
}

///|
fn EventLoopWaker::EventLoopWaker() -> EventLoopWaker {
  { next_fire_date_ms: None, }
}

///|
// Port target: observer.rs::EventLoopWaker::{stop, start_at}. A date arms the
// CFRunLoopTimer (native_appkit_observers.m), which wakes the main run loop
// once it is reached; `None` disarms it.
fn EventLoopWaker::update_next_fire_date(
  self : EventLoopWaker,
  next_fire_date_ms : Int64?,
) -> Unit {
  if self.next_fire_date_ms != next_fire_date_ms {
    self.next_fire_date_ms = next_fire_date_ms
    match next_fire_date_ms {
      Some(ms) => native_event_loop_waker_set_fire_date(ms.to_double() / 1000.0)
      None => native_event_loop_waker_disarm()
    }
  }
}

///|
fn EventLoopWaker::stop(self : EventLoopWaker) -> Unit {
  self.update_next_fire_date(None)
}

///|
// Port target: observer.rs::wakeup_main_loop
fn wakeup_main_loop() -> Unit {
  native_event_loop_wake_up()
}

///|
fn EventLoopWaker::start(self : EventLoopWaker) -> Unit {
  let now = runtime_now_ms()
  if self.next_fire_date_ms != Some(now) {
    self.next_fire_date_ms = Some(now)
    wakeup_main_loop()
  }
}

///|
fn EventLoopWaker::start_at(self : EventLoopWaker, instant_ms : Int64?) -> Unit {
  let now = runtime_now_ms()
  match instant_ms {
    Some(instant_ms) if now >= instant_ms => self.start()
    Some(instant_ms) => self.update_next_fire_date(Some(instant_ms))
    None => self.stop()
  }
}
