// 列表加载中的骨架屏，移植自 gpui-kit 的 `list/loading.rs`（Apache-2.0）：三行
// 占位，每行一条标题、一条说明。

///|
fn list_loading_item() -> @ui.AnyElement {
  ListItem::new("skeleton")
  .disabled(true)
  .child(
    v_flex()
    .gap(rem(0.375))
    .overflow_hidden()
    .child(
      Skeleton::new().refine(block => {
        block.h(rem(1.25)).w(rem(12.0)).max_w(10000.0)
      }),
    )
    .child(
      Skeleton::new()
      .secondary(true)
      .refine(block => block.h(rem(0.75)).w(rem(16.0)).max_w(10000.0)),
    ),
  )
  |> @ui.component
}

///|
/// 加载中的骨架屏：三行占位。
pub fn list_loading() -> @ui.AnyElement {
  v_flex()
  .py(rem(0.625))
  .gap(rem(0.75))
  .child(list_loading_item())
  .child(list_loading_item())
  .child(list_loading_item())
  .into_any()
}
