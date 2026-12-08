// 用例的解析和布局。用例的 JSON 写法和 Rust 一侧（tools/taffy_conformance/src/model.rs）相同：
// 只用 GPUI 写得出的样式，缺省值就是 GPUI Style::default() 的值（display 缺省是 block）；
// 数字是像素，"50%" 是相对父节点的比例，"auto" 是自动；四条边按 [left, top, right, bottom]。
//
// 位置和尺寸的比较（diff）在这里：测试包 tests/taffy_conformance 用同一份。

///|
/// 用例的 JSON 不对。
#derive(Debug)
pub(all) suberror CaseError {
  InvalidCase(String)
}

///|
impl Show for CaseError with fn output(self : CaseError, logger) {
  match self {
    InvalidCase(message) => logger.write_string(message)
  }
}

///|
/// 用例里的一个节点。
pub(all) struct CaseNode {
  text : Text?
  style : Style
  children : Array[CaseNode]
}

///|
/// 一次布局用例：一棵树和可用空间。
pub(all) struct Case {
  available : Size[AvailableSpace]
  root : CaseNode
}

///|
/// 一个节点的结果：相对父节点的位置、尺寸、内容尺寸。
pub(all) struct NodeOut {
  x : Double
  y : Double
  w : Double
  h : Double
  cw : Double
  ch : Double
}

///|
/// 测试包里的一条记录：用例和 Taffy 0.15.0 的结果（先序遍历的 [x, y, w, h, cw, ch]）。
pub(all) struct Loaded {
  id : String
  family : String
  case : Case
  expected : Array[Array[Double]]
}

///|
/// 对象里 `key` 的值；不是对象时没有。
fn field(json : Json, key : String) -> Json? {
  if json is Object(fields) {
    fields.get(key)
  } else {
    None
  }
}

///|
fn number(json : Json) -> Double raise CaseError {
  match json {
    Number(v, ..) => v
    _ => raise InvalidCase("应当是数字")
  }
}

///|
/// 长度取值：数字是像素，"50%" 是比例，"auto" 是自动。
fn parse_val(json : Json) -> Dimension raise CaseError {
  match json {
    Number(v, ..) => @style.DimLength(v)
    String("auto") => @style.DimAuto
    String(s) =>
      if s.has_suffix("%") {
        let percent = @string.parse_double(s[:s.length() - 1]) catch {
          _ => raise InvalidCase("比例写法不对")
        }
        @style.DimPercent(percent / 100.0)
      } else {
        raise InvalidCase("长度写法不对")
      }
    _ => raise InvalidCase("长度写法不对")
  }
}

///|
fn parse_rect(json : Json) -> Rect[Dimension] raise CaseError {
  guard json is Array([left, top, right, bottom]) else {
    raise InvalidCase("四条边应当写成 [left, top, right, bottom]")
  }
  Rect(
    left=parse_val(left),
    top=parse_val(top),
    right=parse_val(right),
    bottom=parse_val(bottom),
  )
}

///|
fn parse_axes(json : Json) -> Size[Dimension] raise CaseError {
  guard json is Array([width, height]) else {
    raise InvalidCase("两个轴应当写成 [width, height]")
  }
  Size(width=parse_val(width), height=parse_val(height))
}

///|
fn parse_avail(json : Json) -> AvailableSpace raise CaseError {
  match json {
    Number(v, ..) => @geometry.AvailDefinite(v)
    String("min") => @geometry.AvailMinContent
    String("max") => @geometry.AvailMaxContent
    _ => raise InvalidCase("可用空间应当是数字、\"min\" 或 \"max\"")
  }
}

///|
fn parse_display(json : Json) -> Display raise CaseError {
  match json {
    String("block") => @style.DisplayBlock
    String("flex") => @style.DisplayFlex
    String("grid") => @style.DisplayGrid
    String("none") => @style.DisplayNone
    _ => raise InvalidCase("display 不对")
  }
}

///|
fn parse_position(json : Json) -> Position raise CaseError {
  match json {
    String("relative") => @style.PosRelative
    String("absolute") => @style.PosAbsolute
    _ => raise InvalidCase("position 不对")
  }
}

///|
fn parse_overflow(json : Json) -> Overflow raise CaseError {
  match json {
    String("visible") => @style.OverflowVisible
    String("hidden") => @style.OverflowHidden
    String("scroll") => @style.OverflowScroll
    _ => raise InvalidCase("overflow 不对")
  }
}

///|
fn parse_align(json : Json) -> AlignItems raise CaseError {
  match json {
    String("start") => @style.ItemsStart
    String("end") => @style.ItemsEnd
    String("flex_start") => @style.ItemsFlexStart
    String("flex_end") => @style.ItemsFlexEnd
    String("center") => @style.ItemsCenter
    String("baseline") => @style.ItemsBaseline
    String("stretch") => @style.ItemsStretch
    _ => raise InvalidCase("对齐方式不对")
  }
}

///|
fn parse_content_align(json : Json) -> AlignContent raise CaseError {
  match json {
    String("start") => @style.AlignStart
    String("end") => @style.AlignEnd
    String("flex_start") => @style.AlignFlexStart
    String("flex_end") => @style.AlignFlexEnd
    String("center") => @style.AlignCenter
    String("stretch") => @style.AlignStretch
    String("space_between") => @style.AlignSpaceBetween
    String("space_around") => @style.AlignSpaceAround
    String("space_evenly") => @style.AlignSpaceEvenly
    _ => raise InvalidCase("分布方式不对")
  }
}

///|
fn parse_direction(json : Json) -> FlexDirection raise CaseError {
  match json {
    String("row") => @style.FlexRow
    String("row_reverse") => @style.FlexRowReverse
    String("column") => @style.FlexColumn
    String("column_reverse") => @style.FlexColumnReverse
    _ => raise InvalidCase("flex_direction 不对")
  }
}

///|
fn parse_wrap(json : Json) -> FlexWrap raise CaseError {
  match json {
    String("no_wrap") => @style.FlexNoWrap
    String("wrap") => @style.FlexWrap
    String("wrap_reverse") => @style.FlexWrapReverse
    _ => raise InvalidCase("flex_wrap 不对")
  }
}

///|
/// GPUI 的网格模板 repeat(n, minmax(_, _))，写成 {"n": 3, "min": "zero" | "min_content" | "max_content"}。
fn parse_template(json : Json) -> Array[Dimension] raise CaseError {
  guard json is { "n": Number(n, ..), "min": String(min), .. } else {
    raise InvalidCase(
      "网格模板应当写成 {\"n\": 轨道数, \"min\": ...}",
    )
  }
  let (low, high) = match min {
    "zero" => (@style.DimLength(0.0), @style.DimFr(1.0))
    "min_content" => (@style.DimMinContent, @style.DimFr(1.0))
    "max_content" => (@style.DimLength(0.0), @style.DimMaxContent)
    _ => raise InvalidCase("网格模板的 min 不对")
  }
  [
    @style.DimRepeat(@style.RepeatCount(n.to_int()), [
      @style.DimMinMax(low, high),
    ]),
  ]
}

///|
/// 网格项的定位：GPUI 把 Range<GridPlacement> 的起点和终点各换成一个 Taffy 的
/// GridPlacement，所以“从第 2 条线起跨 2 格”是起点 Line(2)、终点 Span(2)。
fn parse_placement(json : Json) -> Line[GridPlacement] raise CaseError {
  guard json is Object(fields) else {
    raise InvalidCase("网格定位应当是对象")
  }
  let start = fields.get("start")
  let end = fields.get("end")
  let span = fields.get("span")
  if start is Some(Number(line, ..)) {
    let (first, last) = match end {
      Some(Number(last, ..)) =>
        (@style.PlaceLine(line.to_int()), @style.PlaceLine(last.to_int()))
      _ => (@style.PlaceLine(line.to_int()), parse_span(span))
    }
    return Line(start=first, end=last)
  }
  match span {
    Some(Number(_, ..)) => Line(start=parse_span(span), end=@style.PlaceAuto)
    None => Line(start=@style.PlaceAuto, end=@style.PlaceAuto)
    _ => raise InvalidCase("网格定位的 span 不对")
  }
}

///|
fn parse_span(span : Json?) -> GridPlacement raise CaseError {
  match span {
    Some(Number(k, ..)) => @style.PlaceSpan(k.to_int())
    None => @style.PlaceAuto
    _ => raise InvalidCase("网格定位的 span 不对")
  }
}

///|
/// 解析一个节点的样式：没写的字段保持 GPUI 的缺省值。
fn parse_style(json : Json) -> Style raise CaseError {
  guard json is Object(_) else { raise InvalidCase("样式应当是对象") }
  // GPUI 的缺省值：display 是 block，其余和 chicle 的缺省值相同
  let mut style = { ..Style::default(), display: @style.DisplayBlock, }
  match field(json, "display") {
    Some(v) => style = style.with_display(parse_display(v))
    None => ()
  }
  match field(json, "position") {
    Some(v) => style = style.with_position(parse_position(v))
    None => ()
  }
  match field(json, "inset") {
    Some(v) => style = style.with_inset(parse_rect(v))
    None => ()
  }
  match field(json, "size") {
    Some(v) => style = style.with_size(parse_axes(v))
    None => ()
  }
  match field(json, "min_size") {
    Some(v) => style = style.with_min_size(parse_axes(v))
    None => ()
  }
  match field(json, "max_size") {
    Some(v) => style = style.with_max_size(parse_axes(v))
    None => ()
  }
  match field(json, "margin") {
    Some(v) => style = style.with_margin(parse_rect(v))
    None => ()
  }
  match field(json, "padding") {
    Some(v) => style = style.with_padding(parse_rect(v))
    None => ()
  }
  match field(json, "border") {
    Some(v) => style = style.with_border(parse_rect(v))
    None => ()
  }
  match field(json, "gap") {
    Some(v) => style = style.with_gap(parse_axes(v))
    None => ()
  }
  match field(json, "overflow") {
    Some(Array([x, y])) =>
      style = style.with_overflow({
        x: parse_overflow(x),
        y: parse_overflow(y),
      })
    Some(_) => raise InvalidCase("overflow 应当写成 [x, y]")
    None => ()
  }
  match field(json, "aspect_ratio") {
    Some(v) => style = style.with_aspect_ratio(number(v))
    None => ()
  }
  match field(json, "align_items") {
    Some(v) => style = style.with_align_items(parse_align(v))
    None => ()
  }
  match field(json, "align_self") {
    Some(v) => style = style.with_align_self(parse_align(v))
    None => ()
  }
  match field(json, "align_content") {
    Some(v) => style = style.with_align_content(parse_content_align(v))
    None => ()
  }
  match field(json, "justify_content") {
    Some(v) => style = style.with_justify_content(parse_content_align(v))
    None => ()
  }
  match field(json, "flex_direction") {
    Some(v) => style = style.with_flex_direction(parse_direction(v))
    None => ()
  }
  match field(json, "flex_wrap") {
    Some(v) => style = style.with_flex_wrap(parse_wrap(v))
    None => ()
  }
  match field(json, "flex_basis") {
    Some(v) => style = style.with_flex_basis(parse_val(v))
    None => ()
  }
  match field(json, "flex_grow") {
    Some(v) => style = style.with_flex_grow(number(v))
    None => ()
  }
  match field(json, "flex_shrink") {
    Some(v) => style = style.with_flex_shrink(number(v))
    None => ()
  }
  match field(json, "grid_rows") {
    Some(v) => style = style.with_grid_template_rows(parse_template(v))
    None => ()
  }
  match field(json, "grid_cols") {
    Some(v) => style = style.with_grid_template_columns(parse_template(v))
    None => ()
  }
  match field(json, "grid_row") {
    Some(v) => style = style.with_grid_row(parse_placement(v))
    None => ()
  }
  match field(json, "grid_col") {
    Some(v) => style = style.with_grid_column(parse_placement(v))
    None => ()
  }
  style
}

///|
fn parse_text(json : Json) -> Text raise CaseError {
  guard json
    is {
      "w": Array(words),
      "sp": Number(space, ..),
      "lh": Number(line_height, ..),
      ..
    } else {
    raise InvalidCase(
      "文字应当写成 {\"w\": [词宽], \"sp\": 词间距, \"lh\": 行高}",
    )
  }
  let widths = []
  for word in words {
    widths.push(number(word))
  }
  { words: widths, space, line_height, }
}

///|
fn parse_node(json : Json) -> CaseNode raise CaseError {
  guard json is { "style"? : style, "children"? : children, "text"? : text, .. } else {
    raise InvalidCase("节点应当是对象")
  }
  let parsed_children = []
  match children {
    Some(Array(items)) =>
      for child in items {
        parsed_children.push(parse_node(child))
      }
    Some(_) => raise InvalidCase("children 应当是数组")
    None => ()
  }
  {
    text: match text {
      Some(t) => Some(parse_text(t))
      None => None
    },
    style: match style {
      Some(s) => parse_style(s)
      None => { ..Style::default(), display: @style.DisplayBlock, }
    },
    children: parsed_children,
  }
}

///|
/// 解析一条用例：{"available": [宽, 高], "root": 节点}。
pub fn parse_case(json : Json) -> Case raise CaseError {
  guard json is { "available": Array([width, height]), "root": root, .. } else {
    raise InvalidCase("用例应当有 available 和 root")
  }
  {
    available: Size(width=parse_avail(width), height=parse_avail(height)),
    root: parse_node(root),
  }
}

///|
/// 解析测试包里的一条记录：{"id", "f", "c": 用例, "e": Taffy 的结果}。
pub fn parse_record(json : Json) -> Loaded raise CaseError {
  guard json
    is { "id": String(id), "f"? : family, "c": case, "e": Array(expected), .. } else {
    raise InvalidCase("记录应当有 id、c 和 e")
  }
  let rows = []
  for row in expected {
    guard row is Array([x, y, w, h, cw, ch]) else {
      raise InvalidCase("结果应当是 [x, y, w, h, cw, ch]")
    }
    rows.push([
      number(x),
      number(y),
      number(w),
      number(h),
      number(cw),
      number(ch),
    ])
  }
  {
    id,
    family: match family {
      Some(String(f)) => f
      _ => ""
    },
    case: parse_case(case),
    expected: rows,
  }
}

///|
/// 建树：先序给每个节点记下编号，和 Taffy 一侧收集结果的顺序一致。
fn build_node(
  tree : @tree.ChicleTree[Text],
  node : CaseNode,
  ids : Array[Int32],
) -> Int32 raise @tree.ChicleError {
  // 先占住这一层的位置，子节点排在后面
  let slot = ids.length()
  ids.push(-1)
  let id = if node.children.is_empty() {
    match node.text {
      // 没有子节点也没有文字的节点：测量函数给出 0 x 0，不用挂上下文
      Some(text) => tree.new_leaf_with_context(node.style, text)
      None => tree.new_leaf(node.style)
    }
  } else {
    let child_ids = []
    for child in node.children {
      child_ids.push(build_node(tree, child, ids))
    }
    tree.new_with_children(node.style, child_ids)
  }
  ids[slot] = id
  id
}

///|
/// 按 GPUI 的做法在 chicle 里布局这条用例：不取整，叶子交给测量函数。
pub fn layout_case(case : Case) -> Array[NodeOut] raise @tree.ChicleError {
  let tree : @tree.ChicleTree[Text] = ChicleTree()
  tree.disable_rounding()
  let ids : Array[Int32] = []
  let root = build_node(tree, case.root, ids)
  tree.compute_layout_with_measure(root, case.available, fn(
    known,
    available,
    _node,
    context,
    _style,
  ) {
    match context {
      Some(text) => text_measure(known, available, text)
      None => { width: 0.0, height: 0.0, }
    }
  })
  let out = []
  for id in ids {
    let layout = tree.layout(id)
    out.push({
      x: layout.location.x,
      y: layout.location.y,
      w: layout.size.width,
      h: layout.size.height,
      cw: layout.content_size.width,
      ch: layout.content_size.height,
    })
  }
  out
}
