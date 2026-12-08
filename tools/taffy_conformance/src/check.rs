//! `check`：生成一批用例，Taffy 和 chicle 各算一遍，统计一致的占比。
//!
//! 一致只看位置和尺寸。按生成类别、按用例的特征（有没有 grid 容器、有没有百分比……）
//! 分别统计“含这个特征的用例里有多少全部节点一致”；不一致的节点再按种类和字段计数，
//! 给初步的归类线索。确认原因靠 `cluster`（缩小后按结构归类）。

use crate::diff::{diff, NodeDiff};
use crate::gen::{GenOpts, Generator};
use crate::model::{Avail, Case, Display, Node, Val};
use crate::runner::Runner;
use crate::taffy_run::{self, Out};
use serde_json::json;
use std::collections::BTreeMap;
use std::io::Write;
use std::path::PathBuf;

#[derive(Clone, Debug)]
pub struct CheckOpts {
    pub seed: u64,
    pub from: u64,
    pub count: u64,
    pub gen: GenOpts,
    /// 把不一致的用例（带两边的后果）写到这个文件，供 `cluster`、`minimize` 用
    pub out: Option<PathBuf>,
    /// 结果（位置或者尺寸）里最大的差不超过这个数的算“微小差异”
    pub tiny: f64,
}

#[derive(Default)]
pub struct Summary {
    pub total: u64,
    /// 位置和尺寸全部一致
    pub geometry_ok: u64,
    /// 位置和尺寸一致、只有内容尺寸不同
    pub content_only: u64,
    /// 不一致，但差都很小（数值精度一类的差别）
    pub tiny: u64,
    pub taffy_failed: u64,
    pub runner_failed: u64,
    /// 类别名 → （用例数，一致的用例数）
    pub by_family: BTreeMap<String, (u64, u64)>,
    /// 特征 → （含这个特征的用例数，其中一致的）
    pub by_feature: BTreeMap<&'static str, (u64, u64)>,
    /// 不一致的节点：种类和字段 → 出现的用例数
    pub node_kinds: BTreeMap<String, u64>,
    /// 节点数分桶 → （用例数，一致的用例数）
    pub by_nodes: BTreeMap<usize, (u64, u64)>,
}

fn has_pct<const N: usize>(o: Option<&[Val; N]>) -> bool {
    o.is_some_and(|a| a.iter().any(|v| matches!(v, Val::Pct(_))))
}

fn nonzero<const N: usize>(o: Option<&[Val; N]>) -> bool {
    o.is_some_and(|a| a.iter().any(|v| !matches!(v, Val::Auto) && *v != Val::Px(0.0)))
}

/// 用例具备的特征
fn features(case: &Case) -> Vec<&'static str> {
    let mut has_pct_size = false;
    let mut has_pct_pad = false;
    let mut has_pct_margin = false;
    let mut f: Vec<&'static str> = Vec::new();
    let mut walk = |n: &Node| {
        let s = &n.style;
        if !n.children.is_empty() {
            match n.display() {
                Display::Block => f.push("block 容器"),
                Display::Flex => f.push("flex 容器"),
                Display::Grid => f.push("grid 容器"),
                Display::None => f.push("display none 容器"),
            }
        }
        if s.display == Some(Display::None) {
            f.push("display none");
        }
        if s.position == Some(crate::model::Position::Absolute) {
            f.push("绝对定位节点");
        }
        if s.flex_wrap.is_some() {
            f.push("flex 换行");
        }
        if s.flex_grow.is_some() || s.flex_shrink.is_some() || s.flex_basis.is_some() {
            f.push("flex 伸缩");
        }
        if s.grid_row.is_some() || s.grid_col.is_some() {
            f.push("grid 显式定位");
        }
        if s.overflow.is_some() {
            f.push("overflow");
        }
        if s.aspect_ratio.is_some() {
            f.push("宽高比");
        }
        if s.align_content.is_some() {
            f.push("align_content");
        }
        if s.align_items.is_some() || s.align_self.is_some() {
            f.push("align_items / align_self");
        }
        if s.justify_content.is_some() {
            f.push("justify_content");
        }
        if n.text.is_some() {
            f.push("文字叶子");
        }
        if s.border.is_some() {
            f.push("边框");
        }
        if has_pct(s.size.as_ref()) || has_pct(s.min_size.as_ref()) || has_pct(s.max_size.as_ref()) || matches!(s.flex_basis, Some(Val::Pct(_))) {
            has_pct_size = true;
        }
        if has_pct(s.padding.as_ref()) || has_pct(s.gap.as_ref()) || has_pct(s.border.as_ref()) {
            has_pct_pad = true;
        }
        if has_pct(s.margin.as_ref()) || has_pct(s.inset.as_ref()) {
            has_pct_margin = true;
        }
        if s.margin.is_some_and(|m| m.contains(&Val::Auto)) {
            f.push("自动外边距");
        }
        if s.min_size.is_some() || s.max_size.is_some() {
            f.push("min/max 尺寸");
        }
        if nonzero(s.padding.as_ref()) {
            f.push("内边距");
        }
        if nonzero(s.gap.as_ref()) {
            f.push("间距");
        }
        if nonzero(s.margin.as_ref()) {
            f.push("外边距");
        }
        if nonzero(s.inset.as_ref()) {
            f.push("定位 inset");
        }
    };
    case.root.walk(&mut |n, _| walk(n));
    if has_pct_size {
        f.push("百分比尺寸 / 上下限");
    }
    if has_pct_pad {
        f.push("百分比内边距 / 间距");
    }
    if has_pct_margin {
        f.push("百分比外边距 / 定位");
    }
    let [w, h] = case.available;
    if matches!((w, h), (Avail::Definite(_), Avail::Definite(_))) {
        f.push("可用空间都确定");
    }
    if matches!(w, Avail::MaxContent) || matches!(h, Avail::MaxContent) {
        f.push("最大内容宽度 / 高度");
    }
    if matches!(w, Avail::MinContent) || matches!(h, Avail::MinContent) {
        f.push("最小内容宽度 / 高度");
    }
    f
}

/// 一批用例的编号和生成参数。
pub fn make_records(opts: &CheckOpts) -> Vec<(String, &'static str, Case)> {
    (opts.from..opts.from + opts.count)
        .map(|i| {
            let mut g = Generator::new(opts.seed, i, &opts.gen);
            let (case, family) = g.case();
            (format!("s{}-{}", opts.seed, i), family, case)
        })
        .collect()
}

fn geometry_only(diffs: &[NodeDiff]) -> Vec<&NodeDiff> {
    diffs.iter().filter(|d| !d.geometry.is_empty()).collect()
}

pub fn check(runner: &Runner, opts: &CheckOpts) -> Summary {
    let records = make_records(opts);
    let cases: Vec<&Case> = records.iter().map(|r| &r.2).collect();
    let expected: Vec<Option<Vec<Out>>> = cases.iter().map(|c| taffy_run::run(c)).collect();
    let actual = runner.batch(&cases);
    let mut out_file = opts.out.as_ref().and_then(|p| std::fs::File::create(p).ok().map(|f| std::io::BufWriter::new(f)));
    let mut s = Summary::default();
    for ((id, family, case), (e, a)) in records.iter().zip(expected.iter().zip(&actual)) {
        s.total += 1;
        let fam = s.by_family.entry(family.to_string()).or_insert((0, 0));
        fam.0 += 1;
        let bucket = s.by_nodes.entry(case.root.count().clamp(1, 30) / 5).or_insert((0, 0));
        bucket.0 += 1;
        // 每个特征每条用例只记一次
        let mut feats = features(case);
        feats.sort_unstable();
        feats.dedup();
        for feat in &feats {
            s.by_feature.entry(feat).or_insert((0, 0)).0 += 1;
        }
        let mut mark = |ok: bool| {
            if ok {
                fam.1 += 1;
                bucket.1 += 1;
                for feat in &feats {
                    s.by_feature.entry(feat).or_insert((0, 0)).1 += 1;
                }
            }
        };
        let (e, a) = match (e, a) {
            (Some(e), Ok(a)) => (e, a),
            (None, _) => {
                s.taffy_failed += 1;
                if let Some(f) = out_file.as_mut() {
                    let _ = writeln!(f, "{}", json!({ "id": id, "f": family, "c": case, "error": "taffy" }));
                }
                continue;
            }
            (Some(_), Err(err)) => {
                s.runner_failed += 1;
                if let Some(f) = out_file.as_mut() {
                    let _ = writeln!(f, "{}", json!({ "id": id, "f": family, "c": case, "error": format!("chicle: {err}") }));
                }
                continue;
            }
        };
        let diffs = diff(e, a);
        if diffs.is_empty() {
            s.geometry_ok += 1;
            mark(true);
            continue;
        }
        let geo = geometry_only(&diffs);
        if geo.is_empty() {
            s.content_only += 1;
            mark(true);
            continue;
        }
        if crate::diff::max_delta(e, a) <= opts.tiny {
            s.tiny += 1;
        }
        let mut kinds: Vec<String> = Vec::new();
        case.root.walk(&mut |n, idx| {
            if let Some(d) = geo.iter().find(|d| d.node == idx) {
                let k = format!("{} {}", crate::report::kind(n), d.geometry.join(","));
                if !kinds.contains(&k) {
                    kinds.push(k)
                }
            }
        });
        for k in kinds {
            *s.node_kinds.entry(k).or_insert(0) += 1;
        }
        if let Some(f) = out_file.as_mut() {
            let d: Vec<serde_json::Value> = geo.iter().map(|d| json!([d.node, d.geometry.join(",")])).collect();
            let _ = writeln!(f, "{}", json!({ "id": id, "f": family, "c": case, "e": taffy_run::round_all(e), "a": a, "d": d }));
        }
    }
    s
}

fn pct(n: u64, d: u64) -> String {
    if d == 0 {
        return "-".into();
    }
    format!("{:.1}%", 100.0 * n as f64 / d as f64)
}

pub fn print_summary(s: &Summary, title: &str) {
    println!("{title}");
    println!(
        "  用例 {} 条：位置和尺寸全部一致 {} 条（{}）；只有内容尺寸不同 {} 条；不一致但差 ≤ 0.05 的 {} 条；Taffy 出错 {} 条；运行器出错 {} 条",
        s.total,
        s.geometry_ok,
        pct(s.geometry_ok, s.total),
        s.content_only,
        s.tiny,
        s.taffy_failed,
        s.runner_failed
    );
    println!("  按生成类别（用例数，其中一致）：");
    for (k, (n, ok)) in &s.by_family {
        println!("    {k:<12} {n:>6}  {} {}", ok, pct(*ok, *n));
    }
    println!("  按节点数（每 5 个一档）：");
    for (k, (n, ok)) in &s.by_nodes {
        println!("    {}–{}   {n:>6}  {} {}", k * 5 + 1, k * 5 + 5, ok, pct(*ok, *n));
    }
    println!("  按特征（含这个特征的用例数，其中全部一致）：");
    let mut feats: Vec<_> = s.by_feature.iter().collect();
    feats.sort_by(|a, b| b.1 .0.cmp(&a.1 .0));
    for (k, (n, ok)) in feats {
        println!("    {k:<24} {n:>6}  {} {}", ok, pct(*ok, *n));
    }
    println!("  不一致的节点（种类 字段 → 用例数）：");
    let mut kinds: Vec<_> = s.node_kinds.iter().collect();
    kinds.sort_by(|a, b| b.1.cmp(a.1));
    for (k, n) in kinds.iter().take(40) {
        println!("    {n:>6}  {k}");
    }
}
