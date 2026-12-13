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
/// 节点自己顶部到它的第一行基线的距离。父节点在量完子节点的尺寸以后读它来对齐
/// 基线：尺寸请求命中缓存时子树没有重排，子节点手里的位置不是这一次排出来的，
/// 所以基线跟着尺寸缓存走（`NodeData::cached_baseline`），有缓存的就用它。
fn[C] baseline_offset_y(
  tree : ChicleTree[C],
  node_id : NodeId,
) -> Double raise ChicleError {
  let node = match tree.nodes.get(node_id) {
    Some(n) => n
    None => raise InvalidNodeId(node_id)
  }
  match node.cached_baseline {
    Some(baseline) => return baseline
    None => ()
  }
  let node_layout = node.unrounded_layout
  match node.style.display {
    // 块级容器有真实的基线（第一个有基线的流内子元素的）就用它，没有就取边框盒的高度
    DisplayBlock =>
      match node.first_baselines.y {
        Some(baseline) => baseline
        None => node_layout.size.height
      }
    DisplayGrid => node_layout.size.height
    _ =>
      if tree.children[node_id].length() == 0 {
        node_layout.size.height
      } else {
        if node.style.display is DisplayFlex &&
          !is_column(node.style.flex_direction) {
          let default_align = match node.style.align_items {
            Some(v) => v
            None => ItemsStretch
          }
          let mut has_first_line_top = false
          let mut first_line_top = 0.0
          for child_id in tree.children[node_id] {
            let child = match tree.nodes.get(child_id) {
              Some(c) => c
              None => raise InvalidNodeId(child_id)
            }
            match (child.style.display, child.style.position) {
              (DisplayNone, _) | (_, PosAbsolute) => ()
              _ => {
                let rel_top = child.unrounded_layout.location.y
                if has_first_line_top {
                  first_line_top = @util.min_double(first_line_top, rel_top)
                } else {
                  has_first_line_top = true
                  first_line_top = rel_top
                }
              }
            }
          }
          if has_first_line_top {
            // 没有就是 -1（节点编号不会是负的）
            let mut first_candidate = -1
            let mut baseline_candidate = -1
            for child_id in tree.children[node_id] {
              let child = match tree.nodes.get(child_id) {
                Some(c) => c
                None => raise InvalidNodeId(child_id)
              }
              match (child.style.display, child.style.position) {
                (DisplayNone, _) | (_, PosAbsolute) => ()
                _ => {
                  let rel_top = child.unrounded_layout.location.y
                  if @util.abs_double(rel_top - first_line_top) < 0.0001 {
                    if first_candidate < 0 {
                      first_candidate = child_id
                    }
                    let align = match child.style.align_self {
                      Some(v) => v
                      None => default_align
                    }
                    if baseline_candidate < 0 && align is ItemsBaseline {
                      baseline_candidate = child_id
                    }
                  }
                }
              }
            }
            let chosen = if baseline_candidate >= 0 {
              baseline_candidate
            } else {
              first_candidate
            }
            if chosen >= 0 {
              let chosen_layout = tree.nodes[chosen].unrounded_layout
              return chosen_layout.location.y + baseline_offset_y(tree, chosen)
            }
          }
        }
        for child_id in tree.children[node_id] {
          let child = match tree.nodes.get(child_id) {
            Some(c) => c
            None => raise InvalidNodeId(child_id)
          }
          match child.style.display {
            DisplayNone => ()
            _ =>
              match child.style.position {
                PosAbsolute => ()
                PosRelative => {
                  let child_layout = child.unrounded_layout
                  let child_margin_top = if node.style.display is DisplayFlex &&
                    is_column(node.style.flex_direction) {
                    match child.style.margin.top {
                      DimPercent(_) =>
                        @util.resolve_dimension_width_basis(
                          child.style.margin.top,
                          node_layout.size.width,
                        )
                      _ => 0.0
                    }
                  } else {
                    0.0
                  }
                  return child_layout.location.y +
                    baseline_offset_y(tree, child_id) -
                    child_margin_top
                }
              }
          }
        }
        node_layout.size.height
      }
  }
}
