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
fn[C] ChicleTree::set_unrounded_layout(
  self : ChicleTree[C],
  node_id : NodeId,
  layout : Layout,
) -> Unit {
  self.nodes[node_id].unrounded_layout = layout
}

///|
fn[C] ChicleTree::set_first_baselines(
  self : ChicleTree[C],
  node_id : NodeId,
  first_baselines : Point[Double?],
) -> Unit {
  self.nodes[node_id].first_baselines = first_baselines
}

///|
/// 原点。`Point`、`Size`、`Rect` 都不可变，这几个常量各处共用，不每次新建
let zero_point : Point[Double] = Point::zero()

///|
let zero_size : Size[Double] = Size::zero()

///|
let zero_rect : Rect[Double] = Rect(left=0.0, right=0.0, top=0.0, bottom=0.0)

///|
/// 没有已知尺寸
let no_known_dimensions : Size[Double?] = Size(width=None, height=None)

///|
/// 两个数拼成尺寸；和 `existing` 每一位都相同时直接返回它，不另建对象
fn size_reusing(
  width : Double,
  height : Double,
  existing : Size[Double],
) -> Size[Double] {
  if same_bits(width, existing.width) && same_bits(height, existing.height) {
    existing
  } else {
    Size(width~, height~)
  }
}

///|
/// 记下布局算法排出的节点自己的布局，同
/// `{ ..Layout::zero(), location: Point::zero(), size, content_size, scrollbar_size, border, padding }`：
/// 位置在原点（父节点放置时再加），次序由父节点排完给。尺寸、内容尺寸、滚动条槽和
/// 已有布局里的每一位都相同时沿用那几个对象。
fn NodeData::store_own_layout(
  self : NodeData,
  width : Double,
  height : Double,
  content_width : Double,
  content_height : Double,
  scrollbar_width : Double,
  scrollbar_height : Double,
  border : Rect[Double],
  padding : Rect[Double],
) -> Unit {
  let previous = self.unrounded_layout
  self.unrounded_layout = {
    order: 0,
    location: zero_point,
    size: size_reusing(width, height, previous.size),
    content_size: size_reusing(
      content_width,
      content_height,
      previous.content_size,
    ),
    scrollbar_size: size_reusing(
      scrollbar_width,
      scrollbar_height,
      previous.scrollbar_size,
    ),
    border,
    padding,
  }
}

///|
/// 一个节点按宽度解析出来的四边（内边距、边框或外边距，同
/// `@util.resolve_rect_width_basis`）。整树重排时同一个节点的四边每帧要解析好几遍，
/// 样式和基数几乎总是一样的：样式里的 `Rect` 不可变，同一个对象（`physical_equal`）
/// 里的值就一定相同，基数每一位都相同时上一次的结果就是这一次的结果。
priv struct RectMemo {
  mut style : Rect[Dimension]
  mut basis : Double
  mut value : Rect[Double]
}

///|
/// 不会和任何样式对象相同的占位，新建的节点一定先解析一次
let rect_memo_unset : Rect[Dimension] = Rect(
  left=DimAuto,
  right=DimAuto,
  top=DimAuto,
  bottom=DimAuto,
)

///|
fn RectMemo::new() -> RectMemo {
  { style: rect_memo_unset, basis: 0.0, value: zero_rect, }
}

///|
/// 四边按包含块的宽度 `basis_width` 解析；样式对象和基数都和上一次相同时直接返回
/// 上一次的结果。算出来和上一次每一位都相同时也沿用原来的对象。
fn RectMemo::resolve(
  self : RectMemo,
  rect : Rect[Dimension],
  basis_width : Double,
) -> Rect[Double] {
  if physical_equal(rect, self.style) && same_bits(basis_width, self.basis) {
    return self.value
  }
  let value = rect_width_basis_reusing(rect, basis_width, self.value)
  self.style = rect
  self.basis = basis_width
  self.value = value
  value
}
