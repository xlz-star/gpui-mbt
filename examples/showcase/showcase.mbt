///|
/// 演示画面的逻辑尺寸（逻辑像素）。
pub let width : Float = 640.0

///|
pub let height : Float = 560.0

///|
/// 以逻辑像素描述 M1 演示画面，按 `scale` 换算成设备像素写入场景。
pub fn build(scene : @scene.Scene, scale : Float) -> Unit {
  let b = (x : Float, y : Float, w : Float, h : Float) => {
    @scene.Bounds::new(x * scale, y * scale, w * scale, h * scale)
  }
  let corners = (r : Float) => @scene.Corners::all(r * scale)
  let edges = (w : Float) => @scene.Edges::all(w * scale)
  let shadow_color = @scene.rgba(0x00000060U)

  // 1. 卡片：模糊阴影 + 圆角 + 细边框
  scene.insert_shadow(
    @scene.Shadow::new(
      b(40.0, 44.0, 320.0, 160.0),
      shadow_color,
      blur_radius=12.0 * scale,
      corner_radii=corners(16.0),
    ),
  )
  scene.insert_quad(
    @scene.Quad::new(
      b(40.0, 40.0, 320.0, 160.0),
      background=@scene.rgb(0xFFFFFFU),
      border_color=@scene.rgb(0xD0D7DEU),
      border_widths=edges(1.0),
      corner_radii=corners(16.0),
    ),
  )
  scene.insert_quad(
    @scene.Quad::new(
      b(64.0, 64.0, 120.0, 36.0),
      background=@scene.rgb(0x2563EBU),
      corner_radii=corners(8.0),
    ),
  )
  scene.insert_quad(
    @scene.Quad::new(
      b(196.0, 64.0, 120.0, 36.0),
      border_color=@scene.rgb(0x2563EBU),
      border_widths=edges(2.0),
      corner_radii=corners(8.0),
    ),
  )

  // 2. 各种圆角与边框
  let row_y : Float = 240.0
  scene.insert_quad(
    @scene.Quad::new(
      b(40.0, row_y, 80.0, 80.0),
      background=@scene.rgb(0xF59E0BU),
    ),
  )
  scene.insert_quad(
    @scene.Quad::new(
      b(140.0, row_y, 80.0, 80.0),
      background=@scene.rgb(0x10B981U),
      corner_radii=corners(40.0),
    ),
  )
  scene.insert_quad(
    @scene.Quad::new(
      b(240.0, row_y, 80.0, 80.0),
      background=@scene.rgb(0x8B5CF6U),
      corner_radii={
        top_left: 32.0 * scale,
        top_right: 0.0,
        bottom_right: 32.0 * scale,
        bottom_left: 0.0,
      },
    ),
  )
  scene.insert_quad(
    @scene.Quad::new(
      b(340.0, row_y, 80.0, 80.0),
      background=@scene.rgb(0xFEF3C7U),
      border_color=@scene.rgb(0xB45309U),
      border_widths={
        top: 8.0 * scale,
        right: 2.0 * scale,
        bottom: 8.0 * scale,
        left: 2.0 * scale,
      },
      corner_radii=corners(12.0),
    ),
  )
  scene.insert_quad(
    @scene.Quad::new(
      b(440.0, row_y, 80.0, 80.0),
      background=@scene.rgba(0xEF444400U),
      border_color=@scene.rgba(0xEF4444CCU),
      border_widths=edges(6.0),
      corner_radii=corners(40.0),
    ),
  )

  // 3. 半透明叠加：后画的盖在先画的上面
  scene.insert_quad(
    @scene.Quad::new(
      b(400.0, 50.0, 100.0, 100.0),
      background=@scene.rgba(0xEF4444B0U),
      corner_radii=corners(50.0),
    ),
  )
  scene.insert_quad(
    @scene.Quad::new(
      b(450.0, 50.0, 100.0, 100.0),
      background=@scene.rgba(0x22C55EB0U),
      corner_radii=corners(50.0),
    ),
  )
  scene.insert_quad(
    @scene.Quad::new(
      b(425.0, 95.0, 100.0, 100.0),
      background=@scene.rgba(0x3B82F6B0U),
      corner_radii=corners(50.0),
    ),
  )

  // 4. 交错的阴影和矩形：后一张卡片的阴影要压在前一张卡片上
  for i in 0..<3 {
    let x : Float = 40.0 + Float::from_int(i) * 50.0
    let y : Float = 360.0 + Float::from_int(i) * 30.0
    scene.insert_shadow(
      @scene.Shadow::new(
        b(x, y + 6.0, 160.0, 100.0),
        shadow_color,
        blur_radius=10.0 * scale,
        corner_radii=corners(12.0),
      ),
    )
    scene.insert_quad(
      @scene.Quad::new(
        b(x, y, 160.0, 100.0),
        background=@scene.rgb(0xF8FAFCU),
        border_color=@scene.rgb(0xCBD5E1U),
        border_widths=edges(1.0),
        corner_radii=corners(12.0),
      ),
    )
  }

  // 5. 内容遮罩：容器内的子元素超出部分被裁掉
  let mask = b(380.0, 360.0, 200.0, 140.0)
  scene.insert_quad(
    @scene.Quad::new(
      mask,
      background=@scene.rgb(0xE2E8F0U),
      border_color=@scene.rgb(0x64748BU),
      border_widths=edges(1.0),
    ),
  )
  scene.insert_shadow(
    @scene.Shadow::new(
      b(500.0, 330.0, 120.0, 90.0),
      shadow_color,
      blur_radius=8.0 * scale,
      corner_radii=corners(12.0),
      content_mask=mask,
    ),
  )
  scene.insert_quad(
    @scene.Quad::new(
      b(500.0, 326.0, 120.0, 90.0),
      background=@scene.rgb(0xF97316U),
      corner_radii=corners(12.0),
      content_mask=mask,
    ),
  )
  scene.insert_quad(
    @scene.Quad::new(
      b(350.0, 450.0, 120.0, 90.0),
      background=@scene.rgb(0x0EA5E9U),
      corner_radii=corners(45.0),
      content_mask=mask,
    ),
  )
}
