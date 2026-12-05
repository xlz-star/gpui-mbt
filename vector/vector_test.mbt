///|
/// 图块内 (`x`, `y`) 处的覆盖率。
fn coverage(
  atlas : @scene.Atlas,
  tile : @scene.AtlasTile,
  x : Int32,
  y : Int32,
) -> Int32 {
  let size = atlas.page_size()
  atlas.page_pixels(tile.page)[(tile.y + y) * size + tile.x + x].to_int()
}

///|
fn square() -> @vector.Path {
  @vector.Path::new()
  .move_to(0.0, 0.0)
  .line_to(10.0, 0.0)
  .line_to(10.0, 10.0)
  .line_to(0.0, 10.0)
  .close()
}

///|
test "填充路径：按缩放系数放大，落在原点处，内部完全覆盖" {
  let cache = @vector.VectorCache::new()
  let scene = @scene.Scene::new()
  let atlas = @scene.Atlas::new()
  cache.paint_path(
    square(),
    @vector.PathStyle::fill(),
    scene,
    atlas,
    10.0,
    20.0,
    2.0,
    @scene.rgb(0xFF0000U),
  )
  let sprite = scene.sprites()[0]
  assert_eq(sprite.bounds, @scene.Bounds::new(10.0, 20.0, 20.0, 20.0))
  assert_eq(sprite.color, @scene.rgb(0xFF0000U))
  assert_eq(coverage(atlas, sprite.tile, 10, 10), 255)
}

///|
test "内容相同的路径只光栅化一次，重新构建也命中缓存" {
  let cache = @vector.VectorCache::new()
  let scene = @scene.Scene::new()
  let atlas = @scene.Atlas::new()
  let paint = (x : Float) => {
    cache.paint_path(
      square(),
      @vector.PathStyle::fill(),
      scene,
      atlas,
      x,
      0.0,
      2.0,
      @scene.rgb(0),
    )
  }
  paint(0.0)
  let version = atlas.page_version(0)
  // 平移整数个像素、或者小数部分落在同一档：复用同一个图块
  paint(100.0)
  paint(0.95)
  assert_eq(atlas.page_version(0), version)
  let sprites = scene.sprites()
  assert_eq(sprites.length(), 3)
  assert_eq(sprites[1].tile, sprites[0].tile)
  assert_eq(sprites[1].bounds.x, 100.0)
  assert_eq(sprites[2].bounds.x, 1.0)
  // 小数部分落在另一档：重新光栅化
  paint(0.5)
  assert_true(atlas.page_version(0) != version)
}

///|
test "描边宽度随缩放放大，平端点不超出端点" {
  let cache = @vector.VectorCache::new()
  let scene = @scene.Scene::new()
  let atlas = @scene.Atlas::new()
  let line = @vector.Path::new().move_to(0.0, 5.0).line_to(10.0, 5.0)
  cache.paint_path(
    line,
    @vector.PathStyle::stroke(2.0, cap=Butt),
    scene,
    atlas,
    0.0,
    0.0,
    2.0,
    @scene.rgb(0),
  )
  let sprite = scene.sprites()[0]
  assert_eq(sprite.bounds, @scene.Bounds::new(0.0, 8.0, 20.0, 4.0))
}

///|
test "圆：圆心覆盖、外接正方形的角不覆盖" {
  let cache = @vector.VectorCache::new()
  let scene = @scene.Scene::new()
  let atlas = @scene.Atlas::new()
  cache.paint_path(
    @vector.Path::new().circle(10.0, 10.0, 10.0),
    @vector.PathStyle::fill(),
    scene,
    atlas,
    0.0,
    0.0,
    1.0,
    @scene.rgb(0),
  )
  let tile = scene.sprites()[0].tile
  assert_eq(tile.width, 20)
  assert_eq(coverage(atlas, tile, 10, 10), 255)
  assert_eq(coverage(atlas, tile, 0, 0), 0)
}

///|
test "SVG 按目标尺寸渲染，取 alpha 作遮罩；透明或解析失败时什么也不画" {
  let cache = @vector.VectorCache::new()
  let scene = @scene.Scene::new()
  let atlas = @scene.Atlas::new()
  let half =
    #|<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">
    #|<rect x="0" y="0" width="12" height="24" fill="#3366ff"/></svg>
  cache.paint_svg(
    half,
    scene,
    atlas,
    @scene.Bounds::new(4.0, 6.0, 48.0, 48.0),
    @scene.rgb(0x00FF00U),
  )
  let sprite = scene.sprites()[0]
  assert_eq(sprite.bounds, @scene.Bounds::new(4.0, 6.0, 48.0, 48.0))
  assert_eq(sprite.color, @scene.rgb(0x00FF00U))
  // 左半边是矩形，右半边透明
  assert_eq(coverage(atlas, sprite.tile, 10, 24), 255)
  assert_eq(coverage(atlas, sprite.tile, 40, 24), 0)
  let empty =
    #|<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"></svg>
  cache.paint_svg(
    empty,
    scene,
    atlas,
    @scene.Bounds::new(0.0, 0.0, 24.0, 24.0),
    @scene.rgb(0),
  )
  cache.paint_svg(
    "not svg",
    scene,
    atlas,
    @scene.Bounds::new(0.0, 0.0, 24.0, 24.0),
    @scene.rgb(0),
  )
  assert_eq(scene.sprites().length(), 1)
}
