// 可以自由组合的基础表格，移植自 gpui-kit 的 `base/table.rs`（无样式的语义层）和
// `component/table/table.rs`（带样式的一层）（Apache-2.0）。
//
// 语义层 `BaseTable`、`BaseTableRow` 等只是带编号的容器，记录读屏要用的角色、
// 行列序号和名字（框架还没有无障碍树，这些信息只能查询）；样式层 `Table`、
// `TableHeader`、`TableBody`、`TableFooter`、`TableRow`、`TableHead`、
// `TableCell`、`TableCaption` 在它上面加主题的底色、边线、内边距和文字颜色。
// 没有虚拟滚动和列管理，适合少量数据；大表用 `DataTable`。
//
// 尺寸设在 `Table` 上，自动传给所有子部件。

// ---- 语义层 ----

///|
/// 语义层部件对应的无障碍角色。
#derive(Eq, Debug)
pub(all) enum TableRole {
  Table
  RowGroup
  Row
  ColumnHeader
  Cell
}

///|
/// 无样式的语义表格根。
pub struct BaseTable {
  priv id : String
  priv children : Array[@ui.AnyElement]
  priv mut row_count : Int32?
  priv mut column_count : Int32?
  priv mut accessibility_label : String?
  priv mut refine : ((@ui.Div) -> @ui.Div)?
}

///|
pub fn BaseTable::new(id : String) -> BaseTable {
  {
    id,
    children: [],
    row_count: None,
    column_count: None,
    accessibility_label: None,
    refine: None,
  }
}

///|
/// 总行数，包括没画出来的行：虚拟滚动的表格要靠它让读屏念出“第 5 行，共 200 行”。
pub fn BaseTable::row_count(self : BaseTable, count : Int32) -> BaseTable {
  self.row_count = Some(count)
  self
}

///|
pub fn BaseTable::column_count(self : BaseTable, count : Int32) -> BaseTable {
  self.column_count = Some(count)
  self
}

///|
/// 表格的无障碍名字。
pub fn BaseTable::accessibility_label(
  self : BaseTable,
  label : String,
) -> BaseTable {
  self.accessibility_label = Some(label)
  self
}

///|
pub fn BaseTable::get_row_count(self : BaseTable) -> Int32? {
  self.row_count
}

///|
pub fn BaseTable::get_column_count(self : BaseTable) -> Int32? {
  self.column_count
}

///|
pub fn BaseTable::get_accessibility_label(self : BaseTable) -> String? {
  self.accessibility_label
}

///|
pub fn BaseTable::role(_self : BaseTable) -> TableRole {
  TableRole::Table
}

///|
/// 在容器上追加样式、事件。
pub fn BaseTable::refine(
  self : BaseTable,
  f : (@ui.Div) -> @ui.Div,
) -> BaseTable {
  self.refine = Some(f)
  self
}

///|
pub fn[E : @ui.IntoElement] BaseTable::child(
  self : BaseTable,
  child : E,
) -> BaseTable {
  self.children.push(child.into_any())
  self
}

///|
pub impl @ui.IntoElement for BaseTable with fn into_any(self) {
  @ui.component(self)
}

///|
pub impl @ui.RenderOnce for BaseTable with fn render(self, _window, _app) {
  let root = @ui.div().id(self.id).children(self.children)
  match self.refine {
    Some(f) => f(root).into_any()
    None => root.into_any()
  }
}

///|
/// 一个语义分组（表头、表体）：带编号的容器。
pub struct BaseTableGroup {
  priv id : String
  priv role : TableRole
  priv children : Array[@ui.AnyElement]
  priv mut refine : ((@ui.Div) -> @ui.Div)?
}

///|
/// 表头分组。
pub fn BaseTableGroup::header(id : String) -> BaseTableGroup {
  { id, role: TableRole::RowGroup, children: [], refine: None, }
}

///|
/// 表体分组。
pub fn BaseTableGroup::body(id : String) -> BaseTableGroup {
  { id, role: TableRole::RowGroup, children: [], refine: None, }
}

///|
pub fn BaseTableGroup::role(self : BaseTableGroup) -> TableRole {
  self.role
}

///|
pub fn BaseTableGroup::refine(
  self : BaseTableGroup,
  f : (@ui.Div) -> @ui.Div,
) -> BaseTableGroup {
  self.refine = Some(f)
  self
}

///|
pub fn[E : @ui.IntoElement] BaseTableGroup::child(
  self : BaseTableGroup,
  child : E,
) -> BaseTableGroup {
  self.children.push(child.into_any())
  self
}

///|
pub impl @ui.IntoElement for BaseTableGroup with fn into_any(self) {
  @ui.component(self)
}

///|
pub impl @ui.RenderOnce for BaseTableGroup with fn render(self, _window, _app) {
  let root = @ui.div().id(self.id).children(self.children)
  match self.refine {
    Some(f) => f(root).into_any()
    None => root.into_any()
  }
}

///|
/// 语义行，带从 1 开始的行序号。
pub struct BaseTableRow {
  priv id : String
  priv row_index : Int32
  priv children : Array[@ui.AnyElement]
  priv mut refine : ((@ui.Div) -> @ui.Div)?
}

///|
pub fn BaseTableRow::new(id : String, row_index : Int32) -> BaseTableRow {
  { id, row_index, children: [], refine: None, }
}

///|
pub fn BaseTableRow::row_index(self : BaseTableRow) -> Int32 {
  self.row_index
}

///|
pub fn BaseTableRow::role(_self : BaseTableRow) -> TableRole {
  TableRole::Row
}

///|
pub fn BaseTableRow::refine(
  self : BaseTableRow,
  f : (@ui.Div) -> @ui.Div,
) -> BaseTableRow {
  self.refine = Some(f)
  self
}

///|
pub fn[E : @ui.IntoElement] BaseTableRow::child(
  self : BaseTableRow,
  child : E,
) -> BaseTableRow {
  self.children.push(child.into_any())
  self
}

///|
pub impl @ui.IntoElement for BaseTableRow with fn into_any(self) {
  @ui.component(self)
}

///|
pub impl @ui.RenderOnce for BaseTableRow with fn render(self, _window, _app) {
  let root = @ui.div().id(self.id).children(self.children)
  match self.refine {
    Some(f) => f(root).into_any()
    None => root.into_any()
  }
}

///|
/// 语义单元格（表头格或数据格），带从 1 开始的列序号。
pub struct BaseTableCell {
  priv id : String
  priv role : TableRole
  priv column_index : Int32
  priv children : Array[@ui.AnyElement]
  priv mut refine : ((@ui.Div) -> @ui.Div)?
}

///|
/// 列表头格。
pub fn BaseTableCell::head(id : String, column_index : Int32) -> BaseTableCell {
  {
    id,
    role: TableRole::ColumnHeader,
    column_index,
    children: [],
    refine: None,
  }
}

///|
/// 数据格。
pub fn BaseTableCell::data(id : String, column_index : Int32) -> BaseTableCell {
  { id, role: TableRole::Cell, column_index, children: [], refine: None, }
}

///|
pub fn BaseTableCell::column_index(self : BaseTableCell) -> Int32 {
  self.column_index
}

///|
pub fn BaseTableCell::role(self : BaseTableCell) -> TableRole {
  self.role
}

///|
pub fn BaseTableCell::refine(
  self : BaseTableCell,
  f : (@ui.Div) -> @ui.Div,
) -> BaseTableCell {
  self.refine = Some(f)
  self
}

///|
pub fn[E : @ui.IntoElement] BaseTableCell::child(
  self : BaseTableCell,
  child : E,
) -> BaseTableCell {
  self.children.push(child.into_any())
  self
}

///|
pub impl @ui.IntoElement for BaseTableCell with fn into_any(self) {
  @ui.component(self)
}

///|
pub impl @ui.RenderOnce for BaseTableCell with fn render(self, _window, _app) {
  let root = @ui.div().id(self.id).children(self.children)
  match self.refine {
    Some(f) => f(root).into_any()
    None => root.into_any()
  }
}

///|
/// 无样式的表格标题槽。
pub struct BaseTableCaption {
  priv id : String
  priv children : Array[@ui.AnyElement]
  priv mut refine : ((@ui.Div) -> @ui.Div)?
}

///|
pub fn BaseTableCaption::new(id : String) -> BaseTableCaption {
  { id, children: [], refine: None, }
}

///|
pub fn BaseTableCaption::refine(
  self : BaseTableCaption,
  f : (@ui.Div) -> @ui.Div,
) -> BaseTableCaption {
  self.refine = Some(f)
  self
}

///|
pub fn[E : @ui.IntoElement] BaseTableCaption::child(
  self : BaseTableCaption,
  child : E,
) -> BaseTableCaption {
  self.children.push(child.into_any())
  self
}

///|
pub impl @ui.IntoElement for BaseTableCaption with fn into_any(self) {
  @ui.component(self)
}

///|
pub impl @ui.RenderOnce for BaseTableCaption with fn render(self, _window, _app) {
  let root = @ui.div().id(self.id).children(self.children)
  match self.refine {
    Some(f) => f(root).into_any()
    None => root.into_any()
  }
}

// ---- 样式层 ----

///|
/// 基础表格的子部件：按在父部件里的位置和父部件的尺寸展开成元素。
pub(open) trait TableChild {
  fn into_table_child(Self, Int32, Size) -> @ui.AnyElement
}

///|
/// 单元格的最小宽度。
let table_min_cell_width : Float = 100.0

///|
fn table_text_sm(element : @ui.Div) -> @ui.Div {
  element.text_size(rem(0.875)).line_height(rem(1.25))
}

///|
/// 子部件列表：每个子部件按（位置，尺寸）展开。
priv struct TableChildren {
  items : Array[(Int32, Size) -> @ui.AnyElement]
}

///|
fn TableChildren::new() -> TableChildren {
  { items: [], }
}

///|
fn[C : TableChild] TableChildren::push(self : TableChildren, child : C) -> Unit {
  self.items.push((ix, size) => child.into_table_child(ix, size))
}

///|
fn TableChildren::build(
  self : TableChildren,
  size : Size,
) -> Array[@ui.AnyElement] {
  self.items.mapi((ix, f) => f(ix, size))
}

///|
/// 基础表格的根。
pub struct Table {
  priv id : String?
  priv mut ix : Int32
  priv children : TableChildren
  priv mut size : Size
  priv mut accessibility_label : String?
  priv mut refine : ((@ui.Div) -> @ui.Div)?
}

///|
pub fn Table::new() -> Table {
  {
    id: None,
    ix: 0,
    children: TableChildren::new(),
    size: Medium,
    accessibility_label: None,
    refine: None,
  }
}

///|
/// 给表格一个稳定的编号。不给时按它在父元素里的位置编号，同一个普通元素下的
/// 几个表格会共用编号，里面的滚动位置等状态也就混在一起。
pub fn Table::id(self : Table, id : String) -> Table {
  { ..self, id: Some(id), }
}

///|
/// 屏幕阅读器念的表格名字。标题（`TableCaption`）是可见的说明文字，不会自动
/// 当作名字。
pub fn Table::accessibility_label(self : Table, label : String) -> Table {
  self.accessibility_label = Some(label)
  self
}

///|
pub fn Table::get_accessibility_label(self : Table) -> String? {
  self.accessibility_label
}

///|
pub fn Table::refine(self : Table, f : (@ui.Div) -> @ui.Div) -> Table {
  self.refine = Some(f)
  self
}

///|
pub fn Table::with_size(self : Table, size : Size) -> Table {
  self.size = size
  self
}

///|
pub fn Table::xsmall(self : Table) -> Table {
  self.with_size(XSmall)
}

///|
pub fn Table::small(self : Table) -> Table {
  self.with_size(Small)
}

///|
pub fn Table::large(self : Table) -> Table {
  self.with_size(Large)
}

///|
pub fn[C : TableChild] Table::child(self : Table, child : C) -> Table {
  self.children.push(child)
  self
}

///|
pub impl TableChild for Table with fn into_table_child(self, ix, size) {
  self.ix = ix
  self.size = size
  @ui.component(self)
}

///|
pub impl @ui.IntoElement for Table with fn into_any(self) {
  @ui.component(self)
}

///|
pub impl @ui.RenderOnce for Table with fn render(self, _window, _app) {
  let theme = Theme::global()
  let id = match self.id {
    Some(id) => id
    None => "table-\{self.ix}"
  }
  let base = BaseTable::new(id)
  if self.accessibility_label is Some(label) {
    base.accessibility_label(label) |> ignore
  }
  let children = self.children.build(self.size)
  base
  .refine(root => {
    let root = table_text_sm(root)
      .w_full()
      .overflow_hidden()
      .bg(theme.tokens.table)
      .children(children)
    match self.refine {
      Some(f) => f(root)
      None => root
    }
  })
  .into_any()
}

///|
/// 表头部分，装着表头行。
pub struct TableHeader {
  priv mut ix : Int32
  priv children : TableChildren
  priv mut size : Size
  priv mut refine : ((@ui.Div) -> @ui.Div)?
}

///|
pub fn TableHeader::new() -> TableHeader {
  { ix: 0, children: TableChildren::new(), size: Medium, refine: None, }
}

///|
pub fn TableHeader::refine(
  self : TableHeader,
  f : (@ui.Div) -> @ui.Div,
) -> TableHeader {
  self.refine = Some(f)
  self
}

///|
pub fn TableHeader::with_size(self : TableHeader, size : Size) -> TableHeader {
  self.size = size
  self
}

///|
pub fn[C : TableChild] TableHeader::child(
  self : TableHeader,
  child : C,
) -> TableHeader {
  self.children.push(child)
  self
}

///|
pub impl TableChild for TableHeader with fn into_table_child(self, ix, size) {
  self.ix = ix
  self.size = size
  @ui.component(self)
}

///|
pub impl @ui.IntoElement for TableHeader with fn into_any(self) {
  @ui.component(self)
}

///|
pub impl @ui.RenderOnce for TableHeader with fn render(self, _window, _app) {
  let theme = Theme::global()
  let children = self.children.build(self.size)
  BaseTableGroup::header("table-header-\{self.ix}")
  .refine(root => {
    let root = root
      .w_full()
      .bg(theme.tokens.table_head)
      .text_color(theme.colors.table_head_foreground)
    let root = match self.refine {
      Some(f) => f(root)
      None => root
    }
    root
    .border_b(1.0)
    .border_color(theme.colors.table_row_border)
    .children(children)
  })
  .into_any()
}

///|
/// 表体部分，装着数据行。
pub struct TableBody {
  priv mut ix : Int32
  priv children : TableChildren
  priv mut size : Size
  priv mut refine : ((@ui.Div) -> @ui.Div)?
}

///|
pub fn TableBody::new() -> TableBody {
  { ix: 0, children: TableChildren::new(), size: Medium, refine: None, }
}

///|
pub fn TableBody::refine(
  self : TableBody,
  f : (@ui.Div) -> @ui.Div,
) -> TableBody {
  self.refine = Some(f)
  self
}

///|
pub fn TableBody::with_size(self : TableBody, size : Size) -> TableBody {
  self.size = size
  self
}

///|
pub fn[C : TableChild] TableBody::child(
  self : TableBody,
  child : C,
) -> TableBody {
  self.children.push(child)
  self
}

///|
pub impl TableChild for TableBody with fn into_table_child(self, ix, size) {
  self.ix = ix
  self.size = size
  @ui.component(self)
}

///|
pub impl @ui.IntoElement for TableBody with fn into_any(self) {
  @ui.component(self)
}

///|
pub impl @ui.RenderOnce for TableBody with fn render(self, _window, _app) {
  let children = self.children.build(self.size)
  BaseTableGroup::body("table-body-\{self.ix}")
  .refine(root => {
    let root = root.w_full()
    let root = match self.refine {
      Some(f) => f(root)
      None => root
    }
    root.children(children)
  })
  .into_any()
}

///|
/// 表尾部分，装着合计等行。
pub struct TableFooter {
  priv mut ix : Int32
  priv children : TableChildren
  priv mut size : Size
  priv mut refine : ((@ui.Div) -> @ui.Div)?
}

///|
pub fn TableFooter::new() -> TableFooter {
  { ix: 0, children: TableChildren::new(), size: Medium, refine: None, }
}

///|
pub fn TableFooter::refine(
  self : TableFooter,
  f : (@ui.Div) -> @ui.Div,
) -> TableFooter {
  self.refine = Some(f)
  self
}

///|
pub fn TableFooter::with_size(self : TableFooter, size : Size) -> TableFooter {
  self.size = size
  self
}

///|
pub fn[C : TableChild] TableFooter::child(
  self : TableFooter,
  child : C,
) -> TableFooter {
  self.children.push(child)
  self
}

///|
pub impl TableChild for TableFooter with fn into_table_child(self, ix, size) {
  self.ix = ix
  self.size = size
  @ui.component(self)
}

///|
pub impl @ui.IntoElement for TableFooter with fn into_any(self) {
  @ui.component(self)
}

///|
pub impl @ui.RenderOnce for TableFooter with fn render(self, _window, _app) {
  let theme = Theme::global()
  let root = @ui.div()
    .id("table-footer-\{self.ix}")
    .w_full()
    .bg(theme.tokens.table_foot)
    .text_color(theme.colors.table_foot_foreground)
    .border_t(1.0)
    .border_color(theme.colors.table_row_border)
  let root = match self.refine {
    Some(f) => f(root)
    None => root
  }
  root.children(self.children.build(self.size)).into_any()
}

///|
/// 表格的一行。
pub struct TableRow {
  priv id : String?
  priv mut ix : Int32
  priv children : TableChildren
  priv mut size : Size
  priv mut hover : ((@ui.StyleRefinement) -> @ui.StyleRefinement)?
  priv mut refine : ((@ui.Div) -> @ui.Div)?
}

///|
pub fn TableRow::new() -> TableRow {
  {
    id: None,
    ix: 0,
    children: TableChildren::new(),
    size: Medium,
    hover: None,
    refine: None,
  }
}

///|
/// 鼠标在行上时的样式，例如 `.hover(r => r.bg(theme.tokens.table_hover))`。
pub fn TableRow::hover(
  self : TableRow,
  f : (@ui.StyleRefinement) -> @ui.StyleRefinement,
) -> TableRow {
  self.hover = Some(f)
  self
}

///|
/// 给行一个稳定的编号。不给时按位置编号，行重新排序后里面的状态（打开的弹出框、
/// 提示气泡）留在原来的位置。
pub fn TableRow::id(self : TableRow, id : String) -> TableRow {
  { ..self, id: Some(id), }
}

///|
pub fn TableRow::refine(self : TableRow, f : (@ui.Div) -> @ui.Div) -> TableRow {
  self.refine = Some(f)
  self
}

///|
pub fn TableRow::with_size(self : TableRow, size : Size) -> TableRow {
  self.size = size
  self
}

///|
pub fn[C : TableChild] TableRow::child(self : TableRow, child : C) -> TableRow {
  self.children.push(child)
  self
}

///|
pub impl TableChild for TableRow with fn into_table_child(self, ix, size) {
  self.ix = ix
  self.size = size
  @ui.component(self)
}

///|
pub impl @ui.IntoElement for TableRow with fn into_any(self) {
  @ui.component(self)
}

///|
pub impl @ui.RenderOnce for TableRow with fn render(self, _window, app) {
  let theme = Theme::global()
  let id = match self.id {
    Some(id) => id
    None => "table-row-\{self.ix}"
  }
  let children = self.children.build(self.size)
  BaseTableRow::new(id, self.ix + 1)
  .refine(root => {
    let root = root.w_full().flex().flex_row_dir(app).items_center()
    let root = match self.refine {
      Some(f) => f(root)
      None => root
    }
    root.border_color(theme.colors.table_row_border) |> ignore
    if self.ix > 0 {
      root.border_t(1.0) |> ignore
    }
    if self.hover is Some(f) {
      root.hover(f) |> ignore
    }
    root.children(children)
  })
  .into_any()
}

///|
/// 单元格（表头格和数据格）共用的样式：最小宽度、内边距、对齐，不指定宽度时
/// 按 `col_span` 的比例分剩余空间。
fn table_cell_style(
  root : @ui.Div,
  size : Size,
  col_span : Int32,
  align : @ui.TextAlign,
  refine : ((@ui.Div) -> @ui.Div)?,
  app : @ui.App,
) -> @ui.Div {
  let padding = size.table_cell_padding()
  // 起点边是从右往左时的右边：横排按方向排，靠右读作靠终点（和 gpui-kit 一样）
  let root = root
    .flex()
    .flex_row_dir(app)
    .items_center()
    .min_w(table_min_cell_width * Float::from_int(col_span))
    .px(padding.left)
    .py(padding.top)
  match align {
    @ui.TextAlign::Center => root.justify_center() |> ignore
    @ui.TextAlign::Right => root.justify_flex_end() |> ignore
    @ui.TextAlign::Left => ()
  }
  let root = match refine {
    Some(f) => f(root)
    None => root
  }
  // 没有指定宽度：按列数的比例伸缩
  let style = root.style()
  if style.width == @ui.Length::Auto {
    style.flex_grow = Float::from_int(col_span)
    style.flex_shrink = 1.0
    style.flex_basis = @ui.Length::Fraction(0.0)
  }
  root
}

///|
/// 表头行里的一个表头格。
pub struct TableHead {
  priv mut ix : Int32
  priv children : Array[@ui.AnyElement]
  priv mut col_span : Int32
  priv mut align : @ui.TextAlign
  priv mut size : Size
  priv mut refine : ((@ui.Div) -> @ui.Div)?
}

///|
pub fn TableHead::new() -> TableHead {
  {
    ix: 0,
    children: [],
    col_span: 1,
    align: @ui.TextAlign::Left,
    size: Medium,
    refine: None,
  }
}

///|
/// 跨几列。
pub fn TableHead::col_span(self : TableHead, span : Int32) -> TableHead {
  self.col_span = span.max(1)
  self
}

///|
pub fn TableHead::text_center(self : TableHead) -> TableHead {
  self.align = @ui.TextAlign::Center
  self
}

///|
pub fn TableHead::text_right(self : TableHead) -> TableHead {
  self.align = @ui.TextAlign::Right
  self
}

///|
pub fn TableHead::refine(
  self : TableHead,
  f : (@ui.Div) -> @ui.Div,
) -> TableHead {
  self.refine = Some(f)
  self
}

///|
pub fn TableHead::with_size(self : TableHead, size : Size) -> TableHead {
  self.size = size
  self
}

///|
pub fn[E : @ui.IntoElement] TableHead::child(
  self : TableHead,
  child : E,
) -> TableHead {
  self.children.push(child.into_any())
  self
}

///|
pub impl TableChild for TableHead with fn into_table_child(self, ix, size) {
  self.ix = ix
  self.size = size
  @ui.component(self)
}

///|
pub impl @ui.IntoElement for TableHead with fn into_any(self) {
  @ui.component(self)
}

///|
pub impl @ui.RenderOnce for TableHead with fn render(self, _window, app) {
  BaseTableCell::head("table-head-\{self.ix}", self.ix + 1)
  .refine(root => {
    table_cell_style(
      root,
      self.size,
      self.col_span,
      self.align,
      self.refine,
      app,
    ).children(self.children)
  })
  .into_any()
}

///|
/// 数据行里的一个单元格。
pub struct TableCell {
  priv mut ix : Int32
  priv children : Array[@ui.AnyElement]
  priv mut col_span : Int32
  priv mut align : @ui.TextAlign
  priv mut size : Size
  priv mut refine : ((@ui.Div) -> @ui.Div)?
}

///|
pub fn TableCell::new() -> TableCell {
  {
    ix: 0,
    children: [],
    col_span: 1,
    align: @ui.TextAlign::Left,
    size: Medium,
    refine: None,
  }
}

///|
/// 跨几列。
pub fn TableCell::col_span(self : TableCell, span : Int32) -> TableCell {
  self.col_span = span.max(1)
  self
}

///|
pub fn TableCell::text_center(self : TableCell) -> TableCell {
  self.align = @ui.TextAlign::Center
  self
}

///|
pub fn TableCell::text_right(self : TableCell) -> TableCell {
  self.align = @ui.TextAlign::Right
  self
}

///|
pub fn TableCell::refine(
  self : TableCell,
  f : (@ui.Div) -> @ui.Div,
) -> TableCell {
  self.refine = Some(f)
  self
}

///|
pub fn TableCell::with_size(self : TableCell, size : Size) -> TableCell {
  self.size = size
  self
}

///|
pub fn[E : @ui.IntoElement] TableCell::child(
  self : TableCell,
  child : E,
) -> TableCell {
  self.children.push(child.into_any())
  self
}

///|
pub impl TableChild for TableCell with fn into_table_child(self, ix, size) {
  self.ix = ix
  self.size = size
  @ui.component(self)
}

///|
pub impl @ui.IntoElement for TableCell with fn into_any(self) {
  @ui.component(self)
}

///|
pub impl @ui.RenderOnce for TableCell with fn render(self, _window, app) {
  BaseTableCell::data("table-cell-\{self.ix}", self.ix + 1)
  .refine(root => {
    table_cell_style(
      root,
      self.size,
      self.col_span,
      self.align,
      self.refine,
      app,
    ).children(self.children)
  })
  .into_any()
}

///|
/// 显示在表格下面的标题。
pub struct TableCaption {
  priv mut ix : Int32
  priv children : Array[@ui.AnyElement]
  priv mut size : Size
  priv mut refine : ((@ui.Div) -> @ui.Div)?
}

///|
pub fn TableCaption::new() -> TableCaption {
  { ix: 0, children: [], size: Medium, refine: None, }
}

///|
pub fn TableCaption::refine(
  self : TableCaption,
  f : (@ui.Div) -> @ui.Div,
) -> TableCaption {
  self.refine = Some(f)
  self
}

///|
pub fn TableCaption::with_size(
  self : TableCaption,
  size : Size,
) -> TableCaption {
  self.size = size
  self
}

///|
pub fn[E : @ui.IntoElement] TableCaption::child(
  self : TableCaption,
  child : E,
) -> TableCaption {
  self.children.push(child.into_any())
  self
}

///|
pub impl TableChild for TableCaption with fn into_table_child(self, ix, size) {
  self.ix = ix
  self.size = size
  @ui.component(self)
}

///|
pub impl @ui.IntoElement for TableCaption with fn into_any(self) {
  @ui.component(self)
}

///|
pub impl @ui.RenderOnce for TableCaption with fn render(self, _window, _app) {
  let theme = Theme::global()
  let padding = self.size.table_cell_padding()
  BaseTableCaption::new("table-caption-\{self.ix}")
  .refine(root => {
    // 框架没有文字对齐，用 flex 居中
    let root = table_text_sm(root)
      .w_full()
      .px(padding.left)
      .py(padding.top)
      .flex()
      .flex_row()
      .justify_center()
      .text_color(theme.colors.muted_foreground)
    let root = match self.refine {
      Some(f) => f(root)
      None => root
    }
    root.children(self.children)
  })
  .into_any()
}

///|
pub extend BaseTable with @ui.IntoElement::{into_any}

///|
pub extend BaseTableGroup with @ui.IntoElement::{into_any}

///|
pub extend BaseTableRow with @ui.IntoElement::{into_any}

///|
pub extend BaseTableCell with @ui.IntoElement::{into_any}

///|
pub extend BaseTableCaption with @ui.IntoElement::{into_any}

///|
pub extend Table with @ui.IntoElement::{into_any}

///|
pub extend TableHeader with @ui.IntoElement::{into_any}

///|
pub extend TableBody with @ui.IntoElement::{into_any}

///|
pub extend TableFooter with @ui.IntoElement::{into_any}

///|
pub extend TableRow with @ui.IntoElement::{into_any}

///|
pub extend TableHead with @ui.IntoElement::{into_any}

///|
pub extend TableCell with @ui.IntoElement::{into_any}

///|
pub extend TableCaption with @ui.IntoElement::{into_any}
