// Copyright 2025 International Digital Economy Academy
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

///|
/// 块级布局和 Taffy 0.15.0 对照（GPUI 用的特性，关掉取整）。下面每个测试的树用
/// 和探针（Rust 里直接调用 Taffy）相同的写法描述：`(key=value ... 子节点...)`，
/// `ls=WxH` 是按内容定尺寸的叶子，`t=WxLHxn` 是文字叶子（一行宽 `W`、行高 `LH`、
/// `n` 个等宽的词，宽度不够时折行），没写 `d=` 的节点都是块级，`pos=abs` 是绝对
/// 定位。期望值是探针输出的每个节点的 `x y w h`（先序遍历）。
///
/// 没有写进来的情形（都是 chicle 的 flex 自己和 Taffy 不同，和块级无关）：不换行
/// 的 flex 横排把交叉轴间距算进内容高度（`p8`、`v4`、`x10`–`x13`、`x18`、`x19`），
/// flex 容器里绝对定位的子元素没有按 Taffy 的 `inset` 规则算（`j18`）。
struct Leaf {
  kind : Int32
  a : Double
  b : Double
  c : Double
}

///|
struct N {
  atoms : Array[String]
  children : Array[N]
}

///|
struct B {
  id : Int32
  kids : Array[B]
}

///|
fn tokens(s : String) -> Array[String] {
  let chars = s.to_array()
  let n = chars.length()
  let out : Array[String] = []
  let cur = StringBuilder()
  let mut has = false
  let ws = fn(c : Char) { c == ' ' || c == '\n' || c == '\t' || c == '\r' }
  let flush = fn() {
    if has {
      out.push(cur.to_string())
      cur.reset()
      has = false
    } else {
      ()
    }
  }
  let mut i = 0
  while i < n {
    let c = chars[i]
    if ws(c) {
      flush()
      i += 1
    } else if c == ';' {
      while i < n && chars[i] != '\n' {
        i += 1
      }
    } else if c == '(' || c == ')' {
      flush()
      if c == '(' {
        out.push("(")
      } else {
        out.push(")")
      }
      i += 1
    } else {
      cur.write_char(c)
      has = true
      i += 1
    }
  }
  flush()
  out
}

///|
struct P {
  toks : Array[String]
  mut i : Int32
}

///|
fn p_next(p : P) -> String {
  let t = p.toks[p.i]
  p.i += 1
  t
}

///|
fn p_peek(p : P) -> String {
  if p.i < p.toks.length() {
    p.toks[p.i]
  } else {
    ""
  }
}

///|
fn p_node(p : P) -> N {
  if p_next(p) != "(" {
    abort("expected (")
  }
  let atoms : Array[String] = []
  let children : Array[N] = []
  while p_peek(p) != ")" {
    if p_peek(p) == "(" {
      children.push(p_node(p))
    } else {
      atoms.push(p_next(p))
    }
  }
  ignore(p_next(p))
  { atoms, children, }
}

///|
fn dim(v : String) -> @style.Dimension {
  if v == "auto" {
    return DimAuto
  }
  if v == "min" {
    return DimMinContent
  }
  if v == "max" {
    return DimMaxContent
  }
  if v.has_suffix("%") {
    return DimPercent(num(v[:v.length() - 1].to_owned()) / 100.0)
  }
  DimLength(num(v))
}

///|
fn num(v : String) -> Double {
  @string.parse_double(v) catch {
    _ => 0.0
  }
}

///|
fn align(v : String) -> @style.AlignItems {
  match v {
    "start" => ItemsStart
    "end" => ItemsEnd
    "center" => ItemsCenter
    "stretch" => ItemsStretch
    "baseline" => ItemsBaseline
    "fs" => ItemsFlexStart
    _ => ItemsFlexEnd
  }
}

///|
fn content(v : String) -> @style.AlignContent {
  match v {
    "start" => AlignStart
    "end" => AlignEnd
    "center" => AlignCenter
    "stretch" => AlignStretch
    "between" => AlignSpaceBetween
    "around" => AlignSpaceAround
    _ => AlignSpaceEvenly
  }
}

///|
fn overflow(v : String) -> @style.Overflow {
  match v {
    "v" => OverflowVisible
    "c" => OverflowClip
    "h" => OverflowHidden
    _ => OverflowScroll
  }
}

///|
fn avail(v : String) -> @geometry.AvailableSpace {
  if v == "min" {
    AvailMinContent
  } else if v == "max" {
    AvailMaxContent
  } else {
    AvailDefinite(num(v))
  }
}

///|
fn split_char(s : String, sep : Char) -> Array[String] {
  let parts : Array[String] = []
  let st = StringBuilder()
  for c in s {
    if c == sep {
      parts.push(st.to_string())
      st.reset()
    } else {
      st.write_char(c)
    }
  }
  parts.push(st.to_string())
  parts
}

///|
fn leaf_spec(v : String) -> (Double, Double, Double) {
  let parts = split_char(v, 'x')
  (
    num(parts[0]),
    num(parts[1]),
    if parts.length() > 2 {
      num(parts[2])
    } else {
      1.0
    },
  )
}

///|
fn build(tree : @tree.ChicleTree[Leaf], n : N) -> B {
  let mut s = @style.Style::default()
  let mut leaf : Leaf? = None
  let mut explicit_display = false
  for a in n.atoms {
    let kv = split_char(a, '=')
    let k = kv[0]
    let v = if kv.length() > 1 { kv[1] } else { "" }
    match k {
      "d" => {
        explicit_display = true
        s = {
          ..s,
          display: match v {
            "block" => DisplayBlock
            "grid" => DisplayGrid
            "none" => DisplayNone
            _ => DisplayFlex
          },
        }
      }
      "pos" => s = { ..s, position: PosAbsolute, }
      "w" => s = { ..s, size: { ..s.size, width: dim(v), }, }
      "h" => s = { ..s, size: { ..s.size, height: dim(v), }, }
      "minw" => s = { ..s, min_size: { ..s.min_size, width: dim(v), }, }
      "minh" => s = { ..s, min_size: { ..s.min_size, height: dim(v), }, }
      "maxw" => s = { ..s, max_size: { ..s.max_size, width: dim(v), }, }
      "maxh" => s = { ..s, max_size: { ..s.max_size, height: dim(v), }, }
      "mt" => s = { ..s, margin: { ..s.margin, top: dim(v), }, }
      "mr" => s = { ..s, margin: { ..s.margin, right: dim(v), }, }
      "mb" => s = { ..s, margin: { ..s.margin, bottom: dim(v), }, }
      "ml" => s = { ..s, margin: { ..s.margin, left: dim(v), }, }
      "m" =>
        s = {
          ..s,
          margin: { top: dim(v), right: dim(v), bottom: dim(v), left: dim(v), },
        }
      "pt" => s = { ..s, padding: { ..s.padding, top: dim(v), }, }
      "pr" => s = { ..s, padding: { ..s.padding, right: dim(v), }, }
      "pb" => s = { ..s, padding: { ..s.padding, bottom: dim(v), }, }
      "pl" => s = { ..s, padding: { ..s.padding, left: dim(v), }, }
      "p" =>
        s = {
          ..s,
          padding: { top: dim(v), right: dim(v), bottom: dim(v), left: dim(v), },
        }
      "bt" => s = { ..s, border: { ..s.border, top: dim(v), }, }
      "br" => s = { ..s, border: { ..s.border, right: dim(v), }, }
      "bb" => s = { ..s, border: { ..s.border, bottom: dim(v), }, }
      "bl" => s = { ..s, border: { ..s.border, left: dim(v), }, }
      "b" =>
        s = {
          ..s,
          border: { top: dim(v), right: dim(v), bottom: dim(v), left: dim(v), },
        }
      "it" => s = { ..s, inset: { ..s.inset, top: dim(v), }, }
      "ir" => s = { ..s, inset: { ..s.inset, right: dim(v), }, }
      "ib" => s = { ..s, inset: { ..s.inset, bottom: dim(v), }, }
      "il" => s = { ..s, inset: { ..s.inset, left: dim(v), }, }
      "i" =>
        s = {
          ..s,
          inset: { top: dim(v), right: dim(v), bottom: dim(v), left: dim(v), },
        }
      "ox" => s = { ..s, overflow: { x: overflow(v), y: s.overflow.y, }, }
      "oy" => s = { ..s, overflow: { x: s.overflow.x, y: overflow(v), }, }
      "gx" => s = { ..s, gap: { ..s.gap, width: dim(v), }, }
      "gy" => s = { ..s, gap: { ..s.gap, height: dim(v), }, }
      "g" => s = { ..s, gap: { width: dim(v), height: dim(v), }, }
      "ai" => s = { ..s, align_items: Some(align(v)), }
      "as" => s = { ..s, align_self: Some(align(v)), }
      "js" => s = { ..s, justify_self: Some(align(v)), }
      "ji" => s = { ..s, justify_items: Some(align(v)), }
      "ac" => s = { ..s, align_content: Some(content(v)), }
      "jc" => s = { ..s, justify_content: Some(content(v)), }
      "fd" =>
        s = {
          ..s,
          flex_direction: match v {
            "row" => FlexRow
            "col" => FlexColumn
            "rr" => FlexRowReverse
            _ => FlexColumnReverse
          },
        }
      "wrap" => s = { ..s, flex_wrap: FlexWrap, }
      "fg" => s = { ..s, flex_grow: num(v), }
      "fs" => s = { ..s, flex_shrink: num(v), }
      "fb" => s = { ..s, flex_basis: dim(v), }
      "ar" => s = { ..s, aspect_ratio: Some(num(v)), }
      "sw" => s = { ..s, scrollbar_width: num(v), }
      "ls" => {
        let (w, h, _) = leaf_spec(v)
        leaf = Some({ kind: 1, a: w, b: h, c: 0.0, })
      }
      "t" => {
        let (w, lh, n) = leaf_spec(v)
        leaf = Some({ kind: 2, a: w, b: lh, c: n, })
      }
      _ => println("unknown key \{k}")
    }
  }
  // GPUI 的 div() 默认是块级
  if !explicit_display {
    s = { ..s, display: DisplayBlock, }
  }
  if n.children.is_empty() {
    let id = match leaf {
      Some(l) => tree.new_leaf_with_context(s, l)
      None => tree.new_leaf(s)
    }
    { id, kids: [], }
  } else {
    let kids : Array[B] = []
    let ids : Array[Int32] = []
    for c in n.children {
      let b = build(tree, c)
      kids.push(b)
      ids.push(b.id)
    }
    let id = tree.new_with_children(s, ids)
    { id, kids, }
  }
}

///|
fn leaf_size(
  l : Leaf?,
  known : @geometry.Size[Double?],
  available : @geometry.Size[@geometry.AvailableSpace],
) -> @geometry.Size[Double] {
  let l = match l {
    Some(l) => l
    None => return { width: 0.0, height: 0.0, }
  }
  if l.kind == 1 {
    let w = match known.width {
      Some(w) => w
      None =>
        match available.width {
          AvailDefinite(v) => v
          _ => l.a
        }
    }
    { width: w, height: known.height.unwrap_or(l.b), }
  } else {
    let wrap : Double? = match known.width {
      Some(w) => Some(w)
      None =>
        match available.width {
          AvailDefinite(v) => Some(v)
          _ => None
        }
    }
    let word = l.a / l.c
    let per_line = fn(w : Double) {
      let p = (w / word).floor()
      if p < 1.0 {
        1.0
      } else if p > l.c {
        l.c
      } else {
        p
      }
    }
    let height = match known.height {
      Some(h) => h
      None =>
        match wrap {
          None => l.b
          Some(w) =>
            if l.a <= w {
              l.b
            } else {
              (l.c / per_line(w)).ceil() * l.b
            }
        }
    }
    let width = match known.width {
      Some(w) => w
      None =>
        match wrap {
          None => l.a
          Some(w) => if l.a <= w { l.a } else { per_line(w) * word }
        }
    }
    { width, height, }
  }
}

///|
fn measure(
  known : @geometry.Size[Double?],
  available : @geometry.Size[@geometry.AvailableSpace],
  _node : @tree.NodeId,
  ctx : Leaf?,
  _style : @style.Style,
) -> @geometry.Size[Double] {
  leaf_size(ctx, known, available)
}

///|

///|
fn check_block_layout(
  case : String,
  src : String,
  aw : String,
  ah : String,
  expected : Array[String],
) -> Unit {
  let p : P = { toks: tokens(src), i: 0, }
  let n = p_node(p)
  let tree : @tree.ChicleTree[Leaf] = ChicleTree()
  tree.disable_rounding()
  let root = build(tree, n)
  let out = StringBuilder()
  let failure = Ref(false)
  try {
    tree.compute_layout_with_measure(
      root.id,
      Size(width=avail(aw), height=avail(ah)),
      measure,
    )
    walk(tree, root, 0, out)
  } catch {
    _ => failure.val = true
  }
  if failure.val {
    abort("\{case}: layout failed")
  }
  let actual : Array[String] = []
  for line in out.to_string().trim().split("\n") {
    actual.push(line.to_owned().trim().to_owned())
  }
  if actual != expected {
    abort(
      "\{case}: block layout differs from Taffy 0.15.0\nexpected:\n\{expected.join("\n")}\nactual:\n\{actual.join("\n")}",
    )
  }
}

///|
/// 按先序遍历写下每个节点的 `x y w h`，一行一个节点
fn walk(
  tree : @tree.ChicleTree[Leaf],
  b : B,
  idx : Int32,
  out : StringBuilder,
) -> Unit raise @tree.ChicleError {
  ignore(idx)
  let l = tree.layout(b.id)
  out.write_string(
    "\{l.location.x} \{l.location.y} \{l.size.width} \{l.size.height}\n",
  )
  let mut next = idx + 1
  for k in b.kids {
    walk(tree, k, next, out)
    next += count(k)
  }
}

///|
fn count(b : B) -> Int32 {
  let mut n = 1
  for k in b.kids {
    n += count(k)
  }
  n
}

///|
test "block matches taffy: a1 row>block>leaf" {
  check_block_layout(
    "a1",
    "(d=flex w=400 h=300 (d=block (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 100 300", "0 0 100 20"],
  )
}

///|
test "block matches taffy: a2 row>block>block(p10)>leaf" {
  check_block_layout(
    "a2",
    "(d=flex w=400 h=300 (d=block (d=block p=10 (ls=100x20))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 120 300", "0 0 120 40", "10 10 100 20"],
  )
}

///|
test "block matches taffy: a3 row>block>block(w50%)>leaf" {
  check_block_layout(
    "a3",
    "(d=flex w=400 h=300 (d=block (d=block w=50% (ls=100x20))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 100 300", "0 0 50 20", "0 0 50 20"],
  )
}

///|
test "block matches taffy: a4 row>block(m20)>leaf" {
  check_block_layout(
    "a4",
    "(d=flex w=400 h=300 (d=block m=20 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "20 20 100 260", "0 0 100 20"],
  )
}

///|
test "block matches taffy: a5 row>block>text" {
  check_block_layout(
    "a5",
    "(d=flex w=400 h=300 (d=block (t=300x14x10)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 300 300", "0 0 300 14"],
  )
}

///|
test "block matches taffy: a6 row>block(minw120)>leaf" {
  check_block_layout(
    "a6",
    "(d=flex w=400 h=300 (d=block minw=120 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 120 300", "0 0 120 20"],
  )
}

///|
test "block matches taffy: a7 row>block(maxw80)>leaf" {
  check_block_layout(
    "a7",
    "(d=flex w=400 h=300 (d=block maxw=80 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 80 300", "0 0 80 20"],
  )
}

///|
test "block matches taffy: a8 row>block(ox h)>leaf" {
  check_block_layout(
    "a8",
    "(d=flex w=400 h=300 (d=block ox=h (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 100 300", "0 0 100 20"],
  )
}

///|
test "block matches taffy: a9 end,ai start)>block>leaf+leaf row(jc" {
  check_block_layout(
    "a9",
    "(d=flex w=400 h=300 jc=end ai=start (d=block (ls=100x20) (ls=50x30)))",
    "400",
    "300",
    ["0 0 400 300", "300 0 100 50", "0 0 100 20", "0 20 100 30"],
  )
}

///|
test "block matches taffy: a10 row>block(fg1)>leaf" {
  check_block_layout(
    "a10",
    "(d=flex w=400 h=300 (d=block fg=1 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 300", "0 0 400 20"],
  )
}

///|
test "block matches taffy: a11 row>block>leaf,leaf" {
  check_block_layout(
    "a11",
    "(d=flex w=400 h=300 (d=block (ls=100x20) (ls=150x10)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 150 300", "0 0 150 20", "0 20 150 10"],
  )
}

///|
test "block matches taffy: a12 row(300)>block(w200)>leaf" {
  check_block_layout(
    "a12",
    "(d=flex w=300 h=300 (d=block w=200 (ls=100x20)))",
    "300",
    "300",
    ["0 0 300 300", "0 0 200 300", "0 0 200 20"],
  )
}

///|
test "block matches taffy: a13 center)>block>padded block row(ai" {
  check_block_layout(
    "a13",
    "(d=flex w=400 h=300 ai=center (d=block (d=block p=10 (t=100x14))))",
    "400",
    "300",
    ["0 0 400 300", "0 133 120 34", "0 0 120 34", "10 10 100 14"],
  )
}

///|
test "block matches taffy: a14 row>block>block(m10)>leaf" {
  check_block_layout(
    "a14",
    "(d=flex w=400 h=300 (d=block (d=block m=10 (ls=100x20))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 120 300", "10 10 100 20", "0 0 100 20"],
  )
}

///|
test "block matches taffy: a15 row>block(p=10 b=2)>leaf" {
  check_block_layout(
    "a15",
    "(d=flex w=400 h=300 (d=block p=10 b=2 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 124 300", "12 12 100 20"],
  )
}

///|
test "block matches taffy: a16 row>block(gap,ai,jc)>leaf,leaf" {
  check_block_layout(
    "a16",
    "(d=flex w=400 h=300 (d=block g=20 ai=center jc=center (ls=100x20) (ls=150x10)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 150 300", "0 0 150 20", "0 20 150 10"],
  )
}

///|
test "block matches taffy: a17 row>block>leaf,abs leaf" {
  check_block_layout(
    "a17",
    "(d=flex w=400 h=300 (d=block (ls=100x20) (pos=abs i=0 (ls=20x20))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 100 300", "0 0 100 20", "0 0 100 300", "0 0 100 20"],
  )
}

///|
test "block matches taffy: b1 col>block>leaf" {
  check_block_layout(
    "b1",
    "(d=flex fd=col w=400 h=300 (d=block (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 20", "0 0 400 20"],
  )
}

///|
test "block matches taffy: b2 col>block>block(h10),block(h20)" {
  check_block_layout(
    "b2",
    "(d=flex fd=col w=400 h=300 (d=block (d=block h=10) (d=block h=20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 30", "0 0 400 10", "0 10 400 20"],
  )
}

///|
test "block matches taffy: b3 col(ai start)>block>leaf" {
  check_block_layout(
    "b3",
    "(d=flex fd=col ai=start w=400 h=300 (d=block (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 20", "0 0 400 20"],
  )
}

///|
test "block matches taffy: b4 col>block(p10 b2)>block(p5)>leaf" {
  check_block_layout(
    "b4",
    "(d=flex fd=col w=400 h=300 (d=block p=10 b=2 (d=block p=5 (ls=100x20))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 54", "12 12 376 30", "5 5 366 20"],
  )
}

///|
test "block matches taffy: b5 col>block(h50%)>leaf" {
  check_block_layout(
    "b5",
    "(d=flex fd=col w=400 h=300 (d=block h=50% (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 150", "0 0 400 20"],
  )
}

///|
test "block matches taffy: b6 col>block>block(w50%)>leaf" {
  check_block_layout(
    "b6",
    "(d=flex fd=col w=400 h=300 (d=block (d=block w=50% (ls=100x20))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 20", "0 0 200 20", "0 0 200 20"],
  )
}

///|
test "block matches taffy: b7 col>block(minh100)>leaf" {
  check_block_layout(
    "b7",
    "(d=flex fd=col w=400 h=300 (d=block minh=100 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 100", "0 0 400 20"],
  )
}

///|
test "block matches taffy: b8 col(200)>block>text" {
  check_block_layout(
    "b8",
    "(d=flex fd=col w=200 h=300 (d=block (t=300x14x10)))",
    "200",
    "300",
    ["0 0 200 300", "0 0 200 28", "0 0 200 28"],
  )
}

///|
test "block matches taffy: b9 col>block(mb10 mt20)>leaf" {
  check_block_layout(
    "b9",
    "(d=flex fd=col w=400 h=300 (d=block mt=20 mb=10 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 20 400 20", "0 0 400 20"],
  )
}

///|
test "block matches taffy: b10 col>block(h50%)>block(h50%)>leaf" {
  check_block_layout(
    "b10",
    "(d=flex fd=col w=400 h=300 (d=block h=50% (d=block h=50% (ls=100x20))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 150", "0 0 400 75", "0 0 400 20"],
  )
}

///|
test "block matches taffy: b11 col>block(ox h)>leaf(100x200)" {
  check_block_layout(
    "b11",
    "(d=flex fd=col w=400 h=300 (d=block ox=h (ls=100x200)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 200", "0 0 400 200"],
  )
}

///|
test "block matches taffy: b12 col>block>padded text" {
  check_block_layout(
    "b12",
    "(d=flex fd=col w=400 h=300 (d=block (d=block p=10 (t=100x14))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 34", "0 0 400 34", "10 10 380 14"],
  )
}

///|
test "block matches taffy: c1 root block>block>block>leaf" {
  check_block_layout(
    "c1",
    "(d=block w=400 h=300 (d=block (d=block (ls=100x20))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 20", "0 0 400 20", "0 0 400 20"],
  )
}

///|
test "block matches taffy: c2 root>block(m10)>block(m10)>leaf" {
  check_block_layout(
    "c2",
    "(d=block w=400 h=300 (d=block m=10 (d=block m=10 (ls=100x20))))",
    "400",
    "300",
    ["0 0 400 300", "10 10 380 20", "10 0 360 20", "0 0 360 20"],
  )
}

///|
test "block matches taffy: c3 root>block(p10)>block(p10)>leaf" {
  check_block_layout(
    "c3",
    "(d=block w=400 h=300 (d=block p=10 (d=block p=10 (ls=100x20))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 60", "10 10 380 40", "10 10 360 20"],
  )
}

///|
test "block matches taffy: c4 root>block(b5)>block(p10)>leaf" {
  check_block_layout(
    "c4",
    "(d=block w=400 h=300 (d=block b=5 (d=block p=10 (ls=100x20))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 50", "5 5 390 40", "10 10 370 20"],
  )
}

///|
test "block matches taffy: c5 root>block(w200)>block>leaf" {
  check_block_layout(
    "c5",
    "(d=block w=400 h=300 (d=block w=200 (d=block (ls=100x20))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 200 20", "0 0 200 20", "0 0 200 20"],
  )
}

///|
test "block matches taffy: c6 root>block(ox h)>block(p10)>block>leaf" {
  check_block_layout(
    "c6",
    "(d=block w=400 h=300 (d=block ox=h (d=block p=10 (d=block (ls=100x20)))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 40", "0 0 400 40", "10 10 380 20", "0 0 380 20"],
  )
}

///|
test "block matches taffy: d1 siblings" {
  check_block_layout(
    "d1",
    "(d=block w=400 h=300 (d=block h=10 mb=20) (d=block h=10 mt=30))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 10", "0 40 400 10"],
  )
}

///|
test "block matches taffy: d2 siblings negative" {
  check_block_layout(
    "d2",
    "(d=block w=400 h=300 (d=block h=10 mb=20) (d=block h=10 mt=-10))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 10", "0 20 400 10"],
  )
}

///|
test "block matches taffy: d3 parent-first child" {
  check_block_layout(
    "d3",
    "(d=block w=400 h=300 (d=block (d=block mt=30 h=10)))",
    "400",
    "300",
    ["0 0 400 300", "0 30 400 10", "0 0 400 10"],
  )
}

///|
test "block matches taffy: d4 parent-last child" {
  check_block_layout(
    "d4",
    "(d=block w=400 h=300 (d=block (d=block h=10 mb=30)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 10", "0 0 400 10"],
  )
}

///|
test "block matches taffy: d5 by padding blocked" {
  check_block_layout(
    "d5",
    "(d=block w=400 h=300 (d=block p=10 (d=block mt=30 h=10)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 60", "10 40 380 10"],
  )
}

///|
test "block matches taffy: d6 by border blocked" {
  check_block_layout(
    "d6",
    "(d=block w=400 h=300 (d=block b=5 (d=block mt=30 h=10)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 50", "5 35 390 10"],
  )
}

///|
test "block matches taffy: d7 by height blocked" {
  check_block_layout(
    "d7",
    "(d=block w=400 h=300 (d=block h=100 (d=block mt=30 h=10)))",
    "400",
    "300",
    ["0 0 400 300", "0 30 400 100", "0 0 400 10"],
  )
}

///|
test "block matches taffy: d8 block between empty" {
  check_block_layout(
    "d8",
    "(d=block w=400 h=300 (d=block h=10 mb=20) (d=block mt=30 mb=40) (d=block h=10 mt=5))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 10", "0 40 400 0", "0 50 400 10"],
  )
}

///|
test "block matches taffy: d9 hidden parent overflow" {
  check_block_layout(
    "d9",
    "(d=block w=400 h=300 (d=block ox=h (d=block mt=30 h=10)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 40", "0 30 400 10"],
  )
}

///|
test "block matches taffy: d10 leaf between empty" {
  check_block_layout(
    "d10",
    "(d=block w=400 h=300 (d=block h=10 mb=20) (ls=100x0 mt=30 mb=40) (d=block h=10 mt=5))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 10", "0 40 400 0", "0 50 400 10"],
  )
}

///|
test "block matches taffy: d11 in block flex child" {
  check_block_layout(
    "d11",
    "(d=block w=400 h=300 (d=block h=10 mb=20) (d=flex h=10 mt=30))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 10", "0 40 400 10"],
  )
}

///|
test "block matches taffy: d12 in block flex child first" {
  check_block_layout(
    "d12",
    "(d=block w=400 h=300 (d=flex h=10 mt=30))",
    "400",
    "300",
    ["0 0 400 300", "0 30 400 10"],
  )
}

///|
test "block matches taffy: d13 plain block flex first child of" {
  check_block_layout(
    "d13",
    "(d=block w=400 h=300 (d=block (d=flex h=10 mt=30)))",
    "400",
    "300",
    ["0 0 400 300", "0 30 400 10", "0 0 400 10"],
  )
}

///|
test "block matches taffy: d14 margin inside min-height keeps bottom" {
  check_block_layout(
    "d14",
    "(d=block w=400 h=300 (d=block (d=block minh=20 (d=block h=10 mb=30))) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 20", "0 0 400 20", "0 0 400 10", "0 20 400 10"],
  )
}

///|
test "block matches taffy: d15 than content min-height larger" {
  check_block_layout(
    "d15",
    "(d=block w=400 h=300 (d=block (d=block minh=60 (d=block h=10 mb=30))) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 60", "0 0 400 60", "0 0 400 10", "0 60 400 10"],
  )
}

///|
test "block matches taffy: d16 percent margins" {
  check_block_layout(
    "d16",
    "(d=block w=400 h=300 (d=block h=10 mb=10%) (d=block h=10 mt=5%))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 10", "0 50 400 10"],
  )
}

///|
test "block matches taffy: d17 collapse chain nested" {
  check_block_layout(
    "d17",
    "(d=block w=400 h=300 (d=block (d=block (d=block mt=30 h=10))))",
    "400",
    "300",
    ["0 0 400 300", "0 30 400 10", "0 0 400 10", "0 0 400 10"],
  )
}

///|
test "block matches taffy: d18 child margins own and" {
  check_block_layout(
    "d18",
    "(d=block w=400 h=300 (d=block mt=10 mb=15 (d=block mt=30 h=10 mb=40)) (d=block h=5))",
    "400",
    "300",
    ["0 0 400 300", "0 30 400 10", "0 0 400 10", "0 80 400 5"],
  )
}

///|
test "block matches taffy: d19 leaves only empty" {
  check_block_layout(
    "d19",
    "(d=block w=400 h=300 (ls=50x0 mt=10 mb=30) (ls=50x0 mt=20))",
    "400",
    "300",
    ["0 0 400 300", "0 10 400 0", "0 30 400 0"],
  )
}

///|
test "block matches taffy: d20 with padding empty block" {
  check_block_layout(
    "d20",
    "(d=block w=400 h=300 (d=block p=5 mt=10 mb=30) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 10 400 10", "0 50 400 10"],
  )
}

///|
test "block matches taffy: d21 with minh empty block" {
  check_block_layout(
    "d21",
    "(d=block w=400 h=300 (d=block minh=10 mt=10 mb=30) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 10 400 10", "0 50 400 10"],
  )
}

///|
test "block matches taffy: d22 empty blocks two" {
  check_block_layout(
    "d22",
    "(d=block w=400 h=300 (d=block mt=10 mb=30) (d=block mt=50 mb=20) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 10 400 0", "0 50 400 0", "0 50 400 10"],
  )
}

///|
test "block matches taffy: d23 parent collapse content-sized" {
  check_block_layout(
    "d23",
    "(d=flex fd=col w=400 h=300 (d=block (d=block mt=30 h=10 mb=20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 60", "0 30 400 10"],
  )
}

///|
test "block matches taffy: d24 and height block leaf with margins" {
  check_block_layout(
    "d24",
    "(d=block w=400 h=300 (ls=100x0 mt=10 mb=30 h=0) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 10 400 0", "0 30 400 10"],
  )
}

///|
test "block matches taffy: d25 blocks collapse scroll parent" {
  check_block_layout(
    "d25",
    "(d=block w=400 h=300 (d=block oy=s sw=10 (d=block mt=30 h=10 mb=30)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 70", "0 30 390 10"],
  )
}

///|
test "block matches taffy: d26 then sibling margins through three levels" {
  check_block_layout(
    "d26",
    "(d=block w=400 h=300 (d=block (d=block (d=block mt=30 h=10))) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 30 400 10", "0 0 400 10", "0 0 400 10", "0 40 400 10"],
  )
}

///|
test "block matches taffy: d27 in block relative inset child" {
  check_block_layout(
    "d27",
    "(d=block w=400 h=300 (d=block it=5 il=7 h=10) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "7 5 400 10", "0 10 400 10"],
  )
}

///|
test "block matches taffy: d28 move siblings relative inset does not" {
  check_block_layout(
    "d28",
    "(d=block w=400 h=300 (d=block it=15 h=10 mb=4) (d=block h=10 mt=6))",
    "400",
    "300",
    ["0 0 400 300", "0 15 400 10", "0 16 400 10"],
  )
}

///|
test "block matches taffy: e1 both auto" {
  check_block_layout(
    "e1",
    "(d=block w=400 h=300 (ls=100x20 ml=auto mr=auto))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 20"],
  )
}

///|
test "block matches taffy: e2 left auto" {
  check_block_layout(
    "e2",
    "(d=block w=400 h=300 (ls=100x20 ml=auto))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 20"],
  )
}

///|
test "block matches taffy: e3 right auto" {
  check_block_layout(
    "e3",
    "(d=block w=400 h=300 (ls=100x20 mr=auto))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 20"],
  )
}

///|
test "block matches taffy: e4 both auto fixed-width block" {
  check_block_layout(
    "e4",
    "(d=block w=400 h=300 (d=block w=100 h=20 ml=auto mr=auto))",
    "400",
    "300",
    ["0 0 400 300", "150 0 100 20"],
  )
}

///|
test "block matches taffy: e5 margins too both auto fixed" {
  check_block_layout(
    "e5",
    "(d=block w=400 h=300 (d=block w=100 h=20 ml=auto mr=auto mt=0) (d=block w=50 h=10 ml=10 mr=auto))",
    "400",
    "300",
    ["0 0 400 300", "150 0 100 20", "10 20 50 10"],
  )
}

///|
test "block matches taffy: e6 nested content-sized" {
  check_block_layout(
    "e6",
    "(d=block w=400 h=300 (d=block w=200 (d=block w=100 h=20 ml=auto mr=auto)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 200 20", "50 0 100 20"],
  )
}

///|
test "block matches taffy: e7 content-sized block auto margins in" {
  check_block_layout(
    "e7",
    "(d=flex fd=col w=400 h=300 (d=block (d=block w=100 h=20 ml=auto mr=auto)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 20", "150 0 100 20"],
  )
}

///|
test "block matches taffy: f1 definite parent" {
  check_block_layout(
    "f1",
    "(d=block w=400 h=200 (d=block w=50% h=25% p=10% (ls=100x20)))",
    "400",
    "200",
    ["0 0 400 200", "0 0 200 80", "40 40 120 20"],
  )
}

///|
test "block matches taffy: f2 content-sized parent" {
  check_block_layout(
    "f2",
    "(d=block w=400 h=300 (d=block w=200 (d=block w=50% h=50% (ls=100x20))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 200 20", "0 0 100 20", "0 0 100 20"],
  )
}

///|
test "block matches taffy: f3 content-sized parent percent margins" {
  check_block_layout(
    "f3",
    "(d=block w=400 h=300 (d=block w=200 (d=block w=50% mt=10% mb=5% h=10) (d=block h=10)))",
    "400",
    "300",
    ["0 0 400 300", "0 20 200 30", "0 0 100 10", "0 20 200 10"],
  )
}

///|
test "block matches taffy: f4 padded parent" {
  check_block_layout(
    "f4",
    "(d=block w=400 h=200 p=20 (d=block w=50% (ls=100x20)))",
    "400",
    "200",
    ["0 0 400 200", "20 20 180 20", "0 0 180 20"],
  )
}

///|
test "block matches taffy: f5 with max percent height" {
  check_block_layout(
    "f5",
    "(d=block w=400 h=200 (d=block h=50% maxh=50 (ls=100x20)))",
    "400",
    "200",
    ["0 0 400 200", "0 0 400 50", "0 0 400 20"],
  )
}

///|
test "block matches taffy: f6 padding nested percent" {
  check_block_layout(
    "f6",
    "(d=block w=400 h=200 (d=block w=200 p=10% (d=block p=50% (ls=100x20))))",
    "400",
    "200",
    ["0 0 400 200", "0 0 200 220", "40 40 120 140", "60 60 0 20"],
  )
}

///|
test "block matches taffy: f7 in row percent width" {
  check_block_layout(
    "f7",
    "(d=flex w=400 h=300 (d=block (d=block w=50% (ls=100x20))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 100 300", "0 0 50 20", "0 0 50 20"],
  )
}

///|
test "block matches taffy: f8 percent heights nested" {
  check_block_layout(
    "f8",
    "(d=block w=400 h=200 (d=block h=50% (d=block h=50% (ls=100x20))))",
    "400",
    "200",
    ["0 0 400 200", "0 0 400 100", "0 0 400 50", "0 0 400 20"],
  )
}

///|
test "block matches taffy: f9 percent height flex child with" {
  check_block_layout(
    "f9",
    "(d=block w=400 h=200 (d=flex h=50% (ls=100x20)))",
    "400",
    "200",
    ["0 0 400 200", "0 0 400 100", "0 0 100 100"],
  )
}

///|
test "block matches taffy: f10 flex child percent height inside" {
  check_block_layout(
    "f10",
    "(d=block w=400 h=200 (d=flex (ls=100x20 h=50%)))",
    "400",
    "200",
    ["0 0 400 200", "0 0 400 20", "0 0 100 20"],
  )
}

///|
test "block matches taffy: f11 min height percent" {
  check_block_layout(
    "f11",
    "(d=block w=400 h=200 (d=block h=20 minh=50% (ls=100x20)))",
    "400",
    "200",
    ["0 0 400 200", "0 0 400 100", "0 0 400 20"],
  )
}

///|
test "block matches taffy: f12 text leaf percent width on" {
  check_block_layout(
    "f12",
    "(d=block w=400 h=200 (t=300x14x10 w=50%))",
    "400",
    "200",
    ["0 0 400 200", "0 0 200 28"],
  )
}

///|
test "block matches taffy: f13 column block percent in content-sized" {
  check_block_layout(
    "f13",
    "(d=flex fd=col w=400 h=300 (d=block (d=block w=50% p=10% (ls=100x20))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 100", "0 0 200 100", "40 40 120 20"],
  )
}

///|
test "block matches taffy: f14 definite parent percent margins in" {
  check_block_layout(
    "f14",
    "(d=block w=400 h=200 (d=block w=100 h=10 ml=10% mt=25%))",
    "400",
    "200",
    ["0 0 400 200", "40 100 100 10"],
  )
}

///|
test "block matches taffy: f15 padded child percent height of" {
  check_block_layout(
    "f15",
    "(d=block w=400 h=200 (d=block h=50% p=10 (ls=100x20)))",
    "400",
    "200",
    ["0 0 400 200", "0 0 400 100", "10 10 380 20"],
  )
}

///|
test "block matches taffy: f16 max width percent" {
  check_block_layout(
    "f16",
    "(d=block w=400 h=200 (d=block maxw=50% (ls=300x20)))",
    "400",
    "200",
    ["0 0 400 200", "0 0 200 20", "0 0 200 20"],
  )
}

///|
test "block matches taffy: f17 min width percent" {
  check_block_layout(
    "f17",
    "(d=block w=400 h=200 (d=block minw=50% (ls=100x20)))",
    "400",
    "200",
    ["0 0 400 200", "0 0 400 20", "0 0 400 20"],
  )
}

///|
test "block matches taffy: f18 in row percent on grid-less root child" {
  check_block_layout(
    "f18",
    "(d=flex w=400 h=300 (d=block w=50% (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 200 300", "0 0 200 20"],
  )
}

///|
test "block matches taffy: f19 in column percent height with border/padding" {
  check_block_layout(
    "f19",
    "(d=flex fd=col w=400 h=300 (d=block h=50% p=10 b=2 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 150", "12 12 376 20"],
  )
}

///|
test "block matches taffy: f20 relative child percent inset on" {
  check_block_layout(
    "f20",
    "(d=block w=400 h=200 (d=block it=10% il=25% h=10))",
    "400",
    "200",
    ["0 0 400 200", "100 20 400 10"],
  )
}

///|
test "block matches taffy: g1 stretched block maxw on" {
  check_block_layout(
    "g1",
    "(d=block w=400 h=300 (d=block maxw=100 (ls=300x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 100 20", "0 0 100 20"],
  )
}

///|
test "block matches taffy: g2 than root minw larger" {
  check_block_layout(
    "g2",
    "(d=block w=400 h=300 (d=block minw=500 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 500 20", "0 0 500 20"],
  )
}

///|
test "block matches taffy: g3 over height minh" {
  check_block_layout(
    "g3",
    "(d=block w=400 h=300 (d=block h=20 minh=50))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 50"],
  )
}

///|
test "block matches taffy: g4 under content maxh" {
  check_block_layout(
    "g4",
    "(d=block w=400 h=300 (d=block maxh=15 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 15", "0 0 400 20"],
  )
}

///|
test "block matches taffy: g5 block maxw row" {
  check_block_layout(
    "g5",
    "(d=flex w=400 h=300 (d=block maxw=80 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 80 300", "0 0 80 20"],
  )
}

///|
test "block matches taffy: g6 300 min over" {
  check_block_layout(
    "g6",
    "(d=block w=400 h=300 (d=block minh=60 maxh=40 (ls=100x20)))",
    "max",
    "400",
    ["0 0 400 300", "0 0 400 60", "0 0 400 20"],
  )
}

///|
test "block matches taffy: g7 both set 400 and max" {
  check_block_layout(
    "g7",
    "(d=block w=400 h=300 (d=block minw=50 maxw=150 (ls=100x20)))",
    "300",
    "min",
    ["0 0 400 300", "0 0 150 20", "0 0 150 20"],
  )
}

///|
test "block matches taffy: g8 in block maxw on leaf" {
  check_block_layout(
    "g8",
    "(d=block w=400 h=300 (ls=300x20 maxw=100))",
    "400",
    "300",
    ["0 0 400 300", "0 0 100 20"],
  )
}

///|
test "block matches taffy: g9 in block minw on leaf" {
  check_block_layout(
    "g9",
    "(d=block w=400 h=300 (ls=100x20 minw=200))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 20"],
  )
}

///|
test "block matches taffy: g10 in block maxw on text" {
  check_block_layout(
    "g10",
    "(d=block w=400 h=300 (t=300x14x10 maxw=200))",
    "400",
    "300",
    ["0 0 400 300", "0 0 200 28"],
  )
}

///|
test "block matches taffy: g11 minmax definite" {
  check_block_layout(
    "g11",
    "(d=block w=400 h=300 (d=block minw=120 maxw=120 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 120 20", "0 0 120 20"],
  )
}

///|
test "block matches taffy: g12 row block maxh on" {
  check_block_layout(
    "g12",
    "(d=flex w=400 h=300 (d=block maxh=12 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 100 12", "0 0 100 20"],
  )
}

///|
test "block matches taffy: h1 hidden" {
  check_block_layout(
    "h1",
    "(d=block w=400 h=300 (d=block ox=h (ls=100x200)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 200", "0 0 400 200"],
  )
}

///|
test "block matches taffy: h2 y gutter scroll" {
  check_block_layout(
    "h2",
    "(d=block w=400 h=300 (d=block oy=s sw=10 (ls=100x200)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 200", "0 0 390 200"],
  )
}

///|
test "block matches taffy: h3 x gutter scroll" {
  check_block_layout(
    "h3",
    "(d=block w=400 h=300 (d=block ox=s sw=8 (ls=100x200)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 208", "0 0 400 200"],
  )
}

///|
test "block matches taffy: h4 height hidden fixed" {
  check_block_layout(
    "h4",
    "(d=block w=400 h=300 (d=block oy=h h=50 (ls=100x200)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 50", "0 0 400 200"],
  )
}

///|
test "block matches taffy: h5 abs child hidden with" {
  check_block_layout(
    "h5",
    "(d=block w=400 h=300 (d=block ox=h h=100 (ls=100x20) (pos=abs i=0 (ls=20x20))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 100", "0 0 400 20", "0 0 400 100", "0 0 400 20"],
  )
}

///|
test "block matches taffy: h6 padded child scroll gutter with" {
  check_block_layout(
    "h6",
    "(d=block w=400 h=300 (d=block ox=s oy=s sw=10 p=10 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 50", "10 10 370 20"],
  )
}

///|
test "block matches taffy: h7 hidden blocks nested" {
  check_block_layout(
    "h7",
    "(d=block w=400 h=300 (d=block ox=h (d=block ox=h (ls=100x200))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 200", "0 0 400 200", "0 0 400 200"],
  )
}

///|
test "block matches taffy: h8 row block scroll" {
  check_block_layout(
    "h8",
    "(d=flex w=400 h=300 (d=block oy=s sw=10 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 110 300", "0 0 100 20"],
  )
}

///|
test "block matches taffy: h9 with siblings hidden blocks margin collapse" {
  check_block_layout(
    "h9",
    "(d=block w=400 h=300 (d=block ox=h mt=30 mb=20) (d=block h=10 mt=5))",
    "400",
    "300",
    ["0 0 400 300", "0 30 400 0", "0 50 400 10"],
  )
}

///|
test "block matches taffy: h10 clip" {
  check_block_layout(
    "h10",
    "(d=block w=400 h=300 (d=block ox=c mt=0 (d=block mt=30 h=10)))",
    "400",
    "300",
    ["0 0 400 300", "0 30 400 10", "0 0 400 10"],
  )
}

///|
test "block matches taffy: i1 none between" {
  check_block_layout(
    "i1",
    "(d=block w=400 h=300 (d=block h=10) (d=none h=50) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 10", "0 0 0 0", "0 10 400 10"],
  )
}

///|
test "block matches taffy: i2 abs child none with" {
  check_block_layout(
    "i2",
    "(d=block w=400 h=300 (d=block h=10) (d=none (pos=abs i=0 (ls=20x20))) (d=block h=10))",
    "400",
    "300",
    [
      "0 0 400 300", "0 0 400 10", "0 0 0 0", "0 0 0 0", "0 0 0 0", "0 10 400 10",
    ],
  )
}

///|
test "block matches taffy: i3 then margin none first" {
  check_block_layout(
    "i3",
    "(d=block w=400 h=300 (d=none) (d=block mt=30 h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 0 0 0", "0 30 400 10"],
  )
}

///|
test "block matches taffy: i4 margins between none with" {
  check_block_layout(
    "i4",
    "(d=block w=400 h=300 (d=block h=10 mb=20) (d=none mb=50 mt=50) (d=block h=10 mt=5))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 10", "0 0 0 0", "0 30 400 10"],
  )
}

///|
test "block matches taffy: i5 none root" {
  check_block_layout(
    "i5",
    "(d=none w=400 h=300 (d=block h=10))",
    "400",
    "300",
    ["0 0 0 0", "0 0 0 0"],
  )
}

///|
test "block matches taffy: i6 flex child none" {
  check_block_layout(
    "i6",
    "(d=flex w=400 h=300 (d=block h=10) (d=none h=50) (d=block h=10 mt=5))",
    "400",
    "300",
    ["0 0 400 300", "0 0 0 10", "0 0 0 0", "0 5 0 10"],
  )
}

///|
test "block matches taffy: j1 after sibling no inset" {
  check_block_layout(
    "j1",
    "(d=block w=400 h=300 (d=block h=50) (pos=abs (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 50", "0 50 400 20", "0 0 400 20"],
  )
}

///|
test "block matches taffy: j2 inset first no" {
  check_block_layout(
    "j2",
    "(d=block w=400 h=300 (pos=abs (ls=100x20)) (d=block h=50))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 20", "0 0 400 20", "0 0 400 50"],
  )
}

///|
test "block matches taffy: j3 inset 0" {
  check_block_layout(
    "j3",
    "(d=block w=400 h=300 (pos=abs i=0 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 300", "0 0 400 20"],
  )
}

///|
test "block matches taffy: j4 top left inset" {
  check_block_layout(
    "j4",
    "(d=block w=400 h=300 (pos=abs it=10 il=10 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "10 10 390 20", "0 0 390 20"],
  )
}

///|
test "block matches taffy: j5 left right inset" {
  check_block_layout(
    "j5",
    "(d=block w=400 h=300 (pos=abs il=0 ir=0 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 20", "0 0 400 20"],
  )
}

///|
test "block matches taffy: j6 and margin inset" {
  check_block_layout(
    "j6",
    "(d=block w=400 h=300 (pos=abs it=10 il=10 mt=5 ml=5 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "15 15 385 20", "0 0 385 20"],
  )
}

///|
test "block matches taffy: j7 both insets auto margins" {
  check_block_layout(
    "j7",
    "(d=block w=400 h=300 (pos=abs i=0 mt=auto mb=auto ml=auto mr=auto (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 300", "0 0 400 20"],
  )
}

///|
test "block matches taffy: j8 and size percent inset" {
  check_block_layout(
    "j8",
    "(d=block w=400 h=300 (pos=abs i=10% (ls=100x20 w=50%)))",
    "400",
    "300",
    ["0 0 400 300", "40 30 320 240", "0 0 160 20"],
  )
}

///|
test "block matches taffy: j9 padded parent" {
  check_block_layout(
    "j9",
    "(d=block w=400 h=300 p=20 b=3 (pos=abs i=0 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "3 3 394 294", "0 0 394 20"],
  )
}

///|
test "block matches taffy: j10 collapsed margin after" {
  check_block_layout(
    "j10",
    "(d=block w=400 h=300 (d=block h=50 mb=20) (pos=abs (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 50", "0 70 400 20", "0 0 400 20"],
  )
}

///|
test "block matches taffy: j11 nested block abs in" {
  check_block_layout(
    "j11",
    "(d=block w=400 h=300 (d=block h=100 p=10 (pos=abs it=5 il=5 (ls=100x20))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 100", "5 5 395 20", "0 0 395 20"],
  )
}

///|
test "block matches taffy: j12 align_self center" {
  check_block_layout(
    "j12",
    "(d=block w=400 h=300 (d=block h=50) (pos=abs as=center (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 50", "0 40 400 20", "0 0 400 20"],
  )
}

///|
test "block matches taffy: j13 at origin own margin" {
  check_block_layout(
    "j13",
    "(d=block w=400 h=300 (pos=abs mt=20 ml=20 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "20 20 380 20", "0 0 380 20"],
  )
}

///|
test "block matches taffy: j14 content-sized block abs in" {
  check_block_layout(
    "j14",
    "(d=flex w=400 h=300 (d=block h=100 (ls=100x20) (pos=abs i=0 (ls=50x30))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 100 100", "0 0 100 20", "0 0 100 100", "0 0 100 30"],
  )
}

///|
test "block matches taffy: j15 abs maxw" {
  check_block_layout(
    "j15",
    "(d=block w=400 h=300 (pos=abs i=0 maxw=100 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 100 300", "0 0 100 20"],
  )
}

///|
test "block matches taffy: j16 fixed height abs" {
  check_block_layout(
    "j16",
    "(d=block w=400 h=300 (d=block h=50) (pos=abs h=60 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 50", "0 50 400 60", "0 0 400 20"],
  )
}

///|
test "block matches taffy: j17 bottom right abs" {
  check_block_layout(
    "j17",
    "(d=block w=400 h=300 (d=block p=10 h=100 (pos=abs ib=0 ir=0 (ls=30x20))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 100", "0 80 400 20", "0 0 400 20"],
  )
}

///|
test "block matches taffy: j19 abs children two" {
  check_block_layout(
    "j19",
    "(d=block w=400 h=300 (d=block h=20) (pos=abs (ls=100x20)) (pos=abs it=100 il=100 (ls=100x20)))",
    "400",
    "300",
    [
      "0 0 400 300", "0 0 400 20", "0 20 400 20", "0 0 400 20", "100 100 300 20",
      "0 0 300 20",
    ],
  )
}

///|
test "block matches taffy: j20 with child abs block" {
  check_block_layout(
    "j20",
    "(d=block w=400 h=300 (pos=abs (d=block p=10 (ls=100x20))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 40", "0 0 400 40", "10 10 380 20"],
  )
}

///|
test "block matches taffy: j21 for abs justify/align on block ignored" {
  check_block_layout(
    "j21",
    "(d=block w=400 h=300 jc=center ai=center (d=block h=50) (pos=abs (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 50", "0 50 400 20", "0 0 400 20"],
  )
}

///|
test "block matches taffy: j22 scroll container abs in" {
  check_block_layout(
    "j22",
    "(d=block w=400 h=300 (d=block oy=s sw=10 h=100 (pos=abs ib=0 il=0 (ls=30x20))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 100", "0 80 390 20", "0 0 390 20"],
  )
}

///|
test "block matches taffy: j23 minw minh abs" {
  check_block_layout(
    "j23",
    "(d=block w=400 h=300 (pos=abs i=0 minw=500 minh=400 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 500 400", "0 0 500 20"],
  )
}

///|
test "block matches taffy: j24 text unwrapped abs" {
  check_block_layout(
    "j24",
    "(d=block w=200 h=300 (pos=abs (t=300x14x10)))",
    "400",
    "300",
    ["0 0 200 300", "0 0 180 28", "0 0 180 28"],
  )
}

///|
test "block matches taffy: j25 and margin abs with one inset" {
  check_block_layout(
    "j25",
    "(d=block w=400 h=300 (pos=abs ir=20 mb=20 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 380 20", "0 0 380 20"],
  )
}

///|
test "block matches taffy: j26 empty blocks abs between" {
  check_block_layout(
    "j26",
    "(d=block w=400 h=300 (d=block mb=30) (pos=abs (ls=100x20)) (d=block mt=10 h=20))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 0", "0 0 400 20", "0 0 400 20", "0 30 400 20"],
  )
}

///|
test "block matches taffy: j27 with inset abs inside hidden block" {
  check_block_layout(
    "j27",
    "(d=block w=400 h=300 (d=block ox=h h=100 p=10 (pos=abs i=0 (ls=100x20))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 100", "0 0 400 100", "0 0 400 20"],
  )
}

///|
test "block matches taffy: j28 and start abs align_self end" {
  check_block_layout(
    "j28",
    "(d=block w=400 h=300 (d=block h=50) (pos=abs as=end (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 50", "0 30 400 20", "0 0 400 20"],
  )
}

///|
test "block matches taffy: j29 then margin abs stretch" {
  check_block_layout(
    "j29",
    "(d=block w=400 h=300 (pos=abs it=0 ib=0 il=0 ir=0 ml=50 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "50 0 350 300", "0 0 350 20"],
  )
}

///|
test "block matches taffy: j30 after text abs" {
  check_block_layout(
    "j30",
    "(d=block w=200 h=300 (t=300x14x10) (pos=abs (ls=50x50)))",
    "400",
    "300",
    ["0 0 200 300", "0 0 200 28", "0 28 200 50", "0 0 200 50"],
  )
}

///|
test "block matches taffy: k1 align justify gap" {
  check_block_layout(
    "k1",
    "(d=block w=400 h=300 g=10 ai=center jc=center (ls=100x20) (ls=50x10))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 20", "0 20 400 10"],
  )
}

///|
test "block matches taffy: k2 fixed-size children" {
  check_block_layout(
    "k2",
    "(d=block w=400 h=300 g=10 ai=center jc=center (d=block w=100 h=20) (d=block w=50 h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 0 100 20", "0 20 50 10"],
  )
}

///|
test "block matches taffy: k3 align_content stretch" {
  check_block_layout(
    "k3",
    "(d=block w=400 h=300 ac=stretch (d=block w=100 h=20) (d=block w=50 h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 0 100 20", "0 20 50 10"],
  )
}

///|
test "block matches taffy: k4 align_content center" {
  check_block_layout(
    "k4",
    "(d=block w=400 h=300 ac=center (d=block w=100 h=20) (d=block w=50 h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 135 100 20", "0 155 50 10"],
  )
}

///|
test "block matches taffy: k5 with margins align_content center" {
  check_block_layout(
    "k5",
    "(d=block w=400 h=300 ac=center (d=block w=100 h=20 mt=10 mb=10))",
    "400",
    "300",
    ["0 0 400 300", "0 140 100 20"],
  )
}

///|
test "block matches taffy: k6 nested block align_content on" {
  check_block_layout(
    "k6",
    "(d=block w=400 h=300 (d=block ac=center h=100 (d=block w=100 h=20 mt=10)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 100", "0 45 100 20"],
  )
}

///|
test "block matches taffy: l1 at root wrap" {
  check_block_layout(
    "l1",
    "(d=block w=200 h=300 (t=300x14x10))",
    "200",
    "300",
    ["0 0 200 300", "0 0 200 28"],
  )
}

///|
test "block matches taffy: l2 block width wrap at" {
  check_block_layout(
    "l2",
    "(d=block w=200 h=300 (d=block w=100 (t=300x14x10)))",
    "200",
    "300",
    ["0 0 200 300", "0 0 100 56", "0 0 100 56"],
  )
}

///|
test "block matches taffy: l3 with margins wrap" {
  check_block_layout(
    "l3",
    "(d=block w=200 h=300 (d=block ml=50 mr=50 (t=300x14x10)))",
    "200",
    "300",
    ["0 0 200 300", "50 0 100 56", "0 0 100 56"],
  )
}

///|
test "block matches taffy: l4 leaf margins" {
  check_block_layout(
    "l4",
    "(d=block w=200 h=300 (t=300x14x10 ml=20))",
    "200",
    "300",
    ["0 0 200 300", "20 0 180 28"],
  )
}

///|
test "block matches taffy: l5 max-content root" {
  check_block_layout("l5", "(d=block (t=300x14x10))", "max", "max", [
    "0 0 300 14", "0 0 300 14",
  ])
}

///|
test "block matches taffy: l6 root block max-content" {
  check_block_layout("l6", "(d=block (d=block (t=300x14x10)))", "max", "max", [
    "0 0 300 14", "0 0 300 14", "0 0 300 14",
  ])
}

///|
test "block matches taffy: l7 root block min-content" {
  check_block_layout("l7", "(d=block (d=block (t=300x14x10)))", "min", "max", [
    "0 0 300 14", "0 0 300 14", "0 0 300 14",
  ])
}

///|
test "block matches taffy: l8 indefinite height definite width" {
  check_block_layout(
    "l8",
    "(d=block w=100 (d=block (t=300x14x10)))",
    "100",
    "max",
    ["0 0 100 56", "0 0 100 56", "0 0 100 56"],
  )
}

///|
test "block matches taffy: l9 with margins two texts" {
  check_block_layout(
    "l9",
    "(d=block w=200 h=300 (t=300x14x10 mt=10 mb=20) (t=100x14 mt=5))",
    "200",
    "300",
    ["0 0 200 300", "0 10 200 28", "0 58 200 14"],
  )
}

///|
test "block matches taffy: l10 in block text in flex" {
  check_block_layout(
    "l10",
    "(d=block w=200 h=300 (d=flex (t=300x14x10)))",
    "200",
    "300",
    ["0 0 200 300", "0 0 200 14", "0 0 300 14"],
  )
}

///|
test "block matches taffy: l11 after block text" {
  check_block_layout(
    "l11",
    "(d=block w=200 h=300 (d=block h=10) (t=300x14x10))",
    "200",
    "300",
    ["0 0 200 300", "0 0 200 10", "0 10 200 28"],
  )
}

///|
test "block matches taffy: l12 fixed width text with" {
  check_block_layout(
    "l12",
    "(d=block w=200 h=300 (t=300x14x10 w=150))",
    "200",
    "300",
    ["0 0 200 300", "0 0 150 28"],
  )
}

///|
test "block matches taffy: l13 with maxw text" {
  check_block_layout(
    "l13",
    "(d=block w=200 h=300 (t=300x14x10 maxw=120))",
    "200",
    "300",
    ["0 0 200 300", "0 0 120 42"],
  )
}

///|
test "block matches taffy: l14 padded block text in" {
  check_block_layout(
    "l14",
    "(d=block w=200 h=300 (d=block p=10 (t=300x14x10)))",
    "200",
    "300",
    ["0 0 200 300", "0 0 200 48", "10 10 180 28"],
  )
}

///|
test "block matches taffy: l15 centered block text in" {
  check_block_layout(
    "l15",
    "(d=block w=200 h=300 (d=block w=120 ml=auto mr=auto (t=300x14x10)))",
    "200",
    "300",
    ["0 0 200 300", "40 0 120 42", "0 0 120 42"],
  )
}

///|
test "block matches taffy: l16 column block text in" {
  check_block_layout(
    "l16",
    "(d=flex fd=col w=200 h=300 (d=block (t=300x14x10)))",
    "200",
    "300",
    ["0 0 200 300", "0 0 200 28", "0 0 200 28"],
  )
}

///|
test "block matches taffy: l17 row block text in" {
  check_block_layout(
    "l17",
    "(d=flex w=400 h=300 (d=block (d=block w=100 (t=300x14x10))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 100 300", "0 0 100 56", "0 0 100 56"],
  )
}

///|
test "block matches taffy: l18 empty text" {
  check_block_layout(
    "l18",
    "(d=block w=200 h=300 (d=block h=10 mb=20) (t=0x14) (d=block h=10 mt=5))",
    "200",
    "300",
    ["0 0 200 300", "0 0 200 10", "0 30 200 14", "0 49 200 10"],
  )
}

///|
test "block matches taffy: l19 in row text min-content" {
  check_block_layout(
    "l19",
    "(d=flex w=400 h=300 (d=block (t=300x14x10)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 300 300", "0 0 300 14"],
  )
}

///|
test "block matches taffy: l20 in column nested text in auto block" {
  check_block_layout(
    "l20",
    "(d=flex fd=col w=200 h=300 (d=block (d=block (t=300x14x10))))",
    "200",
    "300",
    ["0 0 200 300", "0 0 200 28", "0 0 200 28", "0 0 200 28"],
  )
}

///|
test "block matches taffy: m1 max max max-content" {
  check_block_layout(
    "m1",
    "(d=block (d=block w=100 h=10) (d=block w=150 h=10))",
    "150",
    "20",
    ["0 0 150 20", "0 0 100 10", "0 10 150 10"],
  )
}

///|
test "block matches taffy: m2 min-content text" {
  check_block_layout("m2", "(d=block (d=block (t=300x14x10)))", "min", "max", [
    "0 0 300 14", "0 0 300 14", "0 0 300 14",
  ])
}

///|
test "block matches taffy: m3 min-content widths" {
  check_block_layout(
    "m3",
    "(d=block (d=block w=100 h=10) (t=300x14))",
    "min",
    "max",
    ["0 0 300 24", "0 0 100 10", "0 10 300 14"],
  )
}

///|
test "block matches taffy: m4 max-content margins" {
  check_block_layout(
    "m4",
    "(d=block (d=block m=10 (ls=100x20)))",
    "max",
    "max",
    ["0 0 120 40", "10 10 100 20", "0 0 100 20"],
  )
}

///|
test "block matches taffy: m5 max-content percent" {
  check_block_layout(
    "m5",
    "(d=block (d=block w=50% (ls=100x20)))",
    "max",
    "max",
    ["0 0 100 20", "0 0 100 20", "0 0 100 20"],
  )
}

///|
test "block matches taffy: m6 indefinite height definite width" {
  check_block_layout(
    "m6",
    "(d=block w=400 (d=block (ls=100x20)))",
    "400",
    "max",
    ["0 0 400 20", "0 0 400 20", "0 0 400 20"],
  )
}

///|
test "block matches taffy: m7 flex child max-content" {
  check_block_layout(
    "m7",
    "(d=block (d=flex (ls=100x20) (ls=50x10)))",
    "max",
    "max",
    ["0 0 150 20", "0 0 150 20", "0 0 100 20", "100 0 50 20"],
  )
}

///|
test "block matches taffy: m8 max-content padded" {
  check_block_layout(
    "m8",
    "(d=block (d=block p=10 (d=block p=10 (ls=100x20))))",
    "max",
    "max",
    ["0 0 140 60", "0 0 140 60", "10 10 120 40", "10 10 100 20"],
  )
}

///|
test "block matches taffy: m9 max-content hidden" {
  check_block_layout(
    "m9",
    "(d=block (d=block ox=h (ls=100x20)))",
    "max",
    "max",
    ["0 0 100 20", "0 0 100 20", "0 0 100 20"],
  )
}

///|
test "block matches taffy: m10 min-content padded" {
  check_block_layout(
    "m10",
    "(d=block (d=block p=10 (d=block p=10 (ls=100x20))))",
    "min",
    "max",
    ["0 0 140 60", "0 0 140 60", "10 10 120 40", "10 10 100 20"],
  )
}

///|
test "block matches taffy: m11 min-content margins" {
  check_block_layout(
    "m11",
    "(d=block (d=block m=10 (ls=100x20)))",
    "min",
    "max",
    ["0 0 120 40", "10 10 100 20", "0 0 100 20"],
  )
}

///|
test "block matches taffy: m12 margins collapse max-content" {
  check_block_layout(
    "m12",
    "(d=block (d=block (d=block mt=30 h=10)) (d=block h=10))",
    "max",
    "max",
    ["0 0 0 50", "0 30 0 10", "0 0 0 10", "0 40 0 10"],
  )
}

///|
test "block matches taffy: m13 abs child max-content" {
  check_block_layout(
    "m13",
    "(d=block (d=block (ls=100x20) (pos=abs i=0 (ls=50x50))))",
    "max",
    "max",
    ["0 0 100 20", "0 0 100 20", "0 0 100 20", "0 0 100 20", "0 0 100 50"],
  )
}

///|
test "block matches taffy: m14 block children min-content root with" {
  check_block_layout(
    "m14",
    "(d=block (d=block w=100 h=10) (d=block w=150 h=10))",
    "min",
    "min",
    ["0 0 150 20", "0 0 100 10", "0 10 150 10"],
  )
}

///|
test "block matches taffy: m15 then block max-content text" {
  check_block_layout(
    "m15",
    "(d=block (d=block (t=300x14x10)) (d=block w=100 h=10))",
    "max",
    "max",
    ["0 0 300 24", "0 0 300 14", "0 0 300 14", "0 14 100 10"],
  )
}

///|
test "block matches taffy: m16 in column max-content" {
  check_block_layout(
    "m16",
    "(d=flex fd=col (d=block (ls=100x20) (ls=150x10)))",
    "max",
    "max",
    ["0 0 150 30", "0 0 150 30", "0 0 150 20", "0 20 150 10"],
  )
}

///|
test "block matches taffy: m17 max-content maxw" {
  check_block_layout(
    "m17",
    "(d=block (d=block maxw=120 (ls=100x20) (ls=150x10)))",
    "max",
    "max",
    ["0 0 120 30", "0 0 120 30", "0 0 120 20", "0 20 120 10"],
  )
}

///|
test "block matches taffy: m18 min definite" {
  check_block_layout(
    "m18",
    "(d=block w=400 (d=block (t=300x14x10)))",
    "min",
    "100",
    ["0 0 400 14", "0 0 400 14", "0 0 400 14"],
  )
}

///|
test "block matches taffy: m19 fixed-size root max-content" {
  check_block_layout(
    "m19",
    "(d=block w=200 (d=block w=50% (ls=100x20)))",
    "200",
    "max",
    ["0 0 200 20", "0 0 100 20", "0 0 100 20"],
  )
}

///|
test "block matches taffy: m20 auto margins max-content" {
  check_block_layout(
    "m20",
    "(d=block (d=block w=100 h=20 ml=auto mr=auto))",
    "max",
    "max",
    ["0 0 100 20", "0 0 100 20"],
  )
}

///|
test "block matches taffy: n1 negative through parent" {
  check_block_layout(
    "n1",
    "(d=block w=400 h=300 (d=block (d=block mt=-10 h=10)) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 -10 400 10", "0 0 400 10", "0 0 400 10"],
  )
}

///|
test "block matches taffy: n2 margins only on parent" {
  check_block_layout(
    "n2",
    "(d=block w=400 h=300 (d=block mt=10 mb=20 (d=block h=10)) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 10 400 10", "0 0 400 10", "0 40 400 10"],
  )
}

///|
test "block matches taffy: n3 parent margins larger than child" {
  check_block_layout(
    "n3",
    "(d=block w=400 h=300 (d=block mt=50 mb=20 (d=block mt=10 h=10 mb=60)) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 50 400 10", "0 0 400 10", "0 120 400 10"],
  )
}

///|
test "block matches taffy: n4 top border only" {
  check_block_layout(
    "n4",
    "(d=block w=400 h=300 (d=block bt=3 (d=block mt=30 h=10 mb=40)) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 43", "0 33 400 10", "0 83 400 10"],
  )
}

///|
test "block matches taffy: n5 bottom padding only" {
  check_block_layout(
    "n5",
    "(d=block w=400 h=300 (d=block pb=5 (d=block mt=30 h=10 mb=40)) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 30 400 55", "0 0 400 10", "0 85 400 10"],
  )
}

///|
test "block matches taffy: n6 empty chain" {
  check_block_layout(
    "n6",
    "(d=block w=400 h=300 (d=block (d=block (d=block mt=10 mb=30))) (d=block h=10 mt=5))",
    "400",
    "300",
    ["0 0 400 300", "0 30 400 0", "0 0 400 0", "0 0 400 0", "0 30 400 10"],
  )
}

///|
test "block matches taffy: n7 empty chain with padding deep" {
  check_block_layout(
    "n7",
    "(d=block w=400 h=300 (d=block (d=block p=1 (d=block mt=10 mb=30))) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 32", "0 0 400 32", "1 11 398 0", "0 32 400 10"],
  )
}

///|
test "block matches taffy: n8 all empty" {
  check_block_layout(
    "n8",
    "(d=block w=400 h=300 (d=block mt=10 mb=30) (d=block mt=5) (d=block mb=20))",
    "400",
    "300",
    ["0 0 400 300", "0 10 400 0", "0 30 400 0", "0 30 400 0"],
  )
}

///|
test "block matches taffy: n9 nested heights" {
  check_block_layout(
    "n9",
    "(d=block w=400 h=300 (d=block (d=block h=5 mb=30) (d=block mt=10 h=5)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 40", "0 0 400 5", "0 35 400 5"],
  )
}

///|
test "block matches taffy: n10 deep sibling collapse" {
  check_block_layout(
    "n10",
    "(d=block w=400 h=300 (d=block (d=block h=5 mb=30)) (d=block (d=block mt=10 h=5)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 5", "0 0 400 5", "0 35 400 5", "0 0 400 5"],
  )
}

///|
test "block matches taffy: n11 percent margins nested" {
  check_block_layout(
    "n11",
    "(d=block w=400 h=300 (d=block w=200 (d=block mt=10% h=10 mb=5%) (d=block h=10)))",
    "400",
    "300",
    ["0 0 400 300", "0 20 200 30", "0 0 200 10", "0 20 200 10"],
  )
}

///|
test "block matches taffy: n12 400 height blocks collapse" {
  check_block_layout(
    "n12",
    "(d=block w=400 h=300 (d=block maxh=20 (d=block h=10 mb=30)) (d=block h=10))",
    "300",
    "max",
    ["0 0 400 300", "0 0 400 10", "0 0 400 10", "0 40 400 10"],
  )
}

///|
test "block matches taffy: n13 auto margins on empty block" {
  check_block_layout(
    "n13",
    "(d=block w=400 h=300 (d=block ml=auto mr=auto mb=20) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 0", "0 20 400 10"],
  )
}

///|
test "block matches taffy: n14 flex first then block child" {
  check_block_layout(
    "n14",
    "(d=block w=400 h=300 (d=block (d=flex h=10 mt=20 mb=30) (d=block h=10 mt=5)))",
    "400",
    "300",
    ["0 0 400 300", "0 20 400 50", "0 0 400 10", "0 40 400 10"],
  )
}

///|
test "block matches taffy: n15 margin through scroll child not collapsed" {
  check_block_layout(
    "n15",
    "(d=block w=400 h=300 (d=block (d=block ox=h mt=20 h=10 mb=30)) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 20 400 10", "0 0 400 10", "0 60 400 10"],
  )
}

///|
test "block matches taffy: n16 align_content child is new bfc" {
  check_block_layout(
    "n16",
    "(d=block w=400 h=300 (d=block (d=block ac=center mt=20 h=10 mb=30)) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 20 400 10", "0 0 400 10", "0 60 400 10"],
  )
}

///|
test "block matches taffy: n17 relative first child margin collapses" {
  check_block_layout(
    "n17",
    "(d=block w=400 h=300 (d=block (d=block it=100 il=50 mt=20 h=10)) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 20 400 10", "50 100 400 10", "0 30 400 10"],
  )
}

///|
test "block matches taffy: n18 negative sibling margins" {
  check_block_layout(
    "n18",
    "(d=block w=400 h=300 (d=block h=10 mb=-5) (d=block h=10 mt=-10) (d=block h=10 mt=20 mb=-30))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 10", "0 0 400 10", "0 30 400 10"],
  )
}

///|
test "block matches taffy: n19 zero height with height style" {
  check_block_layout(
    "n19",
    "(d=block w=400 h=300 (d=block h=10 mb=20) (d=block h=0 mt=30 mb=40) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 10", "0 40 400 0", "0 50 400 10"],
  )
}

///|
test "block matches taffy: n20 min-height zero" {
  check_block_layout(
    "n20",
    "(d=block w=400 h=300 (d=block h=10 mb=20) (d=block minh=0 mt=30 mb=40) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 10", "0 40 400 0", "0 50 400 10"],
  )
}

///|
test "block matches taffy: n21 collapse with horizontal margins" {
  check_block_layout(
    "n21",
    "(d=block w=400 h=300 (d=block w=100 ml=20 mb=20) (d=block w=100 ml=20 mt=10))",
    "400",
    "300",
    ["0 0 400 300", "20 0 100 0", "20 20 100 0"],
  )
}

///|
test "block matches taffy: n22 many siblings" {
  check_block_layout(
    "n22",
    "(d=block w=400 h=300 (d=block h=10 mt=5 mb=15) (d=block h=10 mt=10 mb=5) (d=block h=10 mt=20 mb=1) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 5 400 10", "0 30 400 10", "0 60 400 10", "0 71 400 10"],
  )
}

///|
test "block matches taffy: n23 block inside padded inside collapsing" {
  check_block_layout(
    "n23",
    "(d=block w=400 h=300 (d=block (d=block p=10 (d=block mt=20 h=10 mb=30)) (d=block h=10)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 90", "0 0 400 80", "10 30 380 10", "0 80 400 10"],
  )
}

///|
test "block matches taffy: n24 text margins collapse with blocks" {
  check_block_layout(
    "n24",
    "(d=block w=200 h=300 (d=block h=10 mb=30) (t=100x14 mt=10 mb=20) (d=block h=10 mt=5))",
    "200",
    "300",
    ["0 0 200 300", "0 0 200 10", "0 40 200 14", "0 74 200 10"],
  )
}

///|
test "block matches taffy: n25 margin on hidden child ignored" {
  check_block_layout(
    "n25",
    "(d=block w=400 h=300 (d=block h=10 mb=20) (d=none mt=100 mb=100 h=50) (d=block h=10 mt=5))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 10", "0 0 0 0", "0 30 400 10"],
  )
}

///|
test "block matches taffy: o1 inset right only" {
  check_block_layout(
    "o1",
    "(d=block w=400 h=300 (d=block h=50) (pos=abs ir=20 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 50", "0 50 380 20", "0 0 380 20"],
  )
}

///|
test "block matches taffy: o2 inset bottom only" {
  check_block_layout(
    "o2",
    "(d=block w=400 h=300 (d=block h=50) (pos=abs ib=20 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 50", "0 260 400 20", "0 0 400 20"],
  )
}

///|
test "block matches taffy: o3 top right with width height" {
  check_block_layout(
    "o3",
    "(d=block w=400 h=300 (pos=abs it=20 ir=30 w=100 h=40))",
    "400",
    "300",
    ["0 0 400 300", "270 20 100 40"],
  )
}

///|
test "block matches taffy: o4 left only with width" {
  check_block_layout(
    "o4",
    "(d=block w=400 h=300 (pos=abs il=50 w=100 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "50 0 100 20", "0 0 100 20"],
  )
}

///|
test "block matches taffy: o5 top left auto right margin" {
  check_block_layout(
    "o5",
    "(d=block w=400 h=300 (pos=abs it=10 il=10 ir=10 ml=auto (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "10 10 380 20", "0 0 380 20"],
  )
}

///|
test "block matches taffy: o6 top left auto bottom margin" {
  check_block_layout(
    "o6",
    "(d=block w=400 h=300 (pos=abs it=10 il=10 ib=10 mt=auto (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "10 10 390 280", "0 0 390 20"],
  )
}

///|
test "block matches taffy: o7 center alignment overflows" {
  check_block_layout(
    "o7",
    "(d=block w=400 h=300 (pos=abs i=20 as=center (ls=500x20)))",
    "400",
    "300",
    ["0 0 400 300", "20 140 360 20", "0 0 360 20"],
  )
}

///|
test "block matches taffy: o8 end alignment fits" {
  check_block_layout(
    "o8",
    "(d=block w=400 h=300 (pos=abs i=20 as=end (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "20 260 360 20", "0 0 360 20"],
  )
}

///|
test "block matches taffy: o9 end alignment overflows scroll container" {
  check_block_layout(
    "o9",
    "(d=block w=400 h=300 oy=s sw=0 (pos=abs it=20 ib=20 il=20 ir=20 as=end (ls=100x500)))",
    "400",
    "300",
    ["0 0 400 300", "20 0 360 500", "0 0 360 500"],
  )
}

///|
test "block matches taffy: o10 end alignment overflows plain" {
  check_block_layout(
    "o10",
    "(d=block w=400 h=300 (pos=abs i=20 as=end (ls=100x500)))",
    "400",
    "300",
    ["0 0 400 300", "20 0 360 500", "0 0 360 500"],
  )
}

///|
test "block matches taffy: o11 static center after sibling" {
  check_block_layout(
    "o11",
    "(d=block w=400 h=300 (d=block h=100) (pos=abs as=center (ls=100x40)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 100", "0 80 400 40", "0 0 400 40"],
  )
}

///|
test "block matches taffy: o12 static end after sibling" {
  check_block_layout(
    "o12",
    "(d=block w=400 h=300 (d=block h=100) (pos=abs as=end (ls=100x40)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 100", "0 60 400 40", "0 0 400 40"],
  )
}

///|
test "block matches taffy: o13 justify self end" {
  check_block_layout(
    "o13",
    "(d=block w=400 h=300 (pos=abs js=end (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 20", "0 0 400 20"],
  )
}

///|
test "block matches taffy: o14 justify self center" {
  check_block_layout(
    "o14",
    "(d=block w=400 h=300 (pos=abs js=center (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 20", "0 0 400 20"],
  )
}

///|
test "block matches taffy: o15 nested absolute in absolute" {
  check_block_layout(
    "o15",
    "(d=block w=400 h=300 (pos=abs it=50 il=50 w=200 h=100 (pos=abs ib=10 ir=10 (ls=30x20))))",
    "400",
    "300",
    ["0 0 400 300", "50 50 200 100", "0 70 190 20", "0 0 190 20"],
  )
}

///|
test "block matches taffy: o16 abs block with padded child" {
  check_block_layout(
    "o16",
    "(d=block w=400 h=300 (pos=abs (d=block p=10 (ls=100x20))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 40", "0 0 400 40", "10 10 380 20"],
  )
}

///|
test "block matches taffy: o17 abs in content-sized root" {
  check_block_layout(
    "o17",
    "(d=block (ls=100x20) (pos=abs (ls=50x50)))",
    "max",
    "max",
    ["0 0 100 20", "0 0 100 20", "0 20 100 50", "0 0 100 50"],
  )
}

///|
test "block matches taffy: o18 abs min-content root" {
  check_block_layout(
    "o18",
    "(d=block (ls=100x20) (pos=abs i=0 (ls=50x50)))",
    "min",
    "max",
    ["0 0 100 20", "0 0 100 20", "0 0 100 20", "0 0 100 50"],
  )
}

///|
test "block matches taffy: o19 percent insets and size with padding" {
  check_block_layout(
    "o19",
    "(d=block w=400 h=300 p=40 (pos=abs it=10% il=25% w=50% h=50% (ls=20x20)))",
    "400",
    "300",
    ["0 0 400 300", "100 30 200 150", "0 0 200 20"],
  )
}

///|
test "block matches taffy: o20 abs child after empty blocks" {
  check_block_layout(
    "o20",
    "(d=block w=400 h=300 (d=block mb=30) (d=block) (pos=abs (ls=20x20)) (d=block mt=10 h=5))",
    "400",
    "300",
    [
      "0 0 400 300", "0 0 400 0", "0 30 400 0", "0 30 400 20", "0 0 400 20", "0 30 400 5",
    ],
  )
}

///|
test "block matches taffy: o21 abs with margins only one inset" {
  check_block_layout(
    "o21",
    "(d=block w=400 h=300 (pos=abs il=10 mt=30 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "10 30 390 20", "0 0 390 20"],
  )
}

///|
test "block matches taffy: o22 abs with max width smaller" {
  check_block_layout(
    "o22",
    "(d=block w=400 h=300 (pos=abs i=0 maxw=100 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 100 300", "0 0 100 20"],
  )
}

///|
test "block matches taffy: o23 abs with min height larger" {
  check_block_layout(
    "o23",
    "(d=block w=400 h=300 (pos=abs it=10 il=10 minh=500 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "10 10 390 500", "0 0 390 20"],
  )
}

///|
test "block matches taffy: o24 abs stretch with margin" {
  check_block_layout(
    "o24",
    "(d=block w=400 h=300 (pos=abs i=10 m=20 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "30 30 340 240", "0 0 340 20"],
  )
}

///|
test "block matches taffy: o25 abs stretch auto margin both" {
  check_block_layout(
    "o25",
    "(d=block w=400 h=300 (pos=abs i=0 ml=auto (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 300", "0 0 400 20"],
  )
}

///|
test "block matches taffy: o26 abs in scroll container with gutter" {
  check_block_layout(
    "o26",
    "(d=block w=400 h=300 (d=block oy=s sw=12 (pos=abs ib=0 il=0 ir=0 (ls=30x20))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 0", "0 -20 388 20", "0 0 388 20"],
  )
}

///|
test "block matches taffy: o27 two abs in nested block" {
  check_block_layout(
    "o27",
    "(d=block w=400 h=300 (d=block w=200 h=100 ml=100 (ls=50x50) (pos=abs it=10 il=10 (ls=20x20)) (pos=abs ib=10 ir=10 (ls=20x20))))",
    "400",
    "300",
    [
      "0 0 400 300", "100 0 200 100", "0 0 200 50", "10 10 190 20", "0 0 190 20",
      "0 70 190 20", "0 0 190 20",
    ],
  )
}

///|
test "block matches taffy: o28 abs text in column block" {
  check_block_layout(
    "o28",
    "(d=flex fd=col w=200 h=300 (d=block (d=block h=20) (pos=abs (t=300x14x10))))",
    "200",
    "300",
    ["0 0 200 300", "0 0 200 20", "0 0 200 20", "0 20 180 28", "0 0 180 28"],
  )
}

///|
test "block matches taffy: o29 abs after text leaf" {
  check_block_layout(
    "o29",
    "(d=block w=200 h=300 (t=300x14x10) (pos=abs (ls=20x20)))",
    "200",
    "300",
    ["0 0 200 300", "0 0 200 28", "0 28 200 20", "0 0 200 20"],
  )
}

///|
test "block matches taffy: o30 abs child in align_content block" {
  check_block_layout(
    "o30",
    "(d=block w=400 h=300 ac=center (d=block w=100 h=20) (pos=abs (ls=20x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 140 100 20", "0 160 400 20", "0 0 400 20"],
  )
}

///|
test "block matches taffy: p1 row block with padded text child" {
  check_block_layout(
    "p1",
    "(d=flex w=400 h=300 (d=block (d=block p=10 (t=100x14))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 120 300", "0 0 120 34", "10 10 100 14"],
  )
}

///|
test "block matches taffy: p2 row block percent padding with margin" {
  check_block_layout(
    "p2",
    "(d=flex w=400 h=300 (d=block m=10 p=10% (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "10 10 100 280", "40 40 20 20"],
  )
}

///|
test "block matches taffy: p3 col block with margins and children" {
  check_block_layout(
    "p3",
    "(d=flex fd=col w=400 h=300 (d=block m=20 (d=block mt=10 h=10 mb=10) (d=block h=10)))",
    "400",
    "300",
    ["0 0 400 300", "20 20 360 40", "0 10 360 10", "0 30 360 10"],
  )
}

///|
test "block matches taffy: p4 col gap with block children that collapse" {
  check_block_layout(
    "p4",
    "(d=flex fd=col w=400 h=300 g=8 (d=block (d=block mt=20 h=10 mb=30)) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 60", "0 20 400 10", "0 68 400 10"],
  )
}

///|
test "block matches taffy: p5 row block max width with text" {
  check_block_layout(
    "p5",
    "(d=flex w=400 h=300 (d=block maxw=150 (t=300x14x10)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 150 300", "0 0 150 28"],
  )
}

///|
test "block matches taffy: p6 col items center block with auto width" {
  check_block_layout(
    "p6",
    "(d=flex fd=col w=400 h=300 ai=center (d=block (d=block w=100 h=20)))",
    "400",
    "300",
    ["0 0 400 300", "150 0 100 20", "0 0 100 20"],
  )
}

///|
test "block matches taffy: p7 col items end block" {
  check_block_layout(
    "p7",
    "(d=flex fd=col w=400 h=300 ai=end (d=block (d=block w=100 h=20)))",
    "400",
    "300",
    ["0 0 400 300", "300 0 100 20", "0 0 100 20"],
  )
}

///|
test "block matches taffy: p9 block in wrap row" {
  check_block_layout(
    "p9",
    "(d=flex w=200 h=300 wrap g=10 (d=block w=90 (ls=50x20)) (d=block w=90 (ls=50x20)) (d=block w=90 (ls=50x20)))",
    "200",
    "300",
    [
      "0 0 200 300", "0 0 90 145", "0 0 90 20", "100 0 90 145", "0 0 90 20", "0 155 90 145",
      "0 0 90 20",
    ],
  )
}

///|
test "block matches taffy: p10 block flex shrink with text" {
  check_block_layout(
    "p10",
    "(d=flex w=300 h=300 (d=block w=400 (t=300x14x10)) (d=block w=200 (ls=100x20)))",
    "300",
    "300",
    ["0 0 300 300", "0 0 300 300", "0 0 300 14", "300 0 100 300", "0 0 100 20"],
  )
}

///|
test "block matches taffy: p11 row block with min width percent" {
  check_block_layout(
    "p11",
    "(d=flex w=400 h=300 (d=block minw=50% (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 200 300", "0 0 200 20"],
  )
}

///|
test "block matches taffy: p12 col block with relative inset" {
  check_block_layout(
    "p12",
    "(d=flex fd=col w=400 h=300 (d=block it=10 il=20 h=20))",
    "400",
    "300",
    ["0 0 400 300", "20 10 400 20"],
  )
}

///|
test "block matches taffy: p13 block in col with flex basis" {
  check_block_layout(
    "p13",
    "(d=flex fd=col w=400 h=300 (d=block fb=100 (ls=50x50)) (d=block fg=1 (ls=50x50)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 100", "0 0 400 50", "0 100 400 200", "0 0 400 50"],
  )
}

///|
test "block matches taffy: p14 block in row with flex basis" {
  check_block_layout(
    "p14",
    "(d=flex w=400 h=300 (d=block fb=50% (ls=50x50)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 200 300", "0 0 200 50"],
  )
}

///|
test "block matches taffy: p15 block row reverse" {
  check_block_layout(
    "p15",
    "(d=flex fd=rr w=400 h=300 (d=block (ls=50x50)) (d=block (ls=30x30)))",
    "400",
    "300",
    ["0 0 400 300", "350 0 50 300", "0 0 50 50", "320 0 30 300", "0 0 30 30"],
  )
}

///|
test "block matches taffy: p16 block with only abs children in col" {
  check_block_layout(
    "p16",
    "(d=flex fd=col w=400 h=300 (d=block (pos=abs i=0 (ls=20x20))) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 0", "0 0 400 0", "0 0 400 20", "0 0 400 10"],
  )
}

///|
test "block matches taffy: p17 block children with auto margins in col" {
  check_block_layout(
    "p17",
    "(d=flex fd=col w=400 h=300 (d=block (d=block w=100 h=10 ml=auto mr=auto)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 10", "150 0 100 10"],
  )
}

///|
test "block matches taffy: p18 text and block siblings in col" {
  check_block_layout(
    "p18",
    "(d=flex fd=col w=200 h=300 (d=block (d=block h=5) (t=300x14x10)))",
    "200",
    "300",
    ["0 0 200 300", "0 0 200 33", "0 0 200 5", "0 5 200 28"],
  )
}

///|
test "block matches taffy: p19 deep block in flex in block" {
  check_block_layout(
    "p19",
    "(d=block w=400 h=300 (d=flex (d=block (d=block mt=10 mb=20 h=10) (d=block h=10 mt=30))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 60", "0 0 0 60", "0 10 0 10", "0 50 0 10"],
  )
}

///|
test "block matches taffy: p20 block in flex col with align stretch and margins" {
  check_block_layout(
    "p20",
    "(d=flex fd=col w=400 h=300 (d=block mt=10 mb=10 ml=20 mr=20 p=5 (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "20 10 360 30", "5 5 350 20"],
  )
}

///|
test "block matches taffy: r1 child aspect ratio width known" {
  check_block_layout(
    "r1",
    "(d=block w=400 h=300 (d=block w=100 ar=2))",
    "400",
    "300",
    ["0 0 400 300", "0 0 100 50"],
  )
}

///|
test "block matches taffy: r2 child aspect ratio height known" {
  check_block_layout(
    "r2",
    "(d=block w=400 h=300 (d=block h=50 ar=2))",
    "400",
    "300",
    ["0 0 400 300", "0 0 100 50"],
  )
}

///|
test "block matches taffy: r3 child aspect ratio none known" {
  check_block_layout(
    "r3",
    "(d=block w=400 h=300 (d=block ar=2 (ls=10x10)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 200", "0 0 400 10"],
  )
}

///|
test "block matches taffy: r4 child aspect ratio with max height" {
  check_block_layout(
    "r4",
    "(d=block w=400 h=300 (d=block maxh=30 ar=4))",
    "400",
    "300",
    ["0 0 400 300", "0 0 120 30"],
  )
}

///|
test "block matches taffy: r5 block in row aspect ratio" {
  check_block_layout(
    "r5",
    "(d=flex w=400 h=300 (d=block h=40 ar=2))",
    "400",
    "300",
    ["0 0 400 300", "0 0 80 40"],
  )
}

///|
test "block matches taffy: r6 leaf aspect ratio in block" {
  check_block_layout(
    "r6",
    "(d=block w=400 h=300 (ls=100x20 ar=4))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 100"],
  )
}

///|
test "block matches taffy: s1 clip does not block collapse" {
  check_block_layout(
    "s1",
    "(d=block w=400 h=300 (d=block ox=c (d=block mt=30 h=10 mb=30)) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 30 400 10", "0 0 400 10", "0 70 400 10"],
  )
}

///|
test "block matches taffy: s2 scroll x gutter with margins" {
  check_block_layout(
    "s2",
    "(d=block w=400 h=300 (d=block ox=s sw=10 (d=block mt=10 h=20 mb=10)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 50", "0 10 400 20"],
  )
}

///|
test "block matches taffy: s3 scroll both gutters" {
  check_block_layout(
    "s3",
    "(d=block w=400 h=300 (d=block ox=s oy=s sw=8 p=4 (ls=100x50)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 66", "4 4 384 50"],
  )
}

///|
test "block matches taffy: s4 nested scroll in row" {
  check_block_layout(
    "s4",
    "(d=flex w=400 h=300 (d=block oy=s sw=10 (d=block p=6 (ls=100x40))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 122 300", "0 0 112 52", "6 6 100 40"],
  )
}

///|
test "block matches taffy: s5 hidden with min height and margins" {
  check_block_layout(
    "s5",
    "(d=block w=400 h=300 (d=block ox=h minh=100 (d=block mt=10 h=20 mb=30)) (d=block h=10))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 100", "0 10 400 20", "0 100 400 10"],
  )
}

///|
test "block matches taffy: s6 scroll root" {
  check_block_layout(
    "s6",
    "(d=block w=400 h=300 oy=s sw=10 (d=block mt=10 mb=20 h=30))",
    "400",
    "300",
    ["0 0 400 300", "0 10 390 30"],
  )
}

///|
test "block matches taffy: t1 root min width text wraps at measure" {
  check_block_layout(
    "t1",
    "(d=block w=100 (d=block p=10 (t=300x14x10)))",
    "100",
    "max",
    ["0 0 100 90", "0 0 100 90", "10 10 80 70"],
  )
}

///|
test "block matches taffy: t2 text with padding on leaf" {
  check_block_layout(
    "t2",
    "(d=block w=200 h=300 (t=150x14 p=10))",
    "200",
    "300",
    ["0 0 200 300", "0 0 200 34"],
  )
}

///|
test "block matches taffy: t3 text with margin and max width" {
  check_block_layout(
    "t3",
    "(d=block w=200 h=300 (t=300x14x10 ml=20 maxw=100))",
    "200",
    "300",
    ["0 0 200 300", "20 0 100 56"],
  )
}

///|
test "block matches taffy: t4 text percent width in content block" {
  check_block_layout(
    "t4",
    "(d=block w=400 h=300 (d=block w=200 (t=300x14x10 w=50%)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 200 56", "0 0 100 56"],
  )
}

///|
test "block matches taffy: t5 text in nested collapsing blocks" {
  check_block_layout(
    "t5",
    "(d=block w=200 h=300 (d=block (d=block (t=300x14x10 mt=10 mb=10))) (d=block h=10))",
    "200",
    "300",
    ["0 0 200 300", "0 10 200 28", "0 0 200 28", "0 0 200 28", "0 48 200 10"],
  )
}

///|
test "block matches taffy: t6 text in block with h fixed" {
  check_block_layout(
    "t6",
    "(d=block w=200 h=300 (d=block h=100 (t=300x14x10)))",
    "200",
    "300",
    ["0 0 200 300", "0 0 200 100", "0 0 200 28"],
  )
}

///|
test "block matches taffy: t7 two texts margins collapse" {
  check_block_layout(
    "t7",
    "(d=block w=200 h=300 (t=100x14 mt=10 mb=30) (t=100x14 mt=5 mb=20) (t=100x14))",
    "200",
    "300",
    ["0 0 200 300", "0 10 200 14", "0 54 200 14", "0 88 200 14"],
  )
}

///|
test "block matches taffy: t8 text in block with border" {
  check_block_layout(
    "t8",
    "(d=block w=200 h=300 (d=block b=3 (t=300x14x10)))",
    "200",
    "300",
    ["0 0 200 300", "0 0 200 34", "3 3 194 28"],
  )
}

///|
test "block matches taffy: t9 text in block ml auto with width" {
  check_block_layout(
    "t9",
    "(d=block w=200 h=300 (d=block w=120 ml=auto mr=auto (t=300x14x10)))",
    "200",
    "300",
    ["0 0 200 300", "40 0 120 42", "0 0 120 42"],
  )
}

///|
test "block matches taffy: t10 text leaf fixed size in row block" {
  check_block_layout(
    "t10",
    "(d=flex w=400 h=300 (d=block (t=100x14) (d=block h=10)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 100 300", "0 0 100 14", "0 14 100 10"],
  )
}

///|
test "block matches taffy: t11 root max content with padded text" {
  check_block_layout(
    "t11",
    "(d=block (d=block p=10 (t=100x14)))",
    "max",
    "max",
    ["0 0 120 34", "0 0 120 34", "10 10 100 14"],
  )
}

///|
test "block matches taffy: t12 root min content text with margin" {
  check_block_layout(
    "t12",
    "(d=block (d=block m=10 (t=100x14)))",
    "min",
    "max",
    ["0 0 120 34", "10 10 100 14", "0 0 100 14"],
  )
}

///|
test "block matches taffy: t13 text with min height percent" {
  check_block_layout(
    "t13",
    "(d=block w=400 h=200 (t=100x14 minh=50%))",
    "400",
    "200",
    ["0 0 400 200", "0 0 400 100"],
  )
}

///|
test "block matches taffy: t14 text leaf with height style" {
  check_block_layout(
    "t14",
    "(d=block w=200 h=300 (t=100x14 h=50))",
    "200",
    "300",
    ["0 0 200 300", "0 0 200 50"],
  )
}

///|
test "block matches taffy: u1 root with margin" {
  check_block_layout("u1", "(d=block m=10 (d=block h=10))", "400", "300", [
    "10 10 380 10", "0 0 380 10",
  ])
}

///|
test "block matches taffy: u2 root margin and padding" {
  check_block_layout(
    "u2",
    "(d=block m=10 p=5 (d=block h=10) (d=block h=10 mt=20))",
    "400",
    "300",
    ["10 10 380 50", "5 5 370 10", "5 35 370 10"],
  )
}

///|
test "block matches taffy: u3 root max content with margin" {
  check_block_layout("u3", "(d=block m=10 (ls=100x20))", "max", "max", [
    "10 10 100 20", "0 0 100 20",
  ])
}

///|
test "block matches taffy: u4 text margins in content block in row" {
  check_block_layout(
    "u4",
    "(d=flex w=400 h=300 ai=start (d=block (t=100x14 ml=10 mr=20)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 130 14", "10 0 100 14"],
  )
}

///|
test "block matches taffy: u5 abs first then in-flow margin" {
  check_block_layout(
    "u5",
    "(d=block w=400 h=300 (pos=abs (ls=20x20)) (d=block mt=40 h=10) (pos=abs (ls=20x20)))",
    "400",
    "300",
    [
      "0 0 400 300", "0 0 400 20", "0 0 400 20", "0 40 400 10", "0 50 400 20", "0 0 400 20",
    ],
  )
}

///|
test "block matches taffy: u6 abs after nested collapsing margin" {
  check_block_layout(
    "u6",
    "(d=block w=400 h=300 (d=block (d=block mt=40 h=10 mb=10)) (pos=abs (ls=20x20)) (d=block h=10))",
    "400",
    "300",
    [
      "0 0 400 300", "0 40 400 10", "0 0 400 10", "0 60 400 20", "0 0 400 20", "0 60 400 10",
    ],
  )
}

///|
test "block matches taffy: u7 abs after collapsed-through chain" {
  check_block_layout(
    "u7",
    "(d=block w=400 h=300 (d=block h=10) (d=block (d=block (d=block mb=30))) (pos=abs (ls=20x20)) (d=block h=10))",
    "400",
    "300",
    [
      "0 0 400 300", "0 0 400 10", "0 40 400 0", "0 0 400 0", "0 0 400 0", "0 40 400 20",
      "0 0 400 20", "0 40 400 10",
    ],
  )
}

///|
test "block matches taffy: u8 300 height with abs and last margin" {
  check_block_layout(
    "u8",
    "(d=block w=400 h=300 (d=block minh=80 (d=block h=10 mb=30) (pos=abs it=0 il=0 (ls=20x20))) (d=block h=10))",
    "min",
    "400",
    [
      "0 0 400 300", "0 0 400 80", "0 0 400 10", "0 0 400 20", "0 0 400 20", "0 80 400 10",
    ],
  )
}

///|
test "block matches taffy: u9 negative margins text and block" {
  check_block_layout(
    "u9",
    "(d=block w=200 h=300 (t=100x14 mb=-5) (d=block h=10 mt=-3) (t=100x14))",
    "200",
    "300",
    ["0 0 200 300", "0 0 200 14", "0 9 200 10", "0 19 200 14"],
  )
}

///|
test "block matches taffy: u10 none subtree with contexts" {
  check_block_layout(
    "u10",
    "(d=block w=400 h=300 (d=block h=10) (d=none (ls=50x50) (d=block h=50)) (t=100x14))",
    "400",
    "300",
    [
      "0 0 400 300", "0 0 400 10", "0 0 0 0", "0 0 0 0", "0 0 0 0", "0 10 400 14",
    ],
  )
}

///|
test "block matches taffy: u11 auto margins percent width" {
  check_block_layout(
    "u11",
    "(d=block w=400 h=300 (d=block w=50% ml=auto mr=auto (d=block h=10)))",
    "400",
    "300",
    ["0 0 400 300", "100 0 200 10", "0 0 200 10"],
  )
}

///|
test "block matches taffy: u12 abs with percent inset only one side" {
  check_block_layout(
    "u12",
    "(d=block w=400 h=300 (pos=abs it=25% (ls=100x20)))",
    "400",
    "300",
    ["0 0 400 300", "0 75 400 20", "0 0 400 20"],
  )
}

///|
test "block matches taffy: u13 block in row with auto margins children" {
  check_block_layout(
    "u13",
    "(d=flex w=400 h=300 ai=start (d=block w=200 (d=block w=50 h=10 ml=auto mr=auto)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 200 10", "75 0 50 10"],
  )
}

///|
test "block matches taffy: u14 deep nested content-sized" {
  check_block_layout(
    "u14",
    "(d=flex w=400 h=300 ai=start (d=block (d=block (d=block p=2 (d=block (t=60x14 mt=3 mb=3))))))",
    "400",
    "300",
    [
      "0 0 400 300", "0 0 64 24", "0 0 64 24", "0 0 64 24", "2 5 60 14", "0 0 60 14",
    ],
  )
}

///|
test "block matches taffy: u15 scroll child margins siblings" {
  check_block_layout(
    "u15",
    "(d=block w=400 h=300 (d=block oy=s sw=10 mt=10 mb=20 (d=block mt=5 h=10 mb=5)) (d=block h=10 mt=2))",
    "400",
    "300",
    ["0 0 400 300", "0 10 400 20", "0 5 390 10", "0 50 400 10"],
  )
}

///|
test "block matches taffy: u16 text in block with scrollbars" {
  check_block_layout(
    "u16",
    "(d=block w=200 h=100 (d=block ox=s oy=s sw=10 (t=300x14x10)))",
    "200",
    "300",
    ["0 0 200 100", "0 0 200 38", "0 0 190 28"],
  )
}

///|
test "block matches taffy: u17 relative inset bottom on block" {
  check_block_layout(
    "u17",
    "(d=block w=400 h=300 (d=block ib=20 ir=20 w=100 h=20))",
    "400",
    "300",
    ["0 0 400 300", "-20 -20 100 20"],
  )
}

///|
test "block matches taffy: u18 relative percent insets on flex child" {
  check_block_layout(
    "u18",
    "(d=block w=400 h=200 (d=flex it=10% il=25% h=20 (ls=50x10)))",
    "400",
    "200",
    ["0 0 400 200", "100 20 400 20", "0 0 50 20"],
  )
}

///|
test "block matches taffy: u19 abs child of padded scroll block" {
  check_block_layout(
    "u19",
    "(d=block w=400 h=300 (d=block p=20 b=2 oy=s sw=10 h=200 (ls=100x400) (pos=abs i=0 (ls=50x50))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 200", "22 22 346 400", "2 2 386 196", "0 0 386 50"],
  )
}

///|
test "block matches taffy: u20 margin collapse through block with only abs" {
  check_block_layout(
    "u20",
    "(d=block w=400 h=300 (d=block mt=10 (pos=abs (ls=20x20))) (d=block h=10 mt=5))",
    "400",
    "300",
    ["0 0 400 300", "0 10 400 0", "0 0 400 20", "0 0 400 20", "0 10 400 10"],
  )
}

///|
test "block matches taffy: u21 many nested with borders" {
  check_block_layout(
    "u21",
    "(d=block w=400 h=300 (d=block b=1 (d=block b=1 (d=block b=1 (d=block mt=5 mb=5 h=10)))))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 26", "1 1 398 24", "1 1 396 22", "1 6 394 10"],
  )
}

///|
test "block matches taffy: u22 percent height in max-content root child" {
  check_block_layout(
    "u22",
    "(d=block (d=block h=50% (ls=100x20)))",
    "max",
    "max",
    ["0 0 100 20", "0 0 100 20", "0 0 100 20"],
  )
}

///|
test "block matches taffy: u23 percent padding in max-content root child" {
  check_block_layout(
    "u23",
    "(d=block (d=block p=10% (ls=100x20)))",
    "max",
    "max",
    ["0 0 100 40", "0 0 100 40", "10 10 80 20"],
  )
}

///|
test "block matches taffy: u24 percent margins in max-content root child" {
  check_block_layout(
    "u24",
    "(d=block (d=block m=10% (ls=100x20)) (d=block h=5))",
    "max",
    "max",
    ["0 0 100 45", "10 10 80 20", "0 0 80 20", "0 40 100 5"],
  )
}

///|
test "block matches taffy: u25 min-content root block with auto margins" {
  check_block_layout(
    "u25",
    "(d=block (d=block w=100 h=20 ml=auto mr=auto))",
    "min",
    "max",
    ["0 0 100 20", "0 0 100 20"],
  )
}

///|
test "block matches taffy: v1 column with fixed-width block around text" {
  check_block_layout(
    "v1",
    "(d=flex fd=col w=400 h=300 (d=block w=120 (t=300x20x15)))",
    "400",
    "300",
    ["0 0 400 300", "0 0 120 60", "0 0 120 60"],
  )
}

///|
test "block matches taffy: v2 block root with images start-aligned" {
  check_block_layout(
    "v2",
    "(d=block w=400 h=300 ai=center (ls=6x3) (ls=6x3))",
    "400",
    "300",
    ["0 0 400 300", "0 0 400 3", "0 3 400 3"],
  )
}

///|
test "block matches taffy: v3 column with block children of mixed width" {
  check_block_layout(
    "v3",
    "(d=flex fd=col w=400 h=300 (d=block w=120 h=20) (d=block h=30) (d=flex h=10 (ls=30x10) (ls=30x10)))",
    "400",
    "300",
    [
      "0 0 400 300", "0 0 120 20", "0 20 400 30", "0 50 400 10", "0 0 30 10", "30 0 30 10",
    ],
  )
}

///|
test "block matches taffy: y1 baseline row with flex row item (no block)" {
  check_block_layout(
    "y1",
    "(d=flex ai=baseline w=400 h=300 (d=flex ai=baseline (ls=20x20) (ls=20x40)) (ls=20x60))",
    "400",
    "300",
    ["0 0 400 300", "0 20 40 40", "0 20 20 20", "20 0 20 40", "40 0 20 60"],
  )
}

///|
test "block matches taffy: y2 baseline row with block wrapping a baseline flex row" {
  check_block_layout(
    "y2",
    "(d=flex ai=baseline w=400 h=300 (d=block (d=flex ai=baseline (ls=20x20) (ls=20x40))) (ls=20x60))",
    "400",
    "300",
    [
      "0 0 400 300", "0 20 40 40", "0 0 40 40", "0 20 20 20", "20 0 20 40", "40 0 20 60",
    ],
  )
}

///|
test "block matches taffy: y3 same with padding on the block" {
  check_block_layout(
    "y3",
    "(d=flex ai=baseline w=400 h=300 (d=block p=10 (d=flex ai=baseline (ls=20x20) (ls=20x40))) (ls=20x60))",
    "400",
    "300",
    [
      "0 0 400 300", "0 10 60 60", "10 10 40 40", "0 20 20 20", "20 0 20 40", "60 0 20 60",
    ],
  )
}

///|
test "block matches taffy: y4 scroll container child always gives a baseline" {
  check_block_layout(
    "y4",
    "(d=flex ai=baseline w=400 h=300 (d=block oy=h h=30 (ls=20x20)) (ls=20x60))",
    "400",
    "300",
    ["0 0 400 300", "0 30 20 30", "0 0 20 20", "20 0 20 60"],
  )
}

///|
test "block matches taffy: y5 first child without baseline, second with" {
  check_block_layout(
    "y5",
    "(d=flex ai=baseline w=400 h=300 (d=block (d=block h=5) (d=flex ai=baseline (ls=20x20) (ls=20x40))) (ls=20x60))",
    "400",
    "300",
    [
      "0 0 400 300", "0 15 40 45", "0 0 40 5", "0 5 40 40", "0 20 20 20", "20 0 20 40",
      "40 0 20 60",
    ],
  )
}

///|
test "block matches taffy: y6 baseline item only on second wrapped line" {
  check_block_layout(
    "y6",
    "(d=flex ai=baseline w=400 h=300 (d=block (d=flex wrap w=30 ai=baseline (ls=20x20) (ls=20x40 as=baseline))) (ls=20x60))",
    "400",
    "300",
    [
      "0 0 400 300", "0 40 30 60", "0 0 30 60", "0 0 20 20", "0 20 20 40", "30 0 20 60",
    ],
  )
}

///|
test "block matches taffy: y7 block without any baseline" {
  check_block_layout(
    "y7",
    "(d=flex ai=baseline w=400 h=300 (d=block (d=block h=35)) (ls=20x60))",
    "400",
    "300",
    ["0 0 400 300", "0 25 0 35", "0 0 0 35", "0 0 20 60"],
  )
}
