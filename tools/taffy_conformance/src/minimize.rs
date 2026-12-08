//! 把一条不一致的用例缩小：删子树、拆掉中间层、去掉文字、把样式字段恢复成缺省值、
//! 把数值改小，只要目标节点（按编号）的位置或者尺寸仍然和 Taffy 不一致就保留。
//!
//! 每一轮把所有候选各自试一遍（一批交给运行器），再把保留下来的候选从前往后依次
//! 叠加成一串，一次算完，取叠加后仍然不一致的最长一串。候选互相独立时一轮就到位。

use crate::diff::near;
use crate::model::{Avail, Case, Display, Node, Placement, Style, Text, Val};
use crate::runner::Runner;
use crate::taffy_run::{self, Out};
use std::collections::HashSet;

/// 带着固定编号的用例树：编号按先序分配，缩小过程中不变。
#[derive(Clone, Debug)]
pub struct MNode {
    pub uid: u64,
    pub text: Option<Text>,
    pub style: Style,
    pub children: Vec<MNode>,
}

#[derive(Clone, Debug)]
pub struct MinCase {
    pub available: [Avail; 2],
    pub root: MNode,
}

/// 目标：编号为 `uid` 的节点，这些字段（0–3：x、y、w、h）必须继续和 Taffy 不一致。
#[derive(Clone, Debug)]
pub struct Target {
    pub uid: u64,
    pub fields: Vec<usize>,
}

/// 数值的种类，决定缩小的时候换成什么。
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Kind {
    Px,
    Pct,
    /// flex_grow、flex_shrink、宽高比
    Num,
    /// 网格模板的轨道数、跨的格数
    Count,
    /// 网格线的编号
    Line,
    Word,
    /// 词间距
    Space,
    LineHeight,
}

impl MNode {
    pub fn from(node: &Node, next: &mut u64) -> Self {
        let uid = *next;
        *next += 1;
        MNode { uid, text: node.text.clone(), style: node.style.clone(), children: node.children.iter().map(|c| MNode::from(c, next)).collect() }
    }

    pub fn to(&self) -> Node {
        Node { text: self.text.clone(), style: self.style.clone(), children: self.children.iter().map(MNode::to).collect() }
    }

    pub fn count(&self) -> usize {
        1 + self.children.iter().map(MNode::count).sum::<usize>()
    }

    /// 先序遍历的编号。
    pub fn index_of(&self, uid: u64) -> Option<usize> {
        fn go(n: &MNode, uid: u64, i: &mut usize) -> Option<usize> {
            let here = *i;
            *i += 1;
            if n.uid == uid {
                return Some(here);
            }
            n.children.iter().find_map(|c| go(c, uid, i))
        }
        go(self, uid, &mut 0)
    }

    pub fn get(&self, uid: u64) -> Option<&MNode> {
        if self.uid == uid {
            return Some(self);
        }
        self.children.iter().find_map(|c| c.get(uid))
    }

    pub fn get_mut(&mut self, uid: u64) -> Option<&mut MNode> {
        if self.uid == uid {
            return Some(self);
        }
        self.children.iter_mut().find_map(|c| c.get_mut(uid))
    }

    /// `uid` 和它所有祖先的编号。
    pub fn path_to(&self, uid: u64) -> Option<HashSet<u64>> {
        if self.uid == uid {
            return Some(HashSet::from([uid]));
        }
        self.children.iter().find_map(|c| c.path_to(uid)).map(|mut p| {
            p.insert(self.uid);
            p
        })
    }

    /// 先序列出全部节点的编号。
    pub fn uids(&self) -> Vec<u64> {
        let mut v = Vec::new();
        fn go(n: &MNode, v: &mut Vec<u64>) {
            v.push(n.uid);
            for c in &n.children {
                go(c, v)
            }
        }
        go(self, &mut v);
        v
    }

    /// 把 `uid` 这个节点换成它的子节点。
    fn unlink(&mut self, uid: u64) {
        if let Some(i) = self.children.iter().position(|c| c.uid == uid) {
            let kids = std::mem::take(&mut self.children[i].children);
            self.children.splice(i..=i, kids);
            return;
        }
        for c in self.children.iter_mut() {
            c.unlink(uid)
        }
    }

    /// 删掉 `uid` 这个节点和它的子树。
    fn drop(&mut self, uid: u64) {
        if let Some(i) = self.children.iter().position(|c| c.uid == uid) {
            self.children.remove(i);
            return;
        }
        for c in self.children.iter_mut() {
            c.drop(uid)
        }
    }

    /// 遍历这个节点上所有的数值：样式里的像素和比例（路径像 `size[0]`、`margin[2]`）、
    /// flex 的系数、网格的轨道数和定位、文字的词宽、词间距和行高。
    pub fn visit_values(&mut self, f: &mut impl FnMut(&str, &mut f64, Kind)) {
        macro_rules! vals {
            ($path:literal, $slot:ident, $kind:expr) => {
                if let Some(a) = self.style.$slot.as_mut() {
                    for (i, v) in a.iter_mut().enumerate() {
                        match v {
                            Val::Px(x) => {
                                if $kind == Kind::Px {
                                    f(&format!(concat!($path, "[{}]"), i), x, Kind::Px)
                                }
                            }
                            Val::Pct(x) => {
                                if $kind == Kind::Pct {
                                    f(&format!(concat!($path, "[{}]"), i), x, Kind::Pct)
                                }
                            }
                            Val::Auto => {}
                        }
                    }
                }
            };
        }
        // 先像素后比例：同一轮里每个数值只出一个候选
        vals!("inset", inset, Kind::Px);
        vals!("size", size, Kind::Px);
        vals!("min_size", min_size, Kind::Px);
        vals!("max_size", max_size, Kind::Px);
        vals!("margin", margin, Kind::Px);
        vals!("padding", padding, Kind::Px);
        vals!("border", border, Kind::Px);
        vals!("gap", gap, Kind::Px);
        let basis_kind = match self.style.flex_basis {
            Some(Val::Px(_)) => Some(Kind::Px),
            Some(Val::Pct(_)) => Some(Kind::Pct),
            _ => None,
        };
        if let (Some(kind), Some(Val::Px(x) | Val::Pct(x))) = (basis_kind, self.style.flex_basis.as_mut()) {
            f("flex_basis", x, kind);
        }
        vals!("inset", inset, Kind::Pct);
        vals!("size", size, Kind::Pct);
        vals!("min_size", min_size, Kind::Pct);
        vals!("max_size", max_size, Kind::Pct);
        vals!("margin", margin, Kind::Pct);
        vals!("padding", padding, Kind::Pct);
        vals!("border", border, Kind::Pct);
        vals!("gap", gap, Kind::Pct);
        if let Some(x) = self.style.flex_grow.as_mut() {
            f("flex_grow", x, Kind::Num);
        }
        if let Some(x) = self.style.flex_shrink.as_mut() {
            f("flex_shrink", x, Kind::Num);
        }
        if let Some(x) = self.style.aspect_ratio.as_mut() {
            f("aspect_ratio", x, Kind::Num);
        }
        // 整数的字段借一个 f64 出去，写回时再转回去
        if let Some(n) = self.style.grid_cols.as_mut().map(|t| &mut t.n) {
            int_value("grid_cols.n", Kind::Count, &mut |v| swap_u16(n, v), f);
        }
        if let Some(n) = self.style.grid_rows.as_mut().map(|t| &mut t.n) {
            int_value("grid_rows.n", Kind::Count, &mut |v| swap_u16(n, v), f);
        }
        if let Some(p) = self.style.grid_col.as_mut() {
            int_value("grid_col.start", Kind::Line, &mut |v| swap_i(&mut p.start, v), f);
            int_value("grid_col.end", Kind::Line, &mut |v| swap_i(&mut p.end, v), f);
            int_value("grid_col.span", Kind::Count, &mut |v| swap_u(&mut p.span, v), f);
        }
        if let Some(p) = self.style.grid_row.as_mut() {
            int_value("grid_row.start", Kind::Line, &mut |v| swap_i(&mut p.start, v), f);
            int_value("grid_row.end", Kind::Line, &mut |v| swap_i(&mut p.end, v), f);
            int_value("grid_row.span", Kind::Count, &mut |v| swap_u(&mut p.span, v), f);
        }
        if let Some(t) = self.text.as_mut() {
            for (i, w) in t.w.iter_mut().enumerate() {
                f(&format!("text.w[{i}]"), w, Kind::Word);
            }
            f("text.sp", &mut t.sp, Kind::Space);
            f("text.lh", &mut t.lh, Kind::LineHeight);
        }
    }

    pub fn values(&self) -> Vec<(String, f64, Kind)> {
        let mut out = Vec::new();
        self.clone().visit_values(&mut |path, v, kind| out.push((path.to_string(), *v, kind)));
        out
    }

    pub fn set_value(&mut self, path: &str, value: f64) {
        self.visit_values(&mut |p, v, _| {
            if p == path {
                *v = value;
            }
        });
    }
}

/// 缩小数值时的下一个候选（只会变小或者变整）。
fn next_value(kind: Kind, v: f64) -> Option<f64> {
    match kind {
        Kind::Px => (v > 1.0).then(|| (v / 2.0).round().max(1.0)),
        Kind::Pct => Some(if v != 0.5 { 0.5 } else if v != 0.25 { 0.25 } else { 0.1 }).filter(|n| *n != v),
        Kind::Num => (v != 1.0).then_some(1.0),
        Kind::Count => (v > 1.0).then_some(v - 1.0),
        Kind::Line => (v != 1.0).then_some(1.0),
        Kind::Word => (v > 4.0).then_some(4.0),
        Kind::Space => (v != 2.0).then_some(2.0),
        Kind::LineHeight => (v > 14.0).then_some(14.0),
    }
}

/// 一个整数（u16、i16）的 Option 字段借一个 f64 出去，写回时再转回去。
fn swap_u16(slot: &mut u16, v: Option<f64>) -> f64 {
    match v {
        Some(v) => {
            *slot = v.max(0.0).round() as u16;
            0.0
        }
        None => f64::from(*slot),
    }
}

fn swap_u(slot: &mut Option<u16>, v: Option<f64>) -> f64 {
    match v {
        Some(v) => {
            *slot = Some(v.max(0.0).round() as u16);
            0.0
        }
        None => slot.map_or(0.0, |t| t as f64),
    }
}

fn swap_i(slot: &mut Option<i16>, v: Option<f64>) -> f64 {
    match v {
        Some(v) => {
            *slot = Some(v.max(0.0).round() as i16);
            0.0
        }
        None => slot.map_or(0.0, |t| t as f64),
    }
}

fn int_value(path: &str, kind: Kind, slot: &mut impl FnMut(Option<f64>) -> f64, f: &mut impl FnMut(&str, &mut f64, Kind)) {
    let mut v = slot(None);
    f(path, &mut v, kind);
    slot(Some(v));
}

impl MinCase {
    pub fn from_case(case: &Case) -> Self {
        MinCase { available: case.available, root: MNode::from(&case.root, &mut 0) }
    }

    pub fn to_case(&self) -> Case {
        Case { available: self.available, root: self.root.to() }
    }
}

/// 一处修改：改树，也可以改可用空间。
pub type Edit = Box<dyn Fn(&mut MNode, &mut [Avail; 2])>;

pub struct Candidate {
    pub edit: Edit,
}

type CandidateGen = fn(&MinCase, &Target) -> Vec<Candidate>;

pub struct Shrinker<'a> {
    runner: &'a Runner,
}

/// 没法继续缩小的原因
#[derive(Debug)]
pub enum ShrinkError {
    /// Taffy 对这条用例出了 panic
    Taffy,
    /// 原来的用例里目标节点就不不一致
    NotMismatch,
}

type Eval = (Vec<Out>, Vec<Out>);

impl<'a> Shrinker<'a> {
    pub fn new(runner: &'a Runner) -> Self {
        Shrinker { runner }
    }

    /// 一批用例各自的 Taffy 和 chicle 结果；有一边算不出来时是 `None`。
    pub fn eval_batch(&self, cases: &[MinCase]) -> Vec<Option<Eval>> {
        let owned: Vec<Case> = cases.iter().map(MinCase::to_case).collect();
        let taffy: Vec<Option<Vec<Out>>> = owned.iter().map(taffy_run::run).collect();
        let refs: Vec<&Case> = owned.iter().collect();
        let chicle = self.runner.batch(&refs);
        taffy.into_iter().zip(chicle).map(|(e, a)| match (e, a) { (Some(e), Ok(a)) => Some((e, a)), _ => None }).collect()
    }

    fn preserves(&self, case: &MinCase, target: &Target, e: &[Out], a: &[Out]) -> bool {
        let Some(idx) = case.root.index_of(target.uid) else { return false };
        if e.len() != a.len() || idx >= e.len() {
            return false;
        }
        target.fields.iter().all(|k| !near(e[idx][*k], a[idx][*k]))
    }

    fn ok(&self, case: &MinCase, target: &Target, eval: &Option<Eval>) -> bool {
        match eval {
            Some((e, a)) => self.preserves(case, target, e, a),
            None => false,
        }
    }

    /// 缩小 `case`，返回最后的 Taffy 和 chicle 结果。
    pub fn shrink(&self, case: &mut MinCase, target: &Target) -> Result<Eval, ShrinkError> {
        let Some(first) = self.eval_batch(std::slice::from_ref(case)).remove(0) else {
            return Err(ShrinkError::Taffy);
        };
        if !self.preserves(case, target, &first.0, &first.1) {
            return Err(ShrinkError::NotMismatch);
        }
        for _ in 0..4 {
            let before = format!("{case:?}");
            self.reduce(case, target, drop_candidates);
            self.reduce(case, target, unlink_candidates);
            self.reduce(case, target, untext_candidates);
            self.reduce(case, target, style_candidates);
            self.reduce(case, target, number_candidates);
            self.reduce(case, target, available_candidates);
            if format!("{case:?}") == before {
                break;
            }
        }
        self.eval_batch(std::slice::from_ref(case)).remove(0).ok_or(ShrinkError::Taffy)
    }

    /// 一轮缩小：各个候选单独试，再把保留的候选依次叠加成一串一起试。
    fn reduce(&self, case: &mut MinCase, target: &Target, gen: CandidateGen) {
        for _ in 0..64 {
            let candidates = gen(case, target);
            if candidates.is_empty() {
                return;
            }
            let apply = |edit: &Edit, base: &MinCase| {
                let mut t = base.clone();
                edit(&mut t.root, &mut t.available);
                t
            };
            let singles: Vec<MinCase> = candidates.iter().map(|c| apply(&c.edit, case)).collect();
            let results = self.eval_batch(&singles);
            let kept: Vec<usize> = (0..candidates.len()).filter(|i| self.ok(case, target, &results[*i])).collect();
            if kept.is_empty() {
                return;
            }
            // 叠加：第 k 个是依次应用前 k 个保留下来的候选
            let mut ladder = Vec::new();
            let mut t = case.clone();
            for k in &kept {
                t = apply(&candidates[*k].edit, &t);
                ladder.push(t.clone());
            }
            let results = self.eval_batch(&ladder);
            let best = (1..=ladder.len()).rev().find(|k| self.ok(case, target, &results[k - 1]));
            match best {
                Some(k) if format!("{:?}", ladder[k - 1]) != format!("{case:?}") => *case = ladder[k - 1].clone(),
                _ => return,
            }
        }
    }
}

// ---- 候选 -------------------------------------------------------------------------

fn drop_candidates(case: &MinCase, target: &Target) -> Vec<Candidate> {
    let Some(path) = case.root.path_to(target.uid) else { return vec![] };
    // 目标和它的祖先之外的节点都能删
    let mut uids = case.root.uids();
    uids.retain(|uid| !path.contains(uid));
    uids.into_iter().map(|uid| Candidate { edit: Box::new(move |root, _| root.drop(uid)) }).collect()
}

fn unlink_candidates(case: &MinCase, target: &Target) -> Vec<Candidate> {
    case.root
        .uids()
        .into_iter()
        .filter(|uid| *uid != case.root.uid && *uid != target.uid)
        .filter(|uid| case.root.get(*uid).is_some_and(|n| !n.children.is_empty()))
        .map(|uid| Candidate { edit: Box::new(move |root, _| root.unlink(uid)) })
        .collect()
}

fn untext_candidates(case: &MinCase, _target: &Target) -> Vec<Candidate> {
    let mut out = Vec::new();
    for uid in case.root.uids() {
        let Some(node) = case.root.get(uid) else { continue };
        if node.text.is_none() {
            continue;
        }
        out.push(Candidate { edit: Box::new(move |root, _| {
            if let Some(node) = root.get_mut(uid) {
                node.text = None
            }
        }) });
        if node.text.as_ref().is_some_and(|t| t.w.len() > 1) {
            out.push(Candidate { edit: Box::new(move |root, _| {
                if let Some(t) = root.get_mut(uid).and_then(|n| n.text.as_mut()) {
                    t.w.truncate(1)
                }
            }) });
        }
    }
    out
}

/// 样式的每个字段：名字和恢复成缺省值的写法。
const STYLE_FIELDS: &[(&str, fn(&mut Style))] = &[
    ("display", |s| s.display = None),
    ("position", |s| s.position = None),
    ("inset", |s| s.inset = None),
    ("size", |s| s.size = None),
    ("min_size", |s| s.min_size = None),
    ("max_size", |s| s.max_size = None),
    ("margin", |s| s.margin = None),
    ("padding", |s| s.padding = None),
    ("border", |s| s.border = None),
    ("gap", |s| s.gap = None),
    ("overflow", |s| s.overflow = None),
    ("aspect_ratio", |s| s.aspect_ratio = None),
    ("align_items", |s| s.align_items = None),
    ("align_self", |s| s.align_self = None),
    ("align_content", |s| s.align_content = None),
    ("justify_content", |s| s.justify_content = None),
    ("flex_direction", |s| s.flex_direction = None),
    ("flex_wrap", |s| s.flex_wrap = None),
    ("flex_basis", |s| s.flex_basis = None),
    ("flex_grow", |s| s.flex_grow = None),
    ("flex_shrink", |s| s.flex_shrink = None),
    ("grid_rows", |s| s.grid_rows = None),
    ("grid_cols", |s| s.grid_cols = None),
    ("grid_row", |s| s.grid_row = None),
    ("grid_col", |s| s.grid_col = None),
];

fn style_candidates(case: &MinCase, _target: &Target) -> Vec<Candidate> {
    let mut out = Vec::new();
    for uid in case.root.uids() {
        let Some(node) = case.root.get(uid) else { continue };
        for (name, clear) in STYLE_FIELDS {
            let before = serde_json::to_string(&node.style).expect("style");
            if before.contains(&format!("\"{name}\"")) {
                out.push(Candidate { edit: Box::new(move |root, _| {
                    if let Some(node) = root.get_mut(uid) {
                        clear(&mut node.style)
                    }
                }) });
            }
        }
    }
    out
}

fn number_candidates(case: &MinCase, _target: &Target) -> Vec<Candidate> {
    let mut out = Vec::new();
    for uid in case.root.uids() {
        let Some(node) = case.root.get(uid) else { continue };
        for (path, value, kind) in node.values() {
            if let Some(next) = next_value(kind, value) {
                out.push(Candidate { edit: Box::new(move |root, _| {
                    if let Some(node) = root.get_mut(uid) {
                        node.set_value(&path, next)
                    }
                }) });
            }
        }
    }
    out
}

/// 可用空间：确定的长度减半到 100，再换成最大内容宽度。
fn next_avail(a: Avail) -> Option<Avail> {
    match a {
        Avail::Definite(v) if v > 100.0 => Some(Avail::Definite(((v / 2.0).round() / 100.0).ceil() * 100.0)),
        Avail::Definite(_) | Avail::MinContent => Some(Avail::MaxContent),
        Avail::MaxContent => None,
    }
}

fn available_candidates(case: &MinCase, _target: &Target) -> Vec<Candidate> {
    (0..2)
        .filter_map(|axis| next_avail(case.available[axis]).map(|next| (axis, next)))
        .map(|(axis, next)| Candidate { edit: Box::new(move |_, available| available[axis] = next) })
        .collect()
}

// ---- 归类 -------------------------------------------------------------------------

/// 用例的结构签名：每个节点的种类和写了哪些样式（只区分像素、比例和枚举名，不看数值），
/// 加上目标节点的编号和不一致的字段。结构相同的缩小结果算同一类。
pub fn signature(case: &Case, target: usize, fields: &[usize]) -> String {
    fn node(n: &Node) -> String {
        use crate::model::{ContentAlign, GridMin, Overflow, Position};
        let vals = |o: Option<&[Val]>| {
            o.map(|a| a.iter().map(|v| match v { Val::Auto => "a".to_string(), Val::Px(_) => "p".to_string(), Val::Pct(_) => "%".to_string() }).collect::<Vec<_>>().join(""))
                .unwrap_or_default()
        };
        let mut f: Vec<String> = Vec::new();
        let s = &n.style;
        if s.position == Some(Position::Absolute) {
            f.push(format!("in={}", vals(s.inset.as_ref().map(|a| &a[..]))));
        }
        let pairs: [(&str, Option<&[Val]>); 7] = [
            ("sz", s.size.as_ref().map(|a| &a[..])),
            ("min", s.min_size.as_ref().map(|a| &a[..])),
            ("max", s.max_size.as_ref().map(|a| &a[..])),
            ("mg", s.margin.as_ref().map(|a| &a[..])),
            ("pd", s.padding.as_ref().map(|a| &a[..])),
            ("bd", s.border.as_ref().map(|a| &a[..])),
            ("gap", s.gap.as_ref().map(|a| &a[..])),
        ];
        for (name, v) in pairs {
            if v.is_some() {
                f.push(format!("{name}={}", vals(v)));
            }
        }
        if let Some(o) = s.overflow {
            let c = |x: Overflow| match x { Overflow::Visible => "v", Overflow::Hidden => "h", Overflow::Scroll => "s" };
            f.push(format!("ov={}{}", c(o[0]), c(o[1])));
        }
        if s.aspect_ratio.is_some() {
            f.push("ar".into());
        }
        let align = |a: Option<crate::model::Align>| a.map(|a| format!("{a:?}").to_lowercase());
        let calign = |a: Option<ContentAlign>| a.map(|a| format!("{a:?}").to_lowercase());
        for (name, v) in [("ai", align(s.align_items)), ("as", align(s.align_self)), ("ac", calign(s.align_content)), ("jc", calign(s.justify_content)), ("fd", s.flex_direction.map(|d| format!("{d:?}").to_lowercase())), ("fw", s.flex_wrap.map(|w| format!("{w:?}").to_lowercase()))] {
            if let Some(v) = v {
                f.push(format!("{name}={v}"));
            }
        }
        if let Some(b) = s.flex_basis {
            f.push(format!("fb={}", vals(Some(std::slice::from_ref(&b)))));
        }
        if s.flex_grow.is_some() {
            f.push("fg".into());
        }
        if s.flex_shrink.is_some() {
            f.push("fs".into());
        }
        let tpl = |t: Option<&crate::model::GridTemplate>| t.map(|t| format!("{}{}", t.n, match t.min { GridMin::Zero => "0", GridMin::MinContent => "m", GridMin::MaxContent => "M" }));
        if let Some(t) = tpl(s.grid_rows.as_ref()) {
            f.push(format!("gr={t}"));
        }
        if let Some(t) = tpl(s.grid_cols.as_ref()) {
            f.push(format!("gc={t}"));
        }
        let place = |p: &Placement| match (p.start, p.end, p.span) {
            (Some(l), None, Some(k)) => format!("{l}+{k}"),
            (None, None, Some(k)) => format!("+{k}"),
            (Some(a), Some(b), _) => format!("{a}-{b}"),
            _ => "?".to_string(),
        };
        if let Some(p) = s.grid_row.as_ref() {
            f.push(format!("grow={}", place(p)));
        }
        if let Some(p) = s.grid_col.as_ref() {
            f.push(format!("gcol={}", place(p)));
        }
        let kind = if n.children.is_empty() {
            if n.text.is_some() { "t" } else { "e" }.to_string()
        } else {
            match n.display() {
                Display::Block => "B".into(),
                Display::Flex => "F".into(),
                Display::Grid => "G".into(),
                Display::None => "N".into(),
            }
        };
        format!("{kind}[{}]{{{}}}", f.join(","), n.children.iter().map(node).collect::<Vec<_>>().join(" "))
    }
    let avails: Vec<String> = case.available.iter().map(|a| match a { Avail::Definite(_) => "d".into(), Avail::MinContent => "m".into(), Avail::MaxContent => "M".into() }).collect();
    format!("av={} {} @{}:{}", avails.join(""), node(&case.root), target, fields.iter().map(|k| crate::diff::FIELDS[*k]).collect::<Vec<_>>().join(""))
}
