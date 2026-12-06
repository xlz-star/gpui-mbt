// 列表的行缓存，移植自 gpui-kit 的 `list/cache.rs`（Apache-2.0）：把“分区 ×
// 行”拍平成一维的 [分区头, 行…, 分区尾]，没有行的分区整个跳过；按拍平后的
// 位置做上下移动（越界回绕），并记着每一项的高度给虚拟列表用。

///|
/// 拍平后的一项。
priv enum RowEntry {
  Entry(IndexPath)
  SectionHeader(Int32)
  SectionFooter(Int32)
}

///|
fn RowEntry::is_entry(self : RowEntry) -> Bool {
  self is Entry(_)
}

///|
/// 这一项是不是 `path` 那一行（分区头、分区尾不是）。
fn RowEntry::eq_index_path(self : RowEntry, path : IndexPath) -> Bool {
  match self {
    Entry(index_path) => index_path == path
    SectionHeader(_) | SectionFooter(_) => false
  }
}

///|
fn RowEntry::index(self : RowEntry) -> IndexPath {
  match self {
    Entry(index_path) => index_path
    SectionHeader(section) | SectionFooter(section) =>
      IndexPath::default().with_section(section)
  }
}

///|
/// 三种项的高度（逻辑像素）。虚拟列表构建出一项后量到真实高度，再回写这里；
/// 没量到的项按同类的高度估计。
#derive(Eq)
priv struct MeasuredEntrySize {
  item : Float
  section_header : Float
  section_footer : Float
}

///|
/// 还没量过时的估计：一行按 `text_base` 的行高加上下内边距。分区头、尾的
/// 默认实现不画东西，按 0 算。
fn MeasuredEntrySize::initial() -> MeasuredEntrySize {
  { item: 32.0, section_header: 0.0, section_footer: 0.0, }
}

///|
priv struct RowsCache {
  /// 只含有行的分区
  mut entities : Array[RowEntry]
  mut items_count : Int32
  /// 各分区的行数
  mut sections : Array[Int32]
  /// 拍平后每一项的高度，下标同 `entities`
  mut entries_sizes : Array[Float]
  mut measured : MeasuredEntrySize
}

///|
fn RowsCache::new() -> RowsCache {
  {
    entities: [],
    items_count: 0,
    sections: [],
    entries_sizes: [],
    measured: MeasuredEntrySize::initial(),
  }
}

///|
/// 拍平后的第 `flatten_ix` 项。
fn RowsCache::get(self : RowsCache, flatten_ix : Int32) -> RowEntry? {
  if flatten_ix >= 0 && flatten_ix < self.entities.length() {
    Some(self.entities[flatten_ix])
  } else {
    None
  }
}

///|
/// 拍平后一共几项（含分区头、尾）。
fn RowsCache::len(self : RowsCache) -> Int32 {
  self.entities.length()
}

///|
/// `path` 那一行在拍平后的位置。
fn RowsCache::position_of(self : RowsCache, path : IndexPath) -> Int32? {
  self.entities.search_by(entry => entry.is_entry() && entry.eq_index_path(path))
}

///|
/// 第一行（跳过分区头、尾）在拍平后的位置。
fn RowsCache::first_entry_position(self : RowsCache) -> Int32? {
  self.entities.search_by(entry => entry.is_entry())
}

///|
fn RowsCache::first_entry(self : RowsCache) -> IndexPath {
  match self.first_entry_position() {
    Some(pos) => self.entities[pos].index()
    None => IndexPath::default()
  }
}

///|
fn RowsCache::last_entry(self : RowsCache) -> IndexPath {
  for i = self.entities.length() - 1; i >= 0; i = i - 1 {
    if self.entities[i].is_entry() {
      return self.entities[i].index()
    }
  }
  IndexPath::default()
}

///|
/// 上一行；已经是第一行时回到最后一行。空分区跳过。`path` 不在列表里时取最后
/// 一行。
fn RowsCache::prev(self : RowsCache, path : IndexPath?) -> IndexPath {
  let path = path.unwrap_or(IndexPath::default())
  guard self.position_of(path) is Some(pos) else { return self.last_entry() }
  for i = pos - 1; i >= 0; i = i - 1 {
    if self.entities[i].is_entry() {
      return self.entities[i].index()
    }
  }
  self.last_entry()
}

///|
/// 下一行；已经是最后一行时回到第一行。空分区跳过。没有选中项时取第一行；
/// `path` 不在列表里时也取第一行。
fn RowsCache::next(self : RowsCache, path : IndexPath?) -> IndexPath {
  guard path is Some(path) else { return IndexPath::default() }
  guard self.position_of(path) is Some(pos) else { return self.first_entry() }
  for i = pos + 1; i < self.entities.length(); i = i + 1 {
    if self.entities[i].is_entry() {
      return self.entities[i].index()
    }
  }
  self.first_entry()
}

///|
/// 分区数、各分区的行数或量到的高度变了就重新拍平；没变什么都不做。
/// `rows_count` 给出各分区当前的行数。
fn RowsCache::prepare_if_needed(
  self : RowsCache,
  sections_count : Int32,
  measured : MeasuredEntrySize,
  rows_count : (Int32) -> Int32,
) -> Unit {
  let new_sections : Array[Int32] = []
  for section in 0..<sections_count {
    new_sections.push(rows_count(section))
  }
  if new_sections == self.sections && measured == self.measured {
    return
  }
  let entities : Array[RowEntry] = []
  let sizes : Array[Float] = []
  let mut total = 0
  for section, count in new_sections {
    total += count
    if count == 0 {
      continue
    }
    entities.push(SectionHeader(section))
    sizes.push(measured.section_header)
    for row in 0..<count {
      entities.push(Entry({ section, row, column: 0, }))
      sizes.push(measured.item)
    }
    entities.push(SectionFooter(section))
    sizes.push(measured.section_footer)
  }
  self.measured = measured
  self.sections = new_sections
  self.entities = entities
  self.entries_sizes = sizes
  self.items_count = total
}
