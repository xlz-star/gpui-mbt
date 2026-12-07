// 布局节点跨帧配对的测试：有编号的按编号路径配对，没有编号的在配上的父节点下
// 按位置配对。用计数的测量叶子（`counted`，见 `layout_root_test.mbt`）看哪些
// 节点重新测量了。

///|
/// 测试页：父元素 A 里依次是可选插入的 `inserted`、有编号的大子树（色号 1，十个
/// 测量叶子）、一个没有编号的元素；A 后面是另一个父元素 B（色号 2）。块级布局，
/// 叶子都是 10 x 10：大子树高 100，B 高 20。
fn keyed_page(counts : Map[String, Int32], inserted : @ui.Div?) -> @ui.Div {
  let a = @ui.div()
  if inserted is Some(inserted) {
    a.child(inserted) |> ignore
  }
  let big = @ui.div().id("big").bg(color(1))
  for i in 0..<10 {
    big.child(@ui.div().child(counted("big-\{i}", counts))) |> ignore
  }
  @ui.div()
  .child(a.child(big).child(@ui.div().child(counted("a-after", counts))))
  .child(
    @ui.div()
    .bg(color(2))
    .child(@ui.div().child(counted("b-0", counts)))
    .child(counted("b-1", counts)),
  )
}

///|
/// 没有编号、高 10 的插入元素。
fn unkeyed_insert(counts : Map[String, Int32]) -> @ui.Div? {
  Some(@ui.div().child(counted("inserted", counts)))
}

///|
/// 有编号、高 10 的插入元素。
fn keyed_insert(counts : Map[String, Int32]) -> @ui.Div? {
  Some(@ui.div().id("banner").child(counted("banner", counts)))
}

///|
/// 依次画 `pages`（第一页之前先画 `first`），返回每一页重新测量的键。
fn measured_per_frame(
  counts : Map[String, Int32],
  first : () -> Unit,
  pages : Array[() -> Unit],
) -> Array[Array[String]] {
  first()
  let result = []
  for page in pages {
    let before = copy_counts(counts)
    page()
    result.push(measured_keys(before, counts))
  }
  result
}

///|
test "按键配对：父元素开头插入、删除没有编号的元素，只有这个父元素里错位的重新测量" {
  let counts = Map([])
  let window = @ui.Window::new(@ui.App::new())
  frame(window, keyed_page(counts, None))
  let before = copy_counts(counts)
  frame(window, keyed_page(counts, unkeyed_insert(counts)))
  // A 里没有编号的兄弟按位置错开一位，重新测量；有编号的大子树按编号、B 按
  // 位置认得出，不测量
  assert_eq(measured_keys(before, counts), ["a-after", "inserted"])
  assert_eq(bounds_of(window, color(1)).y, 10.0)
  assert_eq(bounds_of(window, color(2)).y, 120.0)
  let before = copy_counts(counts)
  frame(window, keyed_page(counts, None))
  assert_eq(measured_keys(before, counts), ["a-after"])
  assert_eq(bounds_of(window, color(1)).y, 0.0)
  assert_eq(bounds_of(window, color(2)).y, 110.0)
}

///|
test "按键配对：父元素开头插入、删除有编号的元素，只测量插入的元素" {
  let counts = Map([])
  let window = @ui.Window::new(@ui.App::new())
  frame(window, keyed_page(counts, None))
  let before = copy_counts(counts)
  frame(window, keyed_page(counts, keyed_insert(counts)))
  // 有编号的元素不占没有编号的兄弟的位置：A 里后面的兄弟也不错位
  assert_eq(measured_keys(before, counts), ["banner"])
  assert_eq(bounds_of(window, color(1)).y, 10.0)
  assert_eq(bounds_of(window, color(2)).y, 120.0)
  let before = copy_counts(counts)
  frame(window, keyed_page(counts, None))
  assert_eq(measured_keys(before, counts), [])
  assert_eq(bounds_of(window, color(1)).y, 0.0)
  assert_eq(bounds_of(window, color(2)).y, 110.0)
  // 再插回来：上一帧删掉了，重新测量
  let before = copy_counts(counts)
  frame(window, keyed_page(counts, keyed_insert(counts)))
  assert_eq(measured_keys(before, counts), ["banner"])
}

///|
/// 有编号的几行（第 i 行色号 10 + i，两个测量叶子，高 20）按 `order` 排，后面跟
/// 一个没有编号的元素（色号 20）。
fn keyed_rows(counts : Map[String, Int32], order : Array[Int32]) -> @ui.Div {
  let list = @ui.div()
  for i in order {
    list.child(
      @ui.div()
      .id("row-\{i}")
      .bg(color(10U + i.reinterpret_as_uint()))
      .child(counted("row-\{i}", counts))
      .child(@ui.div().child(counted("note-\{i}", counts))),
    )
    |> ignore
  }
  @ui.div()
  .child(list)
  .child(@ui.div().bg(color(20)).child(counted("tail", counts)))
}

///|
test "按键配对：有编号的兄弟换了顺序，不测量，位置按新顺序" {
  let counts = Map([])
  let window = @ui.Window::new(@ui.App::new())
  frame(window, keyed_rows(counts, [0, 1, 2, 3]))
  let before = copy_counts(counts)
  frame(window, keyed_rows(counts, [3, 1, 0, 2]))
  assert_eq(measured_keys(before, counts), [])
  assert_eq(bounds_of(window, color(13)).y, 0.0)
  assert_eq(bounds_of(window, color(11)).y, 20.0)
  assert_eq(bounds_of(window, color(10)).y, 40.0)
  assert_eq(bounds_of(window, color(12)).y, 60.0)
  assert_eq(bounds_of(window, color(20)).y, 80.0)
  // 删掉中间一行、换回原来的顺序：剩下的照样认得出
  frame(window, keyed_rows(counts, [0, 2, 3]))
  assert_eq(measured_keys(before, counts), [])
  assert_eq(bounds_of(window, color(12)).y, 20.0)
  assert_eq(bounds_of(window, color(20)).y, 60.0)
}

///|
test "按键配对：有编号的元素换到别的父元素下，认得出，不测量" {
  let counts = Map([])
  let page = (in_first : Bool) => {
    let moved = @ui.div()
      .id("moved")
      .bg(color(5))
      .child(counted("moved", counts))
      .child(@ui.div().child(counted("moved-note", counts)))
    let first = @ui.div().child(@ui.div().child(counted("first", counts)))
    let second = @ui.div().child(@ui.div().child(counted("second", counts)))
    if in_first {
      first.child(moved) |> ignore
    } else {
      second.child(moved) |> ignore
    }
    @ui.div().child(first).child(second)
  }
  let window = @ui.Window::new(@ui.App::new())
  frame(window, page(true))
  assert_eq(bounds_of(window, color(5)).y, 10.0)
  let before = copy_counts(counts)
  frame(window, page(false))
  assert_eq(measured_keys(before, counts), [])
  assert_eq(bounds_of(window, color(5)).y, 20.0)
  frame(window, page(true))
  assert_eq(measured_keys(before, counts), [])
  assert_eq(bounds_of(window, color(5)).y, 10.0)
}

///|
/// 两个没有编号的父元素：A（色号 3）里有三个、B（色号 4）里有五个没有编号的
/// 子元素；`extra` 在 A 的开头（`Some(true)`）或末尾（`Some(false)`）插一个。
fn two_parents(counts : Map[String, Int32], extra : Bool?) -> @ui.Div {
  let a = @ui.div().bg(color(3))
  let new = @ui.div().child(counted("a-new", counts))
  if extra is Some(true) {
    a.child(new) |> ignore
  }
  for i in 0..<3 {
    a.child(@ui.div().child(counted("a-\{i}", counts))) |> ignore
  }
  if extra is Some(false) {
    a.child(new) |> ignore
  }
  let b = @ui.div().bg(color(4))
  for i in 0..<5 {
    b.child(@ui.div().child(@ui.div().child(counted("b-\{i}", counts))))
    |> ignore
  }
  @ui.div().child(a).child(b)
}

///|
test "按位置配对：只在同一个父元素的兄弟里数，A 里插入不影响 B" {
  let counts = Map([])
  let window = @ui.Window::new(@ui.App::new())
  frame(window, two_parents(counts, None))
  let before = copy_counts(counts)
  frame(window, two_parents(counts, Some(true)))
  // A 里的兄弟错开一位，B 里一个都不测量
  assert_eq(measured_keys(before, counts), ["a-0", "a-1", "a-2", "a-new"])
  assert_eq(bounds_of(window, color(4)).y, 40.0)
  let before = copy_counts(counts)
  frame(window, two_parents(counts, None))
  assert_eq(measured_keys(before, counts), ["a-0", "a-1", "a-2"])
  assert_eq(bounds_of(window, color(4)).y, 30.0)
  // 插在末尾：前面的兄弟位置不变，只测量插入的
  let before = copy_counts(counts)
  frame(window, two_parents(counts, Some(false)))
  assert_eq(measured_keys(before, counts), ["a-new"])
  assert_eq(bounds_of(window, color(4)).y, 40.0)
}

///|
/// 几个编号都是 "dup" 的兄弟（第 i 个色号 30 + i，内容是 `labels[i]`），后面另一个
/// 父元素下还有一个同样编号的（色号 40）。
fn duplicates(counts : Map[String, Int32], labels : Array[String]) -> @ui.Div {
  let list = @ui.div().flex().flex_row()
  for i, label in labels {
    list.child(
      @ui.div()
      .id("dup")
      .bg(color(30U + i.reinterpret_as_uint()))
      .child(counted(label, counts, width=Float::from_int(10 * label.length()))),
    )
    |> ignore
  }
  @ui.div()
  .child(list)
  .child(
    @ui.div().child(
      @ui.div().id("dup").bg(color(40)).child(counted("other", counts)),
    ),
  )
}

///|
test "按键配对：同一帧里重复的编号不出错，布局和新窗口一致，结果每帧一样" {
  let counts = Map([])
  let window = @ui.Window::new(@ui.App::new())
  for
    labels in [
      ["x", "yy"],
      ["yy", "x"],
      ["x"],
      ["zzz", "x", "yy"],
      [],
      ["x", "yy"],
    ] {
    let page = () => duplicates(counts, labels)
    assert_same_as_fresh(window, page, 400.0)
    // 同样的元素树再画一帧：配对每帧一样，什么都不测量
    let before = copy_counts(counts)
    window.draw(page().into_any(), 400.0, 300.0, 1.0)
    assert_eq(measured_keys(before, counts), [])
  }
  window.draw(duplicates(counts, ["x", "yy"]).into_any(), 400.0, 300.0, 1.0)
  assert_eq(
    bounds_of(window, color(30)),
    @scene.Bounds::new(0.0, 0.0, 10.0, 10.0),
  )
  assert_eq(
    bounds_of(window, color(31)),
    @scene.Bounds::new(10.0, 0.0, 20.0, 10.0),
  )
  assert_eq(bounds_of(window, color(40)).y, 10.0)
}

///|
test "按键配对：单独布局的根里一样，插入只测量插入的元素" {
  let counts = Map([])
  let root = @ui.LayoutRoot::new()
  let page = (inserted : @ui.Div?) => {
    @ui.div().child(
      hosted(_ => root, keyed_page(counts, inserted).into_any(), shift=5.0),
    )
  }
  let window = @ui.Window::new(@ui.App::new())
  let measured = measured_per_frame(counts, () => frame(window, page(None)), [
    () => frame(window, page(keyed_insert(counts))),
    () => frame(window, page(None)),
    () => frame(window, page(unkeyed_insert(counts))),
    () => frame(window, page(None)),
  ])
  assert_eq(measured, [["banner"], [], ["a-after", "inserted"], ["a-after"]])
  assert_eq(bounds_of(window, color(2)).y, 115.0)
}

///|
test "按键配对：缓存视图里一样，插入只测量插入的元素" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let counts = Map([])
  // 色号 1 是初始状态，2 插入有编号的元素，3 插入没有编号的
  let (cached, renders) = panel(app, (shade, _) => {
    keyed_page(
      counts,
      match shade {
        2 => keyed_insert(counts)
        3 => unkeyed_insert(counts)
        _ => None
      },
    )
  })
  host(app, window, () => {
    @ui.div().child(
      @ui.cached_view(cached, @ui.div().w(200.0).h(250.0).style()),
    )
  })
  |> ignore
  let set_shade = (shade : UInt32) => {
    cached.update(app, (p, cx) => {
      p.shade = shade
      cx.notify()
    })
    render(window)
  }
  let measured = measured_per_frame(counts, () => render(window), [
    () => set_shade(2),
    () => set_shade(1),
    () => set_shade(3),
    () => set_shade(1),
  ])
  assert_eq(renders.val, 5)
  assert_eq(measured, [["banner"], [], ["a-after", "inserted"], ["a-after"]])
  assert_eq(bounds_of(window, color(2)).y, 110.0)
}

///|
/// 一行：开头的占位宽 `shift`（`keyed` 时有编号的盒子前面只在 `shift > 0` 时有
/// 占位），后面是宽 38 的盒子，里面绝对定位铺满的 flex 容器里有一个 `flex_1` 的
/// 色块（色号 77）。
fn shifted_box(shift : Float, keyed~ : Bool) -> @ui.Div {
  let row = @ui.div().flex().flex_row()
  if !keyed || shift > 0.0 {
    row.child(@ui.div().w(shift).h(10.0)) |> ignore
  }
  let box = @ui.div()
  if keyed {
    box.id("box") |> ignore
  }
  row.child(
    box
    .w(38.0)
    .h(30.0)
    .child(
      @ui.div()
      .absolute()
      .top(0.0)
      .left(0.0)
      .right(0.0)
      .bottom(0.0)
      .flex()
      .child(@ui.div().flex_1().bg(color(77))),
    ),
  )
}

///|
test "保留布局树：没变的子树在原点和别处之间来回挪，里面的位置跟着变" {
  for keyed in [true, false] {
    let window = @ui.Window::new(@ui.App::new())
    let xs : Array[Float] = []
    let shifts : Array[Float] = [0.0, 42.0, 0.0, 42.0, 0.0]
    for shift in shifts {
      frame(window, shifted_box(shift, keyed~))
      xs.push(bounds_of(window, color(77)).x)
    }
    assert_eq(xs, [0.0, 42.0, 0.0, 42.0, 0.0])
  }
}

///|
/// 一行（高 80、顶对齐、内边距 3）：开头是宽 `grown` 的占位（色号 1），后面是有编号
/// 的一块子树（色号 2）：宽 60、内边距 4、间距 2 的横向容器（顶对齐），里面依次是
/// 一个测量叶子、可以点击的方块（色号 3）、绝对定位在右下角的方块（色号 4）。子树
/// 在行里的左边是 `grown + 3`。
fn growing_row(
  counts : Map[String, Int32],
  clicks : Array[String],
  grown : Float,
) -> @ui.Div {
  @ui.div()
  .flex_row()
  .items_start()
  .h(80.0)
  .p(3.0)
  .child(@ui.div().w(grown).h(10.0).bg(color(1)))
  .child(
    @ui.div()
    .id("clean")
    .flex_row()
    .items_start()
    .w(60.0)
    .p(4.0)
    .gap(2.0)
    .bg(color(2))
    .child(counted("text", counts))
    .child(
      @ui.div()
      .id("box")
      .w(20.0)
      .h(10.0)
      .bg(color(3))
      .on_click((_, _, _) => clicks.push("box")),
    )
    .child(
      @ui.div().absolute().right(2.0).bottom(2.0).w(8.0).h(8.0).bg(color(4)),
    ),
  )
}

///|
/// 子树的左边在 `left` 时三个色块的位置（见 `growing_row`）：子树自己、里面的
/// 方块、绝对定位的方块。
fn moved_bounds(left : Float) -> (@scene.Bounds, @scene.Bounds, @scene.Bounds) {
  (
    { x: left, y: 3.0, width: 60.0, height: 18.0, },
    { x: left + 16.0, y: 7.0, width: 20.0, height: 10.0, },
    { x: left + 50.0, y: 11.0, width: 8.0, height: 8.0, },
  )
}

///|
test "保留布局树：前面的兄弟变宽，没变的子树整个挪开，位置和命中区域跟着变" {
  let counts = Map([])
  let clicks = []
  let window = @ui.Window::new(@ui.App::new())
  frame(window, growing_row(counts, clicks, 20.0))
  // 占位从 `previous` 变成 `grown`
  let steps : Array[(Float, Float)] = [(20.0, 60.0), (60.0, 20.0), (20.0, 60.0)]
  for step in steps {
    let (previous, grown) = step
    let before = copy_counts(counts)
    frame(window, growing_row(counts, clicks, grown))
    // 占位变宽只让它到根的路径重排；子树里的叶子没有重新测量
    assert_eq(measured_keys(before, counts), [])
    let (clean, box, corner) = moved_bounds(grown + 3.0)
    assert_eq(bounds_of(window, color(2)), clean)
    assert_eq(bounds_of(window, color(3)), box)
    assert_eq(bounds_of(window, color(4)), corner)
    // 命中区域在挪动以后的位置上：方块里点得到，上一帧方块所在的地方点不到
    clicks.clear()
    press_at(window, box.x + 5.0, box.y + 5.0)
    release_at(window, box.x + 5.0, box.y + 5.0)
    assert_eq(clicks, ["box"])
    let (_, old_box, _) = moved_bounds(previous + 3.0)
    clicks.clear()
    press_at(window, old_box.x + 5.0, old_box.y + 5.0)
    release_at(window, old_box.x + 5.0, old_box.y + 5.0)
    assert_eq(clicks, [])
  }
}

///|
test "保留布局树：单独布局的根里一样，根挪了位置、里面的子树也被挪开" {
  let counts = Map([])
  let clicks = []
  let root = @ui.LayoutRoot::new()
  let page = (grown : Float, shift : Float) => {
    @ui.div().child(
      hosted(
        _ => root,
        growing_row(counts, clicks, grown).into_any(),
        width=Definite(200.0),
        shift~,
      ),
    )
  }
  let window = @ui.Window::new(@ui.App::new())
  frame(window, page(20.0, 0.0))
  let cases : Array[(Float, Float)] = [(60.0, 10.0), (20.0, 0.0), (20.0, 25.0)]
  for case in cases {
    let (grown, shift) = case
    let before = copy_counts(counts)
    frame(window, page(grown, shift))
    assert_eq(measured_keys(before, counts), [])
    let (clean, box, corner) = moved_bounds(grown + 3.0)
    // 根放在宿主里往下 `shift` 处，子树的位置加上它
    assert_eq(bounds_of(window, color(2)), { ..clean, y: clean.y + shift, })
    assert_eq(bounds_of(window, color(3)), { ..box, y: box.y + shift, })
    assert_eq(bounds_of(window, color(4)), { ..corner, y: corner.y + shift, })
    clicks.clear()
    press_at(window, box.x + 5.0, box.y + shift + 5.0)
    release_at(window, box.x + 5.0, box.y + shift + 5.0)
    assert_eq(clicks, ["box"])
  }
}
