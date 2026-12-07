// 单独布局（`layout_as_root`）的测试：用计数的测量叶子看哪些节点重新测量了。

///|
/// 测量叶子：每次测量给 `counts` 里自己的键记一次，尺寸 `width` x `height`；
/// 登记布局时把继承到的文字样式记进 `text`。
priv struct Counted {
  key : String
  counts : Map[String, Int32]
  width : Float
  height : Float
  text : Ref[@ui.ResolvedText?]
}

///|
fn counted(
  key : String,
  counts : Map[String, Int32],
  width~ : Float = 10.0,
  height~ : Float = 10.0,
  text~ : Ref[@ui.ResolvedText?] = Ref(None),
) -> @ui.AnyElement {
  @ui.AnyElement::new(Counted::{ key, counts, width, height, text, })
}

///|
impl @ui.Element for Counted with fn request_layout(self, window) {
  self.text.val = Some(window.text_style())
  window.request_measured_layout(
    @ui.Style::new(),
    (_, _, _, _) => {
      self.counts[self.key] = self.counts.get(self.key).unwrap_or(0) + 1
      (self.width, self.height)
    },
    key=self.key,
  )
}

///|
impl @ui.Element for Counted with fn prepaint(_self, _bounds, _window) {

}

///|
impl @ui.Element for Counted with fn paint(_self, _bounds, _window) {

}

///|
fn copy_counts(counts : Map[String, Int32]) -> Map[String, Int32] {
  let copy = Map([])
  for key, n in counts {
    copy[key] = n
  }
  copy
}

///|
/// `before` 之后又测量过的键，排好序（`String` 的顺序：先比长度）。
fn measured_keys(
  before : Map[String, Int32],
  counts : Map[String, Int32],
) -> Array[String] {
  let keys = []
  for key, n in counts {
    if before.get(key) != Some(n) {
      keys.push(key)
    }
  }
  keys.sort()
  keys
}

///|
/// 自己占 100 x 50；预绘制时把 `child` 单独布局在 `width` x `height` 的可用空间
/// 里，放在自己左上角往下 `shift` 处。`root` 在预绘制时取。
priv struct RootHost {
  root : (@ui.Window) -> @ui.LayoutRoot
  child : @ui.AnyElement
  width : @ui.AvailableSpace
  height : @ui.AvailableSpace
  shift : Float
  /// `layout_as_root` 返回的尺寸
  size : Ref[(Float, Float)]
}

///|
fn hosted(
  root : (@ui.Window) -> @ui.LayoutRoot,
  child : @ui.AnyElement,
  width~ : @ui.AvailableSpace = Definite(100.0),
  height~ : @ui.AvailableSpace = MaxContent,
  shift~ : Float = 0.0,
  size~ : Ref[(Float, Float)] = Ref((0.0, 0.0)),
) -> @ui.AnyElement {
  @ui.AnyElement::new(RootHost::{ root, child, width, height, shift, size, })
}

///|
impl @ui.Element for RootHost with fn request_layout(_self, window) {
  window.request_layout(
    { ..@ui.Style::new(), width: Px(100.0), height: Px(50.0), },
    [],
  )
}

///|
impl @ui.Element for RootHost with fn prepaint(self, bounds, window) {
  self.size.val = self.child.layout_as_root(
    (self.root)(window),
    self.width,
    self.height,
    window,
  )
  self.child.prepaint_at(bounds.x, bounds.y + self.shift, window)
}

///|
impl @ui.Element for RootHost with fn paint(self, _bounds, window) {
  self.child.paint(window)
}

///|
test "layout_as_root：元素树没变时下一帧不测量，位置每帧可以不同" {
  let counts = Map([])
  let root = @ui.LayoutRoot::new()
  let size : Ref[(Float, Float)] = Ref((0.0, 0.0))
  let page = (shift : Float) => {
    @ui.div().child(
      hosted(
        _ => root,
        @ui.div()
        .flex_row()
        .child(counted("a", counts))
        .child(@ui.div().w(20.0).h(5.0).bg(color(1)))
        .child(counted("b", counts, height=30.0))
        .into_any(),
        shift~,
        size~,
      ),
    )
  }
  let window = @ui.Window::new(@ui.App::new())
  frame(window, page(0.0))
  assert_eq(measured_keys(Map([]), counts), ["a", "b"])
  // 宽度确定，高度按内容（最高的子元素 30）
  assert_eq(size.val, (100.0, 30.0))
  assert_eq(bounds_of(window, color(1)), {
    x: 10.0,
    y: 0.0,
    width: 20.0,
    height: 5.0,
  })
  let before = copy_counts(counts)
  frame(window, page(40.0))
  assert_eq(measured_keys(before, counts), [])
  assert_eq(bounds_of(window, color(1)).y, 40.0)
  assert_eq(size.val, (100.0, 30.0))
}

///|
test "layout_as_root：可用空间按方向给，确定的方向撑满，按内容的方向量内容" {
  let counts = Map([])
  let size : Ref[(Float, Float)] = Ref((0.0, 0.0))
  let window = @ui.Window::new(@ui.App::new())
  let child = () => {
    @ui.div()
    .flex_col()
    .child(@ui.div().w_full().h(4.0).bg(color(2)))
    .child(counted("w", counts, width=30.0))
    .into_any()
  }
  let root = @ui.LayoutRoot::new()
  frame(
    window,
    @ui.div().child(
      hosted(
        _ => root,
        child(),
        width=Definite(80.0),
        height=Definite(60.0),
        size~,
      ),
    ),
  )
  assert_eq(size.val, (80.0, 60.0))
  // 块级的根撑满确定的宽度：子元素的 w_full 按 80 算
  assert_eq(bounds_of(window, color(2)).width, 80.0)
  frame(
    window,
    @ui.div().child(
      hosted(_ => root, child(), width=MaxContent, height=MaxContent, size~),
    ),
  )
  // 按内容：宽度是测量叶子的 30（w_full 的子元素不撑宽度），高度是 4 + 10
  assert_eq(size.val, (30.0, 14.0))
  assert_eq(bounds_of(window, color(2)).width, 30.0)
}

///|
test "layout_as_root：改了一个根的样式只重新测量这个根，另一个根不动" {
  let counts = Map([])
  let first = @ui.LayoutRoot::new()
  let second = @ui.LayoutRoot::new()
  let page = (width : Float) => {
    @ui.div()
    .child(
      hosted(
        _ => first,
        @ui.div()
        .w(width)
        .bg(color(1))
        .child(counted("first", counts))
        .into_any(),
      ),
    )
    .child(
      hosted(
        _ => second,
        @ui.div()
        .w(40.0)
        .bg(color(2))
        .child(counted("second", counts))
        .into_any(),
      ),
    )
  }
  let window = @ui.Window::new(@ui.App::new())
  frame(window, page(50.0))
  let before = copy_counts(counts)
  frame(window, page(60.0))
  assert_eq(measured_keys(before, counts), ["first"])
  assert_eq(bounds_of(window, color(1)).width, 60.0)
  assert_eq(bounds_of(window, color(2)), {
    x: 0.0,
    y: 50.0,
    width: 40.0,
    height: 10.0,
  })
}

///|
test "layout_as_root：继承的文字样式和在原位置布局时一样" {
  let counts = Map([])
  let root = @ui.LayoutRoot::new()
  let in_place : Ref[@ui.ResolvedText?] = Ref(None)
  let as_root : Ref[@ui.ResolvedText?] = Ref(None)
  let window = @ui.Window::new(@ui.App::new())
  frame(
    window,
    @ui.div()
    .text_size(20.0)
    .text_color(color(3))
    .font_weight(700)
    .italic()
    .child(
      @ui.div()
      .line_height(31.0)
      .child(
        @ui.div().text_right().child(counted("in-place", counts, text=in_place)),
      )
      .child(
        hosted(
          _ => root,
          @ui.div()
          .text_right()
          .child(counted("as-root", counts, text=as_root))
          .into_any(),
        ),
      ),
    ),
  )
  guard as_root.val is Some(text) else {
    fail("单独布局的叶子没有登记")
  }
  assert_eq(as_root.val, in_place.val)
  assert_eq(text.style.font_size, 20.0)
  assert_eq(text.style.line_height, 31.0)
  assert_eq(text.color, color(3))
}

///|
test "layout_as_root：根里面再单独布局，各自只在自己变了时重新测量" {
  let counts = Map([])
  let outer = @ui.LayoutRoot::new()
  let inner = @ui.LayoutRoot::new()
  let page = (inner_key : String) => {
    @ui.div().child(
      hosted(
        _ => outer,
        @ui.div()
        .flex_col()
        .child(@ui.div().h(15.0).bg(color(6)).child(counted("outer", counts)))
        .child(
          hosted(
            _ => inner,
            @ui.div()
            .h(10.0)
            .bg(color(7))
            .child(counted(inner_key, counts))
            .into_any(),
            shift=5.0,
          ),
        )
        .into_any(),
        shift=100.0,
      ),
    )
  }
  let window = @ui.Window::new(@ui.App::new())
  frame(window, page("inner"))
  assert_eq(measured_keys(Map([]), counts), ["inner", "outer"])
  // 外层的根放在 100；里层的宿主在外层的根里排在 15，里层的根再往下 5
  assert_eq(bounds_of(window, color(6)).y, 100.0)
  assert_eq(bounds_of(window, color(7)), {
    x: 0.0,
    y: 120.0,
    width: 100.0,
    height: 10.0,
  })
  let before = copy_counts(counts)
  frame(window, page("inner"))
  assert_eq(measured_keys(before, counts), [])
  frame(window, page("inner-2"))
  assert_eq(measured_keys(before, counts), ["inner-2"])
  assert_eq(bounds_of(window, color(7)).y, 120.0)
}

///|
test "LayoutRoots：取用的帧里没用到的根下一次取用时丢掉，一直在用的保留" {
  let counts = Map([])
  let roots : @ui.LayoutRoots[Int32] = @ui.LayoutRoots::new()
  let page = (keys : Array[Int32]) => {
    let page = @ui.div()
    for key in keys {
      page.child(
        hosted(window => roots.root(key, window), counted("key-\{key}", counts)),
      )
      |> ignore
    }
    page
  }
  let window = @ui.Window::new(@ui.App::new())
  frame(window, page([0, 1]))
  let before = copy_counts(counts)
  // 第 1 项这一帧没用到
  frame(window, page([0]))
  frame(window, page([0, 1]))
  assert_eq(measured_keys(before, counts), ["key-1"])
  // 每帧都在用：不再测量
  let before = copy_counts(counts)
  frame(window, page([0, 1]))
  frame(window, page([1, 0]))
  assert_eq(measured_keys(before, counts), [])
}

///|
/// 放进缓存视图的列表：`renders` 记下 `render` 次数。
struct LrPanel {
  scroll : @ui.ScrollHandle
  counts : Map[String, Int32]
  renders : Ref[Int32]
}

///|
impl @ui.Render for LrPanel with fn render(self, _window, _cx) {
  self.renders.val += 1
  @ui.div().size_full()
  |> @ui.uniform_list(self.scroll, 100, 20.0, (start, end) => {
    Array::makei(end - start, i => {
      let row = start + i
      @ui.div()
      .h_full()
      .bg(color(row.reinterpret_as_uint()))
      .child(counted("row-\{row}", self.counts))
    })
  })
}

///|
test "layout_as_root：缓存视图沿用录制的帧里根不丢，重画时接着用" {
  let app = @ui.App::new()
  let window = @ui.Window::new(app)
  let counts = Map([])
  let renders = Ref(0)
  let panel = app.new_entity(_ => {
    scroll: @ui.ScrollHandle::new(),
    counts,
    renders,
  })
  let (root, _) = host(app, window, () => {
    @ui.div().child(@ui.cached_view(panel, box100()))
  })
  render(window)
  assert_eq(renders.val, 1)
  assert_eq(measured_keys(Map([]), counts), [
    "row-0", "row-1", "row-2", "row-3", "row-4",
  ])
  let before = copy_counts(counts)
  // 两帧只重画根视图：列表沿用录制，行的根没人取用
  root.notify(app)
  render(window)
  root.notify(app)
  render(window)
  assert_eq(renders.val, 1)
  assert_eq(bounds_of(window, color(4)).y, 80.0)
  // 列表重画：行的根还在，元素树没变，不测量
  panel.notify(app)
  render(window)
  assert_eq(renders.val, 2)
  assert_eq(measured_keys(before, counts), [])
  assert_eq(bounds_of(window, color(4)).y, 80.0)
  // 在缓存视图里滚一行：只重画列表，只测量新露出来的一行
  wheel_at(window, 50.0, 50.0, -20.0)
  render(window)
  assert_eq(renders.val, 3)
  assert_eq(measured_keys(before, counts), ["row-5"])
  assert_eq(bounds_of(window, color(5)).y, 80.0)
}
