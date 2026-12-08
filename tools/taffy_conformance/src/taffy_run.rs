//! 把一条用例交给 Taffy 0.15.0：按 GPUI `LayoutStyle::to_taffy`（gpui-pre 0.3.15
//! `src/taffy.rs:826-903`）的写法建树，不取整，每个叶子走 `compute_leaf_layout`，再由文字
//! 测量给出内容尺寸（GPUI `src/taffy.rs:516-558`）。
//!
//! 输出先序遍历的每个节点：相对父节点的位置 `x, y`，尺寸 `w, h`，以及内容尺寸
//! `cw, ch`（Taffy 的 `scrollable_overflow_rect` 的高和宽）。GPUI 自己不读 Taffy 的内容
//! 尺寸（它按子节点的边界算，`src/elements/div.rs:2092-2115`），所以 `cw, ch` 只作参考，
//! 一致性只比较位置和尺寸。

use crate::model::{Align, Avail, Case, ContentAlign, Display, FlexDirection, FlexWrap, GridMin, GridTemplate, Node, Overflow, Placement, Position, Style, Text, Val};
use crate::text::{self, In};
use taffy::prelude::{TaffyMaxContent, TaffyMinContent, TaffyTree};
use taffy::style::{AlignContent, AlignItems, AvailableSpace, Dimension, FlexDirection as TDirection, FlexWrap as TWrap, GridPlacement, LengthPercentage, LengthPercentageAuto};
use taffy::style_helpers::{fr, length, max_content, min_content, minmax, percent, repeat, TaffyGridLine, TaffyGridSpan};
use taffy::{Line, NodeId, Point, Rect, Size};

pub use crate::model::Out;

fn avail(a: Avail) -> AvailableSpace {
    match a {
        Avail::Definite(v) => AvailableSpace::Definite(v as f32),
        Avail::MinContent => AvailableSpace::MIN_CONTENT,
        Avail::MaxContent => AvailableSpace::MAX_CONTENT,
    }
}

fn dim(v: Val) -> Dimension {
    match v {
        Val::Auto => Dimension::auto(),
        Val::Px(x) => length(x as f32),
        Val::Pct(p) => percent(p as f32),
    }
}

/// GPUI 的 `DefiniteLength`：只有像素和比例。
fn definite(v: Val) -> LengthPercentage {
    match v {
        Val::Px(x) => length(x as f32),
        Val::Pct(p) => percent(p as f32),
        Val::Auto => panic!("GPUI 的这个属性不能写 auto"),
    }
}

/// GPUI 的 `Length`：`DefiniteLength` 或者 `auto`。
fn auto(v: Val) -> LengthPercentageAuto {
    match v {
        Val::Auto => LengthPercentageAuto::auto(),
        other => definite(other).into(),
    }
}

fn rect<T>(r: &[Val; 4], f: impl Fn(Val) -> T) -> Rect<T> {
    Rect { left: f(r[0]), top: f(r[1]), right: f(r[2]), bottom: f(r[3]) }
}

fn axes<T>(a: &[Val; 2], f: impl Fn(Val) -> T) -> Size<T> {
    Size { width: f(a[0]), height: f(a[1]) }
}

fn align(a: Align) -> AlignItems {
    match a {
        Align::Start => AlignItems::START,
        Align::End => AlignItems::END,
        Align::FlexStart => AlignItems::FLEX_START,
        Align::FlexEnd => AlignItems::FLEX_END,
        Align::Center => AlignItems::CENTER,
        Align::Baseline => AlignItems::BASELINE,
        Align::Stretch => AlignItems::STRETCH,
    }
}

fn content_align(c: ContentAlign) -> AlignContent {
    match c {
        ContentAlign::Start => AlignContent::START,
        ContentAlign::End => AlignContent::END,
        ContentAlign::FlexStart => AlignContent::FLEX_START,
        ContentAlign::FlexEnd => AlignContent::FLEX_END,
        ContentAlign::Center => AlignContent::CENTER,
        ContentAlign::Stretch => AlignContent::STRETCH,
        ContentAlign::SpaceBetween => AlignContent::SPACE_BETWEEN,
        ContentAlign::SpaceAround => AlignContent::SPACE_AROUND,
        ContentAlign::SpaceEvenly => AlignContent::SPACE_EVENLY,
    }
}

/// GPUI 把 `Range<GridPlacement>` 的起点和终点各换成一个 Taffy 的 GridPlacement
/// （gpui-pre 0.3.15 `src/taffy.rs:833-839`）：“从第 2 条线起跨 2 格”是
/// `Line { start: Line(2), end: Span(2) }`，只写跨度是 `Line { start: Span(2), end: Auto }`。
fn placement(p: Placement) -> Line<GridPlacement> {
    let (start, end) = match (p.start, p.end, p.span) {
        (Some(l), Some(e), _) => (GridPlacement::from_line_index(l), GridPlacement::from_line_index(e)),
        (Some(l), None, span) => (GridPlacement::from_line_index(l), span.map_or(GridPlacement::Auto, GridPlacement::from_span)),
        (None, _, Some(k)) => (GridPlacement::from_span(k), GridPlacement::Auto),
        (None, _, None) => (GridPlacement::Auto, GridPlacement::Auto),
    };
    Line { start, end }
}

fn grid_template<S: taffy::style::CheapCloneStr>(t: &GridTemplate) -> Vec<taffy::style::GridTemplateComponent<S>> {
    let min = match t.min {
        GridMin::Zero | GridMin::MaxContent => length(0.0_f32),
        GridMin::MinContent => min_content(),
    };
    let max = match t.min {
        GridMin::MaxContent => max_content(),
        GridMin::Zero | GridMin::MinContent => fr(1.0_f32),
    };
    vec![repeat(t.n, vec![minmax(min, max)])]
}

/// GPUI 的缺省值：`display: block`、`position: relative`，其余同 Taffy 的缺省值
/// （GPUI `src/style.rs:771-820` 的 `Style::default()`）。
pub fn to_taffy(s: &Style) -> taffy::style::Style {
    taffy::style::Style {
        display: match s.display.unwrap_or(Display::Block) {
            Display::Block => taffy::style::Display::Block,
            Display::Flex => taffy::style::Display::Flex,
            Display::Grid => taffy::style::Display::Grid,
            Display::None => taffy::style::Display::None,
        },
        overflow: s.overflow.map_or(Point { x: taffy::style::Overflow::Visible, y: taffy::style::Overflow::Visible }, |o| Point {
            x: overflow(o[0]),
            y: overflow(o[1]),
        }),
        scrollbar_width: 0.0,
        position: match s.position.unwrap_or(Position::Relative) {
            Position::Relative => taffy::style::Position::Relative,
            Position::Absolute => taffy::style::Position::Absolute,
        },
        inset: s.inset.as_ref().map_or(Rect::auto(), |r| rect(r, auto)),
        size: s.size.as_ref().map_or(Size::auto(), |a| axes(a, dim)),
        min_size: s.min_size.as_ref().map_or(Size::auto(), |a| axes(a, auto)),
        max_size: s.max_size.as_ref().map_or(Size::auto(), |a| axes(a, auto)),
        aspect_ratio: s.aspect_ratio.map(|v| v as f32),
        margin: s.margin.as_ref().map_or(Rect::zero(), |r| rect(r, auto)),
        padding: s.padding.as_ref().map_or(Rect::zero(), |r| rect(r, definite)),
        border: s.border.as_ref().map_or(Rect::zero(), |r| rect(r, definite)),
        align_items: s.align_items.map_or_default(align),
        align_self: s.align_self.map(align),
        align_content: s.align_content.map_or_default(content_align),
        justify_content: s.justify_content.map_or_default(content_align),
        gap: s.gap.as_ref().map_or(Size::zero(), |a| axes(a, definite)),
        flex_direction: match s.flex_direction.unwrap_or(FlexDirection::Row) {
            FlexDirection::Row => TDirection::Row,
            FlexDirection::RowReverse => TDirection::RowReverse,
            FlexDirection::Column => TDirection::Column,
            FlexDirection::ColumnReverse => TDirection::ColumnReverse,
        },
        flex_wrap: match s.flex_wrap.unwrap_or(FlexWrap::NoWrap) {
            FlexWrap::NoWrap => TWrap::NoWrap,
            FlexWrap::Wrap => TWrap::Wrap,
            FlexWrap::WrapReverse => TWrap::WrapReverse,
        },
        flex_basis: s.flex_basis.map_or(Dimension::auto(), dim),
        flex_grow: s.flex_grow.unwrap_or(0.0) as f32,
        flex_shrink: s.flex_shrink.unwrap_or(1.0) as f32,
        grid_template_rows: s.grid_rows.as_ref().map(grid_template).unwrap_or_default(),
        grid_template_columns: s.grid_cols.as_ref().map(grid_template).unwrap_or_default(),
        grid_row: s.grid_row.map_or_default(placement),
        grid_column: s.grid_col.map_or_default(placement),
        ..Default::default()
    }
}

fn overflow(o: Overflow) -> taffy::style::Overflow {
    match o {
        Overflow::Visible => taffy::style::Overflow::Visible,
        Overflow::Hidden => taffy::style::Overflow::Hidden,
        Overflow::Scroll => taffy::style::Overflow::Scroll,
    }
}

/// 按用例里的一个节点建树（递归）。
pub fn build(tree: &mut TaffyTree<Text>, node: &Node) -> NodeId {
    let style = to_taffy(&node.style);
    if node.children.is_empty() {
        // 没有文字的空叶子：GPUI 的测量函数对它返回 0 x 0
        let text = node.text.clone().unwrap_or(Text { w: vec![], sp: 0.0, lh: 0.0 });
        tree.new_leaf_with_context(style, text).expect("taffy new_leaf")
    } else {
        let kids: Vec<NodeId> = node.children.iter().map(|c| build(tree, c)).collect();
        tree.new_with_children(style, &kids).expect("taffy new_with_children")
    }
}

/// 把结果按先序收成 `[x, y, w, h, cw, ch]`。
pub fn results(tree: &TaffyTree<Text>, node: NodeId) -> Vec<Out> {
    fn go(tree: &TaffyTree<Text>, node: NodeId, out: &mut Vec<Out>) {
        let l = tree.layout(node).expect("taffy layout");
        let r = l.scrollable_overflow_rect;
        out.push([
            l.location.x as f64,
            l.location.y as f64,
            l.size.width as f64,
            l.size.height as f64,
            (r.right - r.left) as f64,
            (r.bottom - r.top) as f64,
        ]);
        for k in tree.children(node).expect("taffy children") {
            go(tree, k, out)
        }
    }
    let mut out = Vec::new();
    go(tree, node, &mut out);
    out
}

/// 新建一棵不取整的树（GPUI 的 `taffy.disable_rounding()`）。
pub fn new_tree() -> TaffyTree<Text> {
    let mut tree = TaffyTree::new();
    tree.disable_rounding();
    tree
}

fn to_avail(a: AvailableSpace) -> Avail {
    match a {
        AvailableSpace::Definite(v) => Avail::Definite(v as f64),
        AvailableSpace::MinContent => Avail::MinContent,
        AvailableSpace::MaxContent => Avail::MaxContent,
    }
}

/// 以 `root` 为根、在 `available` 里布局：叶子先过 compute_leaf_layout，再由文字测量
/// 给出内容尺寸（GPUI `src/taffy.rs:516-558` 的写法）。
pub fn compute(tree: &mut TaffyTree<Text>, root: NodeId, available: [Avail; 2]) {
    let space = Size { width: avail(available[0]), height: avail(available[1]) };
    tree.compute_layout_with_measure(root, space, |input, _id, context, style| {
        // 测量函数拿到的是 compute_leaf_layout 算出来的已知尺寸和可用空间；没有文字
        // 的叶子量出来是 0 x 0
        taffy::compute_leaf_layout(
            input,
            style,
            |_, _| 0.0,
            |known, available| match context {
                Some(t) => {
                    let (w, h) = text::measure(
                        In {
                            known_w: known.width.map(f64::from),
                            known_h: known.height.map(f64::from),
                            avail_w: to_avail(available.width),
                        },
                        t,
                    );
                    Size { width: w as f32, height: h as f32 }
                }
                None => Size::ZERO,
            },
        )
    })
    .expect("taffy compute_layout");
}

fn run_inner(case: &Case) -> Vec<Out> {
    let mut tree = new_tree();
    let root = build(&mut tree, &case.root);
    compute(&mut tree, root, case.available);
    results(&tree, root)
}

/// 算出一条用例在 Taffy 里的结果；Taffy 或者这个映射里出了 panic 时返回 `None`。
pub fn run(case: &Case) -> Option<Vec<Out>> {
    std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| run_inner(case))).ok()
}

/// 存进用例时保留 4 位小数（比较的容差是 0.01 像素）。
pub fn round_all(e: &[Out]) -> Vec<Out> {
    e.iter()
        .map(|n| {
            let mut o = [0.0; 6];
            for i in 0..6 {
                o[i] = (n[i] * 10000.0).round() / 10000.0;
            }
            o
        })
        .collect()
}
