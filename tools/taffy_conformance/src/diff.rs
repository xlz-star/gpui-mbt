//! 比较两份布局结果（先序遍历的 `[x, y, w, h, cw, ch]`）。
//!
//! 一致性只看位置和尺寸（`x, y, w, h`），容差 0.01 像素（Taffy 用 f32，chicle 用 f64）。
//! 内容尺寸（`cw, ch`）单独记下，只作参考：GPUI 不读 Taffy 的内容尺寸。

use crate::taffy_run::Out;

/// 位置和尺寸的容差（像素）
pub const TOL: f64 = 0.01;

pub const FIELDS: [&str; 4] = ["x", "y", "w", "h"];
pub const CONTENT_FIELDS: [&str; 2] = ["cw", "ch"];

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct NodeDiff {
    pub node: usize,
    /// 位置和尺寸里不一致的字段
    pub geometry: Vec<&'static str>,
    /// 只有内容尺寸不一致的字段
    pub content: Vec<&'static str>,
}

pub fn near(a: f64, b: f64) -> bool {
    (a - b).abs() <= TOL || (a.is_nan() && b.is_nan())
}

/// 数值差得最多的字段差了多少（像素）。
pub fn max_delta(e: &[Out], a: &[Out]) -> f64 {
    e.iter().zip(a).flat_map(|(e, a)| e.iter().zip(a).take(4).map(|(e, a)| (e - a).abs())).fold(0.0, f64::max)
}

pub fn diff(e: &[Out], a: &[Out]) -> Vec<NodeDiff> {
    let mut out = Vec::new();
    for (i, (e, a)) in e.iter().zip(a).enumerate() {
        let geometry: Vec<_> = (0..4).filter(|k| !near(e[*k], a[*k])).map(|k| FIELDS[k]).collect();
        let content: Vec<_> = (4..6).filter(|k| !near(e[*k], a[*k])).map(|k| CONTENT_FIELDS[k - 4]).collect();
        if !geometry.is_empty() || !content.is_empty() {
            out.push(NodeDiff { node: i, geometry, content })
        }
    }
    out
}

/// 数字写成最多两位小数（`8`、`12.5`、`33.33`）。
pub fn fmt(v: f64) -> String {
    if !v.is_finite() {
        return format!("{v}");
    }
    let r = (v * 100.0).round() / 100.0;
    if r == r.trunc() && r.abs() < 1e15 {
        format!("{}", r as i64)
    } else {
        let s = format!("{r:.2}");
        s.trim_end_matches('0').trim_end_matches('.').to_string()
    }
}
