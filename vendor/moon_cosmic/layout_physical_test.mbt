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
test "LayoutGlyph::physical computes CacheKey subpixel bins" {
  let g = @moon_cosmic.LayoutGlyph::new(
    0, 1, 10.0F, 7, 400, 42, 1.125F, 2.75F, 0.0F, 0,
  )
  let p = g.physical((0.0F, 0.0F), 1.0F)
  assert_eq((p.x, p.y), (1, 3))
  assert_eq(g.physical((0.0, -5.5), 1.0).y, -3)
  assert_eq(g.physical((0.0, -0.5), 1.0).y, 2)
  // X 保留四分之一像素分箱，Y 取最近的设备像素。
  debug_inspect(
    (p.cache_key.x_bin(), p.cache_key.y_bin()),
    content="(One, Zero)",
  )
}

///|
test "layout_from_shape propagates font_weight into CacheKey" {
  let attrs = @moon_cosmic.Attrs::new().weight(@moon_cosmic.Weight::bold())
  let attrs_list = @moon_cosmic.AttrsList::new(attrs)
  let text = "a"
  let shape = @moon_cosmic.ShapeLine::build(
    @moon_cosmic.ShapeLine::empty(),
    text,
    attrs_list,
    Basic,
    4,
  )
  let lines = @moon_cosmic.layout_from_shape(
    text,
    shape,
    10.0F,
    1.0F,
    None,
    None,
  )
  let g = lines[0].glyphs[0]
  inspect(g.font_weight, content="700")
  let p = g.physical((0.0F, 0.0F), 1.0F)
  inspect(
    p.cache_key,
    content="CacheKey{font_id=0, glyph_id=97, font_size_bits=1092616192, x_bin=Zero, y_bin=Zero, font_weight=700, flags=0}",
  )
}
