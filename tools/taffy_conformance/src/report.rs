//! 给人看的报告：一棵用例的每个节点的种类、样式，以及 Taffy 和 chicle 的结果。

use crate::diff::{fmt, near, FIELDS};
use crate::model::{Case, Node};
use crate::taffy_run::Out;

/// 节点的种类：`文字`、`空叶子`、`block`、`flex`、`grid`、`none`，绝对定位的加注。
pub fn kind(n: &Node) -> String {
    use crate::model::Display;
    let mut s = if n.children.is_empty() {
        if n.text.is_some() { "文字".to_string() } else { "空叶子".to_string() }
    } else {
        match n.display() {
            Display::Block => "block".to_string(),
            Display::Flex => "flex".to_string(),
            Display::Grid => "grid".to_string(),
            Display::None => "none".to_string(),
        }
    };
    if n.style.position == Some(crate::model::Position::Absolute) {
        s.push_str("(绝对定位)");
    }
    s
}

fn avails(case: &Case) -> String {
    case.available.iter().map(|a| match a { crate::model::Avail::Definite(v) => fmt(*v), crate::model::Avail::MinContent => "min".into(), crate::model::Avail::MaxContent => "max".into() }).collect::<Vec<_>>().join(" x ")
}

/// 节点的一行说明（不含结果）。
pub fn describe(n: &Node) -> String {
    let mut s = kind(n);
    if let Some(t) = &n.text {
        let widths = t.w.iter().map(|w| fmt(*w)).collect::<Vec<_>>().join(",");
        s.push_str(&format!(" 词宽[{widths}] 词间距 {} 行高 {}", fmt(t.sp), fmt(t.lh)));
    }
    let style = serde_json::to_string(&n.style).expect("style");
    if style != "{}" {
        s.push(' ');
        s.push_str(&style);
    }
    s
}

fn numbers(o: &Out) -> String {
    format!("({},{}) {}x{} 内容 {}x{}", fmt(o[0]), fmt(o[1]), fmt(o[2]), fmt(o[3]), fmt(o[4]), fmt(o[5]))
}

/// 整棵树：每个节点一行，Taffy 的结果，有 chicle 的结果时并列，不一致的字段加 `!!`。
pub fn tree(case: &Case, e: Option<&[Out]>, a: Option<&[Out]>) -> String {
    let mut lines = vec![format!("可用空间 {}", avails(case))];
    case.root.walk(&mut |n, i| {
        let depth = indent_of(case, i);
        let mut line = format!("{}#{} {}", "  ".repeat(depth), i, describe(n));
        match (e.and_then(|e| e.get(i)), a.and_then(|a| a.get(i))) {
            (Some(e), None) => line.push_str(&format!("  →  Taffy {}", numbers(e))),
            (Some(e), Some(a)) => {
                let marks: Vec<&str> = (0..4).filter(|k| !near(e[*k], a[*k])).map(|k| FIELDS[k]).collect();
                line.push_str(&format!("  →  Taffy {}", numbers(e)));
                line.push_str(&format!("\n{}    chicle {}{}", "  ".repeat(depth), numbers(a), if marks.is_empty() { String::new() } else { format!("   !! {}", marks.join(" ")) }));
            }
            (None, _) => {}
        }
        lines.push(line);
    });
    lines.join("\n")
}

/// 第 `index` 个节点（先序）的深度。
fn indent_of(case: &Case, index: usize) -> usize {
    fn find(n: &Node, counter: &mut usize, want: usize, depth: usize) -> Option<usize> {
        let here = *counter;
        *counter += 1;
        if here == want {
            return Some(depth);
        }
        n.children.iter().find_map(|c| find(c, counter, want, depth + 1))
    }
    find(&case.root, &mut 0, index, 0).unwrap_or(0)
}
