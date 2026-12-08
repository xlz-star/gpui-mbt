//! 随机用例生成器：按种子确定，取值贴近真实界面。
//!
//! - 长度 0–400 像素、0.5 的倍数；比例取 0.1、0.25、0.3333、0.5、0.75、1.0 这样的值。
//! - 每棵树 2–25 个节点，最深 5 层；叶子多数是文字（词宽是 0.5 的倍数）。
//! - 容器有 block、flex（行、列、换行）、grid（GPUI 的三种模板写法和显式定位），
//!   还有 `display: none`；子项有普通定位和绝对定位（带定位、不带定位、自动外边距）。
//! - 两类用例：`generic` 是通用的随机树；其余是围绕已知可疑点的小树（百分比尺寸的
//!   叶子、纵向 flex 的列间距、block 里的绝对定位子项、百分比的上下限、自动外边距、
//!   flex 的伸缩、grid 里的百分比），保证少量用例里也一定碰到这些形状。
//!
//! 每条用例的随机数流只由种子和序号决定，`--from`、`--count` 取中间一段时用例不变。

use crate::model::*;
use crate::rng::Rng;

const FRACS: [f64; 11] = [0.1, 0.2, 0.25, 0.3333, 0.4, 0.5, 0.6667, 0.75, 0.8, 0.9, 1.0];
const SIZES: [f64; 22] = [1.0, 2.0, 4.0, 8.0, 12.0, 16.0, 20.0, 24.0, 32.0, 40.0, 48.0, 56.0, 64.0, 80.0, 100.0, 120.0, 150.0, 180.0, 200.0, 240.0, 300.0, 400.0];
const SPACING: [f64; 11] = [1.0, 2.0, 4.0, 6.0, 8.0, 10.0, 12.0, 16.0, 20.0, 24.0, 32.0];
const PADDING: [f64; 9] = [2.0, 4.0, 6.0, 8.0, 10.0, 12.0, 16.0, 20.0, 24.0];
const BORDERS: [f64; 4] = [0.5, 1.0, 1.5, 2.0];
const WIDTHS: [f64; 8] = [240.0, 320.0, 400.0, 480.0, 600.0, 768.0, 800.0, 1024.0];
const HEIGHTS: [f64; 8] = [160.0, 200.0, 240.0, 320.0, 400.0, 480.0, 600.0, 800.0];
const LINE_HEIGHTS: [f64; 6] = [14.0, 16.0, 18.0, 20.0, 22.0, 24.0];
const WORD_SPACES: [f64; 4] = [2.0, 2.5, 3.0, 4.0];
const RATIOS: [f64; 5] = [0.5, 1.0, 1.5, 1.618, 2.0];
const MAX_DEPTH: usize = 5;

/// 容器允许的布局方式
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Mode {
    Flex,
    Block,
    Grid,
}

#[derive(Clone, Debug)]
pub struct GenOpts {
    pub modes: Vec<Mode>,
    /// 抽到“围绕已知可疑点的小树”的百分比
    pub targeted: u32,
    /// 只生成“文字测量探针”：根上放一个文字叶子，宽度定在折行点的边上
    pub probe: bool,
}

impl Default for GenOpts {
    fn default() -> Self {
        GenOpts { modes: vec![Mode::Flex, Mode::Block, Mode::Grid], targeted: 30, probe: false }
    }
}

/// 父节点是什么容器（决定子项可以带哪些样式）
#[derive(Clone, Copy, PartialEq)]
enum Parent {
    Root,
    Flex,
    Block,
    /// 网格，带上模板的列数和行数（没有模板时是 0）
    Grid(u16, u16),
}

pub struct Generator {
    rng: Rng,
    modes: Vec<Mode>,
    targeted: u32,
    probe: bool,
}

impl Generator {
    pub fn new(seed: u64, index: u64, opts: &GenOpts) -> Self {
        let key = seed.wrapping_mul(0x9E3779B97F4A7C15) ^ index.wrapping_add(1).wrapping_mul(0xC2B2AE3D27D4EB4F);
        Generator { rng: Rng::new(key), modes: opts.modes.clone(), targeted: opts.targeted, probe: opts.probe }
    }

    /// 生成一条用例和它的类别名。
    pub fn case(&mut self) -> (Case, &'static str) {
        if self.probe {
            return self.text_probe();
        }
        if self.rng.chance(self.targeted) {
            match self.rng.below(7) {
                0 => self.pct_leaf(),
                1 => self.col_gap(),
                2 => self.abs_static(),
                3 => self.pct_chain(),
                4 => self.auto_margin(),
                5 => self.flex_sizing(),
                _ => self.grid_pct(),
            }
        } else {
            let budget = 2 + self.rng.below(24);
            (self.generic(budget), "generic")
        }
    }

    /// 根是一个文字叶子，或者一个定宽的容器里放一个文字叶子；宽度取“前几个词正好排成
    /// 一行”的宽度上下，专查两边的文字测量是不是同一段计算（折行点的两边）。
    fn text_probe(&mut self) -> (Case, &'static str) {
        let text = self.text();
        let k = 1 + self.rng.below(text.w.len());
        let line = text.w[..k].iter().sum::<f64>() + text.sp * (k - 1) as f64;
        let w = (line + *self.rng.pick(&[-1.0, -0.5, 0.0, 0.5, 1.0, 4.5])).max(0.5);
        let leaf = Node { text: Some(text), style: Style::default(), children: vec![] };
        let root = match self.rng.below(5) {
            0 | 1 => Node { text: leaf.text, style: Style { size: Some([Val::Px(w), Val::Auto]), ..Default::default() }, children: vec![] },
            2 => Node {
                text: leaf.text,
                style: Style { size: Some([Val::Px(w), Val::Auto]), padding: self.insets(&PADDING), ..Default::default() },
                children: vec![],
            },
            3 => Node { text: None, style: Style { size: Some([Val::Px(w), Val::Auto]), ..Default::default() }, children: vec![leaf] },
            _ => Node {
                text: None,
                style: Style {
                    display: Some(Display::Flex),
                    flex_direction: Some(*self.rng.pick(&[FlexDirection::Row, FlexDirection::Column])),
                    size: Some([Val::Px(w), Val::Auto]),
                    ..Default::default()
                },
                children: vec![leaf],
            },
        };
        (Case { available: self.available(), root }, "text_probe")
    }

    // ---- 取值 ---------------------------------------------------------------------

    fn len(&mut self) -> f64 {
        if self.rng.chance(85) {
            *self.rng.pick(&SIZES)
        } else {
            0.5 * (1 + self.rng.below(800)) as f64
        }
    }

    fn frac(&mut self) -> f64 {
        *self.rng.pick(&FRACS)
    }

    /// 按概率给出取值：`p_px` 是像素，`p_pct` 是比例，其余是自动。
    fn val(&mut self, p_px: u32, p_pct: u32) -> Val {
        let r = self.rng.below(100) as u32;
        if r < p_px {
            Val::Px(self.len())
        } else if r < p_px + p_pct {
            Val::Pct(self.frac())
        } else {
            Val::Auto
        }
    }

    /// 两个轴的尺寸；都是自动时返回 `None`（即不写这个属性）。
    fn axes(&mut self, p_w: u32, p_h: u32) -> Option<Axes> {
        let a = [self.val(p_w, p_h), self.val(p_w, p_h)];
        (a != [Val::Auto, Val::Auto]).then_some(a)
    }

    /// 四条边，每条按概率取一个值，其余是 0；全是 0 时返回 `None`。
    fn rect(&mut self, p: u32, pool: &[f64]) -> Option<Rect> {
        let mut r = [Val::Px(0.0); 4];
        let mut any = false;
        for side in r.iter_mut() {
            if self.rng.chance(p) {
                *side = Val::Px(*self.rng.pick(pool));
                any = true;
            }
        }
        any.then_some(r)
    }

    /// 内边距、边框：四边相同、横竖不同、或者每边不同。
    fn insets(&mut self, pool: &[f64]) -> Option<Rect> {
        let a = Val::Px(*self.rng.pick(pool));
        let b = Val::Px(*self.rng.pick(pool));
        Some(match self.rng.below(10) {
            0..=5 => [a, a, a, a],
            6..=8 => [a, b, a, b],
            _ => [a, Val::Px(*self.rng.pick(pool)), Val::Px(*self.rng.pick(pool)), b],
        })
    }

    fn spacing(&mut self) -> Val {
        Val::Px(*self.rng.pick(&SPACING))
    }

    fn gap(&mut self) -> Axes {
        let (x, y) = match self.rng.below(5) {
            0 | 1 => (self.spacing(), Val::Px(0.0)),
            2 | 3 => (Val::Px(0.0), self.spacing()),
            _ => (self.spacing(), self.spacing()),
        };
        [x, y]
    }

    fn align(&mut self) -> Align {
        *self.rng.pick(&[Align::Start, Align::Center, Align::End, Align::FlexStart, Align::FlexEnd, Align::Baseline, Align::Stretch])
    }

    fn content_align(&mut self) -> ContentAlign {
        *self.rng.pick(&[
            ContentAlign::Start,
            ContentAlign::Center,
            ContentAlign::End,
            ContentAlign::SpaceBetween,
            ContentAlign::SpaceAround,
            ContentAlign::SpaceEvenly,
            ContentAlign::FlexStart,
            ContentAlign::FlexEnd,
            ContentAlign::Stretch,
        ])
    }

    fn overflow(&mut self) -> [Overflow; 2] {
        *self.rng.pick(&[
            [Overflow::Hidden, Overflow::Visible],
            [Overflow::Visible, Overflow::Hidden],
            [Overflow::Hidden, Overflow::Hidden],
            [Overflow::Scroll, Overflow::Visible],
            [Overflow::Visible, Overflow::Scroll],
        ])
    }

    fn text(&mut self) -> Text {
        // 两次取小：短词多、长词少，宽度 0.5–60
        let n = 1 + self.rng.below(8);
        let words = (0..n)
            .map(|_| {
                let a = (1 + self.rng.below(120)) as f64;
                let b = (1 + self.rng.below(120)) as f64;
                0.5 * a.min(b)
            })
            .collect();
        Text { w: words, sp: *self.rng.pick(&WORD_SPACES), lh: *self.rng.pick(&LINE_HEIGHTS) }
    }

    fn available(&mut self) -> [Avail; 2] {
        let w = if self.rng.chance(75) {
            Avail::Definite(*self.rng.pick(&WIDTHS))
        } else if self.rng.chance(30) {
            Avail::MinContent
        } else {
            Avail::MaxContent
        };
        let h = if self.rng.chance(50) {
            Avail::Definite(*self.rng.pick(&HEIGHTS))
        } else if self.rng.chance(20) {
            Avail::MinContent
        } else {
            Avail::MaxContent
        };
        [w, h]
    }

    fn grid_min(&mut self) -> GridMin {
        *self.rng.pick(&[GridMin::Zero, GridMin::MinContent, GridMin::MaxContent])
    }

    /// 小树里容器和子项常见的尺寸：比例或者像素定一边、两边都定、都不定。
    fn common_size(&mut self) -> Axes {
        let a = Val::Px(self.len());
        let b = Val::Px(self.len());
        let p = Val::Pct(self.frac());
        match self.rng.below(6) {
            0 => [p, Val::Auto],
            1 => [a, Val::Auto],
            2 => [Val::Auto, b],
            3 => [a, b],
            4 => [p, Val::Pct(self.frac())],
            _ => [Val::Auto, Val::Auto],
        }
    }

    /// 从 `wants` 里挑一种布局方式，这一轮不允许时换成允许的。
    fn pick_display(&mut self, wants: &[Display]) -> Display {
        let want = *self.rng.pick(wants);
        self.display_like(want)
    }

    fn display(&mut self) -> Display {
        match *self.rng.pick(&self.modes) {
            Mode::Flex => Display::Flex,
            Mode::Block => Display::Block,
            Mode::Grid => Display::Grid,
        }
    }

    /// 小树里的容器：想用 `want`，这一轮不允许时换成允许的。
    fn display_like(&mut self, want: Display) -> Display {
        let ok = match want {
            Display::Flex => self.modes.contains(&Mode::Flex),
            Display::Block => self.modes.contains(&Mode::Block),
            Display::Grid => self.modes.contains(&Mode::Grid),
            Display::None => false,
        };
        if ok { want } else { self.display() }
    }

    // ---- 通用的随机树 ---------------------------------------------------------------

    fn generic(&mut self, budget: usize) -> Case {
        let (root, _) = self.container(0, budget, Parent::Root, true);
        Case { available: self.available(), root }
    }

    /// 一个节点：到了深度上限或者只剩一个节点的份额时是叶子。
    fn node(&mut self, depth: usize, budget: usize, parent: Parent) -> (Node, usize) {
        if depth >= MAX_DEPTH || budget < 2 {
            return (self.leaf(parent, 80), 1);
        }
        match self.rng.below(100) {
            0..=14 => (self.leaf(parent, 80), 1),
            15..=17 => self.hidden(parent, budget),
            _ => self.container(depth, budget, parent, false),
        }
    }

    /// `display: none` 的容器，带 1–2 个叶子（不超过份额）。
    fn hidden(&mut self, parent: Parent, budget: usize) -> (Node, usize) {
        let mut s = Style::default();
        s.display = Some(Display::None);
        self.item_style(&mut s, parent);
        let mut children = Vec::new();
        let n = self.rng.below(2).min(budget - 1);
        for _ in 0..n {
            children.push(self.leaf(Parent::Block, 60));
        }
        (Node { text: None, style: s, children }, 1 + n)
    }

    fn container(&mut self, depth: usize, budget: usize, parent: Parent, root: bool) -> (Node, usize) {
        let display = self.display();
        let mut s = Style::default();
        s.display = Some(display);
        self.container_style(&mut s, display);
        if !root {
            self.item_style(&mut s, parent);
        }
        self.box_style(&mut s);
        if root {
            if self.rng.chance(30) {
                s.size = Some([Val::Pct(1.0), Val::Pct(1.0)]);
            }
        } else {
            self.positioned(&mut s, 10);
        }
        let want = 1 + self.rng.below(if display == Display::Grid { 7 } else { 5 });
        let kind = match display {
            Display::Flex => Parent::Flex,
            Display::Grid => Parent::Grid(s.grid_cols.map_or(0, |t| t.n), s.grid_rows.map_or(0, |t| t.n)),
            _ => Parent::Block,
        };
        let mut children = Vec::new();
        let mut used = 1;
        let mut remaining = budget - 1;
        for i in 0..want {
            if remaining == 0 {
                break;
            }
            // 前面的子项随机分一部分，给后面的每个子项至少留一个节点；最后一个拿剩下的全部
            let reserve = want - 1 - i;
            let child_budget = if reserve == 0 { remaining } else { 1 + self.rng.below(remaining.saturating_sub(reserve)) };
            let (child, u) = self.node(depth + 1, child_budget, kind);
            remaining = remaining.saturating_sub(u);
            used += u;
            children.push(child);
        }
        (Node { text: None, style: s, children }, used)
    }

    fn leaf(&mut self, parent: Parent, text_pct: u32) -> Node {
        let mut s = Style::default();
        self.item_style(&mut s, parent);
        // 文字元素上常见的样式：外边距、尺寸（比例居多）、内边距
        if self.rng.chance(16) {
            let a = [self.val(5, 11), self.val(4, 8)];
            if a != [Val::Auto, Val::Auto] {
                s.size = Some(a);
            }
        }
        if self.rng.chance(18) {
            s.margin = self.rect(50, &SPACING);
        }
        if self.rng.chance(6) {
            s.padding = self.insets(&PADDING);
        }
        if self.rng.chance(5) {
            s.max_size = self.axes(25, 25);
        }
        if self.rng.chance(4) {
            s.min_size = self.axes(25, 25);
        }
        self.positioned(&mut s, 7);
        Node { text: self.rng.chance(text_pct).then(|| self.text()), style: s, children: vec![] }
    }

    fn container_style(&mut self, s: &mut Style, display: Display) {
        let mut wraps = false;
        match display {
            Display::Flex => {
                s.flex_direction = Some(match self.rng.below(10) {
                    0..=3 => FlexDirection::Row,
                    4..=7 => FlexDirection::Column,
                    8 => FlexDirection::RowReverse,
                    _ => FlexDirection::ColumnReverse,
                });
                if self.rng.chance(22) {
                    wraps = true;
                    s.flex_wrap = Some(if self.rng.chance(15) { FlexWrap::WrapReverse } else { FlexWrap::Wrap });
                }
                if self.rng.chance(35) {
                    s.gap = Some(self.gap());
                }
                if self.rng.chance(25) {
                    s.justify_content = Some(self.content_align());
                }
                if self.rng.chance(25) {
                    s.align_items = Some(self.align());
                }
                if self.rng.chance(if wraps { 15 } else { 3 }) {
                    s.align_content = Some(self.content_align());
                }
            }
            Display::Block => {
                if self.rng.chance(4) {
                    s.align_content = Some(self.content_align());
                }
            }
            Display::Grid => {
                if self.rng.chance(88) {
                    s.grid_cols = Some(GridTemplate { n: (2 + self.rng.below(4)) as u16, min: self.grid_min() });
                }
                if self.rng.chance(35) {
                    s.grid_rows = Some(GridTemplate { n: (1 + self.rng.below(4)) as u16, min: self.grid_min() });
                }
                if self.rng.chance(50) {
                    s.gap = Some(self.gap());
                }
                if self.rng.chance(12) {
                    s.justify_content = Some(self.content_align());
                }
                if self.rng.chance(12) {
                    s.align_content = Some(self.content_align());
                }
            }
            Display::None => {}
        }
    }

    /// 子项的样式：flex 子项的伸展、收缩、基准和对齐，grid 子项的定位。
    fn item_style(&mut self, s: &mut Style, parent: Parent) {
        match parent {
            Parent::Flex => {
                if self.rng.chance(22) {
                    s.flex_grow = Some(*self.rng.pick(&[1.0, 1.0, 2.0, 0.5, 3.0]));
                }
                if self.rng.chance(14) {
                    s.flex_shrink = Some(*self.rng.pick(&[0.0, 0.0, 2.0, 0.5]));
                }
                if self.rng.chance(9) {
                    s.flex_basis = Some(self.val(50, 50));
                }
                if self.rng.chance(10) {
                    s.align_self = Some(self.align());
                }
                if self.rng.chance(5) {
                    s.margin = Some(self.auto_margins());
                }
            }
            Parent::Grid(cols, rows) => {
                let a = self.placement(cols);
                let b = self.placement(rows);
                if self.rng.chance(35) {
                    s.grid_col = Some(a);
                }
                if self.rng.chance(15) {
                    s.grid_row = Some(b);
                }
            }
            Parent::Block | Parent::Root => {}
        }
    }

    fn auto_margins(&mut self) -> Rect {
        *self.rng.pick(&[
            [Val::Auto, Val::Px(0.0), Val::Px(0.0), Val::Px(0.0)],
            [Val::Px(0.0), Val::Px(0.0), Val::Auto, Val::Px(0.0)],
            [Val::Auto, Val::Px(0.0), Val::Auto, Val::Px(0.0)],
            [Val::Px(0.0), Val::Auto, Val::Px(0.0), Val::Auto],
            [Val::Auto, Val::Auto, Val::Auto, Val::Auto],
        ])
    }

    /// 盒子的通用样式：尺寸、上下限、外边距、内边距、边框、溢出、宽高比。
    fn box_style(&mut self, s: &mut Style) {
        s.size = self.axes(30, 22);
        if self.rng.chance(9) {
            s.min_size = self.axes(40, 35);
        }
        if self.rng.chance(11) {
            s.max_size = self.axes(40, 35);
        }
        if s.margin.is_none() && self.rng.chance(22) {
            s.margin = self.rect(60, &SPACING);
        }
        if self.rng.chance(22) {
            s.padding = self.insets(&PADDING);
        }
        if self.rng.chance(12) {
            s.border = self.insets(&BORDERS);
        }
        if self.rng.chance(9) {
            s.overflow = Some(self.overflow());
        }
        if self.rng.chance(4) {
            s.aspect_ratio = Some(*self.rng.pick(&RATIOS));
        }
    }

    /// grid 子项的定位：多数是“从第几条线起、跨几格”，也有只跨格、或者起止线都写明的。
    fn placement(&mut self, tracks: u16) -> Placement {
        let start = (1 + self.rng.below(tracks.max(3) as usize)) as i16;
        let span = (1 + self.rng.below(2)) as u16;
        match self.rng.below(10) {
            0..=6 => Placement { start: Some(start), end: None, span: Some(span) },
            7 | 8 => Placement { start: None, end: None, span: Some(span) },
            _ => Placement { start: Some(start), end: Some(start + span as i16), span: None },
        }
    }

    /// 绝对定位的节点：按概率定位（四边、左上、两边，偶而是比例）。
    fn positioned(&mut self, s: &mut Style, pct: u32) {
        if !self.rng.chance(pct) {
            return;
        }
        s.position = Some(Position::Absolute);
        // 定位的取值：多数是像素，两成的节点全用比例
        let percent = self.rng.chance(20);
        let side = |rng: &mut Rng| if percent { Val::Pct(*rng.pick(&FRACS)) } else { Val::Px(*rng.pick(&SPACING)) };
        let zero = Val::Px(0.0);
        let a = Val::Auto;
        let inset = match self.rng.below(100) {
            0..=14 => [zero, zero, zero, zero],
            15..=39 => [side(&mut self.rng), side(&mut self.rng), a, a],
            40..=54 => [side(&mut self.rng), side(&mut self.rng), side(&mut self.rng), a],
            55..=69 => [a, side(&mut self.rng), a, side(&mut self.rng)],
            70..=84 => [side(&mut self.rng), a, side(&mut self.rng), a],
            _ => [side(&mut self.rng), a, a, a],
        };
        if self.rng.chance(65) {
            s.inset = Some(inset);
        }
        if self.rng.chance(25) {
            s.margin = self.rect(60, &SPACING);
        }
    }

    // ---- 围绕已知可疑点的小树 -------------------------------------------------------

    /// 容器里一个尺寸、下限或者上限带百分比的叶子。
    fn pct_leaf(&mut self) -> (Case, &'static str) {
        let want = *self.rng.pick(&[Display::Flex, Display::Flex, Display::Block, Display::Grid]);
        let display = self.display_like(want);
        let mut s = Style { display: Some(display), ..Default::default() };
        s.size = Some(self.common_size());
        if self.rng.chance(30) {
            s.padding = self.insets(&PADDING);
        }
        if self.rng.chance(20) {
            s.margin = self.insets(&SPACING);
        }
        if display == Display::Flex {
            s.flex_direction = Some(*self.rng.pick(&[FlexDirection::Row, FlexDirection::Column]));
            if self.rng.chance(25) {
                s.flex_wrap = Some(FlexWrap::Wrap);
            }
            if self.rng.chance(25) {
                s.align_items = Some(self.align());
            }
        } else if display == Display::Grid {
            s.grid_cols = Some(GridTemplate { n: (2 + self.rng.below(3)) as u16, min: self.grid_min() });
        }
        let mut children = Vec::new();
        for _ in 0..(1 + self.rng.below(2) as usize) {
            let mut leaf = self.leaf(Parent::Block, 60);
            let q = Val::Pct(self.frac());
            let pick = self.rng.below(9);
            match pick {
                0 => leaf.style.size = Some([q, Val::Auto]),
                1 => leaf.style.size = Some([Val::Auto, q]),
                2 => leaf.style.size = Some([q, Val::Pct(self.frac())]),
                3 => leaf.style.min_size = Some([q, Val::Auto]),
                4 => leaf.style.min_size = Some([Val::Auto, q]),
                5 => leaf.style.max_size = Some([q, Val::Auto]),
                6 => leaf.style.max_size = Some([Val::Auto, q]),
                7 => {
                    leaf.style.size = Some([q, Val::Auto]);
                    leaf.style.max_size = Some([Val::Pct(self.frac()), Val::Auto]);
                }
                _ => {
                    leaf.style.min_size = Some([Val::Auto, q]);
                    leaf.style.max_size = Some([Val::Auto, Val::Pct(self.frac())]);
                }
            }
            if self.rng.chance(30) {
                leaf.style.padding = self.insets(&PADDING);
            }
            if display == Display::Flex {
                self.item_style(&mut leaf.style, Parent::Flex);
            } else if display == Display::Grid {
                self.item_style(&mut leaf.style, Parent::Grid(s.grid_cols.unwrap().n, 0));
            }
            children.push(leaf);
        }
        let root = Node { text: None, style: s, children };
        (Case { available: self.pick_avail(), root }, "pct_leaf")
    }

    /// 不换行的纵向 flex 容器带列间距（`ui/style.mbt` 为此把交叉轴的间距置 0）。
    fn col_gap(&mut self) -> (Case, &'static str) {
        let g = self.spacing();
        let mut col = Style {
            display: Some(self.display_like(Display::Flex)),
            flex_direction: Some(FlexDirection::Column),
            gap: Some([Val::Px(0.0), g]),
            ..Default::default()
        };
        if self.rng.chance(50) {
            col.padding = self.insets(&PADDING);
        }
        if self.rng.chance(25) {
            col.border = self.insets(&BORDERS);
        }
        if self.rng.chance(30) {
            col.align_items = Some(*self.rng.pick(&[Align::Start, Align::Center, Align::End]));
        }
        if self.rng.chance(30) {
            col.size = Some(self.common_size());
        }
        let mut children = Vec::new();
        for _ in 0..(2 + self.rng.below(3)) {
            let mut leaf = self.leaf(Parent::Flex, 60);
            if self.rng.chance(50) {
                leaf.style.size = Some(self.common_size());
            }
            children.push(leaf);
        }
        let mut root = Node { text: None, style: col, children };
        if self.rng.chance(50) {
            // 放进一个横向 flex 或者 block 里，看它的交叉轴尺寸
            let outer = Style {
                display: Some(self.pick_display(&[Display::Flex, Display::Block])),
                flex_direction: Some(FlexDirection::Row),
                align_items: self.rng.chance(50).then(|| self.align()),
                ..Default::default()
            };
            root = Node { text: None, style: outer, children: vec![root] };
        }
        (Case { available: self.available(), root }, "col_gap")
    }

    /// 容器里一个不带定位（或者只带左、上）的绝对定位子项：位置由静态位置决定。
    fn abs_static(&mut self) -> (Case, &'static str) {
        let mut c = Style {
            display: Some(self.pick_display(&[Display::Block, Display::Flex])),
            flex_direction: Some(*self.rng.pick(&[FlexDirection::Row, FlexDirection::Column])),
            ..Default::default()
        };
        if self.rng.chance(40) {
            c.padding = self.insets(&PADDING);
        }
        if self.rng.chance(20) {
            c.size = Some(self.common_size());
        }
        let mut children = Vec::new();
        for _ in 0..self.rng.below(3) {
            let mut leaf = self.leaf(Parent::Block, 50);
            leaf.style.size = Some([Val::Px(self.len()), Val::Px(self.len())]);
            children.push(leaf);
        }
        let mut abs = self.leaf(Parent::Block, 50);
        abs.style.position = Some(Position::Absolute);
        let l = Val::Px(*self.rng.pick(&SPACING));
        match self.rng.below(10) {
            0..=6 => {}
            7 | 8 => abs.style.inset = Some([l, l, Val::Auto, Val::Auto]),
            _ => abs.style.inset = Some([Val::Pct(self.frac()), Val::Pct(self.frac()), Val::Auto, Val::Auto]),
        }
        if self.rng.chance(40) {
            abs.style.size = Some(self.common_size());
        }
        if self.rng.chance(30) {
            abs.style.margin = self.insets(&SPACING);
        }
        children.push(abs);
        (Case { available: self.available(), root: Node { text: None, style: c, children } }, "abs_static")
    }

    /// 定尺寸的外层、百分比尺寸的中层、带百分比上下限的子项。
    fn pct_chain(&mut self) -> (Case, &'static str) {
        let w = (*self.rng.pick(&SIZES[13..])).max(100.0);
        let h = (*self.rng.pick(&SIZES[13..])).max(100.0);
        let mut outer = Style { display: Some(self.display()), size: Some([Val::Px(w), Val::Px(h)]), ..Default::default() };
        if self.rng.chance(30) {
            outer.padding = self.insets(&PADDING);
        }
        let mid_display = self.display();
        let mut mid = Style {
            display: Some(mid_display),
            size: Some([Val::Pct(self.frac()), Val::Pct(self.frac())]),
            padding: self.insets(&PADDING),
            ..Default::default()
        };
        if mid_display == Display::Grid {
            mid.grid_cols = Some(GridTemplate { n: 2, min: self.grid_min() });
        }
        let kind = match mid_display {
            Display::Flex => Parent::Flex,
            Display::Grid => Parent::Grid(2, 0),
            _ => Parent::Block,
        };
        let mut leaf = self.leaf(kind, 60);
        let q = Val::Pct(self.frac());
        match self.rng.below(5) {
            0 => leaf.style.min_size = Some([q, Val::Auto]),
            1 => leaf.style.max_size = Some([q, Val::Auto]),
            2 => {
                leaf.style.size = Some([q, Val::Auto]);
                leaf.style.max_size = Some([Val::Pct(self.frac()), Val::Auto]);
            }
            3 => {
                leaf.style.flex_grow = Some(1.0);
                leaf.style.min_size = Some([q, Val::Auto]);
            }
            _ => leaf.style.min_size = Some([Val::Auto, q]),
        }
        let mut children = vec![leaf];
        if self.rng.chance(40) {
            children.push(self.leaf(kind, 60));
        }
        let mid = Node { text: None, style: mid, children };
        (Case { available: self.pick_avail(), root: Node { text: None, style: outer, children: vec![mid] } }, "pct_chain")
    }

    /// 带自动外边距的 flex 子项和绝对定位子项。
    fn auto_margin(&mut self) -> (Case, &'static str) {
        let mut row = Style {
            display: Some(Display::Flex),
            flex_direction: Some(*self.rng.pick(&[FlexDirection::Row, FlexDirection::Column])),
            size: Some([Val::Px(self.len()), Val::Px(self.len())]),
            ..Default::default()
        };
        if self.rng.chance(50) {
            row.padding = self.insets(&PADDING);
        }
        let mut children = Vec::new();
        for _ in 0..(2 + self.rng.below(2)) {
            let mut leaf = self.leaf(Parent::Flex, 50);
            if self.rng.chance(60) {
                leaf.style.size = Some([Val::Px(self.len()), Val::Px(self.len())]);
                leaf.style.margin = Some(self.auto_margins());
            }
            children.push(leaf);
        }
        if self.rng.chance(50) {
            let mut abs = self.leaf(Parent::Block, 50);
            abs.style.position = Some(Position::Absolute);
            abs.style.inset = Some([Val::Px(0.0), Val::Px(*self.rng.pick(&SPACING)), Val::Px(0.0), Val::Auto]);
            abs.style.margin = Some([Val::Auto, Val::Px(0.0), Val::Auto, Val::Px(0.0)]);
            abs.style.size = Some([Val::Px(self.len()), Val::Auto]);
            children.push(abs);
        }
        (Case { available: self.available(), root: Node { text: None, style: row, children } }, "auto_margin")
    }

    /// 一行（或者一列）里混着文字、会伸展的、定宽的、百分比宽的、带上下限的子项。
    fn flex_sizing(&mut self) -> (Case, &'static str) {
        let mut row = Style { display: Some(Display::Flex), flex_direction: Some(*self.rng.pick(&[FlexDirection::Row, FlexDirection::Column])), ..Default::default() };
        if self.rng.chance(25) {
            row.flex_wrap = Some(FlexWrap::Wrap);
        }
        if self.rng.chance(40) {
            row.gap = Some(self.gap());
        }
        if self.rng.chance(30) {
            row.padding = self.insets(&PADDING);
        }
        if self.rng.chance(20) {
            row.justify_content = Some(self.content_align());
        }
        if self.rng.chance(20) {
            row.align_items = Some(self.align());
        }
        let mut children = Vec::new();
        for _ in 0..(2 + self.rng.below(3)) {
            let mut leaf = self.leaf(Parent::Flex, 80);
            match self.rng.below(9) {
                0 => {}
                1 => leaf.style.flex_grow = Some(1.0),
                2 => {
                    leaf.style.flex_grow = Some(1.0);
                    leaf.style.flex_basis = Some(Val::Px(self.len()));
                }
                3 => leaf.style.flex_shrink = Some(0.0),
                4 => leaf.style.size = Some([Val::Px(self.len()), Val::Auto]),
                5 => leaf.style.size = Some([Val::Pct(self.frac()), Val::Auto]),
                6 => leaf.style.max_size = Some([Val::Px(self.len()), Val::Auto]),
                7 => leaf.style.min_size = Some([Val::Px(self.len()), Val::Auto]),
                _ => {
                    leaf.style.size = Some([Val::Px(self.len()), Val::Auto]);
                    leaf.style.flex_shrink = Some(2.0);
                }
            }
            children.push(leaf);
        }
        (Case { available: self.pick_avail(), root: Node { text: None, style: row, children } }, "flex_sizing")
    }

    /// 网格里的百分比尺寸、跨列和上下限。
    fn grid_pct(&mut self) -> (Case, &'static str) {
        let n = (2 + self.rng.below(3)) as u16;
        let mut grid = Style { display: Some(Display::Grid), grid_cols: Some(GridTemplate { n, min: self.grid_min() }), ..Default::default() };
        if self.rng.chance(40) {
            grid.grid_rows = Some(GridTemplate { n: (1 + self.rng.below(2)) as u16, min: self.grid_min() });
        }
        if self.rng.chance(50) {
            grid.gap = Some(self.gap());
        }
        if self.rng.chance(30) {
            grid.padding = self.insets(&PADDING);
        }
        let mut children = Vec::new();
        for i in 0..(n as usize + self.rng.below(3)) {
            let mut leaf = self.leaf(Parent::Grid(n, 0), 50);
            match self.rng.below(6) {
                0 => leaf.style.size = Some([Val::Pct(self.frac()), Val::Auto]),
                1 => leaf.style.size = Some([Val::Auto, Val::Pct(self.frac())]),
                2 => leaf.style.size = Some([Val::Px(self.len()), Val::Auto]),
                3 => leaf.style.max_size = Some([Val::Pct(self.frac()), Val::Auto]),
                4 => leaf.style.min_size = Some([Val::Auto, Val::Pct(self.frac())]),
                _ => {}
            }
            if self.rng.chance(40) && n >= 2 {
                leaf.style.grid_col = Some(Placement { start: Some((1 + (i % n as usize)) as i16), end: None, span: Some(2) });
            }
            children.push(leaf);
        }
        (Case { available: self.pick_avail(), root: Node { text: None, style: grid, children } }, "grid_pct")
    }

    /// 小树常用的可用空间：宽定高不定、都定、都按内容，偶而是最小内容宽度。
    fn pick_avail(&mut self) -> [Avail; 2] {
        let w = Avail::Definite(*self.rng.pick(&WIDTHS));
        let h = Avail::Definite(*self.rng.pick(&HEIGHTS));
        *self.rng.pick(&[[w, Avail::MaxContent], [w, h], [Avail::MaxContent, Avail::MaxContent], [Avail::MaxContent, h], [Avail::MinContent, Avail::MaxContent]])
    }
}
