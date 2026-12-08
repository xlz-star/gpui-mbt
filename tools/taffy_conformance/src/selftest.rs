//! 自检：确认工具自己的映射没错，这样不一致才是 chicle 的。
//!
//! 做法是用 Taffy 的接口手工建树（照 `$S/ref/probe` 的写法，不经过 JSON），和同一棵树
//! 经 JSON → `to_taffy` 的结果逐节点比较；再对几个能手算的数字直接断言。
//!
//!     cargo run -- selftest

use crate::model::{Avail, Case, Style, Text};
use crate::taffy_run::{self, Out};
use serde_json::json;
use taffy::prelude::TaffyTree;
use taffy::style::{AlignContent, AlignItems, BoxSizing, Dimension, Display, FlexDirection as Dir, FlexWrap as Wrap, GridPlacement, Overflow, Position};
use taffy::style_helpers::{fr, length, line, max_content, min_content, minmax, percent, repeat, span};
use taffy::{Line, NodeId, Point, Rect, Size};

type Tree = TaffyTree<Text>;

fn empty() -> Text {
    Text { w: Vec::new(), sp: 0.0, lh: 0.0 }
}

fn words(w: &[f64], sp: f64, lh: f64) -> Text {
    Text { w: w.to_vec(), sp, lh }
}

/// GPUI `Style::default()`（gpui-pre 0.3.15 `src/style.rs:771-820`）经 `to_taffy` 之后的
/// Taffy 样式，每个字段都显式写出来（对齐、网格定位这些在 Taffy 里没有 const 构造的
/// 字段用 `..Default::default()`，它们的缺省值就是 NORMAL 和 Auto）。
fn gpui_defaults() -> taffy::style::Style {
    taffy::style::Style {
        display: Display::Block,
        box_sizing: BoxSizing::BorderBox,
        overflow: Point { x: Overflow::Visible, y: Overflow::Visible },
        scrollbar_width: 0.0,
        position: Position::Relative,
        inset: Rect::auto(),
        size: Size::auto(),
        min_size: Size::auto(),
        max_size: Size::auto(),
        aspect_ratio: None,
        margin: Rect { left: length(0.0f32), top: length(0.0f32), right: length(0.0f32), bottom: length(0.0f32) },
        padding: Rect { left: length(0.0f32), top: length(0.0f32), right: length(0.0f32), bottom: length(0.0f32) },
        border: Rect { left: length(0.0f32), top: length(0.0f32), right: length(0.0f32), bottom: length(0.0f32) },
        gap: Size { width: length(0.0f32), height: length(0.0f32) },
        flex_direction: Dir::Row,
        flex_wrap: Wrap::NoWrap,
        flex_basis: Dimension::auto(),
        flex_grow: 0.0,
        flex_shrink: 1.0,
        grid_template_rows: vec![],
        grid_template_columns: vec![],
        grid_row: Line { start: GridPlacement::Auto, end: GridPlacement::Auto },
        grid_column: Line { start: GridPlacement::Auto, end: GridPlacement::Auto },
        ..Default::default()
    }
}

/// 手工建的树
struct Hand(Tree);

impl Hand {
    fn new() -> Self {
        Hand(taffy_run::new_tree())
    }

    fn leaf(&mut self, text: Option<Text>, style: taffy::style::Style) -> NodeId {
        self.0.new_leaf_with_context(style, text.unwrap_or_else(empty)).unwrap()
    }

    fn node(&mut self, style: taffy::style::Style, children: &[NodeId]) -> NodeId {
        self.0.new_with_children(style, children).unwrap()
    }

    fn run(&mut self, root: NodeId, available: [Avail; 2]) -> Vec<Out> {
        taffy_run::compute(&mut self.0, root, available);
        taffy_run::results(&self.0, root)
    }
}

fn case(v: serde_json::Value) -> Case {
    serde_json::from_value(v.clone()).unwrap_or_else(|e| panic!("用例的 JSON 不对：{e}: {v}"))
}

fn harness(case: &Case) -> Vec<Out> {
    taffy_run::run(case).expect("taffy panic")
}

fn same(name: &str, a: &[Out], b: &[Out]) {
    assert_eq!(a.len(), b.len(), "{name}: 节点数不同");
    for (i, (a, b)) in a.iter().zip(b).enumerate() {
        assert_eq!(a, b, "{name}: 节点 {i} 不同");
    }
    println!("  ok  {name}");
}

fn expect(name: &str, actual: f64, want: f64) {
    assert!((actual - want).abs() < 1e-3, "{name}: 得到 {actual}，应为 {want}");
}

/// 手工建的树和 JSON 用例的结果必须相同。
fn both(name: &str, case: &Case, available: [Avail; 2], hand: impl FnOnce(&mut Hand) -> NodeId) -> Vec<Out> {
    let mut h = Hand::new();
    let root = hand(&mut h);
    let a = h.run(root, available);
    same(name, &harness(case), &a);
    a
}

pub fn run() {
    std::panic::set_hook(Box::new(|info| eprintln!("selftest 失败: {info}")));
    println!("selftest：工具自身的映射");
    // 1. GPUI 的缺省值：什么都不写的用例等于手工把每个字段写成 GPUI 的缺省值
    let d = taffy_run::to_taffy(&Style::default());
    assert_eq!(format!("{d:?}"), format!("{:?}", gpui_defaults()), "GPUI 缺省样式的映射");
    println!("  ok  GPUI 缺省样式（display: block、position: relative）");

    let c = case(json!({"available":[400,300],"root":{"children":[
        {"style":{"size":[100,50]}},
        {"style":{"margin":[10,"auto",10,"auto"],"size":[50,20]}},
        {"children":[{"style":{"size":[20,20]}}]}
    ]}}));
    let r = both("缺省样式是 block、自动外边距", &c, [Avail::Definite(400.0), Avail::Definite(300.0)], |h| {
        let a = h.leaf(None, taffy::style::Style { size: Size { width: length(100.0f32), height: length(50.0f32) }, ..gpui_defaults() });
        let b = h.leaf(None, taffy::style::Style {
            margin: Rect { left: length(10.0f32), top: taffy::style::LengthPercentageAuto::auto(), right: length(10.0f32), bottom: taffy::style::LengthPercentageAuto::auto() },
            size: Size { width: length(50.0f32), height: length(20.0f32) },
            ..gpui_defaults()
        });
        let d = h.leaf(None, taffy::style::Style { size: Size { width: length(20.0f32), height: length(20.0f32) }, ..gpui_defaults() });
        let k = h.node(gpui_defaults(), &[d]);
        h.node(gpui_defaults(), &[a, b, k])
    });
    expect("block 子项和父节点同宽", r[0][2], 400.0);

    // 2. 比例："25%" 就是 Taffy 的 percent(0.25)
    let c = case(json!({"available":[400,300],"root":{"style":{
        "display":"flex","size":["50%",100],"padding":[10,"10%",0,0],"margin":["25%",0,0,0],"gap":["10%",0],"flex_wrap":"wrap"
      },"children":[{"style":{"size":["25%",20]}},{"style":{"flex_basis":"50%","flex_grow":1}}]}}));
    let r = both("比例、百分比内边距和外边距", &c, [Avail::Definite(400.0), Avail::Definite(300.0)], |h| {
        let a = h.leaf(None, taffy::style::Style { size: Size { width: percent(0.25f32), height: length(20.0f32) }, ..gpui_defaults() });
        let b = h.leaf(None, taffy::style::Style { flex_basis: Dimension::percent(0.5f32), flex_grow: 1.0, ..gpui_defaults() });
        h.node(
            taffy::style::Style {
                display: Display::Flex,
                size: Size { width: percent(0.5f32), height: length(100.0f32) },
                padding: Rect { left: length(10.0f32), top: percent(0.1f32), right: length(0.0f32), bottom: length(0.0f32) },
                margin: Rect { left: percent(0.25f32), top: length(0.0f32), right: length(0.0f32), bottom: length(0.0f32) },
                gap: Size { width: percent(0.1f32), height: length(0.0f32) },
                flex_wrap: Wrap::Wrap,
                ..gpui_defaults()
            },
            &[a, b],
        )
    });
    expect("根的宽是 400 的 50%", r[0][2], 200.0);
    expect("根的左外边距是 400 的 25%", r[0][0], 100.0);

    // 3. 网格：GPUI 的三种模板写法和显式定位
    let text_leaf = json!({"text":{"w":[12,30],"sp":3,"lh":20},"style":{"margin":[4,0,0,0]}});
    for (min_cols, min_rows, name) in [
        ("zero", "min_content", "列 minmax(0,1fr)、行 minmax(min-content,1fr)"),
        ("max_content", "zero", "列 minmax(0,max-content)、行 minmax(0,1fr)"),
    ] {
        let c = case(json!({"available":[300,"max"],"root":{"style":{
            "display":"grid","grid_cols":{"n":3,"min":min_cols},"grid_rows":{"n":2,"min":min_rows},"gap":[8,4],"align_content":"center","justify_content":"end"
          },"children":[
            {"style":{"grid_col":{"start":2,"span":2},"size":[40,30]}},
            {"style":{"grid_row":{"span":2}}},
            {"style":{"grid_row":{"start":1,"end":3},"grid_col":{"start":3}}},
            text_leaf.clone()
        ]}}));
        let cols = |min: &str| match min {
            "zero" => vec![repeat(3, vec![minmax(length(0.0f32), fr(1.0f32))])],
            "max_content" => vec![repeat(3, vec![minmax(length(0.0f32), max_content())])],
            _ => vec![repeat(3, vec![minmax(min_content(), fr(1.0f32))])],
        };
        let rows = |min: &str| match min {
            "zero" => vec![repeat(2, vec![minmax(length(0.0f32), fr(1.0f32))])],
            "max_content" => vec![repeat(2, vec![minmax(length(0.0f32), max_content())])],
            _ => vec![repeat(2, vec![minmax(min_content(), fr(1.0f32))])],
        };
        let (mc, mr) = (min_cols.to_string(), min_rows.to_string());
        both(&format!("网格模板 {name}"), &c, [Avail::Definite(300.0), Avail::MaxContent], |h| {
            let a = h.leaf(None, taffy::style::Style {
                grid_column: Line { start: line(2), end: span(2) },
                size: Size { width: length(40.0f32), height: length(30.0f32) },
                ..gpui_defaults()
            });
            let b = h.leaf(None, taffy::style::Style { grid_row: Line { start: span(2), end: GridPlacement::Auto }, ..gpui_defaults() });
            let d = h.leaf(None, taffy::style::Style {
                grid_row: Line { start: line(1), end: line(3) },
                grid_column: Line { start: line(3), end: GridPlacement::Auto },
                ..gpui_defaults()
            });
            let t2 = h.leaf(
                Some(words(&[12.0, 30.0], 3.0, 20.0)),
                taffy::style::Style { margin: Rect { left: length(4.0f32), top: length(0.0f32), right: length(0.0f32), bottom: length(0.0f32) }, ..gpui_defaults() },
            );
            h.node(
                taffy::style::Style {
                    display: Display::Grid,
                    grid_template_columns: cols(&mc),
                    grid_template_rows: rows(&mr),
                    gap: Size { width: length(8.0f32), height: length(4.0f32) },
                    align_content: AlignContent::CENTER,
                    justify_content: AlignContent::END,
                    ..gpui_defaults()
                },
                &[a, b, d, t2],
            )
        });
    }

    // 4. 绝对定位：四边定位、左上定位加自动外边距、百分比定位
    let inner = json!([
        {"style":{"size":[50,20]}},
        {"style":{"position":"absolute","inset":[0,0,0,0]}},
        {"style":{"position":"absolute","inset":[10,20,"auto","auto"],"margin":["auto",0,"auto",0],"size":[60,"auto"]},"children":[{"style":{"size":[30,10]}}]},
        {"style":{"position":"absolute","inset":["10%","25%","auto","auto"],"size":[30,30]}}
    ]);
    let build = |h: &mut Hand| -> NodeId {
        let a = h.leaf(None, taffy::style::Style { size: Size { width: length(50.0f32), height: length(20.0f32) }, ..gpui_defaults() });
        let b = h.leaf(None, taffy::style::Style { position: Position::Absolute, inset: Rect { left: length(0.0f32), top: length(0.0f32), right: length(0.0f32), bottom: length(0.0f32) }, ..gpui_defaults() });
        let inner = h.leaf(None, taffy::style::Style { size: Size { width: length(30.0f32), height: length(10.0f32) }, ..gpui_defaults() });
        let d = h.node(
            taffy::style::Style {
                position: Position::Absolute,
                inset: Rect { left: length(10.0f32), top: length(20.0f32), right: auto(), bottom: auto() },
                margin: Rect { left: auto(), top: length(0.0f32), right: auto(), bottom: length(0.0f32) },
                size: Size { width: length(60.0f32), height: Dimension::auto() },
                ..gpui_defaults()
            },
            &[inner],
        );
        let e = h.leaf(None, taffy::style::Style {
            position: Position::Absolute,
            inset: Rect { left: percent(0.1f32), top: percent(0.25f32), right: auto(), bottom: auto() },
            size: Size { width: length(30.0f32), height: length(30.0f32) },
            ..gpui_defaults()
        });
        let box_style = taffy::style::Style {
            display: Display::Flex,
            flex_direction: Dir::Column,
            size: Size { width: length(200.0f32), height: length(100.0f32) },
            padding: Rect { left: length(4.0f32), top: length(8.0f32), right: length(4.0f32), bottom: length(8.0f32) },
            border: Rect { left: length(2.0f32), top: length(2.0f32), right: length(2.0f32), bottom: length(2.0f32) },
            ..gpui_defaults()
        };
        h.node(box_style, &[a, b, d, e])
    };
    // 直接做根：Taffy 给根上的绝对定位子项用边框盒
    let c = case(json!({"available":[300,200],"root":{"style":{"display":"flex","flex_direction":"column","size":[200,100],"padding":[4,8,4,8],"border":[2,2,2,2]},"children":inner}}));
    both("绝对定位（子项直接挂在根上）", &c, [Avail::Definite(300.0), Avail::Definite(200.0)], build);
    // 挂在一个带内边距的定位容器里：包含块是内边距盒
    let c = case(json!({"available":[300,200],"root":{"children":[{"style":{"display":"flex","flex_direction":"column","size":[200,100],"padding":[4,8,4,8],"border":[2,2,2,2]},"children":inner}]}}));
    let r = both("绝对定位", &c, [Avail::Definite(300.0), Avail::Definite(200.0)], |h| {
        let k = build(h);
        h.node(gpui_defaults(), &[k])
    });
    // 包含块是内边距盒：边框盒去掉边框，从边框内侧的角量起（flexbox.rs:508-516）
    expect("四边定位为 0 的子项填满内边距盒的宽（200 - 2 - 2）", r[3][2], 196.0);
    expect("内边距盒的高（100 - 2 - 2）", r[3][3], 96.0);
    expect("内边距盒从边框内侧算起", r[3][0], 2.0);
    expect("左上定位从边框内侧算起", r[4][0], 12.0);
    expect("百分比定位按内边距盒的宽算：10% 的 196", r[6][0], 2.0 + 19.6);

    // 5. display: none
    let c = case(json!({"available":[300,200],"root":{"style":{"display":"flex"},"children":[
        {"style":{"display":"none","size":[100,50]},"children":[{"style":{"size":[20,20]}}]},
        {"style":{"size":[40,40]}}
    ]}}));
    let r = both("display: none", &c, [Avail::Definite(300.0), Avail::Definite(200.0)], |h| {
        let inner = h.leaf(None, taffy::style::Style { size: Size { width: length(20.0f32), height: length(20.0f32) }, ..gpui_defaults() });
        let a = h.node(taffy::style::Style { display: Display::None, size: Size { width: length(100.0f32), height: length(50.0f32) }, ..gpui_defaults() }, &[inner]);
        let b = h.leaf(None, taffy::style::Style { size: Size { width: length(40.0f32), height: length(40.0f32) }, ..gpui_defaults() });
        h.node(taffy::style::Style { display: Display::Flex, ..gpui_defaults() }, &[a, b])
    });
    expect("隐藏的节点尺寸是 0", r[1][2], 0.0);
    expect("隐藏节点的子节点尺寸也是 0", r[2][3], 0.0);

    // 6. flex 的全部属性
    let c = case(json!({"available":[240,200],"root":{"style":{
        "display":"flex","flex_direction":"row_reverse","flex_wrap":"wrap_reverse","gap":[4,6],"justify_content":"space_around",
        "align_items":"baseline","align_content":"space_between","padding":[2,2,2,2],"border":[1,1,1,1],"overflow":["hidden","scroll"]
      },"children":[
        {"style":{"flex_basis":80,"flex_grow":2,"flex_shrink":0.5,"align_self":"center","min_size":[30,"auto"],"max_size":["60%","auto"]}},
        {"text":{"w":[12,30],"sp":3,"lh":20},"style":{"margin":[4,0,0,0]}},
        {"style":{"size":[20,"auto"]}},
        {"style":{"aspect_ratio":1.5,"size":[40,"auto"]}}
    ]}}));
    both("flex 的全部属性", &c, [Avail::Definite(240.0), Avail::Definite(200.0)], |h| {
        let a = h.leaf(None, taffy::style::Style {
            flex_basis: Dimension::length(80.0f32),
            flex_grow: 2.0,
            flex_shrink: 0.5,
            align_self: Some(AlignItems::CENTER),
            min_size: Size { width: length(30.0f32), height: taffy::style::LengthPercentageAuto::auto() },
            max_size: Size { width: percent(0.6f32), height: taffy::style::LengthPercentageAuto::auto() },
            ..gpui_defaults()
        });
        let b = h.leaf(Some(words(&[12.0, 30.0], 3.0, 20.0)), taffy::style::Style { margin: Rect { left: length(4.0f32), top: length(0.0f32), right: length(0.0f32), bottom: length(0.0f32) }, ..gpui_defaults() });
        let d = h.leaf(None, taffy::style::Style { size: Size { width: length(20.0f32), height: Dimension::auto() }, ..gpui_defaults() });
        let e = h.leaf(None, taffy::style::Style { aspect_ratio: Some(1.5f32), size: Size { width: length(40.0f32), height: Dimension::auto() }, ..gpui_defaults() });
        h.node(
            taffy::style::Style {
                display: Display::Flex,
                flex_direction: Dir::RowReverse,
                flex_wrap: Wrap::WrapReverse,
                gap: Size { width: length(4.0f32), height: length(6.0f32) },
                justify_content: AlignContent::SPACE_AROUND,
                align_items: AlignItems::BASELINE,
                align_content: AlignContent::SPACE_BETWEEN,
                padding: taffy::Rect { left: length(2.0f32), top: length(2.0f32), right: length(2.0f32), bottom: length(2.0f32) },
                border: taffy::Rect { left: length(1.0f32), top: length(1.0f32), right: length(1.0f32), bottom: length(1.0f32) },
                overflow: Point { x: Overflow::Hidden, y: Overflow::Scroll },
                ..gpui_defaults()
            },
            &[a, b, d, e],
        )
    });

    // 7. block 的链：满宽、自动外边距、百分比宽度，可用高度按内容
    let c = case(json!({"available":[400,"max"],"root":{"style":{"size":["100%","auto"],"margin":["auto",0,"auto",0]},"children":[
        {"style":{"size":["50%",20],"margin":[4,8,4,8]}},
        {"children":[{"style":{"size":[100,10],"margin":["auto",0,"auto",0]}}]}
    ]}}));
    let r = both("block 链、自动外边距", &c, [Avail::Definite(400.0), Avail::MaxContent], |h| {
        let a = h.leaf(None, taffy::style::Style {
            size: Size { width: percent(0.5f32), height: length(20.0f32) },
            margin: Rect { left: length(4.0f32), top: length(8.0f32), right: length(4.0f32), bottom: length(8.0f32) },
            ..gpui_defaults()
        });
        let inner = h.leaf(None, taffy::style::Style {
            size: Size { width: length(100.0f32), height: length(10.0f32) },
            margin: Rect { left: auto(), top: length(0.0f32), right: auto(), bottom: length(0.0f32) },
            ..gpui_defaults()
        });
        let b = h.node(gpui_defaults(), &[inner]);
        h.node(
            taffy::style::Style {
                size: Size { width: percent(1.0f32), height: Dimension::auto() },
                margin: Rect { left: auto(), top: length(0.0f32), right: auto(), bottom: length(0.0f32) },
                ..gpui_defaults()
            },
            &[a, b],
        )
    });
    expect("100% 宽的根", r[0][2], 400.0);
    expect("自动外边距把 100 宽的子节点居中", r[3][0], 150.0);

    // 8. 绝对定位的根
    let c = case(json!({"available":[300,200],"root":{"style":{"position":"absolute","inset":[10,20,"auto","auto"],"size":[100,"auto"],"margin":[5,0,0,0]},"children":[
        {"text":{"w":[30],"sp":3,"lh":10}}
    ]}}));
    let r = both("绝对定位的根", &c, [Avail::Definite(300.0), Avail::Definite(200.0)], |h| {
        let a = h.leaf(Some(words(&[30.0], 3.0, 10.0)), gpui_defaults());
        h.node(
            taffy::style::Style {
                position: Position::Absolute,
                inset: Rect { left: length(10.0f32), top: length(20.0f32), right: auto(), bottom: auto() },
                size: Size { width: length(100.0f32), height: Dimension::auto() },
                margin: Rect { left: length(5.0f32), top: length(0.0f32), right: length(0.0f32), bottom: length(0.0f32) },
                ..gpui_defaults()
            },
            &[a],
        )
    });
    expect("根的位置 = 定位 + 外边距", r[0][0], 15.0);
    expect("根的位置 = 定位 + 外边距", r[0][1], 20.0);

    // 9. 最小内容宽度和最大内容宽度：文字不折行
    let c = case(json!({"available":["max",300],"root":{"style":{"display":"flex","flex_direction":"column"},"children":[
        {"text":{"w":[12,30,8],"sp":3,"lh":20}},
        {"text":{"w":[12,30,8],"sp":3,"lh":20},"style":{"padding":[8,8,8,8]}}
    ]}}));
    let r = both("最大内容宽度下文字不折行", &c, [Avail::MaxContent, Avail::Definite(300.0)], |h| {
        let a = h.leaf(Some(words(&[12.0, 30.0, 8.0], 3.0, 20.0)), gpui_defaults());
        let b = h.leaf(Some(words(&[12.0, 30.0, 8.0], 3.0, 20.0)), taffy::style::Style {
            padding: taffy::Rect { left: length(8.0f32), top: length(8.0f32), right: length(8.0f32), bottom: length(8.0f32) },
            ..gpui_defaults()
        });
        h.node(taffy::style::Style { display: Display::Flex, flex_direction: Dir::Column, ..gpui_defaults() }, &[a, b])
    });
    // 第二个文字叶子带内边距 8：56 + 16 = 72；纵向 flex 的子项拉伸到容器的宽 72
    expect("三个词一行加内边距：12 + 3 + 30 + 3 + 8 + 16 = 72", r[1][2], 72.0);
    expect("文字的高度是一行", r[1][3], 20.0);
    expect("内边距加在测量结果外面", r[2][3], 36.0);

    // 10. 文字测量本身
    let m = |known: (Option<f64>, Option<f64>), w: Avail| {
        let (a, b) = crate::text::measure(
            crate::text::In { known_w: known.0, known_h: known.1, avail_w: w },
            &words(&[10.0, 20.0, 30.0], 5.0, 20.0),
        );
        (a, b)
    };
    assert_eq!(m((Some(50.5), Some(9.5)), Avail::Definite(10.0)), (51.0, 10.0), "两个都知道时原样返回（再向上取整）");
    assert_eq!(m((None, None), Avail::MaxContent), (70.0, 20.0), "不限宽：10 + 5 + 20 + 5 + 30 = 70");
    assert_eq!(m((None, None), Avail::Definite(70.0)), (70.0, 20.0), "正好放得下");
    assert_eq!(m((None, None), Avail::Definite(69.5)), (35.0, 40.0), "差 0.5 就折行：第一行 10 + 5 + 20 = 35");
    assert_eq!(m((Some(16.0), None), Avail::Definite(999.0)), (16.0, 60.0), "已知宽度优先：三个词各占一行");
    assert_eq!(m((None, None), Avail::MinContent), (70.0, 20.0), "最小内容宽度也不折行");
    println!("  ok  文字测量");

    // 11. 每条用例都用一棵新树：先后顺序不影响结果
    let a = case(json!({"available":[300,200],"root":{"style":{"display":"flex","flex_wrap":"wrap"},"children":[{"text":{"w":[12,30],"sp":3,"lh":20}},{"style":{"size":[50,20]}}]}}));
    let b = case(json!({"available":["max","max"],"root":{"children":[{"style":{"size":[80,80]},"children":[{"style":{"size":[10,10]}}]}]}}));
    let first = harness(&a);
    harness(&b);
    assert_eq!(first, harness(&a), "先用过别的用例再算，结果应当相同");
    assert_eq!(harness(&b), harness(&b));
    println!("  ok  用例之间互不影响");

    println!("selftest 通过");
}

fn auto() -> taffy::style::LengthPercentageAuto {
    taffy::style::LengthPercentageAuto::auto()
}
