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
fn f32_from_bits(bits : UInt32) -> Float {
  Float::reinterpret_from_uint(bits)
}

///|
fn clamp_double(v : Double, lo : Double, hi : Double) -> Double {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn build_scaler(
  context : @scale.ScaleContext,
  font : @moon_swash.FontRef,
  cache_key : CacheKey,
) -> @scale.Scaler {
  let size = f32_from_bits(cache_key.font_size_bits).to_double()
  let mut builder = context.builder(font).size(size)
  builder = builder.hint(!cache_key.has_disable_hinting())

  // Apply variable font weight axis if present (upstream uses "wght").
  let settings : Array[@moon_swash.Setting[Double]] = []
  let variations = font.variations()
  let wght_tag = @moon_swash.tag_from_str_lossy("wght")
  if variations.find_by_tag(wght_tag) is Some(variation) {
    let weight = clamp_double(
      cache_key.font_weight.to_double(),
      variation.min_value(),
      variation.max_value(),
    )
    settings.push(Setting(wght_tag, weight))
  }
  // gpui-mbt 补丁：设置了光学字号时按它设置 `opsz`，与塑形一致
  let optical_size = f32_from_bits(cache_key.optical_size_bits).to_double()
  let opsz_tag = @moon_swash.tag_from_str_lossy("opsz")
  if optical_size > 0.0 && variations.find_by_tag(opsz_tag) is Some(variation) {
    settings.push(
      Setting(
        opsz_tag,
        clamp_double(optical_size, variation.min_value(), variation.max_value()),
      ),
    )
  }
  if !settings.is_empty() {
    builder = builder.variations(settings[:])
  }
  builder.build()
}

///|
fn swash_image(
  font_system : FontSystem,
  context : @scale.ScaleContext,
  cache_key : CacheKey,
) -> @scale.Image? {
  let font_opt = font_system.get_font(cache_key.font_id)
  let font = match font_opt {
    None => return None
    Some(f) => f
  }

  // Build scaler (with variable font weight axis when available).
  let scaler = build_scaler(context, font, cache_key)
  let offset = if cache_key.has_pixel_font() {
    // Quantize to pixel grid (x + 1 matches upstream).
    @scale.Vector::Vector(
      cache_key.x_bin.as_float().to_double().round() + 1.0,
      cache_key.y_bin.as_float().to_double().round(),
    )
  } else {
    Vector(
      cache_key.x_bin.as_float().to_double(),
      cache_key.y_bin.as_float().to_double(),
    )
  }

  @scale.Render::Render([ColorOutline(0), ColorBitmap(BestFit), Outline])
  .format(Alpha)
  .offset(offset)
  .transform(
    if cache_key.has_fake_italic() {
      Some(
        @moon_zeno.Transform::skew(
          @moon_zeno.Angle::from_degrees(14.0),
          @moon_zeno.Angle::from_degrees(0.0),
        ),
      )
    } else {
      None
    },
  )
  .render(scaler, cache_key.glyph_id.to_uint16())
}

///|
fn swash_outline_path(
  font_system : FontSystem,
  context : @scale.ScaleContext,
  cache_key : CacheKey,
) -> (Array[@moon_zeno.Vector], Array[@moon_zeno.Verb])? {
  let font_opt = font_system.get_font(cache_key.font_id)
  let font = match font_opt {
    None => return None
    Some(f) => f
  }
  let scaler = build_scaler(context, font, cache_key)
  let outline_opt = match scaler.scale_outline(cache_key.glyph_id.to_uint16()) {
    None => scaler.scale_color_outline(cache_key.glyph_id.to_uint16())
    Some(o) => Some(o)
  }
  let outline = match outline_opt {
    None => return None
    Some(o) => o
  }
  if cache_key.has_fake_italic() {
    outline.transform(
      @moon_zeno.Transform::skew(
        @moon_zeno.Angle::from_degrees(14.0),
        @moon_zeno.Angle::from_degrees(0.0),
      ),
    )
  }
  Some(outline.path())
}

///|
pub struct SwashCache {
  context : @scale.ScaleContext
  image_cache : @hashmap.HashMap[CacheKey, @scale.Image?]
  outline_path_cache : @hashmap.HashMap[
    CacheKey,
    (Array[@moon_zeno.Vector], Array[@moon_zeno.Verb])?,
  ]
}

///|
pub fn SwashCache::new() -> SwashCache {
  {
    context: ScaleContext(),
    image_cache: Default::default(),
    outline_path_cache: Default::default(),
  }
}

///|
pub fn SwashCache::get_image_uncached(
  self : SwashCache,
  font_system : FontSystem,
  cache_key : CacheKey,
) -> @scale.Image? {
  swash_image(font_system, self.context, cache_key)
}

///|
pub fn SwashCache::get_image(
  self : SwashCache,
  font_system : FontSystem,
  cache_key : CacheKey,
) -> @scale.Image? {
  match self.image_cache.get(cache_key) {
    Some(v) => v
    None => {
      let img = swash_image(font_system, self.context, cache_key)
      self.image_cache.set(cache_key, img)
      img
    }
  }
}

///|
/// Create outline commands (path data) from a cache key, without caching results.
///
/// This matches upstream `SwashCache::get_outline_commands_uncached`.
pub fn SwashCache::get_outline_commands_uncached(
  self : SwashCache,
  font_system : FontSystem,
  cache_key : CacheKey,
) -> (Array[@moon_zeno.Vector], Array[@moon_zeno.Verb])? {
  swash_outline_path(font_system, self.context, cache_key)
}

///|
/// Create outline commands (path data) from a cache key, caching results.
///
/// This matches upstream `SwashCache::get_outline_commands`.
pub fn SwashCache::get_outline_commands(
  self : SwashCache,
  font_system : FontSystem,
  cache_key : CacheKey,
) -> (Array[@moon_zeno.Vector], Array[@moon_zeno.Verb])? {
  match self.outline_path_cache.get(cache_key) {
    Some(v) => v
    None => {
      let path = swash_outline_path(font_system, self.context, cache_key)
      self.outline_path_cache.set(cache_key, path)
      path
    }
  }
}

///|
/// Enumerate pixels in a cached glyph image.
pub fn SwashCache::with_pixels(
  self : SwashCache,
  font_system : FontSystem,
  cache_key : CacheKey,
  base : Color,
  f : (Int32, Int32, Color) -> Unit,
) -> Unit {
  fn scale_byte_alpha(v : Byte, alpha : UInt32) -> Byte {
    (v.to_int().reinterpret_as_uint() * alpha / 255U)
    .reinterpret_as_int()
    .to_byte()
  }

  fn emit_rgba_pixels(
    x0 : Int32,
    y0 : Int32,
    width : Int32,
    height : Int32,
    data : Bytes,
    alpha_scale : UInt32?,
    f : (Int32, Int32, Color) -> Unit,
  ) -> Unit {
    let mut i = 0
    for off_y in 0..<height {
      for off_x in 0..<width {
        let mut r = if data.get(i) is Some(v) { v } else { 0x00 }
        let mut g = if data.get(i + 1) is Some(v) { v } else { 0x00 }
        let mut b = if data.get(i + 2) is Some(v) { v } else { 0x00 }
        let mut a = if data.get(i + 3) is Some(v) { v } else { 0x00 }
        if alpha_scale is Some(s) {
          r = scale_byte_alpha(r, s)
          g = scale_byte_alpha(g, s)
          b = scale_byte_alpha(b, s)
          a = scale_byte_alpha(a, s)
        }
        f(x0 + off_x, y0 + off_y, Color::rgba(r, g, b, a))
        i = i + 4
      }
    }
  }

  match self.get_image(font_system, cache_key) {
    None => ()
    Some(image) => {
      let placement = image.placement()
      let x0 = placement.left
      let y0 = -placement.top
      let width = placement.width.reinterpret_as_int()
      let height = placement.height.reinterpret_as_int()
      let data = image.data()
      match image.content() {
        Mask => {
          let rgba = image
          if rgba.to_rgba8([base.r(), base.g(), base.b(), base.a()]) {
            emit_rgba_pixels(x0, y0, width, height, rgba.data(), None, f)
          }
        }
        Color => {
          let alpha_scale : UInt32? = {
            let a = base.a().to_int().reinterpret_as_uint()
            if a == 255U {
              None
            } else {
              Some(a)
            }
          }
          emit_rgba_pixels(x0, y0, width, height, data, alpha_scale, f)
        }
        SubpixelMask => {
          let rgba = image
          if rgba.to_rgba8([base.r(), base.g(), base.b(), base.a()]) {
            emit_rgba_pixels(x0, y0, width, height, rgba.data(), None, f)
          }
        }
      }
    }
  }
}
