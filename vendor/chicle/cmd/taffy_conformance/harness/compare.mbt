// 比较两份布局结果（先序遍历）。一致性只看位置和尺寸（x、y、w、h），容差 0.01 像素
// （Taffy 用 f32，chicle 用 f64）。内容尺寸（cw、ch）单独记下：GPUI 不读 Taffy 的内容
// 尺寸，它只作参考。

///|
/// 位置和尺寸的容差（像素）
const Tol : Double = 0.01

///|
/// 一个节点不一致的字段。
pub(all) struct NodeDiff {
  node : Int32
  /// 位置和尺寸里不一致的字段名
  geometry : Array[String]
  /// 内容尺寸里不一致的字段名
  content : Array[String]
}

///|
fn near(a : Double, b : Double) -> Bool {
  (a - b).abs() <= Tol
}

///|
/// 逐节点比较；两边节点数不同时每一条都算不一致。
pub fn diff(
  expected : Array[Array[Double]],
  actual : Array[NodeOut],
) -> Array[NodeDiff] {
  let diffs = []
  if expected.length() != actual.length() {
    for i in 0..<Int32::max(expected.length(), actual.length()) {
      diffs.push({ node: i, geometry: ["x", "y", "w", "h"], content: [], })
    }
    return diffs
  }
  for i, row in expected {
    let got = actual[i]
    let values = [got.x, got.y, got.w, got.h, got.cw, got.ch]
    let geometry = []
    let content = []
    for k, name in ["x", "y", "w", "h"] {
      if !near(row[k], values[k]) {
        geometry.push(name)
      }
    }
    for k, name in ["cw", "ch"] {
      if !near(row[k + 4], values[k + 4]) {
        content.push(name)
      }
    }
    if geometry.length() > 0 || content.length() > 0 {
      diffs.push({ node: i, geometry, content, })
    }
  }
  diffs
}

///|
/// 数字写成最多两位小数：8、12.5、33.33。
fn fmt(v : Double) -> String {
  let rounded = (v * 100.0).round() / 100.0
  if rounded.to_int().to_double() == rounded {
    rounded.to_int().to_string()
  } else {
    rounded.to_string()
  }
}

///|
/// 一行说明：哪些节点的哪些字段不一致（最多列 `max_nodes` 个位置或尺寸不一致的节点）。
pub fn describe(
  expected : Array[Array[Double]],
  actual : Array[NodeOut],
  diffs : Array[NodeDiff],
  max_nodes : Int32,
) -> String {
  if expected.length() != actual.length() {
    return "节点数不同：Taffy \{expected.length()}，chicle \{actual.length()}"
  }
  let parts = []
  let mut geometry_nodes = 0
  for d in diffs {
    if d.geometry.is_empty() {
      continue
    }
    geometry_nodes += 1
    if parts.length() >= max_nodes {
      continue
    }
    let got = actual[d.node]
    let values = [got.x, got.y, got.w, got.h]
    let fields = []
    for k, name in ["x", "y", "w", "h"] {
      if d.geometry.contains(name) {
        fields.push("\{name} \{fmt(expected[d.node][k])} vs \{fmt(values[k])}")
      }
    }
    parts.push("节点 \{d.node}: \{fields.join(", ")}")
  }
  let mut text = "\{geometry_nodes}/\{expected.length()} 节点的位置或尺寸不同"
  if parts.length() > 0 {
    text += "：" + parts.join("；")
  }
  if geometry_nodes > parts.length() {
    text += "；……另有 \{geometry_nodes - parts.length()} 个节点"
  }
  text
}

///|
/// 位置和尺寸不一致的节点数。
pub fn geometry_diff_count(diffs : Array[NodeDiff]) -> Int32 {
  let mut n = 0
  for d in diffs {
    if d.geometry.length() > 0 {
      n += 1
    }
  }
  n
}

///|
/// 只有内容尺寸不一致的节点数。
pub fn content_only_count(diffs : Array[NodeDiff]) -> Int32 {
  let mut n = 0
  for d in diffs {
    if d.geometry.is_empty() && d.content.length() > 0 {
      n += 1
    }
  }
  n
}
