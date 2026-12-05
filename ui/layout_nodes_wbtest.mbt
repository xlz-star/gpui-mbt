///|
test "保留布局树：结构反复大起大落时，删除的节点超过上限就整棵树重建" {
  let window = Window::new(App::new())
  let big = () => {
    // 块级容器：子元素不收缩，第 i 个排在 y = i 处
    let root = div()
    for _ in 0..<1500 {
      root.child(div().h(1.0)) |> ignore
    }
    root.into_any()
  }
  for _ in 0..<4 {
    window.draw(big(), 100.0, 100.0, 1.0)
    window.draw(div().into_any(), 100.0, 100.0, 1.0)
  }
  // 每轮删掉约 1500 个节点；不重建的话会累积到 6000 个
  assert_true(window.layout_state.removed <= 1501)
  // 重建后布局照常
  window.draw(big(), 100.0, 100.0, 1.0)
  assert_eq(window.layout_state.nodes.length(), 1502)
  assert_eq(window.layout(LayoutId(1499)).y, 1499.0)
}
