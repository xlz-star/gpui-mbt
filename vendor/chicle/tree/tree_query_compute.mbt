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
pub fn[C] ChicleTree::node_context(
  self : ChicleTree[C],
  node : NodeId,
) -> C? raise ChicleError {
  let node_ref = match self.nodes.get(node) {
    Some(n) => n
    None => raise InvalidNodeId(node)
  }
  if !node_ref.alive {
    raise InvalidNodeId(node)
  }
  self.node_context_data[node]
}

///|
/// 上次计算的最终布局。位置相对父节点边框盒的左上角；布局根的位置相对布局根，
/// 通常是原点（有 `position: relative` 的偏移时是偏移量）。
pub fn[C] ChicleTree::layout(
  self : ChicleTree[C],
  node : NodeId,
) -> Layout raise ChicleError {
  let node_ref = match self.nodes.get(node) {
    Some(n) => n
    None => raise InvalidNodeId(node)
  }
  if !node_ref.alive {
    raise InvalidNodeId(node)
  }
  node_ref.final_layout
}

///|
pub fn[C] ChicleTree::compute_layout(
  self : ChicleTree[C],
  root : NodeId,
  available_space : Size[AvailableSpace],
) -> Unit raise ChicleError {
  fn default_measure(
    _known_dimensions : Size[Double?],
    _available_space : Size[AvailableSpace],
    _node_id : NodeId,
    _context : C?,
    _style : Style,
  ) -> Size[Double] {
    Size::zero()
  }

  self.compute_layout_with_measure(root, available_space, default_measure)
}

///|
pub fn[C] ChicleTree::enable_rounding(self : ChicleTree[C]) -> Unit {
  self.config.use_rounding = true
}

///|
pub fn[C] ChicleTree::disable_rounding(self : ChicleTree[C]) -> Unit {
  self.config.use_rounding = false
}

///|
/// `intrinsic` 可为没有样式约束的测量叶子提供固有尺寸。仅当最小和最大内容宽度
/// 相同、按该宽度排版仍得到这个尺寸、且高度不受可用高度影响时才可返回 `Some`。
/// 和测量函数一样，结果变化时须标脏节点。
pub fn[C] ChicleTree::compute_layout_with_measure(
  self : ChicleTree[C],
  root : NodeId,
  available_space : Size[AvailableSpace],
  measure_function : (Size[Double?], Size[AvailableSpace], NodeId, C?, Style) -> Size[
    Double,
  ],
  intrinsic? : (C) -> Size[Double]?,
) -> Unit raise ChicleError {
  match self.nodes.get(root) {
    Some(_) =>
      if !self.nodes[root].alive {
        raise InvalidNodeId(root)
      } else {
        ()
      }
    None => raise InvalidNodeId(root)
  }
  let view : ChicleView[C] = { tree: self, measure_function, intrinsic, }
  view.compute_root_layout(root, available_space)
}
