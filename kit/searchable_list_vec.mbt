// 内存里的可搜索数据，移植自 gpui-kit 的 `searchable_list/vec.rs`（Apache-2.0）：
// `SearchableListDelegate::from_array` 是不筛选的 `Vec<T>`，`SearchableVec` 是每次
// 搜索都从完整列表重新筛选的 `SearchableVec<T>`，`SearchableGroups` 是分组的
// `SearchableVec<SearchableGroup<I>>`。

///|
/// 一个不筛选的委托：搜索不改变列表（gpui-kit 里 `Vec<T>` 的实现）。
pub fn[V : Eq] SearchableListDelegate::from_array(
  items : Array[SearchableItem[V]],
) -> SearchableListDelegate[V] {
  SearchableListDelegate::new(
    items_count=_ => items.length(),
    item=ix => {
      if ix.row >= 0 && ix.row < items.length() {
        Some(items[ix.row])
      } else {
        None
      }
    },
    position=value => {
      match items.search_by(found => found.value == value) {
        Some(row) => Some(IndexPath::default().with_row(row))
        None => None
      }
    },
  )
}

///|
/// 支持逐步筛选的一列项：每次 `perform_search` 都从完整列表重新筛选出匹配的
/// 项。数据都在内存里时用它。
pub struct SearchableVec[V] {
  priv items : Array[SearchableItem[V]]
  /// 筛选后的视图：匹配的项在 `items` 里的下标
  priv mut matched : Array[Int32]
}

///|
pub fn[V] SearchableVec::new(
  items : Array[SearchableItem[V]],
) -> SearchableVec[V] {
  { items, matched: Array::makei(items.length(), i => i), }
}

///|
/// 在完整列表和当前筛选的视图末尾各加一项。
pub fn[V] SearchableVec::push(
  self : SearchableVec[V],
  item : SearchableItem[V],
) -> Unit {
  self.matched.push(self.items.length())
  self.items.push(item)
}

///|
/// 筛选后的项数。
pub fn[V] SearchableVec::len(self : SearchableVec[V]) -> Int32 {
  self.matched.length()
}

///|
/// 筛选后的第 `row` 项。
pub fn[V] SearchableVec::get(
  self : SearchableVec[V],
  row : Int32,
) -> SearchableItem[V]? {
  if row >= 0 && row < self.matched.length() {
    Some(self.items[self.matched[row]])
  } else {
    None
  }
}

///|
/// 按搜索词重新筛选。
pub fn[V] SearchableVec::search(
  self : SearchableVec[V],
  query : String,
) -> Unit {
  let matched : Array[Int32] = []
  for i, item in self.items {
    if item.matches(query) {
      matched.push(i)
    }
  }
  self.matched = matched
}

///|
/// 这份数据对应的委托。
pub fn[V : Eq] SearchableVec::delegate(
  self : SearchableVec[V],
) -> SearchableListDelegate[V] {
  SearchableListDelegate::new(
    items_count=_ => self.matched.length(),
    item=ix => self.get(ix.row),
    position=value => {
      for row, index in self.matched {
        if self.items[index].value == value {
          return Some(IndexPath::default().with_row(row))
        }
      }
      None
    },
    perform_search=(query, _, _) => self.search(query),
  )
}

///|
/// 分组列表里的一组：分区标题和这一组的项。
pub struct SearchableGroup[V] {
  title : String
  items : Array[SearchableItem[V]]
}

///|
/// 一个空的组。
pub fn[V] SearchableGroup::new(title : String) -> SearchableGroup[V] {
  { title, items: [], }
}

///|
/// 加一项。
pub fn[V] SearchableGroup::item(
  self : SearchableGroup[V],
  item : SearchableItem[V],
) -> SearchableGroup[V] {
  self.items.push(item)
  self
}

///|
/// 加一批项。
pub fn[V] SearchableGroup::with_items(
  self : SearchableGroup[V],
  items : Array[SearchableItem[V]],
) -> SearchableGroup[V] {
  for item in items {
    self.items.push(item)
  }
  self
}

///|
/// 匹配 `query` 的行；标题和所有行都不匹配时整组隐藏（`None`），标题匹配但没有
/// 一行匹配时保留这一组、一行都不显示。
fn[V] SearchableGroup::matched_rows(
  self : SearchableGroup[V],
  query : String,
) -> Array[Int32]? {
  let rows : Array[Int32] = []
  for row, item in self.items {
    if item.matches(query) {
      rows.push(row)
    }
  }
  if !rows.is_empty() || self.title.to_lower().contains(query.to_lower()) {
    Some(rows)
  } else {
    None
  }
}

///|
/// 筛选后的一组：它在完整列表里的下标，和保留的行。
priv struct MatchedGroup {
  ix : Int32
  rows : Array[Int32]
}

///|
/// 分组的可搜索数据：每个分区对应一组，分区头是组的标题。
pub struct SearchableGroups[V] {
  priv groups : Array[SearchableGroup[V]]
  priv mut matched : Array[MatchedGroup]
}

///|
pub fn[V] SearchableGroups::new(
  groups : Array[SearchableGroup[V]],
) -> SearchableGroups[V] {
  {
    groups,
    matched: Array::makei(groups.length(), i => {
      ix: i,
      rows: Array::makei(groups[i].items.length(), row => row),
    }),
  }
}

///|
/// 在完整列表和当前筛选的视图末尾各加一组（保留它所有的行）。
pub fn[V] SearchableGroups::push(
  self : SearchableGroups[V],
  group : SearchableGroup[V],
) -> Unit {
  self.matched.push({
    ix: self.groups.length(),
    rows: Array::makei(group.items.length(), row => row),
  })
  self.groups.push(group)
}

///|
/// 筛选后的分区数。
pub fn[V] SearchableGroups::sections_count(self : SearchableGroups[V]) -> Int32 {
  self.matched.length()
}

///|
/// 筛选后第 `section` 个分区的行数。
pub fn[V] SearchableGroups::items_count(
  self : SearchableGroups[V],
  section : Int32,
) -> Int32 {
  if section >= 0 && section < self.matched.length() {
    self.matched[section].rows.length()
  } else {
    0
  }
}

///|
/// 筛选后某个位置的项。
pub fn[V] SearchableGroups::get(
  self : SearchableGroups[V],
  ix : IndexPath,
) -> SearchableItem[V]? {
  guard ix.section >= 0 && ix.section < self.matched.length() else {
    return None
  }
  let matched = self.matched[ix.section]
  guard ix.row >= 0 && ix.row < matched.rows.length() else { return None }
  Some(self.groups[matched.ix].items[matched.rows[ix.row]])
}

///|
/// 按搜索词重新筛选：组标题匹配的组保留（只留匹配的行）。
pub fn[V] SearchableGroups::search(
  self : SearchableGroups[V],
  query : String,
) -> Unit {
  let matched : Array[MatchedGroup] = []
  for ix, group in self.groups {
    if group.matched_rows(query) is Some(rows) {
      matched.push({ ix, rows, })
    }
  }
  self.matched = matched
}

///|
/// 这份数据对应的委托：分区头是组的标题。
pub fn[V : Eq] SearchableGroups::delegate(
  self : SearchableGroups[V],
) -> SearchableListDelegate[V] {
  SearchableListDelegate::new(
    sections_count=_ => self.matched.length(),
    items_count=section => self.items_count(section),
    item=ix => self.get(ix),
    section=section => {
      if section >= 0 && section < self.matched.length() {
        Some(self.groups[self.matched[section].ix].title)
      } else {
        None
      }
    },
    position=value => {
      for section, matched in self.matched {
        for row, index in matched.rows {
          if self.groups[matched.ix].items[index].value == value {
            return Some({ section, row, column: 0, })
          }
        }
      }
      None
    },
    perform_search=(query, _, _) => self.search(query),
  )
}
