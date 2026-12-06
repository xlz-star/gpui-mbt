///|
/// 取完一个流：所有行，以及结束码。
fn drain(stream : @background.Stream) -> (Array[String], Int32) {
  let lines = []
  while true {
    match stream.wait_recv() {
      Message(bytes) => lines.push(@utf8.decode_lossy(bytes))
      Finished(code) => return (lines, code)
    }
  }
  abort("unreachable")
}

///|
test "子进程：按行读标准输出和标准错误，最后一行没有换行也送出，结束码是退出码" {
  let child = @process.spawn("/bin/sh", [
    "-c", "printf 'a\\nb\\r\\nc'; printf 'oops\\n' >&2; exit 3",
  ])
  assert_eq(drain(child.stdout()), (["a", "b", "c"], 3))
  assert_eq(drain(child.stderr()), (["oops"], 3))
}

///|
test "子进程：写标准输入（UTF-8），关闭后子进程读到结尾正常退出" {
  let child = @process.spawn("cat", [])
  child.write_line("你好 hello")
  match child.stdout().wait_recv() {
    Message(bytes) => assert_eq(@utf8.decode_lossy(bytes), "你好 hello")
    _ => fail("应该先收到一行")
  }
  child.close_stdin()
  assert_eq(drain(child.stdout()), ([], 0))
}

///|
test "子进程：在指定目录下运行" {
  let child = @process.spawn("/bin/pwd", [], cwd="/usr")
  assert_eq(drain(child.stdout()), (["/usr"], 0))
}

///|
/// 调用 `f`，它报 `ProcessError` 时返回 true。
fn raises_process_error(f : () -> Unit raise @process.ProcessError) -> Bool {
  try {
    f()
    false
  } catch {
    @process.ProcessError(_) => true
  }
}

///|
test "子进程：程序不存在、参数里有 NUL 时报错" {
  assert_true(
    raises_process_error(() => {
      @process.spawn("gpui-mbt-no-such-program", []) |> ignore
    }),
  )
  assert_true(
    raises_process_error(() => @process.spawn("echo", ["a\u{0}b"]) |> ignore),
  )
}

///|
test "子进程：kill 结束整个进程组，结束码是 128 + SIGTERM；之后写入报错" {
  // sh 再启动一个 sleep：只结束 sh 的话 sleep 还拿着输出管道，读不到结尾
  let child = @process.spawn("/bin/sh", ["-c", "sleep 30; echo late"])
  child.kill()
  assert_eq(drain(child.stdout()), ([], 143))
  assert_true(raises_process_error(() => child.write_line("x")))
}

///|
test "子进程：超长的一行完整送出" {
  let child = @process.spawn("/bin/sh", [
    "-c", "head -c 200000 /dev/zero | tr '\\000' x; echo",
  ])
  let (lines, code) = drain(child.stdout())
  assert_eq(code, 0)
  assert_eq(lines.length(), 1)
  assert_eq(lines[0].length(), 200000)
}

///|
test "子进程：对象被释放后关闭标准输入，排队的数据照样写完，子进程读到结尾退出，输出流照常读完" {
  let stdout = {
    let child = @process.spawn("/bin/sh", ["-c", "cat; echo done"])
    child.stdout()
  }
  assert_eq(drain(stdout), (["done"], 0))
  let stdout = {
    let child = @process.spawn("/bin/sh", ["-c", "cat; echo done"])
    child.write_line("最后一行")
    child.stdout()
  }
  assert_eq(drain(stdout), (["最后一行", "done"], 0))
}

///|
test "子进程：写入不等子进程读，超过管道缓冲区也立即返回；按顺序写完后才关闭标准输入" {
  let dir = drain(@process.spawn("mktemp", ["-d"]).stdout()).0[0]
  let flag = "\{dir}/go"
  // 子进程等标记文件出现后才开始读标准输入
  let child = @process.spawn("/bin/sh", [
    "-c", "while [ ! -e \"$1\" ]; do sleep 0.01; done; cut -c1", "sh", flag,
  ])
  // 每行 40 万字节，远超 64 KB 的管道缓冲区；同步写的话这里会一直卡住
  for c in ["a", "b", "c"] {
    child.write_line(c.repeat(400000))
  }
  child.close_stdin()
  assert_true(raises_process_error(() => child.write_line("x")))
  assert_eq(drain(@process.spawn("touch", [flag]).stdout()).1, 0)
  assert_eq(drain(child.stdout()), (["a", "b", "c"], 0))
  drain(@process.spawn("rm", ["-r", dir]).stdout()) |> ignore
}
