// 焦点陷阱（移植自 gpui-kit 的 `focus_trap`）：对话框、侧边栏这类浮层里，
// Tab / Shift-Tab 只在它里面的停靠点之间循环，焦点出不去。
//
// 陷阱是键盘分发树里的一个节点（`DispatchNode::trap`），所以放在缓存视图里、
// 里面有推迟绘制的元素（下拉菜单）都照常工作：谁在陷阱里，看分发树的祖先关系，
// 不看绘制顺序。焦点所在的最内层陷阱接管 Tab，嵌套时里层优先。
//
// 出现和消失在每帧末判断：
//
// - 新出现的陷阱记下当时的焦点，然后把焦点移进去（给了初始焦点句柄就用它，
//   否则是第一个停靠点，一个都没有就是容器自己）；焦点已经在里面时不抢。
// - 消失的陷阱，如果焦点在它里面，就把焦点还给出现时记下的那个元素；那个元素
//   已经不在了、或者出现时没有焦点，就取消焦点（否则焦点会停在已经消失的元素上）。

///|
/// 焦点陷阱的设置，挂在容器的键盘分发节点上，见 `Div::focus_trap`。
priv struct FocusTrap {
  /// 容器自己的焦点句柄：分发节点靠它认出陷阱
  handle : FocusHandle
  /// 出现时优先获得焦点的句柄
  initial : FocusHandle?
  auto_focus : Bool
  restore_focus : Bool
}

///|
/// 跨帧记着的陷阱，按容器的焦点句柄编号。
priv struct TrapRecord {
  trap : FocusTrap
  /// 出现时的焦点；消失时还回去
  previous : Int32?
  /// 上一帧陷阱里（含容器自己）所有可获得焦点的元素的句柄编号
  members : @hashset.HashSet[Int32]
  /// 出现在第几帧，几个陷阱一起消失时，后出现的先还原
  since : Int32
  /// 出现时它在分发树里是第几个陷阱，同一帧出现的里层的在后
  order : Int32
}

///|
/// 把容器设为焦点陷阱：焦点在容器里时，Tab / Shift-Tab 只在里面的停靠点
/// （`FocusHandle::tab_stop`）之间循环，不会移到外面。容器用 `handle` 获得
/// 焦点（相当于对它调用 `track_focus(handle)`），所以它自己的 `track_focus`
/// 会被替换。
///
/// - 陷阱出现的那一帧结束时，把焦点移进去：`initial_focus` 在陷阱里时用它，
///   否则是第一个停靠点，一个都没有就是容器自己；焦点已经在里面时不动。
///   `auto_focus` 为 `false` 时不移。
/// - 陷阱消失的那一帧结束时，如果焦点在它里面，就把焦点还给出现时的那个
///   元素（它已经不在了或者当时没有焦点则取消焦点）。`restore_focus` 为
///   `false` 时不还。
/// - 里面没有停靠点时，Tab 把焦点留在容器上。
/// - 嵌套时，焦点所在的最内层陷阱接管 Tab。焦点在所有陷阱之外时，陷阱不
///   拦截 Tab。
/// - 容器里推迟绘制的元素（`deferred`）算在里面。
///
/// `handle` 要跨帧保持不变（存在视图里，或用 `Window::use_focus_handle`）：
/// 陷阱靠它认出自己，每帧新建的句柄会让陷阱每帧都当成新出现的。
pub fn Div::focus_trap(
  self : Div,
  handle : FocusHandle,
  initial_focus? : FocusHandle,
  auto_focus~ : Bool = true,
  restore_focus~ : Bool = true,
) -> Div {
  self.interactivity.focus = Some(handle)
  self.interactivity.focus_trap = Some({
    handle,
    initial: initial_focus,
    auto_focus,
    restore_focus,
  })
  self
}

///|
/// `node` 是 `ancestor` 本身或它的后代。
fn Window::node_within(self : Window, node : Int32, ancestor : Int32) -> Bool {
  let mut current = node
  while current >= 0 {
    if current == ancestor {
      return true
    }
    current = self.dispatch_nodes[current].parent
  }
  false
}

///|
/// 键盘分发树里带焦点句柄 `id` 的节点。
fn Window::focus_node(self : Window, id : Int32) -> Int32? {
  for i, node in self.dispatch_nodes {
    if node.focus_id == Some(id) {
      return Some(i)
    }
  }
  None
}

///|
/// 分发节点 `node` 里（含它自己）所有可获得焦点的元素的句柄编号。
fn Window::focus_ids_within(
  self : Window,
  node : Int32,
) -> @hashset.HashSet[Int32] {
  let ids = @hashset.HashSet([])
  for i, other in self.dispatch_nodes {
    if other.focus_id is Some(id) && self.node_within(i, node) {
      ids.insert(id)
    }
  }
  ids
}

///|
/// 焦点所在的最内层焦点陷阱的分发节点；焦点不在任何陷阱里时为 `None`。
fn Window::active_trap_node(self : Window) -> Int32? {
  guard self.focused is Some(_) else { return None }
  for node in self.focus_path() {
    if self.dispatch_nodes[node].trap is Some(_) {
      return Some(node)
    }
  }
  None
}

///|
/// 焦点所在的最内层焦点陷阱的容器句柄（按上一帧的分发树）；焦点不在任何
/// 陷阱里时为 `None`。Tab 在它里面循环。
pub fn Window::active_focus_trap(self : Window) -> FocusHandle? {
  match self.active_trap_node() {
    Some(node) => self.dispatch_nodes[node].trap.map(trap => trap.handle)
    None => None
  }
}

///|
/// 陷阱 `node` 里的停靠点，按 Tab 顺序（含推迟绘制的元素里的）。
fn Window::trap_tab_stops(self : Window, node : Int32) -> Array[Int32] {
  let members = self.focus_ids_within(node)
  self.tab_stops.filter(id => members.contains(id))
}

///|
/// 陷阱出现时把焦点移进去：初始焦点句柄在陷阱里就用它，否则第一个停靠点，
/// 都没有就是容器自己。
fn Window::focus_into_trap(
  self : Window,
  node : Int32,
  trap : FocusTrap,
) -> Unit {
  let members = self.focus_ids_within(node)
  let target = match trap.initial {
    Some(initial) if members.contains(initial.id) => initial.id
    _ =>
      match self.tab_stops.search_by(id => members.contains(id)) {
        Some(i) => self.tab_stops[i]
        None => trap.handle.id
      }
  }
  self.focus(target)
}

///|
/// 每帧末对照上一帧登记的陷阱：新出现的把焦点移进去，消失的还原焦点，仍在的
/// 更新里面有哪些元素。
fn Window::update_focus_traps(self : Window) -> Unit {
  let present : Array[(Int32, Int32, FocusTrap)] = []
  for i, node in self.dispatch_nodes {
    if node.trap is Some(trap) && node.focus_id is Some(id) {
      present.push((i, id, trap))
    }
  }
  let previous = self.focus_traps
  if previous.is_empty() && present.is_empty() {
    return
  }
  // 消失的陷阱：判断焦点在不在里面要用同一个起点，还原的先后才不互相影响
  let focused = self.focused
  let vanished = []
  for id, record in previous {
    if !present.any(entry => entry.1 == id) {
      vanished.push(record)
    }
  }
  vanished.sort_by((a, b) => {
    if a.since != b.since {
      b.since.compare(a.since)
    } else {
      b.order.compare(a.order)
    }
  })
  for record in vanished {
    if record.trap.restore_focus &&
      focused is Some(id) &&
      record.members.contains(id) {
      match record.previous {
        Some(target) if self.focus_node(target) is Some(_) => self.focus(target)
        _ => self.blur()
      }
    }
  }
  let next = @hashmap.HashMap([])
  for order, entry in present {
    let (node, id, trap) = entry
    let members = self.focus_ids_within(node)
    match previous.get(id) {
      Some(record) => next.set(id, { ..record, trap, members, })
      None => {
        let inside = self.focused is Some(current) && members.contains(current)
        next.set(id, {
          trap,
          previous: if inside {
            None
          } else {
            self.focused
          },
          members,
          since: self.frame_count,
          order,
        })
        if trap.auto_focus && !inside {
          self.focus_into_trap(node, trap)
        }
      }
    }
  }
  self.focus_traps = next
}
