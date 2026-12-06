///|
#callsite(autofill(loc))
fn same(
  actual : SliderValue,
  expected : SliderValue,
  loc~ : SourceLoc,
) -> Unit raise {
  assert_true(actual == expected, loc~)
}

///|
fn near_value(a : Double, b : Double) -> Bool {
  (a - b).abs() < 0.0001
}

///|
test "取整到步长：从 min 数起的格子，夹在范围内；步长不是正的有限数时原样" {
  assert_eq(snap_to_step(9.4, 3.0, 100.0, 5.0), 8.0)
  assert_eq(snap_to_step(11.0, 3.0, 100.0, 5.0), 13.0)
  // 最后一格放不下时停在 max
  assert_eq(snap_to_step(99.0, 3.0, 100.0, 5.0), 98.0)
  assert_eq(snap_to_step(100.0, 0.0, 99.0, 10.0), 99.0)
  for step in [0.0, -5.0, 0.0 / 0.0, 1.0 / 0.0] {
    assert_eq(snap_to_step(42.5, 0.0, 100.0, step), 42.5)
  }
}

///|
test "方向键、翻页键、Home End 对应的移动距离；带修饰键、别的键没有；竖向、右到左的方向" {
  let key = (text : String, axis : @ui.Axis, rtl : Bool) => {
    key_delta(@ui.Keystroke::parse(text), axis, rtl, 5.0, 100.0)
  }
  for axis in [@ui.Axis::Horizontal, Vertical] {
    assert_eq(key("right", axis, false), Some(5.0))
    assert_eq(key("left", axis, false), Some(-5.0))
    assert_eq(key("up", axis, false), Some(5.0))
    assert_eq(key("down", axis, false), Some(-5.0))
    assert_eq(key("pageup", axis, false), Some(50.0))
    assert_eq(key("pagedown", axis, false), Some(-50.0))
    assert_eq(key("home", axis, false), Some(-100.0))
    assert_eq(key("end", axis, false), Some(100.0))
    assert_eq(key("a", axis, false), None)
    assert_eq(key("ctrl-right", axis, false), None)
    assert_eq(key("shift-home", axis, false), None)
  }
  // 横向的滑块在右到左的布局里往左增大，竖向的不受影响
  assert_eq(key("right", Horizontal, true), Some(-5.0))
  assert_eq(key("left", Horizontal, true), Some(5.0))
  assert_eq(key("up", Horizontal, true), Some(5.0))
  assert_eq(key("right", Vertical, true), Some(5.0))
}

///|
test "连续的滑块方向键走范围的百分之一，有步长时走一步" {
  for step in [0.0, -5.0, 0.0 / 0.0, 1.0 / 0.0] {
    assert_eq(accessibility_step(0.0, 200.0, step), 2.0)
  }
  assert_eq(accessibility_step(0.0, 100.0, 5.0), 5.0)
}

///|
test "按步移动：只动一个滑钮，落在步长格子上，不越过另一个滑钮和范围两端；不能移动的值原样返回" {
  same(
    step_thumb(Range(20.0, 60.0), false, 1.0, 0.0, 100.0, 1.0),
    Range(20.0, 61.0),
  )
  same(
    step_thumb(Range(20.0, 60.0), true, 5.0, 0.0, 100.0, 1.0),
    Range(25.0, 60.0),
  )
  // 不越过另一个
  same(
    step_thumb(Range(58.0, 60.0), true, 5.0, 0.0, 100.0, 1.0),
    Range(60.0, 60.0),
  )
  same(
    step_thumb(Range(58.0, 60.0), false, -5.0, 0.0, 100.0, 1.0),
    Range(58.0, 58.0),
  )
  // 单个值：`start` 没有意义，动的还是它
  same(step_thumb(Single(50.0), true, 1.0, 0.0, 100.0, 1.0), Single(51.0))
  // 从 min 数起的格子：3 起步长 5，从 8 走一步到 13，从 9 走一步到 13（9 先取到 8？不：
  // 目标 14 取整到 13）
  same(step_thumb(Single(8.0), false, 5.0, 3.0, 103.0, 5.0), Single(13.0))
  same(step_thumb(Single(9.0), false, 5.0, 3.0, 103.0, 5.0), Single(13.0))
  // NaN 值不会跳到 max；min 大于 max、起点超过终点的范围都不动
  let nan = step_thumb(Single(0.0 / 0.0), false, 1.0, 0.0, 100.0, 1.0)
  assert_true(nan.end().is_nan())
  same(step_thumb(Single(50.0), false, 1.0, 100.0, 0.0, 1.0), Single(50.0))
  same(
    step_thumb(Range(60.0, 20.0), true, 1.0, 0.0, 100.0, 1.0),
    Range(60.0, 20.0),
  )
}

///|
test "值和位置的换算：线性、对数、自定义；位置越界、不是有限数时夹住" {
  let linear : SliderScale = {
    min: 0.0,
    max: 200.0,
    step: 1.0,
    mapping: Linear,
  }
  let (a, b) = linear.percentages(Range(50.0, 150.0))
  assert_true(near_value(a, 0.25) && near_value(b, 0.75))
  assert_true(near_value(linear.percentage_to_value(0.25), 50.0))
  // 值超出范围：滑钮停在较近的一端，值本身不动
  let (_, over) = linear.percentages(Single(500.0))
  assert_eq(over, 1.0)
  // 对数：1 到 1000，10 在三分之一处
  let log : SliderScale = {
    min: 1.0,
    max: 1000.0,
    step: 0.0,
    mapping: Logarithmic,
  }
  let (_, third) = log.percentages(Single(10.0))
  assert_true(near_value(third, 1.0 / 3.0))
  assert_true(near_value(log.percentage_to_value(1.0 / 3.0), 10.0))
  assert_eq(log.percentage_to_value(0.0), 1.0)
  assert_eq(log.percentage_to_value(1.0), 1000.0)
  // 自定义：往返一致
  let custom : SliderScale = {
    min: 0.0,
    max: 100.0,
    step: 0.0,
    mapping: ValueMapping::custom(v => v * v / 10000.0, p => p.sqrt() * 100.0),
  }
  let (_, quarter) = custom.percentages(Single(50.0))
  assert_true(near_value(quarter, 0.25))
  assert_true(near_value(custom.percentage_to_value(0.25), 50.0))
  // 自定义的输入输出不是有限数或越界时夹住
  let wild : SliderScale = {
    min: 2.0,
    max: 10.0,
    step: 0.0,
    mapping: ValueMapping::custom(_ => 5.0, _ => 1.0 / 0.0),
  }
  let (_, p) = wild.percentages(Single(5.0))
  assert_eq(p, 1.0)
  assert_eq(wild.percentage_to_value(0.5), 2.0)
  let broken : SliderScale = {
    min: 2.0,
    max: 10.0,
    step: 0.0,
    mapping: ValueMapping::custom(_ => 0.0 / 0.0, _ => 20.0),
  }
  let (_, q) = broken.percentages(Single(5.0))
  assert_eq(q, 0.0)
  assert_eq(broken.percentage_to_value(0.5), 10.0)
}

///|
test "min 暂时比 max 大（构造过程中）也不会出非有限数" {
  let scale : SliderScale = {
    min: 150.0,
    max: 100.0,
    step: 1.0,
    mapping: Linear,
  }
  let (_, p) = scale.percentages(Single(120.0))
  assert_true(is_finite(p))
}

///|
test "按指针位置取值：取整到从 min 数起的步长；滑钮落在值上，不在指针处" {
  let scale : SliderScale = {
    min: 3.0,
    max: 103.0,
    step: 5.0,
    mapping: Linear,
  }
  // 轨道 100 长：6 的位置值是 9，在 8 和 13 之间
  same(scale.value_at(Single(0.0), 6.0, 100.0, false), Single(8.0))
  let quarter : SliderScale = {
    min: 0.0,
    max: 100.0,
    step: 25.0,
    mapping: Linear,
  }
  same(quarter.value_at(Single(0.0), 30.0, 100.0, false), Single(25.0))
  // 范围：拖起点到 40 取整成 50，终点再拖到 60 取整成 50，两个滑钮重合
  let range = quarter.value_at(Range(25.0, 75.0), 40.0, 100.0, true)
  same(range, Range(50.0, 75.0))
  same(quarter.value_at(range, 60.0, 100.0, false), Range(50.0, 50.0))
  // 起点拖不过终点，终点拖不过起点
  same(
    quarter.value_at(Range(25.0, 50.0), 90.0, 100.0, true),
    Range(50.0, 50.0),
  )
  same(
    quarter.value_at(Range(50.0, 75.0), 10.0, 100.0, false),
    Range(50.0, 50.0),
  )
  // 指针超出轨道：夹在两端
  same(quarter.value_at(Single(0.0), -30.0, 100.0, false), Single(0.0))
  same(quarter.value_at(Single(0.0), 130.0, 100.0, false), Single(100.0))
  // 步长为 0、负数、NaN、无穷：连续
  for step in [0.0, -5.0, 0.0 / 0.0, 1.0 / 0.0] {
    let continuous : SliderScale = {
      min: 0.0,
      max: 100.0,
      step,
      mapping: Linear,
    }
    let v = continuous.value_at(Single(0.0), 30.0, 100.0, false).end()
    assert_true(near_value(v, 30.0))
  }
}

///|
test "最近的滑钮：指针在两个滑钮的中点左边就是起点；右到左的滑块靠右边的是起点" {
  let scale : SliderScale = {
    min: 0.0,
    max: 100.0,
    step: 1.0,
    mapping: Linear,
  }
  assert_true(scale.is_nearer_start(Range(20.0, 60.0), 39.0, 100.0))
  assert_false(scale.is_nearer_start(Range(20.0, 60.0), 41.0, 100.0))
  // 两个滑钮重合时，指针在它们左边是起点，右边是终点
  assert_true(scale.is_nearer_start(Range(50.0, 50.0), 49.0, 100.0))
  assert_false(scale.is_nearer_start(Range(50.0, 50.0), 51.0, 100.0))
}

///|
test "范围的起点不会超过终点，终点不会低于起点" {
  same(Range(10.0, 20.0).set_start(30.0), Range(20.0, 20.0))
  same(Range(10.0, 20.0).set_end(5.0), Range(10.0, 10.0))
  same(Single(1.0).set_start(4.0), Single(4.0))
}
