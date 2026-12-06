///|
fn tag(i : UInt32) -> @scene.Rgba {
  @scene.rgb(0x200000U + i)
}

///|
fn block(i : UInt32) -> @ui.Div {
  @ui.div().bg(tag(i))
}

///|
/// 同一窗口连续绘制的几种结构：插入、删除、换父节点、调换顺序、加深嵌套。
fn variant(n : Int32) -> @ui.Div {
  match n {
    0 =>
      @ui.div()
      .size_full()
      .flex_row()
      .gap(4.0)
      .child(block(1).w(50.0))
      .child(
        block(2)
        .flex_col()
        .child("第一行文字")
        .child(block(3).h(20.0))
        .child(block(4).h(30.0)),
      )
      .child(block(5).flex_1().child("右侧说明 Notes"))
    1 =>
      @ui.div()
      .size_full()
      .flex_row()
      .gap(4.0)
      .child(block(6).w(20.0))
      .child(block(1).w(50.0))
      .child(
        block(5)
        .flex_1()
        .p(5.0)
        .child(block(3).h(20.0))
        .child("换行到这里"),
      )
    2 =>
      @ui.div()
      .size_full()
      .flex_col()
      .child(
        block(5)
        .flex_row()
        .child(block(4).w(30.0).h(10.0))
        .child(
          block(2)
          .flex_1()
          .child("顶部")
          .child(block(3).h(40.0))
          .child(block(1).h(5.0)),
        ),
      )
    3 => @ui.div()
    _ => variant(0)
  }
}

///|
fn assert_same_as_fresh(
  window : @ui.Window,
  root : () -> @ui.Div,
  width : Float,
) -> Unit raise {
  window.draw(root().into_any(), width, 300.0, 1.0)
  let fresh = @ui.Window::new(window.app())
  fresh.draw(root().into_any(), width, 300.0, 1.0)
  assert_eq(window.scene().quads(), fresh.scene().quads())
  assert_eq(window.scene().sprites(), fresh.scene().sprites())
}

///|
test "保留布局树：连续几帧结构变化后，布局和新窗口一致" {
  let window = @ui.Window::new(fonts())
  for n in [0, 1, 2, 3, 4, 2, 0, 1] {
    assert_same_as_fresh(window, () => variant(n), 400.0)
  }
  // 结构不变只改窗口宽度
  assert_same_as_fresh(window, () => variant(1), 250.0)
  assert_same_as_fresh(window, () => variant(1), 400.0)
}

///|
/// 测量叶子：宽度取 `width`，记录测量函数被调用的次数。
struct Probe {
  key : String?
  width : Float
  calls : Ref[Int32]
}

///|
impl @ui.Element for Probe with fn request_layout(self, window) {
  window.request_measured_layout(
    @ui.Style::new(),
    (_, _, _, _) => {
      self.calls.val += 1
      (self.width, 10.0)
    },
    key?=self.key,
  )
}

///|
impl @ui.Element for Probe with fn prepaint(_self, _bounds, _window) {

}

///|
impl @ui.Element for Probe with fn paint(_self, bounds, window) {
  window.paint_quad(bounds, background=tag(9))
}

///|
test "保留布局树：测量键不变时沿用上一帧的测量结果，键变了或没有键时重新测量" {
  let window = @ui.Window::new(@ui.App::new())
  let calls = Ref(0)
  let frame = (key : String?, width : Float, background : UInt32) => {
    let before = calls.val
    window.draw(
      @ui.div()
      .size_full()
      .flex_row()
      .items_start()
      .bg(tag(background))
      .child(@ui.AnyElement::new(Probe::{ key, width, calls, }))
      .into_any(),
      400.0,
      300.0,
      1.0,
    )
    let probe = window
      .scene()
      .quads()
      .filter(q => q.background == Solid(tag(9)))
    (calls.val - before, probe[0].bounds.width)
  }
  let (measured, width) = frame(Some("a"), 40.0, 1)
  assert_true(measured > 0)
  assert_eq(width, 40.0)
  // 键相同、只改了父元素颜色：不重新测量
  assert_eq(frame(Some("a"), 40.0, 2), (0, 40.0))
  // 键变了：重新测量，用新尺寸
  let (measured, width) = frame(Some("b"), 70.0, 2)
  assert_true(measured > 0)
  assert_eq(width, 70.0)
  // 没有键：每帧都重新测量
  assert_true(frame(None, 70.0, 2).0 > 0)
  assert_true(frame(None, 70.0, 2).0 > 0)
}
