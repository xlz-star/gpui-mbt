///|
/// 像 `Window::draw` 一样在 100 x 100 的窗口里登记、提交 `root` 的布局（不
/// 计算），返回布局树里各个 `divs` 的节点是不是脏的。
fn dirty_after_commit(
  window : Window,
  root : AnyElement,
  divs : Array[Div],
) -> Array[Bool] {
  window.begin_layout_frame()
  let child = root.request_layout(window)
  window.request_layout(
    { ..Style::new(), width: Px(100.0), height: Px(100.0), },
    [child],
  )
  |> ignore
  window.commit_layout()
  let state = window.layout_state
  divs.map(div => {
    let id = state.nodes[div.layout_id.0].id
    layout_call(() => state.tree.dirty(id))
  })
}

///|
test "按键配对：父元素开头插入元素，只有这个父元素到根的路径要重新计算" {
  let window = Window::new(App::new())
  // 根下面是 A、B；A 里是可选插入的元素和有编号的 big，B 里是两个没有编号的
  let page = (insert : Bool) => {
    let big_row = div().h(10.0)
    let big = div().id("big").child(big_row).child(div().h(10.0))
    let a = div()
    let inserted = if insert {
      let inserted = div().h(10.0)
      a.child(inserted) |> ignore
      [inserted]
    } else {
      []
    }
    a.child(big) |> ignore
    let b_row = div().h(10.0)
    let b = div().child(b_row).child(div().h(10.0))
    let root = div().child(a).child(b)
    (root, [root, a, ..inserted, big, big_row, b, b_row])
  }
  let (root, _) = page(false)
  window.draw(root.into_any(), 100.0, 100.0, 1.0)
  let (root, divs) = page(true)
  // 根、A 和插入的元素变了；big、B 和它们里面的都不动
  assert_eq(dirty_after_commit(window, root.into_any(), divs), [
    true, true, true, false, false, false, false,
  ])
  window.draw(root.into_any(), 100.0, 100.0, 1.0)
  let (root, divs) = page(false)
  assert_eq(dirty_after_commit(window, root.into_any(), divs), [
    true, true, false, false, false, false,
  ])
}
