// 跟着布局方向走的样式方法，移植自 gpui-kit 的 `LogicalStyledExt`（Apache-2.0）。
//
// `s`（start，起点）是从左往右时的左边、从右往左时的右边，`e`（end，终点）相反。
// 方向取自应用的 `LayoutDirection::global`，所以这些方法要多一个 `app` 参数
// （gpui-kit 里是 `cx`）。MoonBit 不能在别的包里给 `Div` 加方法，所以放在 `ui`
// 包里。另外补上它们用到的物理方向方法：`ml`、`mr`、`rounded_l`、`rounded_r`，
// 以及反向的 flex 方向。

// ---- 物理方向的补充 ----

///|
/// 左外边距。
pub fn Div::ml(self : Div, margin : Float) -> Div {
  self.update(s => s.margin = { ..s.margin, left: Px(margin), })
}

///|
/// 右外边距。
pub fn Div::mr(self : Div, margin : Float) -> Div {
  self.update(s => s.margin = { ..s.margin, right: Px(margin), })
}

///|
/// 左边两个角的圆角，右边两个角不动。
pub fn Div::rounded_l(self : Div, radius : Float) -> Div {
  self.update(s => {
    s.corner_radii = {
      ..s.corner_radii,
      top_left: radius,
      bottom_left: radius,
    }
  })
}

///|
/// 右边两个角的圆角，左边两个角不动。
pub fn Div::rounded_r(self : Div, radius : Float) -> Div {
  self.update(s => {
    s.corner_radii = {
      ..s.corner_radii,
      top_right: radius,
      bottom_right: radius,
    }
  })
}

///|
/// 反向的横向 flex：第一个子元素在右边，往左排（CSS 的 `row-reverse`）。
pub fn Div::flex_row_reverse(self : Div) -> Div {
  self.update(s => {
    s.display = Flex
    s.flex_direction = RowReverse
  })
}

///|
/// 反向的纵向 flex：第一个子元素在下边，往上排（CSS 的 `column-reverse`）。
pub fn Div::flex_col_reverse(self : Div) -> Div {
  self.update(s => {
    s.display = Flex
    s.flex_direction = ColumnReverse
  })
}

// ---- 逻辑方向 ----

///|
/// 起点边的内边距。
pub fn Div::ps(self : Div, padding : Float, app : App) -> Div {
  if LayoutDirection::global(app).start_is_left() {
    self.pl(padding)
  } else {
    self.pr(padding)
  }
}

///|
/// 终点边的内边距。
pub fn Div::pe(self : Div, padding : Float, app : App) -> Div {
  if LayoutDirection::global(app).start_is_left() {
    self.pr(padding)
  } else {
    self.pl(padding)
  }
}

///|
/// 起点边的外边距。
pub fn Div::ms(self : Div, margin : Float, app : App) -> Div {
  if LayoutDirection::global(app).start_is_left() {
    self.ml(margin)
  } else {
    self.mr(margin)
  }
}

///|
/// 终点边的外边距。
pub fn Div::me(self : Div, margin : Float, app : App) -> Div {
  if LayoutDirection::global(app).start_is_left() {
    self.mr(margin)
  } else {
    self.ml(margin)
  }
}

///|
/// 离绝对定位的父元素起点边的距离。
pub fn Div::inset_s(self : Div, offset : Float, app : App) -> Div {
  if LayoutDirection::global(app).start_is_left() {
    self.left(offset)
  } else {
    self.right(offset)
  }
}

///|
/// 离绝对定位的父元素终点边的距离。
pub fn Div::inset_e(self : Div, offset : Float, app : App) -> Div {
  if LayoutDirection::global(app).start_is_left() {
    self.right(offset)
  } else {
    self.left(offset)
  }
}

///|
/// 离绝对定位的父元素起点边父元素宽度的 `fraction` 倍。
pub fn Div::inset_s_relative(self : Div, fraction : Float, app : App) -> Div {
  if LayoutDirection::global(app).start_is_left() {
    self.left_relative(fraction)
  } else {
    self.right_relative(fraction)
  }
}

///|
/// 离绝对定位的父元素终点边父元素宽度的 `fraction` 倍。
pub fn Div::inset_e_relative(self : Div, fraction : Float, app : App) -> Div {
  if LayoutDirection::global(app).start_is_left() {
    self.right_relative(fraction)
  } else {
    self.left_relative(fraction)
  }
}

///|
/// 起点边的边框宽度。
pub fn Div::border_s(self : Div, width : Float, app : App) -> Div {
  if LayoutDirection::global(app).start_is_left() {
    self.border_l(width)
  } else {
    self.border_r(width)
  }
}

///|
/// 终点边的边框宽度。
pub fn Div::border_e(self : Div, width : Float, app : App) -> Div {
  if LayoutDirection::global(app).start_is_left() {
    self.border_r(width)
  } else {
    self.border_l(width)
  }
}

///|
/// 起点边两个角的圆角。
pub fn Div::rounded_s(self : Div, radius : Float, app : App) -> Div {
  if LayoutDirection::global(app).start_is_left() {
    self.rounded_l(radius)
  } else {
    self.rounded_r(radius)
  }
}

///|
/// 终点边两个角的圆角。
pub fn Div::rounded_e(self : Div, radius : Float, app : App) -> Div {
  if LayoutDirection::global(app).start_is_left() {
    self.rounded_r(radius)
  } else {
    self.rounded_l(radius)
  }
}

///|
/// 第一个子元素在起点边的横排：从左往右时是 `flex_row`，从右往左时是
/// `flex_row_reverse`。
pub fn Div::flex_row_dir(self : Div, app : App) -> Div {
  if LayoutDirection::global(app).is_rtl() {
    self.flex_row_reverse()
  } else {
    self.flex_row()
  }
}

///|
/// 子元素靠向第一个子元素所在的那一边：`flex_row_dir` 横排的起点边。CSS 的
/// `flex-start`；`justify_start` 是物理的左边，反向排列时也不跟着变。
pub fn Div::justify_flex_start(self : Div) -> Div {
  self.update(s => s.justify_content = Some(FlexStart))
}

///|
/// 子元素靠向最后一个子元素所在的那一边：`flex_row_dir` 横排的终点边。CSS 的
/// `flex-end`；`justify_end` 是物理的右边。
pub fn Div::justify_flex_end(self : Div) -> Div {
  self.update(s => s.justify_content = Some(FlexEnd))
}

///|
/// 文字靠起点边：从左往右时是 `text_left`，从右往左时是 `text_right`。
pub fn Div::text_start(self : Div, app : App) -> Div {
  if LayoutDirection::global(app).start_is_left() {
    self.text_left()
  } else {
    self.text_right()
  }
}

///|
/// 文字靠终点边：从左往右时是 `text_right`，从右往左时是 `text_left`。
pub fn Div::text_end(self : Div, app : App) -> Div {
  if LayoutDirection::global(app).start_is_left() {
    self.text_right()
  } else {
    self.text_left()
  }
}
