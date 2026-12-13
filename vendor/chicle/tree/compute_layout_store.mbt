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
/// 同 `size_reusing`，`existing` 对不上时再看 `other`（比如测量函数量出来的那个对象）
fn size_reusing2(
  width : Double,
  height : Double,
  existing : Size[Double],
  other : Size[Double],
) -> Size[Double] {
  if same_bits(width, existing.width) && same_bits(height, existing.height) {
    existing
  } else if same_bits(width, other.width) && same_bits(height, other.height) {
    other
  } else {
    Size(width~, height~)
  }
}

///|
/// 记下布局算法排出的节点自己的布局，同
/// `{ ..Layout::zero(), location: Point::zero(), size, content_size, scrollbar_size, border, padding }`：
/// 位置在原点（父节点放置时再加），次序由父节点排完给。尺寸、内容尺寸、滚动条槽和
/// 已有布局里的每一位都相同时沿用那几个对象；尺寸、内容尺寸对不上已有的时再看
/// `measured`（叶子量出来的尺寸，没有内边距时内容尺寸和它一样），都对不上才新建。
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
  measured~ : Size[Double] = zero_size,
) -> Unit {
  let previous = self.unrounded_layout
  self.unrounded_layout = {
    order: 0,
    location: zero_point,
    size: size_reusing2(width, height, previous.size, measured),
    content_size: size_reusing2(
      content_width,
      content_height,
      previous.content_size,
      measured,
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
/// 里的值就一定相同，基数每一位都相同时上一次的结果就是这一次的结果。四边里没有
/// 百分比时结果和基数无关，基数变了也照样沿用（同一个节点一遍里常常在“父节点宽度
/// 没定（按 0 算）”和“已定”之间来回换基数）。
priv struct RectMemo {
  mut style : Rect[Dimension]
  mut basis : Double
  mut value : Rect[Double]
  /// 样式的四边里有没有按基数算的值（百分比）
  mut uses_basis : Bool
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
  { style: rect_memo_unset, basis: 0.0, value: zero_rect, uses_basis: true, }
}

///|
/// 这个尺寸样式解析出来的值取决于基数（`@util.resolve_dimension_width_basis` 只在
/// 百分比上用到它，`DimMinMax` 取上限那一支）
fn dimension_uses_basis(d : Dimension) -> Bool {
  match d {
    DimPercent(_) => true
    DimMinMax(_, max) => dimension_uses_basis(max)
    _ => false
  }
}

///|
/// 四边按包含块的宽度 `basis_width` 解析；样式对象和基数都和上一次相同时直接返回
/// 上一次的结果。算出来和上一次每一位都相同时也沿用原来的对象。
fn RectMemo::resolve(
  self : RectMemo,
  rect : Rect[Dimension],
  basis_width : Double,
) -> Rect[Double] {
  if physical_equal(rect, self.style) &&
    (!self.uses_basis || same_bits(basis_width, self.basis)) {
    return self.value
  }
  let value = rect_width_basis_reusing(rect, basis_width, self.value)
  self.style = rect
  self.basis = basis_width
  self.value = value
  self.uses_basis = dimension_uses_basis(rect.left) ||
    dimension_uses_basis(rect.right) ||
    dimension_uses_basis(rect.top) ||
    dimension_uses_basis(rect.bottom)
  value
}
