// 组合框的行为测试：根元素（对应 gpui-kit 的 base combobox）、状态的增删改查、单选和
// 多选的点选、键盘、搜索、清除按钮、自定义触发框和底部区域、移植自 gpui-kit 的测试。

// ---------------------------------------------------------------------------
// ComboboxRoot
// ---------------------------------------------------------------------------

///|
priv struct ComboRootHarness {
  mut open : Bool
  trigger : @ui.FocusHandle
  content : @ui.FocusHandle
  events : Array[String]
}

///|
impl @ui.Render for ComboRootHarness with fn render(self, _window, cx) {
  let entity = cx.entity()
  @kit.ComboboxRoot::new("combobox")
  .open(self.open)
  .focus_handle(self.trigger)
  .content_focus_handle(self.content)
  .on_confirm((_, _) => self.events.push("confirm"))
  .on_dismiss((_, _) => self.events.push("dismiss"))
  .on_open_change((open, _, app) => {
    self.events.push("close")
    entity.update(app, (this, cx) => {
      this.open = open
      cx.notify()
    })
  })
  .child(@ui.div().track_focus(self.content).size(20.0))
  |> @ui.IntoElement::into_any
}

///|
fn combo_root_rig() -> (@ui.App, @ui.Window, @ui.Entity[ComboRootHarness]) {
  let window = kit_window()
  let app = window.app()
  let harness = app.new_entity(cx => ComboRootHarness::{
    open: true,
    trigger: cx.focus_handle(),
    content: cx.focus_handle(),
    events: [],
  })
  window.set_root(harness)
  window.render_root(300.0, 200.0, 1.0) |> ignore
  harness.read(app).content.focus(window)
  window.refresh()
  window.render_root(300.0, 200.0, 1.0) |> ignore
  (app, window, harness)
}

///|
test "组合框根元素：Esc 先通知 dismiss 再请求关闭，并把焦点还给触发框" {
  let (app, window, harness) = combo_root_rig()
  key(window, "escape")
  assert_false(harness.read(app).open)
  assert_true(harness.read(app).trigger.is_focused(window))
  // 先 dismiss，调用方还能提交待定的值
  assert_eq(harness.read(app).events, ["dismiss", "close"])
}

///|
test "组合框根元素：打开时回车只确认，不关闭" {
  let (app, window, harness) = combo_root_rig()
  key(window, "enter")
  assert_true(harness.read(app).open)
  assert_eq(harness.read(app).events, ["confirm"])
}

///|
test "组合框根元素：没有空格绑定：空格不打开，也不确认" {
  let (app, window, harness) = combo_root_rig()
  key(window, "space")
  assert_true(harness.read(app).open)
  assert_eq(harness.read(app).events, [])
}

// ---------------------------------------------------------------------------
// 状态
// ---------------------------------------------------------------------------

///|
fn cmb_path(row : Int32) -> @kit.IndexPath {
  { section: 0, row, column: 0, }
}

///|
fn cmb_delegate(titles : Array[String]) -> @kit.SearchableListDelegate[String] {
  sel_items(titles)
}

///|
priv struct CmbRig {
  app : @ui.App
  window : @ui.Window
  combo : @ui.Entity[@kit.ComboboxState[String]]
  now : Ref[Double]
  events : Array[String]
}

///|
/// 窗口 300x400；组合框 200 宽，左上角在 (20, top)。
fn cmb_rig(
  delegate : @kit.SearchableListDelegate[String],
  selected~ : Array[@kit.IndexPath] = [],
  multiple~ : Bool = false,
  searchable~ : Bool = false,
  cleanable~ : Bool = false,
  disabled~ : Bool = false,
  top~ : Float = 20.0,
  configure~ : (@kit.Combobox[String]) -> @kit.Combobox[String] = c => c,
) -> CmbRig {
  let window = kit_window()
  let app = window.app()
  let now = Ref(0.0)
  app.set_clock(() => now.val)
  let combo = app.new_entity(cx => {
    @kit.ComboboxState::new(delegate, selected, window, cx)
    .multiple(multiple)
    .searchable(searchable)
  })
  let events : Array[String] = []
  combo
  .read(app)
  .events()
  .subscribe((event, _) => {
    match event {
      Change(values) => events.push("change " + values.join(","))
      Confirm(values) => events.push("confirm " + values.join(","))
    }
  })
  |> ignore
  window.set_root(
    app.new_entity(_ => SelHost::{
      build: () => {
        @ui.div()
        .w(300.0)
        .h(400.0)
        .px(20.0)
        .pt(top)
        .child(
          configure(
            @kit.Combobox::new(combo)
            .w(200.0)
            .cleanable(cleanable)
            .disabled(disabled)
            .placeholder("选几个"),
          ),
        )
        .into_any()
      },
    }),
  )
  let rig = { app, window, combo, now, events, }
  cmb_draw(rig)
  rig
}

///|
fn cmb_draw(rig : CmbRig) -> Unit {
  rig.window.render_root(300.0, 400.0, 1.0) |> ignore
  rig.window.render_root(300.0, 400.0, 1.0) |> ignore
}

///|
fn cmb_settle(rig : CmbRig) -> Unit {
  rig.now.val += 400.0
  rig.app.poll_background() |> ignore
  rig.window.refresh()
  cmb_draw(rig)
  rig.window.refresh()
  cmb_draw(rig)
}

///|
fn cmb_values(rig : CmbRig) -> Array[String] {
  rig.combo.read(rig.app).selected_values()
}

///|
fn cmb_open(rig : CmbRig) -> Bool {
  rig.combo.read(rig.app).is_open()
}

///|
/// 弹出面板的位置：宽 200、底色 popover 的最大那块。
fn cmb_panel(rig : CmbRig) -> @scene.Bounds? {
  let popover = @kit.Theme::global().colors.popover
  let mut found : @scene.Bounds? = None
  for q in rig.window.scene().quads() {
    let same = match q.background {
      Solid(c) =>
        c.r == popover.r && c.g == popover.g && c.b == popover.b && c.a > 0.99
      _ => false
    }
    if same && q.bounds.width == 200.0 && q.bounds.height > 40.0 {
      found = Some(q.bounds)
    }
  }
  found
}

///|
/// 点开菜单（点触发框）。
fn cmb_click_open(rig : CmbRig, top~ : Float = 20.0) -> Unit {
  click(rig.window, 100.0, top + 16.0)
  cmb_draw(rig)
  cmb_settle(rig)
}

///|
/// 点开着的菜单里的第 `row` 行（三行以上等高、没有搜索框和分区头时）。
fn cmb_click_row(rig : CmbRig, row : Int32, rows : Int32) -> Unit {
  match cmb_panel(rig) {
    Some(panel) => {
      let height = (panel.height - 8.0) / Float::from_int(rows)
      click(
        rig.window,
        100.0,
        panel.y + 4.0 + height * (Float::from_int(row) + 0.5),
      )
      cmb_draw(rig)
    }
    None => abort("没有弹出面板")
  }
}

///|
test "组合框：初始选中项把值和列表光标都定下来；多选的初始值" {
  let rig = cmb_rig(
    cmb_delegate(["React", "Vue", "Angular"]),
    selected=[cmb_path(1)],
    multiple=true,
    searchable=true,
  )
  let state = rig.combo.read(rig.app)
  assert_eq(state.list().read(rig.app).selected_index(), Some(cmb_path(1)))
  assert_eq(state.selected_values(), ["Vue"])
  assert_eq(state.selected_value(), Some("Vue"))
  assert_true(state.is_multiple())
}

///|
test "组合框：搜索筛选数据，set_query 设文字并筛选，首尾空白不影响文字" {
  let rig = cmb_rig(cmb_delegate(["Rust", "Go", "C++"]), searchable=true)
  let state = rig.combo.read(rig.app)
  let delegate = state.list().read(rig.app).delegate().delegate
  assert_eq((delegate.items_count)(0), 3)
  rig.combo.update(rig.app, (this, cx) => this.set_query(" Rust ", cx))
  assert_eq(state.query(rig.app), " Rust ")
  assert_eq((delegate.items_count)(0), 1)
}

///|
test "组合框：set_selected_values 按当前委托找位置，找不到的忽略；换数据后再设；清空" {
  let rig = cmb_rig(cmb_delegate(["React", "Vue", "Angular"]), multiple=true)
  let state = rig.combo.read(rig.app)
  rig.combo.update(rig.app, (this, cx) => {
    this.set_selected_values(["Vue", "Missing"], cx)
  })
  assert_eq(state.selected_values(), ["Vue"])
  assert_eq(state.selection().map(entry => entry.0), [cmb_path(1)])
  let snapshot = () => {
    state
    .list()
    .read(rig.app)
    .delegate()
    .selection_snapshot()
    .map(entry => entry.0)
  }
  assert_eq(snapshot(), [cmb_path(1)])
  rig.combo.update(rig.app, (this, cx) => {
    this.set_items(cmb_delegate(["Vue", "Rust", "Go"]), cx)
    this.set_selected_values(["Go", "Vue"], cx)
  })
  // 顺序按给的值
  assert_eq(state.selected_values(), ["Go", "Vue"])
  assert_eq(state.selection().map(entry => entry.0), [cmb_path(2), cmb_path(0)])
  assert_eq(snapshot(), [cmb_path(2), cmb_path(0)])
  rig.combo.update(rig.app, (this, cx) => this.set_selected_values([], cx))
  assert_true(state.selection().is_empty())
  assert_true(snapshot().is_empty())
}

///|
test "组合框：从外面给的值不受搜索词影响：搜索筛掉的值照样能选中" {
  let rig = cmb_rig(
    cmb_delegate(["React", "Vue", "Angular"]),
    multiple=true,
    searchable=true,
  )
  let state = rig.combo.read(rig.app)
  rig.combo.update(rig.app, (this, cx) => {
    this.set_selected_values(["React", "Vue"], cx)
  })
  state.list().update(rig.app, (list, cx) => list.set_query("Angular", cx))
  rig.combo.update(rig.app, (this, cx) => {
    this.set_selected_values(["React", "Vue", "Angular"], cx)
  })
  assert_eq(state.selected_values(), ["React", "Vue", "Angular"])
  // 搜索词清掉了，每个选中项都回到视图里
  assert_eq(state.selection().map(entry => entry.0), [
    cmb_path(0),
    cmb_path(1),
    cmb_path(2),
  ])
}

///|
test "组合框：set_selected_values 不发事件" {
  let rig = cmb_rig(cmb_delegate(["React", "Vue", "Angular"]), multiple=true)
  rig.combo.update(rig.app, (this, cx) => {
    this.set_selected_values(["React", "Vue"], cx)
  })
  assert_eq(rig.events, [])
}

///|
test "组合框：多选：加、去掉位置；单选模式下 add_selected_index 也是追加" {
  let rig = cmb_rig(cmb_delegate(["React", "Vue", "Angular"]), multiple=true)
  rig.combo.update(rig.app, (this, cx) => {
    ignore(this.add_selected_index(cmb_path(0), cx))
  })
  assert_eq(cmb_values(rig), ["React"])
  rig.combo.update(rig.app, (this, cx) => {
    ignore(this.add_selected_index(cmb_path(1), cx))
  })
  assert_eq(cmb_values(rig), ["React", "Vue"])
  // 重复加不算
  let added = Ref(true)
  rig.combo.update(rig.app, (this, cx) => {
    added.val = this.add_selected_index(cmb_path(1), cx)
  })
  assert_false(added.val)
  rig.combo.update(rig.app, (this, cx) => {
    ignore(this.remove_selected_index(cmb_path(0), cx))
  })
  assert_eq(cmb_values(rig), ["Vue"])
  let single = cmb_rig(cmb_delegate(["Rust", "Go", "C++"]))
  single.combo.update(single.app, (this, cx) => {
    ignore(this.add_selected_index(cmb_path(0), cx))
  })
  single.combo.update(single.app, (this, cx) => {
    ignore(this.add_selected_index(cmb_path(1), cx))
  })
  assert_eq(cmb_values(single), ["Rust", "Go"])
}

///|
test "组合框：多选里搜索后按值判断选中和取消，不按行号" {
  let rig = cmb_rig(cmb_delegate(["React", "Vue", "Angular"]), multiple=true)
  let state = rig.combo.read(rig.app)
  rig.combo.update(rig.app, (this, cx) => {
    ignore(this.add_selected_index(cmb_path(0), cx))
  })
  assert_eq(cmb_values(rig), ["React"])
  let delegate = state.list().read(rig.app).delegate().delegate
  (delegate.perform_search)("Vue", rig.window, rig.app)
  // 筛选后的第 0 行是 Vue，不会继承 React 的选中状态
  let ix = cmb_path(0)
  let item = (delegate.item)(ix).unwrap_or(@kit.SearchableItem::of("?"))
  assert_eq(item.value, "Vue")
  assert_false((delegate.is_item_checked)(ix, item, state.selection(), rig.app))
  rig.combo.update(rig.app, (this, cx) => {
    this.handle_item_select(ix, rig.window, cx)
  })
  assert_eq(cmb_values(rig), ["React", "Vue"])
  // 筛选成 React 以后点第 0 行：取消 React
  (delegate.perform_search)("React", rig.window, rig.app)
  rig.combo.update(rig.app, (this, cx) => {
    this.handle_item_select(ix, rig.window, cx)
  })
  assert_eq(cmb_values(rig), ["Vue"])
}

///|
test "组合框：清空选中：去掉全部并发出 Change" {
  let rig = cmb_rig(
    cmb_delegate(["React", "Vue", "Angular"]),
    selected=[cmb_path(0), cmb_path(1)],
    multiple=true,
  )
  assert_eq(cmb_values(rig).length(), 2)
  rig.combo.update(rig.app, (this, cx) => this.clear_selection(cx))
  assert_true(cmb_values(rig).is_empty())
  assert_eq(rig.events, ["change "])
}

///|
test "组合框：委托的 on_will_change 不改选中就是否决" {
  let items = @kit.SearchableItem::of_strings(["Rust", "Go", "C++"])
  let delegate = @kit.SearchableListDelegate::new(
    items_count=_ => items.length(),
    item=ix => if ix.row < items.length() { Some(items[ix.row]) } else { None },
    position=value => items.search_by(item => item.value == value).map(cmb_path),
    on_will_change=(_, _) => (),
  )
  let rig = cmb_rig(delegate)
  rig.combo.update(rig.app, (this, cx) => {
    ignore(this.add_selected_index(cmb_path(0), cx))
  })
  assert_eq(cmb_values(rig), ["Rust"])
  rig.combo.update(rig.app, (this, cx) => {
    this.handle_item_select(cmb_path(1), rig.window, cx)
  })
  assert_eq(cmb_values(rig), ["Rust"])
}

///|
/// 把任何选中变化改成选 `C++`；记下 `on_confirm` 收到的选中。
fn cmb_redirect(
  confirmations : Array[String],
) -> @kit.SearchableListDelegate[String] {
  let items = @kit.SearchableItem::of_strings(["Rust", "Go", "C++"])
  @kit.SearchableListDelegate::new(
    items_count=_ => items.length(),
    item=ix => if ix.row < items.length() { Some(items[ix.row]) } else { None },
    position=value => items.search_by(item => item.value == value).map(cmb_path),
    on_will_change=(selection, _) => {
      selection.clear()
      selection.push((cmb_path(2), items[2]))
    },
    on_confirm=selection => confirmations.push(selection[0].1.value),
  )
}

///|
test "组合框：单选时委托替换了选中：确认的是替换后的，Change 和 Confirm 各一次，菜单关闭" {
  for through_list in [false, true] {
    let confirmations : Array[String] = []
    let rig = cmb_rig(cmb_redirect(confirmations), selected=[cmb_path(0)])
    cmb_click_open(rig)
    assert_true(cmb_open(rig))
    if through_list {
      rig.combo
      .read(rig.app)
      .list()
      .update(rig.app, (list, cx) => {
        list.set_selected_index(Some(cmb_path(1)), cx)
        @kit.ListDelegate::confirm(list.delegate(), false, rig.window, cx)
      })
    } else {
      rig.combo.update(rig.app, (this, cx) => {
        this.handle_item_select(cmb_path(1), rig.window, cx)
      })
    }
    cmb_draw(rig)
    assert_eq(cmb_values(rig), ["C++"])
    assert_false(cmb_open(rig))
    assert_eq(confirmations, ["C++"])
    assert_eq(rig.events, ["change C++", "confirm C++"])
  }
}

///|
/// 搜索后第 0 行是 `Vue`，选中的是 `React`：单选时点它替换。
fn cmb_filtered_replacement(through_list : Bool) -> Unit raise {
  let rig = cmb_rig(
    cmb_delegate(["React", "Vue"]),
    selected=[cmb_path(0)],
    searchable=true,
  )
  cmb_click_open(rig)
  let state = rig.combo.read(rig.app)
  let delegate = state.list().read(rig.app).delegate().delegate
  (delegate.perform_search)("Vue", rig.window, rig.app)
  state
  .list()
  .update(rig.app, (list, cx) => list.set_selected_index(Some(cmb_path(0)), cx))
  assert_eq(state.selected_values(), ["React"])
  assert_eq((delegate.item)(cmb_path(0)).map(item => item.value), Some("Vue"))
  if through_list {
    state
    .list()
    .update(rig.app, (list, cx) => {
      @kit.ListDelegate::confirm(list.delegate(), false, rig.window, cx)
    })
  } else {
    rig.combo.update(rig.app, (this, cx) => {
      this.handle_item_select(cmb_path(0), rig.window, cx)
    })
  }
  assert_eq(state.selected_values(), ["Vue"])
  assert_false(cmb_open(rig))
  // 一次 Change，一次 Confirm
  assert_eq(rig.events, ["change Vue", "confirm Vue"])
}

///|
test "组合框：单选时点筛选后的行替换选中并关闭（直接处理和经列表确认）" {
  cmb_filtered_replacement(false)
  cmb_filtered_replacement(true)
}

///|
test "组合框：单选时点已选的项：关闭、只发 Confirm、不发 Change" {
  for through_list in [false, true] {
    let rig = cmb_rig(cmb_delegate(["React", "Vue"]), selected=[cmb_path(0)])
    cmb_click_open(rig)
    if through_list {
      rig.combo
      .read(rig.app)
      .list()
      .update(rig.app, (list, cx) => {
        @kit.ListDelegate::confirm(list.delegate(), false, rig.window, cx)
      })
    } else {
      rig.combo.update(rig.app, (this, cx) => {
        this.handle_item_select(cmb_path(0), rig.window, cx)
      })
    }
    cmb_draw(rig)
    assert_false(cmb_open(rig))
    assert_eq(cmb_values(rig), ["React"])
    assert_eq(rig.events, ["confirm React"])
  }
}

// ---------------------------------------------------------------------------
// 鼠标和键盘
// ---------------------------------------------------------------------------

///|
test "组合框：点触发框打开，再点它关闭并发出 Confirm；点外面关闭也发 Confirm" {
  let rig = cmb_rig(cmb_delegate(["Rust", "Go", "C++"]), multiple=true)
  assert_true(cmb_panel(rig) is None)
  cmb_click_open(rig)
  assert_true(cmb_open(rig))
  let panel = cmb_panel(rig)
  assert_true(panel is Some(_))
  // 再点触发框：按下不处理，松开时关闭
  press_at(rig.window, 100.0, 36.0)
  cmb_draw(rig)
  assert_true(cmb_open(rig))
  release_at(rig.window, 100.0, 36.0)
  cmb_draw(rig)
  assert_false(cmb_open(rig))
  assert_eq(rig.events, ["confirm "])
  cmb_click_open(rig)
  click(rig.window, 280.0, 380.0)
  cmb_draw(rig)
  assert_false(cmb_open(rig))
  assert_eq(rig.events, ["confirm ", "confirm "])
}

///|
test "组合框：多选：点行切换选中，菜单保持打开；每次发 Change；对勾和触发框跟着变" {
  let rig = cmb_rig(cmb_delegate(["React", "Vue", "Angular"]), multiple=true)
  cmb_click_open(rig)
  cmb_click_row(rig, 0, 3)
  assert_eq(cmb_values(rig), ["React"])
  cmb_click_row(rig, 2, 3)
  assert_eq(cmb_values(rig), ["React", "Angular"])
  assert_true(cmb_open(rig))
  // 点已选的：取消
  cmb_click_row(rig, 0, 3)
  assert_eq(cmb_values(rig), ["Angular"])
  assert_true(cmb_open(rig))
  assert_eq(rig.events, [
    "change React", "change React,Angular", "change Angular",
  ])
  let snapshot = rig.combo
    .read(rig.app)
    .list()
    .read(rig.app)
    .delegate()
    .selection_snapshot()
  assert_eq(snapshot.map(entry => entry.1.value), ["Angular"])
  key(rig.window, "escape")
  cmb_draw(rig)
  assert_false(cmb_open(rig))
  // 同一次 Esc 只发一次 Confirm
  assert_eq(rig.events.length(), 4)
  assert_eq(rig.events[3], "confirm Angular")
}

///|
test "组合框：单选：点行替换选中，关闭，发 Change 和 Confirm，焦点回到触发框" {
  let rig = cmb_rig(cmb_delegate(["Rust", "Go", "C++"]), selected=[cmb_path(0)])
  cmb_click_open(rig)
  cmb_click_row(rig, 1, 3)
  assert_eq(cmb_values(rig), ["Go"])
  assert_false(cmb_open(rig))
  assert_eq(rig.events, ["change Go", "confirm Go"])
  assert_true(
    rig.combo.read(rig.app).list_state().focus_handle().is_focused(rig.window),
  )
}

///|
test "组合框：键盘：Tab 聚焦，方向键打开，上下移动光标，回车选中；空格不打开" {
  let rig = cmb_rig(cmb_delegate(["Rust", "Go", "C++"]))
  key(rig.window, "tab")
  cmb_draw(rig)
  key(rig.window, "space")
  cmb_draw(rig)
  assert_false(cmb_open(rig))
  key(rig.window, "down")
  cmb_draw(rig)
  assert_true(cmb_open(rig))
  key(rig.window, "down")
  key(rig.window, "down")
  cmb_draw(rig)
  key(rig.window, "enter")
  cmb_draw(rig)
  assert_eq(cmb_values(rig), ["Go"])
  assert_false(cmb_open(rig))
  assert_eq(rig.events, ["change Go", "confirm Go"])
}

///|
test "组合框：键盘多选：回车切换光标所在的行，菜单保持打开，Esc 关闭并发 Confirm" {
  let rig = cmb_rig(cmb_delegate(["a", "b", "c"]), multiple=true)
  key(rig.window, "tab")
  key(rig.window, "enter")
  cmb_draw(rig)
  assert_true(cmb_open(rig))
  key(rig.window, "down")
  key(rig.window, "enter")
  cmb_draw(rig)
  key(rig.window, "down")
  key(rig.window, "down")
  key(rig.window, "enter")
  cmb_draw(rig)
  assert_eq(cmb_values(rig), ["a", "c"])
  assert_true(cmb_open(rig))
  key(rig.window, "escape")
  cmb_draw(rig)
  assert_false(cmb_open(rig))
  assert_eq(rig.events, ["change a", "change a,c", "confirm a,c"])
  assert_true(
    rig.combo.read(rig.app).list_state().focus_handle().is_focused(rig.window),
  )
}

///|
test "组合框：禁用时点击和键盘都打不开" {
  let rig = cmb_rig(cmb_delegate(["Rust", "Go"]), disabled=true)
  click(rig.window, 100.0, 36.0)
  key(rig.window, "tab")
  key(rig.window, "down")
  key(rig.window, "enter")
  cmb_draw(rig)
  assert_false(cmb_open(rig))
}

///|
test "组合框：可搜索：输入文字筛选，空格是文字，回车切换筛选后的行；搜索词保留到下次打开" {
  let rig = cmb_rig(
    cmb_delegate(["Rust", "Ruby", "Go", "Java"]),
    multiple=true,
    searchable=true,
  )
  key(rig.window, "tab")
  key(rig.window, "down")
  cmb_draw(rig)
  assert_true(cmb_open(rig))
  let state = rig.combo.read(rig.app)
  let input = state.list().read(rig.app).query_input()
  assert_true(input.read(rig.app).focus_handle().is_focused(rig.window))
  sel_type(rig.window, "ru")
  cmb_draw(rig)
  assert_eq(state.query(rig.app), "ru")
  let delegate = state.list().read(rig.app).delegate().delegate
  assert_eq((delegate.items_count)(0), 2)
  key(rig.window, "down")
  key(rig.window, "enter")
  cmb_draw(rig)
  assert_eq(cmb_values(rig), ["Ruby"])
  // 搜索词还在（组合框关闭时不清它）
  key(rig.window, "escape")
  cmb_draw(rig)
  assert_false(cmb_open(rig))
  assert_eq(state.query(rig.app), "ru")
}

///|
test "组合框：清除按钮：选中后出现，点它清空并发 Change，不会同时打开菜单" {
  let rig = cmb_rig(
    cmb_delegate(["Rust", "Go"]),
    selected=[cmb_path(1)],
    cleanable=true,
  )
  click(rig.window, 20.0 + 200.0 - 10.0 - 4.0 - 1.0, 36.0)
  cmb_draw(rig)
  assert_true(cmb_values(rig).is_empty())
  assert_eq(rig.events, ["change "])
  assert_false(cmb_open(rig))
  // 没有选中项就没有清除按钮：同一位置再点是打开菜单
  click(rig.window, 20.0 + 200.0 - 10.0 - 4.0 - 1.0, 36.0)
  cmb_draw(rig)
  assert_true(cmb_open(rig))
}

///|
test "组合框：分组：多选可以跨组，分区头不能选" {
  let groups = @kit.SearchableGroups::new([
    @kit.SearchableGroup::new("水果").with_items(
      @kit.SearchableItem::of_strings(["苹果", "香蕉"]),
    ),
    @kit.SearchableGroup::new("蔬菜").with_items(
      @kit.SearchableItem::of_strings(["白菜", "土豆"]),
    ),
  ])
  let rig = cmb_rig(groups.delegate(), multiple=true)
  key(rig.window, "tab")
  key(rig.window, "down")
  cmb_draw(rig)
  key(rig.window, "down")
  key(rig.window, "enter")
  cmb_draw(rig)
  for _ in 0..<2 {
    key(rig.window, "down")
  }
  cmb_draw(rig)
  key(rig.window, "enter")
  cmb_draw(rig)
  assert_eq(cmb_values(rig), ["苹果", "白菜"])
  assert_eq(rig.combo.read(rig.app).selection().map(entry => entry.0), [
    { section: 0, row: 0, column: 0, },
    { section: 1, row: 0, column: 0, },
  ])
}

///|
test "组合框：触发框里：没选是占位文字，多选是标题用逗号连起来；render_trigger 整个换掉" {
  let seen : Array[String] = []
  let rig = cmb_rig(
    cmb_delegate(["React", "Vue", "Angular"]),
    selected=[cmb_path(0), cmb_path(2)],
    multiple=true,
    configure=c => {
      c.render_trigger((context, _, _) => {
        seen.push(
          "\{context.selection().length()} \{context.is_open()} \{context.is_disabled()} \{context.placeholder().unwrap_or("-")}",
        )
        @ui.text("自定义").into_any()
      })
    },
  )
  assert_true(seen.length() > 0)
  assert_eq(seen[0], "2 false false 选几个")
  // 自定义触发框：没有箭头和清除按钮，也还是能打开
  cmb_click_open(rig)
  assert_true(cmb_open(rig))
  assert_eq(seen[seen.length() - 1], "2 true false 选几个")
}

///|
test "组合框：底部区域：菜单底部分隔线下面的元素" {
  let marker = @scene.rgb(0x654321U)
  let rig = cmb_rig(cmb_delegate(["a", "b"]), configure=c => {
    c.footer((_, _) => @ui.div().h(18.0).w(60.0).bg(marker).into_any())
  })
  cmb_click_open(rig)
  let panel = match cmb_panel(rig) {
    Some(p) => p
    None => abort("没有弹出面板")
  }
  let mut footer : @scene.Bounds? = None
  for q in rig.window.scene().quads() {
    if q.background == Solid(marker) {
      footer = Some(q.bounds)
    }
  }
  match footer {
    Some(b) => {
      // 在面板里，靠底部
      assert_true(b.y > panel.y + panel.height / 2.0)
      assert_true(b.bottom() <= panel.bottom() + 0.5)
    }
    None => abort("没有画出底部区域")
  }
}

///|
test "组合框：靠近窗口底边时菜单翻到上面" {
  let rig = cmb_rig(
    cmb_delegate(Array::makei(30, i => "项目 \{i}")),
    searchable=true,
    top=350.0,
    configure=c => c.menu_max_h(200.0),
  )
  cmb_click_open(rig, top=350.0)
  assert_true(rig.combo.read(rig.app).list_state().menu_side.is_above())
  key(rig.window, "escape")
  cmb_draw(rig)
  assert_false(rig.combo.read(rig.app).list_state().menu_side.is_above())
}

///|
test "组合框：打开着时焦点被取走就关闭，不发事件" {
  let rig = cmb_rig(cmb_delegate(["Rust", "Go"]), multiple=true)
  cmb_click_open(rig)
  assert_true(cmb_open(rig))
  rig.window.blur()
  rig.window.refresh()
  cmb_draw(rig)
  assert_false(cmb_open(rig))
  assert_eq(rig.events, [])
}
