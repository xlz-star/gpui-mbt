//! 用例的数据模型：一棵布局树（GPUI 能表达的样式）加可用空间。
//!
//! JSON 里只用 GPUI 写得出的样式，缺省值就是 GPUI `Style::default()` 的值
//! （例如 `display` 缺省是 block）。数值的写法：数字是像素，`"50%"` 是相对父节点的
//! 比例（GPUI 的 `relative(0.5)`，Taffy 的 `percent(0.5)`，chicle 的 `DimPercent(0.5)`），
//! `"auto"` 是自动。四条边一律按 `[left, top, right, bottom]`，两个轴按 `[width, height]`。

use serde::de::{self, Deserializer, Visitor};
use serde::ser::Serializer;
use serde::{Deserialize, Serialize};
use std::fmt;

/// 一条轴上的可用空间：确定的长度、最小内容宽度或最大内容宽度。
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Avail {
    Definite(f64),
    MinContent,
    MaxContent,
}

impl Serialize for Avail {
    fn serialize<S: Serializer>(&self, s: S) -> Result<S::Ok, S::Error> {
        match self {
            Avail::Definite(v) => s.serialize_f64(*v),
            Avail::MinContent => s.serialize_str("min"),
            Avail::MaxContent => s.serialize_str("max"),
        }
    }
}

impl<'de> Deserialize<'de> for Avail {
    fn deserialize<D: Deserializer<'de>>(d: D) -> Result<Self, D::Error> {
        struct V;
        impl<'de> Visitor<'de> for V {
            type Value = Avail;
            fn expecting(&self, f: &mut fmt::Formatter) -> fmt::Result {
                f.write_str("a length, \"min\" or \"max\"")
            }
            fn visit_f64<E: de::Error>(self, v: f64) -> Result<Avail, E> {
                Ok(Avail::Definite(v))
            }
            fn visit_i64<E: de::Error>(self, v: i64) -> Result<Avail, E> {
                Ok(Avail::Definite(v as f64))
            }
            fn visit_u64<E: de::Error>(self, v: u64) -> Result<Avail, E> {
                Ok(Avail::Definite(v as f64))
            }
            fn visit_str<E: de::Error>(self, v: &str) -> Result<Avail, E> {
                match v {
                    "min" => Ok(Avail::MinContent),
                    "max" => Ok(Avail::MaxContent),
                    _ => Err(E::custom(format!("unknown available space {v:?}"))),
                }
            }
        }
        d.deserialize_any(V)
    }
}

/// 长度取值：自动、像素、相对父节点的比例。
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Val {
    Auto,
    Px(f64),
    Pct(f64),
}

impl Serialize for Val {
    fn serialize<S: Serializer>(&self, s: S) -> Result<S::Ok, S::Error> {
        match self {
            Val::Auto => s.serialize_str("auto"),
            Val::Px(v) => s.serialize_f64(*v),
            Val::Pct(p) => s.serialize_str(&format!("{:.4}%", p * 100.0)),
        }
    }
}

impl<'de> Deserialize<'de> for Val {
    fn deserialize<D: Deserializer<'de>>(d: D) -> Result<Self, D::Error> {
        struct V;
        impl<'de> Visitor<'de> for V {
            type Value = Val;
            fn expecting(&self, f: &mut fmt::Formatter) -> fmt::Result {
                f.write_str("a length, \"NN%\" or \"auto\"")
            }
            fn visit_f64<E: de::Error>(self, v: f64) -> Result<Val, E> {
                Ok(Val::Px(v))
            }
            fn visit_i64<E: de::Error>(self, v: i64) -> Result<Val, E> {
                Ok(Val::Px(v as f64))
            }
            fn visit_u64<E: de::Error>(self, v: u64) -> Result<Val, E> {
                Ok(Val::Px(v as f64))
            }
            fn visit_str<E: de::Error>(self, v: &str) -> Result<Val, E> {
                if v == "auto" {
                    return Ok(Val::Auto);
                }
                match v.strip_suffix('%').and_then(|n| n.parse::<f64>().ok()) {
                    Some(p) => Ok(Val::Pct(p / 100.0)),
                    None => Err(E::custom(format!("unknown length {v:?}"))),
                }
            }
        }
        d.deserialize_any(V)
    }
}

pub type Axes = [Val; 2];
pub type Rect = [Val; 4];

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Display {
    Block,
    Flex,
    Grid,
    None,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Position {
    Relative,
    Absolute,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Overflow {
    Visible,
    Hidden,
    Scroll,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Align {
    Start,
    End,
    FlexStart,
    FlexEnd,
    Center,
    Baseline,
    Stretch,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ContentAlign {
    Start,
    End,
    FlexStart,
    FlexEnd,
    Center,
    Stretch,
    SpaceBetween,
    SpaceAround,
    SpaceEvenly,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum FlexDirection {
    Row,
    RowReverse,
    Column,
    ColumnReverse,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum FlexWrap {
    NoWrap,
    Wrap,
    WrapReverse,
}

/// GPUI 的网格模板 `repeat(n, minmax(_, _))`：`min` 选中括号里的最小尺寸，
/// 最大尺寸是 `1fr`，或者 `max_content` 形式下的 `max-content`。
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct GridTemplate {
    pub n: u16,
    pub min: GridMin,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum GridMin {
    Zero,
    MinContent,
    MaxContent,
}

/// 网格项的位置：`GridLocation` 的一边。GPUI 把 `Range<GridPlacement>` 的起点和终点
/// 原样交给 Taffy，所以起点和终点各是一个行号或者跨度，`{"span": 2}` 表示只跨两行。
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Placement {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub start: Option<i16>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub end: Option<i16>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub span: Option<u16>,
}

/// GPUI `LayoutStyle` 能表达的样式，字段缺省就是 GPUI 的缺省值。
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Style {
    #[serde(skip_serializing_if = "Option::is_none")]
    pub display: Option<Display>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub position: Option<Position>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub inset: Option<Rect>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub size: Option<Axes>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub min_size: Option<Axes>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub max_size: Option<Axes>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub margin: Option<Rect>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub padding: Option<Rect>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub border: Option<Rect>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub gap: Option<Axes>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub overflow: Option<[Overflow; 2]>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub aspect_ratio: Option<f64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub align_items: Option<Align>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub align_self: Option<Align>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub align_content: Option<ContentAlign>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub justify_content: Option<ContentAlign>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub flex_direction: Option<FlexDirection>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub flex_wrap: Option<FlexWrap>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub flex_basis: Option<Val>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub flex_grow: Option<f64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub flex_shrink: Option<f64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub grid_rows: Option<GridTemplate>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub grid_cols: Option<GridTemplate>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub grid_row: Option<Placement>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub grid_col: Option<Placement>,
}

/// 文字叶子：每个词的宽度、词间距、行高（像素）。测量规则见 `text.rs`。
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Text {
    pub w: Vec<f64>,
    pub sp: f64,
    pub lh: f64,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Node {
    /// 有 `text` 的叶子按 GPUI 文本元素的规则测量；没有子节点也没有 `text` 的节点量出来是 0 x 0。
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub text: Option<Text>,
    #[serde(default, skip_serializing_if = "is_default")]
    pub style: Style,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub children: Vec<Node>,
}

fn is_default<T: Default + PartialEq>(v: &T) -> bool {
    *v == T::default()
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Case {
    pub available: [Avail; 2],
    pub root: Node,
}

/// 一条用例记录：`gen` 的输出、`check` 的输入。`e` 是 Taffy 的结果，`a` 是 chicle 的结果，
/// 都是先序遍历的 `[x, y, w, h, cw, ch]`。
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Record {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub id: Option<String>,
    /// 生成器的类别名
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub f: Option<String>,
    pub c: Case,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub e: Option<Vec<Out>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub a: Option<Vec<Out>>,
}

/// 一个节点的结果：`[x, y, w, h, cw, ch]`。
pub type Out = [f64; 6];

impl Node {
    /// 先序遍历。
    pub fn walk<'a>(&'a self, f: &mut impl FnMut(&'a Node, usize)) {
        fn go<'a>(n: &'a Node, f: &mut impl FnMut(&'a Node, usize), i: &mut usize) {
            f(n, *i);
            *i += 1;
            for c in &n.children {
                go(c, f, i)
            }
        }
        go(self, f, &mut 0)
    }

    pub fn count(&self) -> usize {
        let mut n = 0;
        self.walk(&mut |_, _| n += 1);
        n
    }

    pub fn display(&self) -> Display {
        self.style.display.unwrap_or(Display::Block)
    }

}
