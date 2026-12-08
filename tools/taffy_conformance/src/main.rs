//! chicle 和 Taffy 0.15.0 的一致性工具。用法见 `tools/taffy_conformance/conformance.sh`
//! （它负责构建和传路径），各个子命令也可以直接用：
//!
//!     taffy_conformance gen [--seed S] [--from K] [--count N] [--modes flex,block,grid] [--targeted P] [--probe]
//!         生成用例并交给 Taffy，每行输出一条记录 {"id","f","c": 用例,"e": 结果}
//!     taffy_conformance taffy        标准输入里的记录或用例补上 Taffy 的结果
//!     taffy_conformance show [--chicle 运行器]    标准输入里的一条用例，打印整棵树的结果
//!     taffy_conformance check --runner 运行器 [--seed S --from K --count N ...] [--out 文件]
//!         生成一批用例，两边各算一遍，统计一致的占比
//!     taffy_conformance minimize --runner 运行器 [--target 节点编号] [--last]
//!         把标准输入里的一条不一致用例缩小；标准输出是最小用例的 JSON，说明在标准错误
//!     taffy_conformance cluster --runner 运行器 [--jobs J] [--out 目录] [--limit N]
//!         把 check --out 写出的不一致用例逐条缩小，按结构归类
//!     taffy_conformance suite --count N --out 文件.mbt [--seed S]
//!         生成 chicle 测试包的用例文件
//!     taffy_conformance selftest      检查工具自己的映射

mod check;
mod diff;
mod gen;
mod minimize;
mod model;
mod report;
mod rng;
mod runner;
mod selftest;
mod suite;
mod taffy_run;
mod text;

use crate::diff::NodeDiff;
use crate::gen::{GenOpts, Generator, Mode};
use crate::model::{Case, Record};
use crate::runner::Runner;
use crate::taffy_run::Out;
use minimize::{MinCase, Shrinker, Target};
use serde_json::json;
use std::collections::{BTreeMap, VecDeque};
use std::io::{IsTerminal, Read, Write};
use std::path::PathBuf;
use std::process::ExitCode;
use std::sync::Mutex;

const USAGE: &str = "用法（见 tools/taffy_conformance/conformance.sh）：
  gen [--seed S] [--from K] [--count N] [--modes flex,block,grid] [--targeted P] [--probe]
      生成用例并交给 Taffy，每行输出一条记录 {\"id\",\"f\",\"c\": 用例,\"e\": 结果}
  taffy          标准输入里的记录或用例补上 Taffy 的结果
  show [--chicle 运行器]       标准输入里的一条用例，打印整棵树的结果
  check --runner 运行器 [--seed S --from K --count N --modes .. --targeted P --probe] [--out 文件]
      生成一批用例，两边各算一遍，统计一致的占比
  minimize --runner 运行器 [--target 节点编号] [--last]
      把标准输入里的一条不一致用例缩小；标准输出是最小用例的 JSON，说明在标准错误
  cluster --runner 运行器 [--jobs J] [--out 目录] [--limit N]
      把 check --out 写出的不一致用例逐条缩小，按结构归类
  suite --count N --out 文件.mbt [--seed S --from K]
      生成 chicle 测试包的用例文件
  selftest        检查工具自己的映射
";

/// `--name value` 或者 `--name=value`
fn opt(args: &[String], name: &str) -> Option<String> {
    let flag = format!("--{name}");
    args.iter().enumerate().find_map(|(i, a)| {
        if a == &flag {
            args.get(i + 1).cloned()
        } else {
            a.strip_prefix(&format!("{flag}=")).map(str::to_string)
        }
    })
}

fn number<T: std::str::FromStr>(args: &[String], name: &str, default: T) -> T {
    opt(args, name).and_then(|v| v.parse().ok()).unwrap_or(default)
}

fn gen_opts(args: &[String]) -> GenOpts {
    let mut opts = GenOpts::default();
    if let Some(m) = opt(args, "modes") {
        opts.modes = m
            .split(',')
            .filter_map(|m| match m.trim() {
                "flex" => Some(Mode::Flex),
                "block" => Some(Mode::Block),
                "grid" => Some(Mode::Grid),
                _ => None,
            })
            .collect();
    }
    opts.targeted = number(args, "targeted", opts.targeted);
    opts.probe = args.iter().any(|a| a == "--probe");
    opts
}

/// 一行要么是记录 `{"id","f","c","e","a"}`，要么是裸的用例 `{"available","root"}`。
fn record_from_value(v: serde_json::Value) -> Record {
    if v.get("c").is_some() {
        serde_json::from_value(v).expect("记录")
    } else {
        Record { id: None, f: None, c: serde_json::from_value(v).expect("用例"), e: None, a: None }
    }
}

fn read_records() -> Vec<Record> {
    let mut text = String::new();
    std::io::stdin().read_to_string(&mut text).expect("read stdin");
    // 连着读 JSON 值：一行一条，或者一个占多行的漂亮格式都行
    serde_json::Deserializer::from_str(&text)
        .into_iter::<serde_json::Value>()
        .map(|v| record_from_value(v.expect("不是 JSON")))
        .collect()
}

/// Taffy 不出 panic 时才继续。
fn taffy_of(case: &Case) -> Vec<Out> {
    taffy_run::run(case).unwrap_or_else(|| panic!("Taffy 对这条用例出了 panic"))
}

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    // Taffy 的 panic 由这里接住，不让默认的 panic 信息刷屏
    std::panic::set_hook(Box::new(|info| {
        let msg = info.to_string();
        eprintln!("（Taffy panic：{}）", msg.lines().next().unwrap_or("").chars().take(200).collect::<String>());
    }));
    let cmd = args.first().map(String::as_str).unwrap_or("");
    match cmd {
        "gen" => cmd_gen(&args[1..]),
        "taffy" => cmd_taffy(&args[1..]),
        "show" => cmd_show(&args[1..]),
        "check" => cmd_check(&args[1..]),
        "minimize" => cmd_minimize(&args[1..]),
        "cluster" => cmd_cluster(&args[1..]),
        "suite" => cmd_suite(&args[1..]),
        "selftest" => {
            selftest::run();
            ExitCode::SUCCESS
        }
        _ => {
            eprint!("{}", USAGE);
            ExitCode::from(2)
        }
    }
}

fn cmd_gen(args: &[String]) -> ExitCode {
    let opts = gen_opts(args);
    let (seed, from, count) = (number(args, "seed", 1u64), number(args, "from", 0u64), number(args, "count", 100u64));
    let stdout = std::io::stdout();
    let mut out = std::io::BufWriter::new(stdout.lock());
    for i in from..from + count {
        let mut g = Generator::new(seed, i, &opts);
        let (case, family) = g.case();
        let rec = json!({ "id": format!("s{seed}-{i}"), "f": family, "c": case, "e": taffy_run::run(&case).map(|e| taffy_run::round_all(&e)) });
        if writeln!(out, "{rec}").is_err() {
            // 输出被 head 之类的命令提前关掉了
            break;
        }
    }
    ExitCode::SUCCESS
}

fn cmd_taffy(_args: &[String]) -> ExitCode {
    let stdout = std::io::stdout();
    let mut out = std::io::BufWriter::new(stdout.lock());
    for mut rec in read_records() {
        if rec.e.is_none() {
            rec.e = taffy_run::run(&rec.c).map(|e| taffy_run::round_all(&e));
        }
        writeln!(out, "{}", serde_json::to_string(&rec).expect("record")).expect("write");
    }
    ExitCode::SUCCESS
}

fn cmd_show(args: &[String]) -> ExitCode {
    let rec = read_records().remove(0);
    let e = taffy_of(&rec.c);
    let a: Option<Vec<Out>> = opt(args, "chicle").map(|exe| Runner::new(std::path::Path::new(&exe)).one(&rec.c).expect("chicle 运行器"));
    println!("{}", report::tree(&rec.c, Some(&e), a.as_deref()));
    ExitCode::SUCCESS
}

fn cmd_check(args: &[String]) -> ExitCode {
    let Some(exe) = opt(args, "runner") else {
        eprintln!("check 需要 --runner <chicle 运行器>");
        return ExitCode::from(2);
    };
    let opts = check::CheckOpts {
        seed: number(args, "seed", 1),
        from: number(args, "from", 0),
        count: number(args, "count", 1000),
        gen: gen_opts(args),
        out: opt(args, "out").map(PathBuf::from),
        tiny: 0.05,
    };
    if let Some(modes) = opt(args, "modes") {
        eprintln!("注意：容器只生成 {modes}");
    }
    let runner = Runner::new(std::path::Path::new(&exe));
    let summary = check::check(&runner, &opts);
    check::print_summary(&summary, &format!("check：种子 {}，序号 {}–{}，共 {} 条", opts.seed, opts.from, opts.from + opts.count - 1, opts.count));
    if let Some(out) = &opts.out {
        eprintln!("不一致的用例写在 {}", out.display());
    }
    ExitCode::SUCCESS
}

/// 几何上不一致的节点（位置或者尺寸）。
fn geometry_diffs(e: &[Out], a: &[Out]) -> Vec<NodeDiff> {
    diff::diff(e, a).into_iter().filter(|d| !d.geometry.is_empty()).collect()
}

fn cmd_minimize(args: &[String]) -> ExitCode {
    let Some(exe) = opt(args, "runner") else {
        eprintln!("minimize 需要 --runner <chicle 运行器>");
        return ExitCode::from(2);
    };
    let rec = read_records().remove(0);
    let e = match &rec.e {
        Some(e) if e.len() == rec.c.root.count() => e.clone(),
        _ => taffy_run::round_all(&taffy_of(&rec.c)),
    };
    let runner = Runner::new(std::path::Path::new(&exe));
    let a = match &rec.a {
        Some(a) if a.len() == e.len() => a.clone(),
        _ => runner.one(&rec.c).expect("chicle 运行器"),
    };
    let diffs = geometry_diffs(&e, &a);
    if diffs.is_empty() {
        eprintln!("这条用例的位置和尺寸与 Taffy 一致，没有可缩小的差异");
        println!("{}", serde_json::to_string_pretty(&rec.c).expect("case"));
        return ExitCode::SUCCESS;
    }
    let target_node = opt(args, "target").map(|v| v.parse::<usize>().expect("--target 是先序编号"));
    let pick = target_node.unwrap_or_else(|| {
        let d = if args.iter().any(|a| a == "--last") { diffs.last() } else { diffs.first() }.expect("diff");
        d.node
    });
    let Some(d) = diffs.iter().find(|d| d.node == pick) else {
        eprintln!("节点 {pick} 的位置和尺寸与 Taffy 一致；不一致的节点：{}", diffs.iter().map(|d| d.node.to_string()).collect::<Vec<_>>().join(", "));
        return ExitCode::from(1);
    };
    let mut case = MinCase::from_case(&rec.c);
    let target = Target { uid: pick as u64, fields: d.geometry.iter().map(|f| diff::FIELDS.iter().position(|x| *x == *f).expect("field")).collect() };
    eprintln!("目标：节点 {} 的 {}（用例 {}，{} 个节点）", pick, d.geometry.join(","), rec.id.clone().unwrap_or_default(), rec.c.root.count());
    eprintln!("原来的：\n{}", report::tree(&rec.c, Some(&e), Some(&a)));
    let (e2, a2) = match Shrinker::new(&runner).shrink(&mut case, &target) {
        Ok(r) => r,
        Err(minimize::ShrinkError::NotMismatch) => {
            eprintln!("chicle 在这条用例上给出的结果和记录里的不同，目标节点不再不一致");
            return ExitCode::from(1);
        }
        Err(minimize::ShrinkError::Taffy) => {
            eprintln!("Taffy 对这条用例出了 panic");
            return ExitCode::from(1);
        }
    };
    let min = case.to_case();
    let out = json!({ "id": format!("{}-min", rec.id.clone().unwrap_or_default()), "f": rec.f.clone().unwrap_or_else(|| "min".into()), "c": min, "e": taffy_run::round_all(&e2), "a": a2 });
    println!("{}", serde_json::to_string_pretty(&out).expect("record"));
    eprintln!("缩小后（{} 个节点）：\n{}", min.root.count(), report::tree(&min, Some(&e2), Some(&a2)));
    ExitCode::SUCCESS
}

struct Minimized {
    ids: Vec<String>,
    /// 最小的代表
    best: (MinCase, Vec<Out>, Vec<Out>),
}

fn cmd_cluster(args: &[String]) -> ExitCode {
    let Some(exe) = opt(args, "runner") else {
        eprintln!("cluster 需要 --runner <chicle 运行器>");
        return ExitCode::from(2);
    };
    let jobs: usize = number(args, "jobs", 4);
    let limit: usize = number(args, "limit", usize::MAX);
    let out_dir = opt(args, "out").map(PathBuf::from);
    let records: Vec<Record> = read_records().into_iter().filter(|r| r.c.root.count() > 0).take(limit).collect();
    let interactive = std::io::stderr().is_terminal();
    eprintln!("cluster：{} 条记录，{} 个进程并行", records.len(), jobs);

    // 每条记录挑两个目标：最外层（先序最前）和最里层（先序最后）的不一致节点
    let mut work: Vec<(usize, usize, Target, MinCase)> = Vec::new();
    {
        let runner = Runner::new(std::path::Path::new(&exe));
        let mut prepared = 0;
        for (i, rec) in records.iter().enumerate() {
            if rec.c.root.count() == 0 {
                continue;
            }
            let e = match &rec.e {
                Some(e) if e.len() == rec.c.root.count() => e.clone(),
                _ => taffy_run::round_all(&taffy_of(&rec.c)),
            };
            let a = match &rec.a {
                Some(a) if a.len() == e.len() => a.clone(),
                _ => match runner.one(&rec.c) {
                    Ok(a) => a,
                    Err(err) => {
                        eprintln!("  {}：chicle 运行器出错：{err}", rec.id.clone().unwrap_or_default());
                        continue;
                    }
                },
            };
            let diffs = geometry_diffs(&e, &a);
            if diffs.is_empty() {
                continue;
            }
            prepared += 1;
            let ends = [diffs.first(), diffs.last()];
            for d in ends.into_iter().flatten() {
                let target = Target { uid: d.node as u64, fields: d.geometry.iter().map(|f| diff::FIELDS.iter().position(|x| *x == *f).expect("field")).collect() };
                work.push((i, d.node, target, MinCase::from_case(&rec.c)));
            }
        }
        eprintln!("位置或尺寸不一致的记录 {prepared} 条，要缩小的目标 {} 个", work.len());
    }
    let queue = Mutex::new(VecDeque::from(work));
    let results: Mutex<Vec<(usize, usize, String, MinCase, Vec<Out>, Vec<Out>)>> = Mutex::new(Vec::new());
    let failed = Mutex::new(0usize);
    std::thread::scope(|scope| {
        for _ in 0..jobs.max(1) {
            scope.spawn(|| loop {
                let item = queue.lock().unwrap().pop_front();
                let Some((i, node, target, mut case)) = item else { return };
                let runner = Runner::new(std::path::Path::new(&exe));
                match Shrinker::new(&runner).shrink(&mut case, &target) {
                    Ok((e, a)) => {
                        let idx = case.root.index_of(target.uid).expect("target");
                        let sig = minimize::signature(&case.to_case(), idx, &target.fields);
                        results.lock().unwrap().push((i, node, sig, case, e, a));
                    }
                    Err(_) => *failed.lock().unwrap() += 1,
                }
                let done = results.lock().unwrap().len() + *failed.lock().unwrap();
                if interactive {
                    eprint!("\r  已缩小 {done} 个目标");
                    let _ = std::io::stderr().flush();
                }
            });
        }
    });
    if interactive {
        eprintln!();
    }
    let mut clusters: BTreeMap<String, Minimized> = BTreeMap::new();
    for (i, _node, sig, case, e, a) in results.into_inner().unwrap() {
        let id = records[i].id.clone().unwrap_or_else(|| format!("#{i}"));
        let c = clusters.entry(sig).or_insert_with(|| Minimized { ids: Vec::new(), best: (case.clone(), e.clone(), a.clone()) });
        if !c.ids.contains(&id) {
            c.ids.push(id);
        }
        if case.root.count() < c.best.0.root.count() {
            c.best = (case, e, a);
        }
    }
    let mut list: Vec<(&String, &Minimized)> = clusters.iter().collect();
    list.sort_by(|a, b| b.1.ids.len().cmp(&a.1.ids.len()).then_with(|| a.1.best.0.root.count().cmp(&b.1.best.0.root.count())));
    if let Some(dir) = &out_dir {
        std::fs::create_dir_all(dir).expect("mkdir");
        let mut index = std::io::BufWriter::new(std::fs::File::create(dir.join("clusters.tsv")).expect("clusters.tsv"));
        writeln!(index, "序号\t用例数\t代表用例\t节点数\t签名\t用例").expect("write");
        for (rank, (sig, m)) in list.iter().enumerate() {
            let (case, e, a) = &m.best;
            let rec = json!({ "id": format!("cluster-{:03}", rank + 1), "c": case.to_case(), "e": taffy_run::round_all(e), "a": a });
            std::fs::write(dir.join(format!("{:03}.json", rank + 1)), serde_json::to_string_pretty(&rec).expect("record")).expect("write");
            std::fs::write(dir.join(format!("{:03}.txt", rank + 1)), report::tree(&case.to_case(), Some(e), Some(a))).expect("write");
            writeln!(index, "{}\t{}\t{}\t{}\t{}\t{}", rank + 1, m.ids.len(), m.ids.iter().take(5).cloned().collect::<Vec<_>>().join(" "), case.root.count(), sig, m.ids.join(" ")).expect("write");
        }
        eprintln!("代表用例和说明写在 {}", dir.display());
    }
    let total: usize = list.iter().map(|c| c.1.ids.len()).sum();
    println!("涉及用例 {total} 条（按目标去重前），缩小失败 {} 个目标，归成 {} 类", *failed.lock().unwrap(), list.len());
    println!("{:<4} {:>6} {:>4}  {}", "序号", "用例数", "节点", "签名（结构；@目标节点:字段）");
    for (rank, (sig, m)) in list.iter().enumerate() {
        println!("{:<4} {:>6} {:>4}  {}", rank + 1, m.ids.len(), m.best.0.root.count(), sig);
    }
    ExitCode::SUCCESS
}

fn cmd_suite(args: &[String]) -> ExitCode {
    let out = PathBuf::from(opt(args, "out").expect("suite 需要 --out <文件.mbt>"));
    let opts = gen_opts(args);
    let (seed, from, count) = (number(args, "seed", 1u64), number(args, "from", 0u64), number(args, "count", 300u64));
    match suite::write_suite(&opts, seed, from, count, &out) {
        Ok((n, bytes)) => {
            eprintln!("写出 {n} 条用例，{} 字节，到 {}", bytes, out.display());
            ExitCode::SUCCESS
        }
        Err(e) => {
            eprintln!("写文件失败：{e}");
            ExitCode::from(1)
        }
    }
}
