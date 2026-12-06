// 列表里一项的位置：分区、行、列，对应 gpui-kit 的 `IndexPath`（Apache-2.0）。
// 没有分区的列表只用 `row`；表格再用 `column`。

///|
/// 列表里一项的位置，三个下标都从 0 开始，缺省都是 0。
#derive(Eq, Hash, Debug)
pub(all) struct IndexPath {
  /// 分区下标
  section : Int32
  /// 分区内的行下标
  row : Int32
  /// 列下标
  column : Int32
}

///|
/// 第 `row` 行，分区、列都是 0。
pub fn IndexPath::new(row : Int32) -> IndexPath {
  { section: 0, row, column: 0, }
}

///|
/// 同一位置换分区。
pub fn IndexPath::with_section(self : IndexPath, section : Int32) -> IndexPath {
  { ..self, section, }
}

///|
/// 同一位置换行。
pub fn IndexPath::with_row(self : IndexPath, row : Int32) -> IndexPath {
  { ..self, row, }
}

///|
/// 同一位置换列。
pub fn IndexPath::with_column(self : IndexPath, column : Int32) -> IndexPath {
  { ..self, column, }
}

///|
/// 分区和行相同（不比较列）。
pub fn IndexPath::eq_row(self : IndexPath, other : IndexPath) -> Bool {
  self.section == other.section && self.row == other.row
}

///|
/// 形如 `IndexPath(section: 1, row: 2, column: 3)`，调试和元素编号用。
pub fn IndexPath::to_string(self : IndexPath) -> String {
  "IndexPath(section: \{self.section}, row: \{self.row}, column: \{self.column})"
}

///|
/// 第一项：三个下标都是 0。
pub fn IndexPath::default() -> IndexPath {
  { section: 0, row: 0, column: 0, }
}

///|
test "IndexPath：缺省全是 0，链式改各个下标，eq_row 不比较列，格式同 gpui-kit" {
  let path = IndexPath::default()
  assert_eq(path.section, 0)
  assert_eq(path.row, 0)
  assert_eq(path.column, 0)
  let path = path.with_section(1).with_row(2).with_column(3)
  assert_eq(path, { section: 1, row: 2, column: 3, })
  assert_eq(IndexPath::new(2).with_section(1), {
    section: 1,
    row: 2,
    column: 0,
  })
  assert_true(path.eq_row(path.with_column(9)))
  assert_false(path.eq_row(path.with_row(0)))
  assert_eq(path.to_string(), "IndexPath(section: 1, row: 2, column: 3)")
}
