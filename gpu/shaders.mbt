///|
/// Quad、Shadow 和单色精灵的 WGSL 着色器。
///
/// 圆角矩形 SDF、边框混合和阴影的高斯积分近似参考了 Zed GPUI 的
/// `platform/blade/shaders.wgsl`（Apache-2.0）。
///
/// 每个图元一个实例，用 4 个顶点的三角形条带画出包围矩形；
/// 实例数据放在只读 storage buffer 里，布局见 `encode.mbt`。
let shaders_wgsl : String =
  #|struct Globals {
  #|  viewport_size: vec2<f32>,
  #|  pad: vec2<f32>,
  #|}
  #|
  #|@group(0) @binding(0) var<uniform> globals: Globals;
  #|
  #|// bounds / content_mask: (x, y, width, height)
  #|// corner_radii / mask_radii: (top_left, top_right, bottom_right, bottom_left)
  #|// border_widths: (top, right, bottom, left)
  #|struct Quad {
  #|  bounds: vec4<f32>,
  #|  content_mask: vec4<f32>,
  #|  mask_radii: vec4<f32>,
  #|  background: vec4<f32>,
  #|  border_color: vec4<f32>,
  #|  corner_radii: vec4<f32>,
  #|  border_widths: vec4<f32>,
  #|}
  #|
  #|struct Shadow {
  #|  bounds: vec4<f32>,
  #|  corner_radii: vec4<f32>,
  #|  content_mask: vec4<f32>,
  #|  mask_radii: vec4<f32>,
  #|  color: vec4<f32>,
  #|  // x: blur_radius（sigma）
  #|  params: vec4<f32>,
  #|}
  #|
  #|// tile: 图集中的 (x, y, width, height)，单位是纹素
  #|struct Sprite {
  #|  bounds: vec4<f32>,
  #|  content_mask: vec4<f32>,
  #|  mask_radii: vec4<f32>,
  #|  color: vec4<f32>,
  #|  tile: vec4<f32>,
  #|}
  #|
  #|struct PolySprite {
  #|  bounds: vec4<f32>,
  #|  content_mask: vec4<f32>,
  #|  mask_radii: vec4<f32>,
  #|  tile: vec4<f32>,
  #|  // x: 不透明度
  #|  params: vec4<f32>,
  #|}
  #|
  #|struct ImageSprite {
  #|  bounds: vec4<f32>,
  #|  content_mask: vec4<f32>,
  #|  mask_radii: vec4<f32>,
  #|  // x: 不透明度
  #|  params: vec4<f32>,
  #|}
  #|
  #|@group(0) @binding(1) var<storage, read> b_quads: array<Quad>;
  #|@group(0) @binding(2) var<storage, read> b_shadows: array<Shadow>;
  #|@group(0) @binding(3) var<storage, read> b_sprites: array<Sprite>;
  #|@group(0) @binding(4) var<storage, read> b_poly_sprites: array<PolySprite>;
  #|@group(0) @binding(5) var<storage, read> b_images: array<ImageSprite>;
  #|
  #|// 精灵的图集页：单色精灵用单通道覆盖率纹理，彩色精灵用 RGBA 纹理（sRGB 编码、
  #|// 非预乘）。精灵与纹素 1:1 对齐，用 textureLoad 直接取值。
  #|// 图片也绑在这里：每张图片一张带 mipmap 的 RGBA 纹理（预乘 alpha），按缩放
  #|// 用三线性采样器采样
  #|@group(1) @binding(0) var t_atlas: texture_2d<f32>;
  #|@group(1) @binding(1) var s_image: sampler;
  #|
  #|const PI: f32 = 3.1415926;
  #|
  #|fn unit_vertex(vertex_id: u32) -> vec2<f32> {
  #|  return vec2<f32>(f32(vertex_id & 1u), 0.5 * f32(vertex_id & 2u));
  #|}
  #|
  #|fn to_device_position(unit: vec2<f32>, bounds: vec4<f32>) -> vec4<f32> {
  #|  let position = bounds.xy + unit * bounds.zw;
  #|  let ndc = position / globals.viewport_size * vec2<f32>(2.0, -2.0) + vec2<f32>(-1.0, 1.0);
  #|  return vec4<f32>(ndc, 0.0, 1.0);
  #|}
  #|
  #|fn pick_corner_radius(center_to_point: vec2<f32>, radii: vec4<f32>) -> f32 {
  #|  if (center_to_point.x < 0.0) {
  #|    return select(radii.x, radii.w, center_to_point.y >= 0.0);
  #|  }
  #|  return select(radii.y, radii.z, center_to_point.y >= 0.0);
  #|}
  #|
  #|// 圆角矩形的有符号距离（内部为负）；bounds 为 (x, y, width, height)。
  #|fn rounded_rect_sdf(point: vec2<f32>, bounds: vec4<f32>, radii: vec4<f32>) -> f32 {
  #|  let half_size = bounds.zw * 0.5;
  #|  let center_to_point = point - (bounds.xy + half_size);
  #|  let corner_radius = pick_corner_radius(center_to_point, radii);
  #|  let rounded_edge_to_point = abs(center_to_point) - half_size + corner_radius;
  #|  return length(max(vec2<f32>(0.0), rounded_edge_to_point))
  #|    + min(0.0, max(rounded_edge_to_point.x, rounded_edge_to_point.y))
  #|    - corner_radius;
  #|}
  #|
  #|// 像素落在内容遮罩里的比例：遮罩是圆角矩形，边缘按半像素抗锯齿。
  #|// 遮罩边界对齐整像素、没有圆角时与按像素中心裁剪的结果相同。
  #|fn mask_coverage(point: vec2<f32>, mask: vec4<f32>, radii: vec4<f32>) -> f32 {
  #|  return saturate(0.5 - rounded_rect_sdf(point, mask, radii));
  #|}
  #|
  #|// 非预乘颜色的 over 混合。
  #|fn over(below: vec4<f32>, above: vec4<f32>) -> vec4<f32> {
  #|  let alpha = above.a + below.a * (1.0 - above.a);
  #|  if (alpha <= 0.0) {
  #|    return vec4<f32>(0.0);
  #|  }
  #|  let color = (above.rgb * above.a + below.rgb * below.a * (1.0 - above.a)) / alpha;
  #|  return vec4<f32>(color, alpha);
  #|}
  #|
  #|// ---- Quad ----
  #|
  #|struct QuadVarying {
  #|  @builtin(position) position: vec4<f32>,
  #|  @location(0) @interpolate(flat) quad_id: u32,
  #|}
  #|
  #|@vertex
  #|fn vs_quad(@builtin(vertex_index) vertex_id: u32, @builtin(instance_index) instance_id: u32) -> QuadVarying {
  #|  let unit = unit_vertex(vertex_id);
  #|  let quad = b_quads[instance_id];
  #|  var out: QuadVarying;
  #|  out.position = to_device_position(unit, quad.bounds);
  #|  out.quad_id = instance_id;
  #|  return out;
  #|}
  #|
  #|@fragment
  #|fn fs_quad(input: QuadVarying) -> @location(0) vec4<f32> {
  #|  let quad = b_quads[input.quad_id];
  #|  let point = input.position.xy;
  #|  let mask = mask_coverage(point, quad.content_mask, quad.mask_radii);
  #|  if (mask <= 0.0) {
  #|    return vec4<f32>(0.0);
  #|  }
  #|  // 无圆角无边框时直接输出背景色。
  #|  if (all(quad.corner_radii == vec4<f32>(0.0)) && all(quad.border_widths == vec4<f32>(0.0))) {
  #|    return quad.background * vec4<f32>(1.0, 1.0, 1.0, mask);
  #|  }
  #|
  #|  let distance = rounded_rect_sdf(point, quad.bounds, quad.corner_radii);
  #|
  #|  var color = quad.background;
  #|  let widths = quad.border_widths; // (top, right, bottom, left)
  #|  if (any(widths > vec4<f32>(0.0))) {
  #|    // 边框 = 外圆角矩形减去按四边宽度内缩后的内圆角矩形。
  #|    // 内角半径 = 外角半径减去相邻两边中较宽的那条，最小为 0。
  #|    let inner_size = quad.bounds.zw - vec2<f32>(widths.w + widths.y, widths.x + widths.z);
  #|    var border_coverage = 1.0;
  #|    if (inner_size.x > 0.0 && inner_size.y > 0.0) {
  #|      let inner_bounds = vec4<f32>(quad.bounds.xy + vec2<f32>(widths.w, widths.x), inner_size);
  #|      let r = quad.corner_radii;
  #|      let inner_radii = max(vec4<f32>(0.0), r - vec4<f32>(
  #|        max(widths.x, widths.w),
  #|        max(widths.x, widths.y),
  #|        max(widths.z, widths.y),
  #|        max(widths.z, widths.w),
  #|      ));
  #|      let inner_distance = rounded_rect_sdf(point, inner_bounds, inner_radii);
  #|      border_coverage = saturate(0.5 + inner_distance);
  #|    }
  #|    // 边框叠在背景上，在内边界处按半像素抗锯齿过渡回背景。
  #|    color = mix(quad.background, over(quad.background, quad.border_color), border_coverage);
  #|  }
  #|  return color * vec4<f32>(1.0, 1.0, 1.0, saturate(0.5 - distance) * mask);
  #|}
  #|
  #|// ---- Shadow ----
  #|
  #|struct ShadowVarying {
  #|  @builtin(position) position: vec4<f32>,
  #|  @location(0) @interpolate(flat) shadow_id: u32,
  #|}
  #|
  #|fn gaussian(x: f32, sigma: f32) -> f32 {
  #|  return exp(-(x * x) / (2.0 * sigma * sigma)) / (sqrt(2.0 * PI) * sigma);
  #|}
  #|
  #|// 误差函数的多项式近似。
  #|fn erf(v: vec2<f32>) -> vec2<f32> {
  #|  let s = sign(v);
  #|  let a = abs(v);
  #|  let r1 = 1.0 + (0.278393 + (0.230389 + 0.078108 * (a * a)) * a) * a;
  #|  let r2 = r1 * r1;
  #|  return s - s / (r2 * r2);
  #|}
  #|
  #|// 圆角矩形在第 y 行沿 x 方向的高斯模糊积分。
  #|fn blur_along_x(x: f32, y: f32, sigma: f32, corner: f32, half_size: vec2<f32>) -> f32 {
  #|  let delta = min(half_size.y - corner - abs(y), 0.0);
  #|  let curved = half_size.x - corner + sqrt(max(0.0, corner * corner - delta * delta));
  #|  let integral = 0.5 + 0.5 * erf((x + vec2<f32>(-curved, curved)) * (sqrt(0.5) / sigma));
  #|  return integral.y - integral.x;
  #|}
  #|
  #|@vertex
  #|fn vs_shadow(@builtin(vertex_index) vertex_id: u32, @builtin(instance_index) instance_id: u32) -> ShadowVarying {
  #|  let unit = unit_vertex(vertex_id);
  #|  let shadow = b_shadows[instance_id];
  #|  // 模糊在 3 sigma 外可以忽略，绘制范围向外扩 3 sigma。
  #|  let margin = 3.0 * shadow.params.x;
  #|  let bounds = vec4<f32>(shadow.bounds.xy - vec2<f32>(margin), shadow.bounds.zw + vec2<f32>(2.0 * margin));
  #|  var out: ShadowVarying;
  #|  out.position = to_device_position(unit, bounds);
  #|  out.shadow_id = instance_id;
  #|  return out;
  #|}
  #|
  #|@fragment
  #|fn fs_shadow(input: ShadowVarying) -> @location(0) vec4<f32> {
  #|  let shadow = b_shadows[input.shadow_id];
  #|  let mask = mask_coverage(input.position.xy, shadow.content_mask, shadow.mask_radii);
  #|  if (mask <= 0.0) {
  #|    return vec4<f32>(0.0);
  #|  }
  #|  let sigma = shadow.params.x;
  #|  let half_size = shadow.bounds.zw * 0.5;
  #|  let center = shadow.bounds.xy + half_size;
  #|  let center_to_point = input.position.xy - center;
  #|  let corner_radius = pick_corner_radius(center_to_point, shadow.corner_radii);
  #|
  #|  // 不模糊时退化为实心圆角矩形。
  #|  if (sigma <= 0.0) {
  #|    let distance = rounded_rect_sdf(input.position.xy, shadow.bounds, shadow.corner_radii);
  #|    return shadow.color * vec4<f32>(1.0, 1.0, 1.0, saturate(0.5 - distance) * mask);
  #|  }
  #|
  #|  // 只在信号非零的范围内沿 y 取 4 个样本做数值积分。
  #|  let low = center_to_point.y - half_size.y;
  #|  let high = center_to_point.y + half_size.y;
  #|  let start = clamp(-3.0 * sigma, low, high);
  #|  let end = clamp(3.0 * sigma, low, high);
  #|  let step = (end - start) / 4.0;
  #|  var y = start + step * 0.5;
  #|  var alpha = 0.0;
  #|  for (var i = 0; i < 4; i += 1) {
  #|    let blur = blur_along_x(center_to_point.x, center_to_point.y - y, sigma, corner_radius, half_size);
  #|    alpha += blur * gaussian(y, sigma) * step;
  #|    y += step;
  #|  }
  #|  return shadow.color * vec4<f32>(1.0, 1.0, 1.0, alpha * mask);
  #|}
  #|
  #|// ---- Monochrome sprite ----
  #|
  #|struct SpriteVarying {
  #|  @builtin(position) position: vec4<f32>,
  #|  @location(0) @interpolate(flat) sprite_id: u32,
  #|  // 当前像素在图集中的纹素坐标
  #|  @location(1) texel: vec2<f32>,
  #|}
  #|
  #|@vertex
  #|fn vs_sprite(@builtin(vertex_index) vertex_id: u32, @builtin(instance_index) instance_id: u32) -> SpriteVarying {
  #|  let unit = unit_vertex(vertex_id);
  #|  let sprite = b_sprites[instance_id];
  #|  var out: SpriteVarying;
  #|  out.position = to_device_position(unit, sprite.bounds);
  #|  out.sprite_id = instance_id;
  #|  out.texel = sprite.tile.xy + unit * sprite.tile.zw;
  #|  return out;
  #|}
  #|
  #|@fragment
  #|fn fs_sprite(input: SpriteVarying) -> @location(0) vec4<f32> {
  #|  let sprite = b_sprites[input.sprite_id];
  #|  let mask = mask_coverage(input.position.xy, sprite.content_mask, sprite.mask_radii);
  #|  if (mask <= 0.0) {
  #|    return vec4<f32>(0.0);
  #|  }
  #|  let coverage = textureLoad(t_atlas, vec2<i32>(floor(input.texel)), 0).r;
  #|  return vec4<f32>(sprite.color.rgb, sprite.color.a * coverage * mask);
  #|}
  #|
  #|// ---- Polychrome sprite ----
  #|
  #|@vertex
  #|fn vs_poly_sprite(@builtin(vertex_index) vertex_id: u32, @builtin(instance_index) instance_id: u32) -> SpriteVarying {
  #|  let unit = unit_vertex(vertex_id);
  #|  let sprite = b_poly_sprites[instance_id];
  #|  var out: SpriteVarying;
  #|  out.position = to_device_position(unit, sprite.bounds);
  #|  out.sprite_id = instance_id;
  #|  out.texel = sprite.tile.xy + unit * sprite.tile.zw;
  #|  return out;
  #|}
  #|
  #|@fragment
  #|fn fs_poly_sprite(input: SpriteVarying) -> @location(0) vec4<f32> {
  #|  let sprite = b_poly_sprites[input.sprite_id];
  #|  let mask = mask_coverage(input.position.xy, sprite.content_mask, sprite.mask_radii);
  #|  if (mask <= 0.0) {
  #|    return vec4<f32>(0.0);
  #|  }
  #|  let color = textureLoad(t_atlas, vec2<i32>(floor(input.texel)), 0);
  #|  return vec4<f32>(color.rgb, color.a * mask * sprite.params.x);
  #|}
  #|
  #|// ---- Image ----
  #|
  #|struct ImageVarying {
  #|  @builtin(position) position: vec4<f32>,
  #|  @location(0) @interpolate(flat) image_id: u32,
  #|  @location(1) uv: vec2<f32>,
  #|}
  #|
  #|@vertex
  #|fn vs_image(@builtin(vertex_index) vertex_id: u32, @builtin(instance_index) instance_id: u32) -> ImageVarying {
  #|  let unit = unit_vertex(vertex_id);
  #|  let image = b_images[instance_id];
  #|  var out: ImageVarying;
  #|  out.position = to_device_position(unit, image.bounds);
  #|  out.image_id = instance_id;
  #|  out.uv = unit;
  #|  return out;
  #|}
  #|
  #|@fragment
  #|fn fs_image(input: ImageVarying) -> @location(0) vec4<f32> {
  #|  // 隐式求导选 mip 层，采样必须在任何分支之前（统一控制流）
  #|  let color = textureSample(t_atlas, s_image, input.uv);
  #|  let image = b_images[input.image_id];
  #|  let mask = mask_coverage(input.position.xy, image.content_mask, image.mask_radii);
  #|  if (mask <= 0.0 || color.a <= 0.0) {
  #|    return vec4<f32>(0.0);
  #|  }
  #|  // 纹理是预乘的，混合方式按非预乘设置：还原颜色再输出
  #|  return vec4<f32>(color.rgb / color.a, color.a * mask * image.params.x);
  #|}
