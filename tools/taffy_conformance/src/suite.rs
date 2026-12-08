//! 生成 chicle 测试包里的用例文件（MoonBit 源码，一个大字符串）。
//!
//! 每行一条记录 `{"id":..,"f":..,"c":..,"e":[[..]]}`：用例和 Taffy 0.15.0 的结果。
//! `vendor/chicle/tests/taffy_conformance` 的测试读这个字符串，逐条交给 chicle 再比较。

use crate::gen::{GenOpts, Generator};
use crate::taffy_run;
use std::io::Write;
use std::path::Path;

/// 写 `count` 条用例，返回写出的条数和字节数。
pub fn write_suite(opts: &GenOpts, seed: u64, from: u64, count: u64, out: &Path) -> std::io::Result<(usize, usize)> {
    let mut lines = Vec::new();
    for i in from..from + count {
        let mut g = Generator::new(seed, i, opts);
        let (case, family) = g.case();
        let e = taffy_run::run(&case).unwrap_or_else(|| panic!("Taffy 对 s{seed}-{i} 出错"));
        let record = serde_json::json!({ "id": format!("s{seed}-{i}"), "f": family, "c": case, "e": taffy_run::round_all(&e) });
        lines.push(serde_json::to_string(&record).expect("record"));
    }
    let mut text = String::new();
    text.push_str("// 由 tools/taffy_conformance 生成（`tools/taffy_conformance/conformance.sh suite`），不要手改。\n");
    text.push_str("//\n");
    text.push_str("// 每行一条用例：{\"id\": 编号, \"f\": 生成类别, \"c\": 用例, \"e\": Taffy 0.15.0 的结果}。用例的写法见\n");
    text.push_str("// tools/taffy_conformance/src/model.rs：GPUI 能表达的样式，缺省值就是 GPUI 的缺省值；`e` 是先序\n");
    text.push_str("// 遍历的 [x, y, w, h, cw, ch]，位置相对父节点，内容尺寸只作参考。\n");
    text.push_str(&format!("// 种子 {seed}，序号 {from}..{}，共 {} 条。\n", from + count - 1, lines.len()));
    text.push_str("\n///|\npub let case_lines : String =\n");
    for l in &lines {
        text.push('#');
        text.push('|');
        text.push_str(l);
        text.push('\n');
    }
    text.push('\n');
    if let Some(dir) = out.parent() {
        std::fs::create_dir_all(dir)?;
    }
    let mut f = std::fs::File::create(out)?;
    f.write_all(text.as_bytes())?;
    Ok((lines.len(), text.len()))
}
