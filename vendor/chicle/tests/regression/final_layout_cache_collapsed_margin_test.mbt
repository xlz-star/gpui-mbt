/// Copyright 2025 International Digital Economy Academy
///
/// Licensed under the Apache License, Version 2.0 (the "License");
/// you may not use this file except in compliance with the License.
/// You may obtain a copy of the License at
///
///     http://www.apache.org/licenses/LICENSE-2.0
///
/// Unless required by applicable law or agreed to in writing, software
/// distributed under the License is distributed on an "AS IS" BASIS,
/// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
/// See the License for the specific language governing permissions and
/// limitations under the License.

///|
/// 折行的文字：三个各宽 100、高 40 的词，宽度不够就换行；不限宽时排成一行。
fn wrapped_text(
  known_dimensions : @regression.Size[Double?],
  available_space : @regression.Size[@regression.AvailableSpace],
  _node_id : @regression.NodeId,
  _node_context : Unit?,
  _style : @regression.Style,
) -> @regression.Size[Double] {
  let width = match known_dimensions.width {
    Some(w) => w
    None =>
      match available_space.width {
        AvailDefinite(w) => w
        _ => 300.0
      }
  }
  let lines = (300.0 / width.max(1.0)).ceil()
  Size(width~, height=lines * 40.0)
}

///|
/// 块级的根：宽 `width`、高 300。
fn block_root(width : Double) -> @regression.Style {
  @regression.Style::default()
  .with_display(@regression.display_block())
  .with_size(
    Size(width=@regression.length(width), height=@regression.length(300.0)),
  )
}

///|
/// 块级叶子：高 `height`，底部外边距 `margin_bottom`，其余外边距为 0。
fn block_leaf(height : Double, margin_bottom : Double) -> @regression.Style {
  @regression.Style::default()
  .with_display(@regression.display_block())
  .with_size(Size(width=@regression.auto(), height=@regression.length(height)))
  .with_margin(
    Rect(
      left=@regression.length(0.0),
      right=@regression.length(0.0),
      top=@regression.length(0.0),
      bottom=@regression.length(margin_bottom),
    ),
  )
}

///|
/// 最终布局的缓存在原地更新时，底部外边距里能和别的元素折叠的负值也要更新：容器
/// 的宽度变了之后它报给父元素的折叠外边距跟着变，之后父元素重新排版、它沿用缓存
/// 的最终布局时，拿到的必须是新值。
test "a container restored from the final layout cache reports the collapsed margin of its latest layout" {
  let chicle : @regression.ChicleTree[Unit] = ChicleTree()
  // 块级的 box 最小高度 100，里面是一段底部外边距 -6 的文字，后面跟着 tail。
  // 根窄（100）时文字折成三行（高 120），最小高度不起作用，文字的底部外边距折叠到
  // box 外面，tail 往上挪 6；根宽（300）时文字一行（高 40），最小高度撑起 box，
  // 底部外边距留在里面，tail 紧挨着 box。
  let text = chicle.new_leaf_with_context(
    @regression.Style::default()
    .with_display(@regression.display_block())
    .with_margin(
      Rect(
        left=@regression.length(0.0),
        right=@regression.length(0.0),
        top=@regression.length(0.0),
        bottom=@regression.length(-6.0),
      ),
    ),
    (),
  )
  let box = chicle.new_with_children(
    @regression.Style::default()
    .with_display(@regression.display_block())
    .with_min_size(
      Size(width=@regression.auto(), height=@regression.length(100.0)),
    ),
    [text],
  )
  let tail = chicle.new_leaf(block_leaf(10.0, 0.0))
  let root = chicle.new_with_children(block_root(100.0), [box, tail])
  let space = @regression.Size::max_content()
  let ys = []
  chicle.compute_layout_with_measure(root, space, wrapped_text)
  ys.push(chicle.layout(tail).location.y)
  // 根变宽：box 的宽度跟着变，重新排版，缓存的那一条原地更新
  chicle.set_style(root, block_root(300.0))
  chicle.compute_layout_with_measure(root, space, wrapped_text)
  ys.push(chicle.layout(tail).location.y)
  // 只改 tail：根重新排版，box 沿用缓存的最终布局
  chicle.set_style(tail, block_leaf(20.0, 0.0))
  chicle.compute_layout_with_measure(root, space, wrapped_text)
  ys.push(chicle.layout(tail).location.y)
  assert_eq(ys, [114.0, 100.0, 100.0])
}
