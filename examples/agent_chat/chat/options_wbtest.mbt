///|
fn parse(text : String) -> Json {
  @json.parse(text) catch {
    e => abort("测试数据不是合法 JSON：\{e}")
  }
}

///|
test "设置项：只认 select，分组的值展开；命令里的技能单独认出来" {
  let options = parse_config_options(
    parse(
      (
        #|{"configOptions":[
        #|  {"id":"mode","name":"Mode","category":"mode","type":"select","currentValue":"plan",
        #|   "options":[{"value":"default","name":"Default"},{"value":"plan","name":"Plan","description":"只读"}]},
        #|  {"id":"model","name":"Model","category":"model","type":"select","currentValue":"b",
        #|   "options":[{"group":"g1","name":"G1","options":[{"value":"a","name":"A"}]},
        #|              {"group":"g2","name":"G2","options":[{"value":"b","name":"B"}]}]},
        #|  {"id":"brave","name":"Brave","type":"boolean","currentValue":true}
        #|]}
      ),
    ),
  )
  assert_eq(options.map(o => o.id), ["mode", "model"])
  assert_eq(options[0].current_name(), "Plan")
  assert_eq(options[0].choices[1].description, "只读")
  assert_eq(options[1].choices.map(c => c.value), ["a", "b"])
  assert_eq(options[1].current_name(), "B")
  let commands = parse_commands(
    parse(
      (
        #|{"availableCommands":[
        #|  {"name":"compact","description":"压缩","input":{"hint":"[focus]"}},
        #|  {"name":"skill:review","description":"审查"}
        #|]}
      ),
    ),
  )
  assert_eq(commands.map(c => (c.name, c.hint, c.is_skill())), [
    ("compact", "[focus]", false),
    ("skill:review", "", true),
  ])
}

///|
test "权限档位：逐项审批都问；完全访问只选“允许这一次”；自动批准编辑只批工作目录里的编辑" {
  let options : Array[PermissionOption] = [
    { id: "always", name: "Allow session", kind: "allow_always", },
    { id: "once", name: "Allow once", kind: "allow_once", },
    { id: "no", name: "Decline", kind: "reject_once", },
  ]
  let cwd = "/work/repo"
  let choose = (mode, kind, paths : Array[String]) => {
    auto_approve(mode, kind, paths, cwd, options).map(o => o.id)
  }
  assert_eq(choose(Supervised, "edit", ["/work/repo/a.mbt"]), None)
  assert_eq(choose(FullAccess, "execute", []), Some("once"))
  assert_eq(
    choose(AcceptEdits, "edit", ["/work/repo/a.mbt", "/work/repo/b/c"]),
    Some("once"),
  )
  assert_eq(choose(AcceptEdits, "execute", ["/work/repo/a.mbt"]), None)
  // 工作目录外、绕出去、没说改哪个文件的编辑都要问
  assert_eq(choose(AcceptEdits, "edit", ["/work/repo2/a.mbt"]), None)
  assert_eq(choose(AcceptEdits, "edit", ["/work/repo/../x"]), None)
  assert_eq(choose(AcceptEdits, "edit", []), None)
  // 只给了“以后都允许”时才选它
  assert_eq(
    auto_approve(FullAccess, "edit", [], cwd, [options[0], options[2]]).map(o => {
      o.id
    }),
    Some("always"),
  )
}

///|
test "补全触发：/ 和 $ 只在开头；@ 前面不是英文字母数字就算；光标在词中间不触发" {
  let at = (text : String, caret : Int32) => {
    find_completion(text, caret).map(c => {
      let kind = match c.kind {
        Command => "/"
        Skill => "$"
        File => "@"
      }
      (kind, c.start, c.query)
    })
  }
  assert_eq(at("/comp", 5), Some(("/", 0, "comp")))
  assert_eq(at("$rev", 4), Some(("$", 0, "rev")))
  assert_eq(at("看看 /comp", 8), None)
  assert_eq(at("看看 @ui/te", 9), Some(("@", 3, "ui/te")))
  assert_eq(at("a@b", 3), None)
  assert_eq(at("@ui x", 2), None)
  assert_eq(at("@ui x", 3), Some(("@", 0, "ui")))
  assert_eq(at("第一行\n@md", 7), Some(("@", 4, "md")))
  assert_eq(at("看看@ui", 5), Some(("@", 2, "ui")))
  assert_eq(at("看（@ui）", 5), Some(("@", 2, "ui")))
  assert_eq(at("/ab @x", 6), Some(("@", 4, "x")))
  assert_eq(at("/", 1), Some(("/", 0, "")))
  assert_eq(at("hello ", 6), None)
  assert_eq(at("@x", 0), None)
}

///|
test "文件列表：收下各级目录；模糊匹配文件名优先，空查询按层级浅排" {
  let index = FileIndex::new()
  for
    line in [
      "ui/text_input.mbt", "ui/text.mbt", "text/text_system.mbt", "./README.md",
      "examples/agent_chat/chat/composer.mbt\r",
    ] {
    index.add(line)
  }
  assert_true(index.known.contains("examples/agent_chat/"))
  assert_true(index.known.contains("README.md"))
  assert_eq(index.search("txtin", 3), ["ui/text_input.mbt"])
  assert_eq(index.search("text", 2), ["text/", "ui/text.mbt"])
  assert_eq(index.search("comp", 1), ["examples/agent_chat/chat/composer.mbt"])
  assert_eq(index.search("", 3), ["README.md", "examples/", "text/"])
  assert_eq(index.search("zzz", 3), [])
}

///|
test "引用：在文件列表里的 @路径附成 resource_link，结尾标点去掉，非 ASCII 编码" {
  let index = FileIndex::new()
  index.add("docs/设计 v2.md")
  index.add("ui/text.mbt")
  let links = index.links(
    "看 @ui/text.mbt，还有 @docs/ 和 @不存在.md 以及 @ui/text.mbt", "/work/repo/",
  )
  assert_eq(links.length(), 2)
  assert_eq(links[0], {
    "type": "resource_link",
    "uri": "file:///work/repo/ui/text.mbt",
    "name": "ui/text.mbt",
  })
  assert_eq(links[1].stringify().contains("\"name\":\"docs/\""), true)
  // 紧跟中文、句末带句号的引用也认；邮件地址不算
  assert_eq(index.links("看看@ui/text.mbt。", "/w").length(), 1)
  assert_eq(index.links("me@ui/text.mbt", "/w").length(), 0)
  assert_eq(
    file_uri("/work", "docs/设计 v2.md"),
    "file:///work/docs/%E8%AE%BE%E8%AE%A1%20v2.md",
  )
}
