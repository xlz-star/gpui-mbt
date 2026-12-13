///|
extern "C" fn native_read(ctx : @wgpu_c.OpaquePtr) -> Bytes = "gpui_native_read"

///|
test "原生渲染与 wgpu 一致：多批次、图集同版换页、图片移除和零尺寸恢复" {
  guard @host.MACOS || @host.WINDOWS else { return }
  let renderer = NativeRenderer::create(0UL, 32U, 16U)
  defer renderer.release()
  let bg = @scene.rgb(0x102030U)
  let scene = @scene.Scene::new()
  let red = @scene.rgb(0xff0000U)
  let blue = @scene.rgb(0x0000ffU)
  let check = (atlas : @scene.Atlas, width : UInt32) => {
    renderer.draw(scene, atlas, bg)
    let actual = native_read(renderer.ctx)
    let expected = render_offscreen(scene, atlas, bg, width, 16U)
    assert_eq(actual.length(), expected.length())
    for i in 0..<expected.length() {
      assert_true((actual[i].to_int() - expected[i].to_int()).abs() <= 1)
    }
  }
  for coverage in [b'\xFF', b'\x60'] {
    let atlas = @scene.Atlas::new(page_size=16)
    scene.clear()
    let tile = atlas.insert(4, 4, Bytes::make(16, coverage)[:]).unwrap()
    let color = atlas.insert_color(1, 1, b"\x00\xFF\x00\x90"[:]).unwrap()
    let image = atlas.insert_image({
      width: 2,
      height: 1,
      levels: [b"\xFF\x00\x00\xFF\x00\x00\xFF\xFF", b"\x80\x00\x80\xFF"],
    })
    let bounds = @scene.Bounds::new(1.0, 1.0, 12.0, 12.0)
    scene.insert_shadow(@scene.Shadow::new(bounds, blue, blur_radius=1.0))
    scene.insert_quad(
      @scene.Quad::new(bounds, background=Solid(red.opacity(0.5))),
    )
    scene.insert_sprite(
      @scene.MonochromeSprite::new(
        @scene.Bounds::new(2.0, 2.0, 4.0, 4.0),
        blue,
        tile,
      ),
    )
    scene.insert_polychrome_sprite(
      @scene.PolychromeSprite::new(
        @scene.Bounds::new(5.0, 5.0, 1.0, 1.0),
        color,
      ),
    )
    scene.insert_path_sprite(
      @scene.PathSprite::new(
        @scene.Bounds::new(8.0, 8.0, 4.0, 4.0),
        bounds,
        @scene.linear_gradient(
          90.0,
          @scene.linear_color_stop(blue, 0.0),
          @scene.linear_color_stop(red, 1.0),
        ),
        tile,
      ),
    )
    scene.insert_image(
      @scene.ImageSprite::new(@scene.Bounds::new(14.0, 1.0, 8.0, 8.0), image),
    )
    renderer.resize(32U, 16U)
    check(atlas, 32U)
    for _ in 0..<4 {
      renderer.draw(scene, atlas, bg)
    }
    atlas.remove_image(image)
    let later = atlas.insert(4, 4, Bytes::make(16, b'\xA0')[:]).unwrap()
    scene.insert_sprite(
      @scene.MonochromeSprite::new(
        @scene.Bounds::new(14.0, 1.0, 4.0, 4.0),
        red,
        later,
      ),
    )
    renderer.resize(0U, 0U)
    renderer.draw(scene, atlas, bg)
    renderer.resize(24U, 16U)
    check(atlas, 24U)
  }
}

///|
test "原生渲染跨批次使用正确的起始实例，下一帧从零重新绘制" {
  guard @host.MACOS || @host.WINDOWS else { return }
  let renderer = NativeRenderer::create(0UL, 8U, 4U)
  defer renderer.release()
  let scene = @scene.Scene::new()
  let atlas = @scene.Atlas::new(page_size=16)
  let tile = atlas.insert(1, 1, b"\xFF"[:]).unwrap()
  let bg = @scene.rgb(0x000000U)
  let left = @scene.Bounds::new(0.0, 0.0, 4.0, 4.0)
  let right = @scene.Bounds::new(4.0, 0.0, 4.0, 4.0)
  scene.insert_quad(
    @scene.Quad::new(left, background=Solid(@scene.rgb(0xff0000U))),
  )
  scene.insert_sprite(
    @scene.MonochromeSprite::new(
      @scene.Bounds::new(1.0, 1.0, 1.0, 1.0),
      bg,
      tile,
    ),
  )
  scene.insert_quad(
    @scene.Quad::new(right, background=Solid(@scene.rgb(0x00ff00U))),
  )
  renderer.draw(scene, atlas, bg)
  let first = native_read(renderer.ctx)
  assert_eq(first[0:4], b"\xFF\x00\x00\xFF"[:])
  assert_eq(first[16:20], b"\x00\xFF\x00\xFF"[:])
  scene.clear()
  scene.insert_quad(
    @scene.Quad::new(left, background=Solid(@scene.rgb(0x0000ffU))),
  )
  renderer.draw(scene, atlas, bg)
  let next = native_read(renderer.ctx)
  assert_eq(next[0:4], b"\x00\x00\xFF\xFF"[:])
  assert_eq(next[16:20], b"\x00\x00\x00\xFF"[:])
}
