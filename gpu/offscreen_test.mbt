///|
fn pixel(
  rgba : Bytes,
  width : Int32,
  x : Int32,
  y : Int32,
) -> (Int32, Int32, Int32) {
  let i = (y * width + x) * 4
  (rgba[i].to_int(), rgba[i + 1].to_int(), rgba[i + 2].to_int())
}

///|
fn near(
  actual : (Int32, Int32, Int32),
  expected : (Int32, Int32, Int32),
) -> Bool {
  let (r, g, b) = actual
  let (er, eg, eb) = expected
  (r - er).abs() <= 1 && (g - eg).abs() <= 1 && (b - eb).abs() <= 1
}

///|
test "离屏渲染：颜色按 sRGB 原值输出，内容遮罩外不绘制，半透明在 sRGB 空间混合" {
  let scene = @scene.Scene::new()
  // 不透明橙色方块，右半边被遮罩裁掉
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(2.0, 2.0, 12.0, 12.0),
      background=Solid(@scene.rgb(0xFF8000U)),
      content_mask=@scene.ContentMask::new(
        @scene.Bounds::new(0.0, 0.0, 8.0, 32.0),
      ),
    ),
  )
  // 50% 白色叠在黑色上
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(16.0, 16.0, 16.0, 16.0),
      background=Solid(@scene.rgb(0x000000U)),
    ),
  )
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(16.0, 16.0, 16.0, 16.0),
      background=Solid(@scene.rgb(0xFFFFFFU).opacity(0.5)),
    ),
  )
  let rgba = @gpu.render_offscreen(
    scene,
    @scene.Atlas::new(),
    @scene.rgb(0x102030U),
    32U,
    32U,
  )
  assert_eq(rgba.length(), 32 * 32 * 4)
  assert_true(near(pixel(rgba, 32, 0, 0), (0x10, 0x20, 0x30)))
  assert_true(near(pixel(rgba, 32, 5, 5), (0xFF, 0x80, 0x00)))
  assert_true(near(pixel(rgba, 32, 11, 5), (0x10, 0x20, 0x30)))
  assert_true(near(pixel(rgba, 32, 24, 24), (128, 128, 128)))
}

///|
test "背景模糊从裁剪外取样，变换后只写到圆角内，保留前景和透明度" {
  let scene = @scene.Scene::new()
  let white = @scene.rgb(0xffffffU)
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(0.0, 0.0, 32.0, 64.0),
      background=Solid(white),
    ),
  )
  let bounds = @scene.Bounds::new(0.0, 0.0, 32.0, 48.0)
  scene.set_transform(
    @scene.Transform::translate(32.0, 8.0),
    @scene.ContentMask::new(@scene.Bounds::new(0.0, 0.0, 64.0, 46.0)),
  )
  scene.insert_backdrop_blur(bounds, 0.0)
  scene.insert_backdrop_blur(bounds, -1.0)
  scene.set_opacity(0.5)
  scene.insert_backdrop_blur(
    bounds,
    4.0,
    corner_radii=@scene.Corners::all(12.0),
    content_mask=@scene.ContentMask::new(
      @scene.Bounds::new(0.0, 0.0, 4.0, 48.0),
    ),
  )
  assert_eq(scene.backdrops().length(), 1)
  scene.set_opacity(1.0)
  scene.set_transform(@scene.Transform::identity(), @scene.unmasked)
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(32.0, 24.0, 1.0, 1.0),
      background=Solid(@scene.rgb(0xff0000U)),
    ),
  )
  let pixels = @gpu.render_offscreen(
    scene,
    @scene.Atlas::new(),
    @scene.rgb(0U),
    64U,
    64U,
  )
  assert_eq(pixel(pixels, 64, 31, 32), (255, 255, 255))
  assert_true(near(pixel(pixels, 64, 32, 32), (57, 57, 57)))
  assert_eq(pixel(pixels, 64, 32, 8), (0, 0, 0))
  assert_eq(pixel(pixels, 64, 36, 32), (0, 0, 0))
  assert_eq(pixel(pixels, 64, 32, 46), (0, 0, 0))
  assert_eq(pixel(pixels, 64, 32, 24), (255, 0, 0))
}

///|
test "背景高斯模糊在三倍屏的 18 和 22 逻辑像素处符合阶跃响应" {
  for sigma in [54, 66] {
    let scene = @scene.Scene::new()
    scene.insert_quad(
      @scene.Quad::new(
        @scene.Bounds::new(0.0, 0.0, 256.0, 128.0),
        background=Solid(@scene.rgb(0xffffffU)),
      ),
    )
    scene.insert_backdrop_blur(
      @scene.Bounds::new(0.0, 0.0, 512.0, 128.0),
      Float::from_int(sigma),
    )
    let pixels = @gpu.render_offscreen(
      scene,
      @scene.Atlas::new(),
      @scene.rgb(0U),
      512U,
      128U,
    )
    for
      (x, expected) in [
        (0, 255),
        (255 - sigma, 215),
        (256, 127),
        (256 + sigma, 40),
        (256 + 2 * sigma, 6),
        (511, 0),
      ] {
      let actual = pixel(pixels, 512, x, 64).0
      assert_true(
        (actual - expected).abs() <= 4,
        msg="sigma=\{sigma} x=\{x} actual=\{actual}",
      )
    }
  }
}

///|
test "小数圆角边缘保留部分覆盖，直线为单像素，阴影直边按高斯衰减" {
  let scene = @scene.Scene::new()
  let white = @scene.rgb(0xffffffU)
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(4.75, 4.75, 20.5, 20.5),
      background=Solid(white),
      corner_radii=@scene.Corners::all(5.0),
    ),
  )
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(0.0, 30.25, 32.0, 1.0),
      background=Solid(white),
    ),
  )
  scene.insert_shadow(
    @scene.Shadow::new(
      @scene.Bounds::new(48.5, 12.5, 48.0, 48.0),
      white,
      blur_radius=4.0,
    ),
  )
  let pixels = @gpu.render_offscreen(
    scene,
    @scene.Atlas::new(),
    @scene.rgb(0U),
    112U,
    76U,
  )
  for x in [4, 25] {
    assert_true(near(pixel(pixels, 112, x, 15), (64, 64, 64)))
  }
  assert_eq(pixel(pixels, 112, 15, 30), (255, 255, 255))
  assert_eq(pixel(pixels, 112, 15, 31), (0, 0, 0))
  for (offset, expected) in [(0, 127), (4, 40), (8, 6)] {
    assert_true((pixel(pixels, 112, 72, 12 - offset).0 - expected).abs() <= 1)
    assert_true((pixel(pixels, 112, 48 - offset, 36).0 - expected).abs() <= 1)
  }
}

///|
/// 区域内与背景色不同的像素数。
fn ink(
  rgba : Bytes,
  width : Int32,
  x0 : Int32,
  x1 : Int32,
  y0 : Int32,
  y1 : Int32,
  background : (Int32, Int32, Int32),
) -> Int32 {
  let mut n = 0
  for y in y0..<y1 {
    for x in x0..<x1 {
      if !near(pixel(rgba, width, x, y), background) {
        n += 1
      }
    }
  }
  n
}

///|
test "离屏渲染文字：字形从图集取样绘制，内容遮罩外的字形不出现" {
  let text = @text.TextSystem::new()
  assert_true(text.load_system_fonts() > 0)
  let atlas = @scene.Atlas::new(page_size=256)
  let scene = @scene.Scene::new()
  let layout = text.layout(
    "Hello 你好 Hello 你好",
    @text.TextStyle::new(font_size=16.0),
  )
  // 左半边可见，右半边被遮罩裁掉
  text.paint(
    layout,
    scene,
    atlas,
    4.0,
    4.0,
    2.0,
    @scene.rgb(0x000000U),
    content_mask=@scene.ContentMask::new(
      @scene.Bounds::new(0.0, 0.0, 128.0, 64.0),
    ),
  )
  assert_true(atlas.page_count() == 1)
  let rgba = @gpu.render_offscreen(
    scene,
    atlas,
    @scene.rgb(0xFFFFFFU),
    256U,
    64U,
  )
  let white = (255, 255, 255)
  assert_true(ink(rgba, 256, 0, 128, 0, 64, white) > 100)
  assert_eq(ink(rgba, 256, 128, 256, 0, 64, white), 0)
}

///|
test "离屏渲染：圆角内容遮罩裁掉角上的像素，圆弧处按覆盖率抗锯齿" {
  let scene = @scene.Scene::new()
  let mask = @scene.ContentMask::new(
    @scene.Bounds::new(0.0, 0.0, 32.0, 32.0),
    corner_radii=@scene.Corners::all(12.0),
  )
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(0.0, 0.0, 32.0, 32.0),
      background=Solid(@scene.rgb(0xFF0000U)),
      content_mask=mask,
    ),
  )
  let rgba = @gpu.render_offscreen(
    scene,
    @scene.Atlas::new(),
    @scene.rgb(0x000000U),
    32U,
    32U,
  )
  // 四个角在圆角外，保持背景色
  for corner in [(0, 0), (31, 0), (0, 31), (31, 31)] {
    assert_true(near(pixel(rgba, 32, corner.0, corner.1), (0, 0, 0)))
  }
  // 圆角内和边的中点被绘制
  assert_true(near(pixel(rgba, 32, 16, 16), (0xFF, 0, 0)))
  assert_true(near(pixel(rgba, 32, 0, 16), (0xFF, 0, 0)))
  assert_true(near(pixel(rgba, 32, 16, 0), (0xFF, 0, 0)))
  // 圆弧上的像素按覆盖率混合
  let (r, _, _) = pixel(rgba, 32, 3, 3)
  assert_true(r > 0 && r < 0xFF)
}

///|
test "离屏渲染：彩色精灵按非预乘 RGBA 原样混合，受内容遮罩限制" {
  let atlas = @scene.Atlas::new(page_size=64)
  // 2x1 图块：左边纯红不透明，右边 50% 透明的绿
  let tile = atlas
    .insert_color(2, 1, b"\xFF\x00\x00\xFF\x00\xFF\x00\x80"[:])
    .unwrap()
  let scene = @scene.Scene::new()
  scene.insert_polychrome_sprite(
    @scene.PolychromeSprite::new(@scene.Bounds::new(4.0, 4.0, 2.0, 1.0), tile),
  )
  // 同一图块再画一次，但遮罩只露出左边一个像素
  scene.insert_polychrome_sprite(
    @scene.PolychromeSprite::new(
      @scene.Bounds::new(4.0, 8.0, 2.0, 1.0),
      tile,
      content_mask=@scene.ContentMask::new(
        @scene.Bounds::new(0.0, 0.0, 5.0, 16.0),
      ),
    ),
  )
  let rgba = @gpu.render_offscreen(
    scene,
    atlas,
    @scene.rgb(0x000000U),
    16U,
    16U,
  )
  assert_true(near(pixel(rgba, 16, 4, 4), (0xFF, 0, 0)))
  assert_true(near(pixel(rgba, 16, 5, 4), (0, 0x80, 0)))
  assert_true(near(pixel(rgba, 16, 4, 8), (0xFF, 0, 0)))
  assert_true(near(pixel(rgba, 16, 5, 8), (0, 0, 0)))
}

///|
/// 由非预乘 RGBA8 像素构造图片数据（第 0 层预乘，mip 链按 2x2 平均生成）。
fn image_data(
  width : Int32,
  height : Int32,
  pixel : (Int32, Int32) -> (Int32, Int32, Int32, Int32),
) -> @scene.ImageData {
  let bytes = Bytes::makei(width * height * 4, i => {
    let (r, g, b, a) = pixel(i / 4 % width, i / 4 / width)
    [r, g, b, a][i % 4].to_byte()
  })
  @image.from_rgba(width, height, bytes) catch {
    _ => abort("构造图片失败")
  }
}

///|
test "图片：按 bounds 缩放采样，半透明边缘按预乘插值，不会出现暗边" {
  let atlas = @scene.Atlas::new()
  // 左半不透明红，右半全透明（颜色是黑，非预乘时会把边缘拉暗）
  let id = atlas.insert_image(
    image_data(2, 1, (x, _) => {
      if x == 0 {
        (255, 0, 0, 255)
      } else {
        (0, 0, 0, 0)
      }
    }),
  )
  let scene = @scene.Scene::new()
  scene.insert_image(
    @scene.ImageSprite::new(@scene.Bounds::new(0.0, 0.0, 32.0, 16.0), id),
  )
  let rgba = @gpu.render_offscreen(
    scene,
    atlas,
    @scene.rgb(0xFFFFFFU),
    32U,
    16U,
  )
  assert_true(near(pixel(rgba, 32, 2, 8), (255, 0, 0)))
  assert_true(near(pixel(rgba, 32, 30, 8), (255, 255, 255)))
  // 中间是红色按一半不透明度叠在白底上：红通道保持 255，绿蓝约一半
  let (r, g, b) = pixel(rgba, 32, 16, 8)
  assert_true(r >= 250, msg="红通道 \{r}：边缘被拉暗")
  assert_true(g > 60 && g < 200 && (g - b).abs() <= 2, msg="\{g} \{b}")
}

///|
test "图片：大幅缩小时按 mipmap 采样，细条纹平均成灰色" {
  let atlas = @scene.Atlas::new()
  // 64x64，2 px 宽的黑白竖条纹
  let id = atlas.insert_image(
    image_data(64, 64, (x, _) => {
      if x / 2 % 2 == 0 {
        (0, 0, 0, 255)
      } else {
        (255, 255, 255, 255)
      }
    }),
  )
  let scene = @scene.Scene::new()
  scene.insert_image(
    @scene.ImageSprite::new(@scene.Bounds::new(0.0, 0.0, 5.0, 5.0), id),
  )
  let rgba = @gpu.render_offscreen(scene, atlas, @scene.rgb(0xFF0000U), 5U, 5U)
  for y in 0..<5 {
    for x in 0..<5 {
      let (r, g, b) = pixel(rgba, 5, x, y)
      assert_true(
        (r - 128).abs() <= 16 && (g - r).abs() <= 2 && (b - r).abs() <= 2,
        msg="(\{x}, \{y}) = \{r} \{g} \{b}",
      )
    }
  }
}

///|
test "图片：受内容遮罩裁剪；引用已移除的图片时跳过，不影响其它图元" {
  let atlas = @scene.Atlas::new()
  let id = atlas.insert_image(image_data(1, 1, (_, _) => (0, 0, 255, 255)))
  let removed = atlas.insert_image(image_data(1, 1, (_, _) => (0, 255, 0, 255)))
  atlas.remove_image(removed)
  let scene = @scene.Scene::new()
  scene.insert_image(
    @scene.ImageSprite::new(
      @scene.Bounds::new(0.0, 0.0, 16.0, 16.0),
      id,
      content_mask=@scene.ContentMask::new(
        @scene.Bounds::new(0.0, 0.0, 8.0, 16.0),
      ),
    ),
  )
  scene.insert_image(
    @scene.ImageSprite::new(@scene.Bounds::new(16.0, 0.0, 16.0, 16.0), removed),
  )
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(24.0, 0.0, 8.0, 16.0),
      background=Solid(@scene.rgb(0xFF8000U)),
    ),
  )
  let rgba = @gpu.render_offscreen(
    scene,
    atlas,
    @scene.rgb(0xFFFFFFU),
    32U,
    16U,
  )
  assert_true(near(pixel(rgba, 32, 4, 8), (0, 0, 255)))
  assert_true(near(pixel(rgba, 32, 12, 8), (255, 255, 255)))
  assert_true(near(pixel(rgba, 32, 20, 8), (255, 255, 255)))
  assert_true(near(pixel(rgba, 32, 28, 8), (0xFF, 0x80, 0x00)))
}

///|
test "离屏渲染：场景不透明度乘在矩形、彩色精灵和图片上，和图元自身的相乘" {
  let atlas = @scene.Atlas::new(page_size=64)
  let tile = atlas.insert_color(1, 1, b"\xFF\x00\x00\xFF"[:]).unwrap()
  let id = atlas.insert_image(image_data(1, 1, (_, _) => (255, 0, 0, 255)))
  let scene = @scene.Scene::new()
  scene.set_opacity(0.5)
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(0.0, 0.0, 4.0, 4.0),
      background=Solid(@scene.rgb(0xFF0000U)),
    ),
  )
  scene.insert_polychrome_sprite(
    @scene.PolychromeSprite::new(@scene.Bounds::new(4.0, 0.0, 1.0, 1.0), tile),
  )
  scene.insert_image(
    @scene.ImageSprite::new(@scene.Bounds::new(8.0, 0.0, 4.0, 4.0), id),
  )
  scene.insert_image(
    @scene.ImageSprite::new(
      @scene.Bounds::new(12.0, 0.0, 4.0, 4.0),
      id,
      opacity=0.5,
    ),
  )
  // 不透明度为 0 时图元直接丢弃
  scene.set_opacity(0.0)
  scene.insert_quad(
    @scene.Quad::new(
      @scene.Bounds::new(0.0, 8.0, 4.0, 4.0),
      background=Solid(@scene.rgb(0x0000FFU)),
    ),
  )
  assert_eq(scene.quads().length(), 1)
  let rgba = @gpu.render_offscreen(
    scene,
    atlas,
    @scene.rgb(0xFFFFFFU),
    16U,
    16U,
  )
  // 红色按一半不透明度叠在白底上（sRGB 空间混合）
  assert_true(near(pixel(rgba, 16, 1, 1), (255, 128, 128)))
  assert_true(near(pixel(rgba, 16, 4, 0), (255, 128, 128)))
  assert_true(near(pixel(rgba, 16, 9, 1), (255, 128, 128)))
  assert_true(near(pixel(rgba, 16, 13, 1), (255, 191, 191)))
  assert_true(near(pixel(rgba, 16, 1, 9), (255, 255, 255)))
}

///|
test "离屏渲染：交替出现的背景和字形保留跨批遮挡和变换后的遮挡" {
  let scene = @scene.Scene::new()
  let atlas = @scene.Atlas::new(page_size=32)
  let tile = atlas.insert(4, 4, Bytes::make(16, b'\xFF')).unwrap()
  let cell = (x : Float, y : Float) => {
    scene.insert_quad(
      @scene.Quad::new(
        @scene.Bounds::new(x, y, 10.0, 10.0),
        background=Solid(@scene.rgb(0x0000FFU)),
      ),
    )
    scene.insert_sprite(
      @scene.MonochromeSprite::new(
        @scene.Bounds::new(x + 2.0, y + 2.0, 4.0, 4.0),
        @scene.rgb(0xFF0000U),
        tile,
      ),
    )
  }
  cell(0.0, 0.0)
  cell(12.0, 0.0)
  // 第三个矩形盖住第一批的一部分，不能只检查紧邻的第二批。
  cell(4.0, 0.0)
  scene.set_transform(@scene.Transform::translate(-12.0, 0.0), @scene.unmasked)
  cell(28.0, 0.0)
  let rgba = @gpu.render_offscreen(scene, atlas, @scene.rgb(0U), 32U, 12U)
  scene.set_transform(@scene.Transform::identity(), @scene.unmasked)
  // 多行合批后再回到第一行，背景仍应遮住前一行的字形。
  scene.clear()
  cell(0.0, 0.0)
  cell(12.0, 0.0)
  cell(0.0, 12.0)
  cell(12.0, 12.0)
  cell(4.0, 0.0)
  let rows = @gpu.render_offscreen(scene, atlas, @scene.rgb(0U), 24U, 24U)
  assert_true(near(pixel(rows, 24, 5, 3), (0, 0, 255)))
  assert_true(near(pixel(rows, 24, 7, 3), (255, 0, 0)))
  assert_true(near(pixel(rows, 24, 15, 15), (255, 0, 0)))
  assert_true(near(pixel(rgba, 32, 3, 3), (255, 0, 0)))
  assert_true(near(pixel(rgba, 32, 5, 3), (0, 0, 255)))
  assert_true(near(pixel(rgba, 32, 7, 3), (255, 0, 0)))
  assert_true(near(pixel(rgba, 32, 15, 3), (255, 0, 0)))
  assert_true(near(pixel(rgba, 32, 17, 3), (0, 0, 255)))
  assert_true(near(pixel(rgba, 32, 19, 3), (255, 0, 0)))
}
