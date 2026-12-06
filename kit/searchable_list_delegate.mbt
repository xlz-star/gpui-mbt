// 可搜索列表的数据来源，移植自 gpui-kit 的 `searchable_list/delegate.rs`、
// `change.rs`（Apache-2.0）。
//
// gpui-kit 的 `SearchableListDelegate` 是带关联类型 `Item` 的 trait；MoonBit 的
// trait 没有关联类型，所以这里是一个按值类型 `V` 参数化的结构体，每个 trait 方法
// 是一个字段里的函数，默认值与 trait 的默认实现相同。数据在内存里时用
// `SearchableVec`、`SearchableGroups`（见 `searchable_list_vec.mbt`）生成，也可以
// 用 `SearchableListDelegate::new` 自己拼（比如按搜索词到远处取数据）。

///|
/// 一次用户操作建议的选中变化，传给 `on_will_change`，让委托知道默认策略
/// 打算怎么改。
pub(all) enum SearchableListChange {
  /// 选中这个位置的项
  Select(index~ : IndexPath)
  /// 取消选中这个位置的项
  Deselect(index~ : IndexPath)
}

///|
/// 可搜索列表的数据来源：下拉框（`SelectState`）和组合框共用。
///
/// 字段是 trait 方法对应的函数，用 `SearchableListDelegate::new` 构造时没给的用
/// 默认实现。
pub struct SearchableListDelegate[V] {
  /// 分区数，默认 1
  sections_count : (@ui.App) -> Int32
  /// 某个分区里有几项
  items_count : (Int32) -> Int32
  /// 某个位置的项
  item : (IndexPath) -> SearchableItem[V]?
  /// 值等于 `value` 的项在哪里
  position : (V) -> IndexPath?
  /// 分区标题，没有标题的分区没有头
  section : (Int32) -> String?
  /// 搜索词变了：筛选或取数据
  perform_search : (String, @ui.Window, @ui.App) -> Unit
  /// 自定义某一项的行内容。返回 `Some` 时适配器不再画默认的行（连右边的对勾都
  /// 不画），原样用它；`checked` 说明这一项是否在当前选中里，方便自己画选中标记
  render_item : (IndexPath, SearchableItem[V], Bool, @ui.Window, @ui.App) -> @ui.AnyElement?
  /// 自定义分区头，返回 `Some` 时跳过默认的小标题样式
  render_section_header : (Int32, @ui.Window, @ui.App) -> @ui.AnyElement?
  /// 这一项是否可以交互，默认看 `disabled`
  is_item_enabled : (IndexPath, SearchableItem[V], @ui.App) -> Bool
  /// 这一项是否显示对勾；`current` 是当前选中的各项。默认看值是否在 `current` 里
  is_item_checked : (
    IndexPath,
    SearchableItem[V],
    Array[(IndexPath, SearchableItem[V])],
    @ui.App,
  ) -> Bool
  /// 用户操作的选中变化提交前调用。`selection` 就是当前选中，可以随意改：增删、
  /// 重排、不动（等于否决）。`changes` 是默认策略算出的变化（单选是先取消全部
  /// 再选这一项，多选是切换点中的项），只是参考；默认实现按顺序全部应用
  on_will_change : (
    Array[(IndexPath, SearchableItem[V])],
    Array[SearchableListChange],
  ) -> Unit
  /// 选择被提交（Esc、选中后关闭、确认）时调用，参数是最终选中
  on_confirm : (Array[(IndexPath, SearchableItem[V])]) -> Unit
}

///|
/// 按“项的值相等”应用默认的变化策略。
fn[V : Eq] default_on_will_change(
  item : (IndexPath) -> SearchableItem[V]?,
) -> (Array[(IndexPath, SearchableItem[V])], Array[SearchableListChange]) -> Unit {
  (selection, changes) => {
    for change in changes {
      match change {
        Select(index~) =>
          match item(index) {
            Some(found) =>
              if !selection.any(entry => entry.1.value == found.value) {
                selection.push((index, found))
              }
            None => ()
          }
        Deselect(index~) => {
          let mut by_value = false
          if item(index) is Some(found) &&
            selection.any(entry => entry.1.value == found.value) {
            selection.retain(entry => entry.1.value != found.value)
            by_value = true
          }
          if !by_value {
            selection.retain(entry => entry.0 != index)
          }
        }
      }
    }
  }
}

///|
/// 拼一个委托。`items_count`、`item`、`position` 必须给，其余的用 trait 的默认
/// 实现。
pub fn[V : Eq] SearchableListDelegate::new(
  items_count~ : (Int32) -> Int32,
  item~ : (IndexPath) -> SearchableItem[V]?,
  position~ : (V) -> IndexPath?,
  sections_count~ : (@ui.App) -> Int32 = _ => 1,
  section~ : (Int32) -> String? = _ => None,
  perform_search~ : (String, @ui.Window, @ui.App) -> Unit = (_, _, _) => (),
  render_item~ : (IndexPath, SearchableItem[V], Bool, @ui.Window, @ui.App) -> @ui.AnyElement? = (
    _,
    _,
    _,
    _,
    _,
  ) => None,
  render_section_header~ : (Int32, @ui.Window, @ui.App) -> @ui.AnyElement? = (
    _,
    _,
    _,
  ) => None,
  is_item_enabled~ : (IndexPath, SearchableItem[V], @ui.App) -> Bool = (
    _,
    found,
    _,
  ) => !found.disabled,
  is_item_checked~ : (
    IndexPath,
    SearchableItem[V],
    Array[(IndexPath, SearchableItem[V])],
    @ui.App,
  ) -> Bool = (_, found, current, _) => {
    current.any(entry => entry.1.value == found.value)
  },
  on_will_change~ : (
    Array[(IndexPath, SearchableItem[V])],
    Array[SearchableListChange],
  ) -> Unit = default_on_will_change(item),
  on_confirm~ : (Array[(IndexPath, SearchableItem[V])]) -> Unit = _ => (),
) -> SearchableListDelegate[V] {
  {
    sections_count,
    items_count,
    item,
    position,
    section,
    perform_search,
    render_item,
    render_section_header,
    is_item_enabled,
    is_item_checked,
    on_will_change,
    on_confirm,
  }
}
