//! 文字叶子的测量：GPUI 文本元素（gpui-pre 0.3.15 `src/elements/text.rs` 的
//! `TextMeasure::measure`，外加 `src/taffy.rs` 的 `snap_measured_size_to_device_pixels`）
//! 的确定性替身。MoonBit 一侧（`vendor/chicle/cmd/taffy_conformance/text.mbt`）是同一段
//! 计算，两边都按 f64 算，运算顺序相同。
//!
//! - 已知的宽度和高度都给了：原样返回。
//! - 折行宽度：已知的宽度，其次是确定的可用宽度；最小内容宽度和最大内容宽度都不限宽，
//!   整段排成一行。
//! - 词逐个放进当前行，放不下就换行；宽度是各行宽度的最大值，高度是行数乘行高。
//! - 两个方向都向上取整到整像素（GPUI 在缩放系数 1 下的做法）。

use crate::model::{Avail, Text};

pub struct In {
    pub known_w: Option<f64>,
    pub known_h: Option<f64>,
    pub avail_w: Avail,
}

pub fn measure(input: In, text: &Text) -> (f64, f64) {
    let In { known_w, known_h, avail_w } = input;
    let wrap = known_w.or(match avail_w {
        Avail::Definite(v) => Some(v),
        Avail::MinContent | Avail::MaxContent => None,
    });
    let mut line = 0.0f64;
    let mut on_line = 0usize;
    let mut rows = 0usize;
    let mut widest = 0.0f64;
    for &w in &text.w {
        if on_line > 0 && wrap.is_some_and(|m| line + text.sp + w > m) {
            widest = widest.max(line);
            rows += 1;
            line = w;
            on_line = 1;
        } else {
            line = if on_line == 0 { w } else { line + text.sp + w };
            on_line += 1;
        }
    }
    if on_line > 0 || rows == 0 {
        widest = widest.max(line);
        rows += 1;
    }
    let width = known_w.unwrap_or(widest.ceil());
    let height = known_h.unwrap_or(rows as f64 * text.lh);
    (width.max(0.0).ceil(), height.max(0.0).ceil())
}
