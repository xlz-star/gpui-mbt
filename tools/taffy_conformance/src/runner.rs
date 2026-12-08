//! 和 chicle 的原生运行器（MoonBit，`vendor/chicle/cmd/taffy_conformance`）通信。
//!
//! 协议很简单：运行器从标准输入一行读一条用例的 JSON，读到 EOF 为止，然后按同样的顺序
//! 每条输出一行 `{"nodes": [[x, y, w, h, cw, ch], ...]}`，出错时是 `{"error": "..."}`。
//! MoonBit 的标准输出不能主动冲刷，所以一批用例一次算完、进程退出时才输出。

use crate::model::Case;
use crate::taffy_run::Out;
use serde_json::Value;
use std::io::{BufRead, BufReader, Write};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::mpsc;

/// 一条用例没拿到 chicle 的结果。
#[derive(Debug, Clone)]
pub enum Failure {
    /// 运行器给这条用例返回了错误（布局抛错等）
    Error(String),
    /// 运行器没有给出这条用例的结果（进程中途退出等）
    Lost(String),
}

impl std::fmt::Display for Failure {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            Failure::Error(m) | Failure::Lost(m) => f.write_str(m),
        }
    }
}

pub struct Runner {
    exe: PathBuf,
}

impl Runner {
    pub fn new(exe: &Path) -> Self {
        Runner { exe: exe.to_path_buf() }
    }

    /// 一批用例，按输入顺序给出每条的结果。
    pub fn batch(&self, cases: &[&Case]) -> Vec<Result<Vec<Out>, Failure>> {
        let lines: Vec<String> = cases.iter().map(|c| serde_json::to_string(c).expect("case json")).collect();
        let outputs = self.spawn(&lines);
        if outputs.len() == cases.len() {
            return outputs;
        }
        // 运行器中途退出了：已经拿到的结果保留，其余的逐条重跑，把出问题的那条找出来
        cases
            .iter()
            .zip(&lines)
            .enumerate()
            .map(|(i, (c, line))| {
                if let Some(Ok(v)) = outputs.get(i) {
                    return Ok(v.clone());
                }
                self.spawn(std::slice::from_ref(line)).into_iter().next().unwrap_or_else(|| {
                    Err(Failure::Lost(format!("运行器没有给出结果（{c:?}）")))
                })
            })
            .collect()
    }

    pub fn one(&self, case: &Case) -> Result<Vec<Out>, Failure> {
        self.batch(&[case]).remove(0)
    }

    /// 启动一次运行器，喂进这些行，收回输出行；进程提前退出时输出的行数会比输入少。
    fn spawn(&self, lines: &[String]) -> Vec<Result<Vec<Out>, Failure>> {
        if lines.is_empty() {
            return vec![];
        }
        let mut child = match Command::new(&self.exe).stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn() {
            Ok(c) => c,
            Err(e) => return vec![Err(Failure::Lost(format!("启动运行器失败 {}: {e}", self.exe.display()))); lines.len()],
        };
        // 先用线程把输入全部写进去，再读输出：两边同时进行，不会卡在管道缓冲区上
        let mut stdin = child.stdin.take().expect("stdin");
        let (tx, rx) = mpsc::channel();
        let input = lines.iter().map(|l| format!("{l}\n")).collect::<String>();
        std::thread::spawn(move || {
            let _ = stdin.write_all(input.as_bytes());
            drop(stdin);
            let _ = tx.send(());
        });
        let outputs = BufReader::new(child.stdout.take().expect("stdout")).lines().map(|l| parse_output(&l.unwrap_or_default())).collect();
        let _ = rx.recv();
        let _ = child.wait();
        outputs
    }
}

fn parse_output(line: &str) -> Result<Vec<Out>, Failure> {
    let v: Value = match serde_json::from_str(line) {
        Ok(v) => v,
        Err(e) => return Err(Failure::Lost(format!("运行器的输出不是 JSON: {e}: {line}"))),
    };
    if let Some(err) = v.get("error") {
        return Err(Failure::Error(err.to_string()));
    }
    let nodes = v.get("nodes").and_then(|n| n.as_array()).ok_or_else(|| Failure::Lost(format!("运行器的输出没有 nodes: {line}")))?;
    nodes
        .iter()
        .map(|n| {
            let a = n.as_array().filter(|a| a.len() >= 6).ok_or_else(|| Failure::Lost("节点结果不是 6 个数字的数组".into()))?;
            let mut out = [0.0; 6];
            for (i, v) in a.iter().take(6).enumerate() {
                out[i] = v.as_f64().ok_or_else(|| Failure::Lost("节点结果不是数字".into()))?;
            }
            Ok(out)
        })
        .collect()
}
