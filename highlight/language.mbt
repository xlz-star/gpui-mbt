// 语言识别：文件路径、Markdown 围栏的语言名 -> `bobzhang/codemirror-lang` 认识的
// 语言名。返回的名字可以直接交给 `Highlighter::new` 和 `tokenize`，也适合
// 显示在代码块的标题栏。

///|
/// 扩展名（小写、不带点）对应的语言。
let language_extensions : Array[(String, Array[String])] = [
  ("moonbit", ["mbt", "mbti", "moon"]),
  ("typescript", ["ts", "mts", "cts"]),
  ("tsx", ["tsx"]),
  ("javascript", ["js", "mjs", "cjs"]),
  ("jsx", ["jsx"]),
  ("json", ["json", "jsonc", "json5", "jsonl", "webmanifest"]),
  ("python", ["py", "pyi", "pyw"]),
  ("rust", ["rs"]),
  ("go", ["go"]),
  ("c", ["c", "h"]),
  ("cpp", ["cc", "cpp", "cxx", "c++", "hh", "hpp", "hxx", "h++", "ipp", "inl"]),
  ("csharp", ["cs"]),
  ("java", ["java"]),
  ("kotlin", ["kt", "kts"]),
  ("scala", ["scala", "sc"]),
  ("dart", ["dart"]),
  ("swift", ["swift"]),
  ("objective-c", ["m"]),
  ("objective-c++", ["mm"]),
  ("ruby", ["rb", "rake", "gemspec", "podspec", "ru"]),
  ("php", ["php", "phtml"]),
  ("shell", ["sh", "bash", "zsh", "ksh", "fish", "command"]),
  ("powershell", ["ps1", "psm1", "psd1"]),
  ("lua", ["lua"]),
  ("perl", ["pl", "pm", "t"]),
  ("r", ["r"]),
  ("julia", ["jl"]),
  ("sql", ["sql"]),
  ("html", ["html", "htm", "xhtml"]),
  (
    "xml",
    ["xml", "svg", "plist", "xsd", "xsl", "xslt", "rss", "atom", "csproj"],
  ),
  ("css", ["css"]),
  ("scss", ["scss"]),
  ("less", ["less"]),
  ("sass", ["sass"]),
  ("stylus", ["styl"]),
  ("vue", ["vue"]),
  ("yaml", ["yml", "yaml"]),
  ("toml", ["toml"]),
  ("properties", ["properties", "ini", "cfg", "conf", "env"]),
  ("markdown", ["md", "markdown", "mdx"]),
  ("diff", ["diff", "patch"]),
  ("protobuf", ["proto"]),
  ("cmake", ["cmake"]),
  ("dockerfile", ["dockerfile"]),
  ("groovy", ["groovy", "gradle"]),
  ("haskell", ["hs"]),
  ("ocaml", ["ml", "mli"]),
  ("fsharp", ["fs", "fsi", "fsx"]),
  ("clojure", ["clj", "cljs", "cljc", "edn"]),
  ("erlang", ["erl", "hrl"]),
  ("commonlisp", ["lisp", "lsp", "cl", "el"]),
  ("scheme", ["scm", "ss", "rkt"]),
  ("elm", ["elm"]),
  ("coffeescript", ["coffee"]),
  ("latex", ["tex", "sty", "cls"]),
  ("tcl", ["tcl"]),
  ("pascal", ["pas", "pp"]),
  ("fortran", ["f", "f90", "f95", "f03", "for"]),
  ("verilog", ["v", "sv", "svh"]),
  ("vhdl", ["vhd", "vhdl"]),
  ("wast", ["wat", "wast"]),
  ("glsl", ["glsl", "vert", "frag", "comp"]),
]

///|
/// Markdown 围栏里常见的别名和写法（小写）。`bobzhang/codemirror-lang` 自己
/// 认识的名字（`ts`、`js`、`sh`、`rs`、`py`、`yml`、`mbt`）不用再列。
let fence_aliases : Array[(String, Array[String])] = [
  ("javascript", ["mjs", "cjs", "node", "nodejs"]),
  ("typescript", ["mts", "cts"]),
  ("json", ["jsonc", "jsonl", "jsonlines", "webmanifest"]),
  (
    "shell",
    [
      "zsh", "ksh", "fish", "console", "shell-session", "shellsession", "terminal",
      "sh-session", "shellscript", "command",
    ],
  ),
  ("shell", ["make", "makefile", "mk", "mak"]),
  ("kotlin", ["kt", "kts"]),
  ("csharp", ["cs", "c-sharp"]),
  ("cpp", ["cc", "cxx", "hpp", "hh", "hxx"]),
  ("c", ["h"]),
  ("go", ["golang"]),
  ("ruby", ["rb"]),
  ("html", ["htm", "xhtml", "vue-html"]),
  ("xml", ["svg", "plist", "xsd", "xsl", "xslt", "rss"]),
  ("diff", ["patch", "udiff"]),
  ("dockerfile", ["docker", "containerfile"]),
  ("properties", ["ini", "cfg", "conf", "env", "dotenv"]),
  ("protobuf", ["proto", "proto3"]),
  ("latex", ["tex"]),
  ("powershell", ["ps1", "pwsh"]),
  ("wast", ["wasm", "wat"]),
  ("moonbit", ["mbt", "mbti"]),
  ("python", ["py", "py3", "python3", "pyi"]),
  ("haskell", ["hs"]),
  ("ocaml", ["ml"]),
  ("fsharp", ["fs"]),
  ("clojure", ["clj", "cljs"]),
  ("commonlisp", ["lisp", "elisp", "emacs-lisp"]),
  ("objective-c", ["objc", "obj-c", "objectivec"]),
  ("groovy", ["gradle"]),
  ("perl", ["pl"]),
  ("markdown", ["md", "mdx"]),
  ("yaml", ["yml"]),
  ("rust", ["rs"]),
]

///|
/// 围栏里写了这些名字，明确表示不要着色。
let plain_names : Array[String] = [
  "", "text", "txt", "plain", "plaintext", "none", "output", "log", "logs", "stdout",
  "stderr", "raw",
]

///|
/// 完整的文件名（小写）对应的语言。
let language_filenames : Array[(String, Array[String])] = [
  ("dockerfile", ["dockerfile", "containerfile"]),
  // Makefile 没有专门的模式，按 shell 着色：注释、字符串、变量和配方里的命令
  // 都对得上
  (
    "shell",
    [
      "makefile", "gnumakefile", "bsdmakefile", ".bashrc", ".bash_profile", ".bash_logout",
      ".zshrc", ".zshenv", ".zprofile", ".profile", ".envrc",
    ],
  ),
  ("cmake", ["cmakelists.txt"]),
  (
    "ruby",
    ["gemfile", "rakefile", "podfile", "vagrantfile", "guardfile", "brewfile"],
  ),
  ("groovy", ["jenkinsfile"]),
  ("toml", ["cargo.lock", "pipfile"]),
  ("nginx", ["nginx.conf"]),
  ("properties", [".env", ".editorconfig", ".gitconfig", ".gitattributes"]),
  // moon.pkg / moon.mod / moon.work 的写法和 MoonBit 一样
  ("moonbit", ["moon.pkg", "moon.mod", "moon.work"]),
]

///|
fn table_map(table : Array[(String, Array[String])]) -> Map[String, String] {
  let map : Map[String, String] = Map([])
  for entry in table {
    let (language, keys) = entry
    for key in keys {
      map[key] = language
    }
  }
  map
}

///|
let extension_map : Map[String, String] = table_map(language_extensions)

///|
let alias_map : Map[String, String] = table_map(fence_aliases)

///|
let filename_map : Map[String, String] = table_map(language_filenames)

///|
/// `name` 是 `tokenize` 认识的语言名吗（空源码只花一点点时间）。
fn is_known(name : String) -> Bool {
  @codemirror.tokenize(name, "") is Some(_)
}

///|
/// 由文件路径识别语言：先看完整的文件名（`Dockerfile`、`Makefile`、
/// `CMakeLists.txt`、`.bashrc`），再看扩展名；大小写不敏感。不认识的返回
/// `None`。返回的名字可以交给 `Highlighter::new`。
pub fn language_for_path(path : String) -> String? {
  let slash = path.rev_find("/")
  let name = (match slash {
    Some(i) => path.clamped_view(start=i + 1).to_owned()
    None => path
  }).to_lower()
  guard !name.is_empty() else { return None }
  if filename_map.get(name) is Some(language) {
    return Some(language)
  }
  // `Dockerfile.dev`、`dockerfile.prod`
  if name.has_prefix("dockerfile.") {
    return Some("dockerfile")
  }
  // 点开头的文件（`.gitignore`）没有扩展名
  match name.rev_find(".") {
    Some(i) if i > 0 && i + 1 < name.length() =>
      extension_map.get(name.clamped_view(start=i + 1).to_owned())
    _ => None
  }
}

///|
/// 由 Markdown 围栏的信息串（```` ```ts title="a.ts" ```` 里 ```` ``` ```` 后面的
/// 部分）识别语言：取第一个词，认 `language-ts`、`{.python}`、`rust,no_run`、
/// `ts{1,3}` 这些写法，别名（`ts`、`sh`、`yml`、`jsonc`、`mbt`）换成规范名。
/// 空的、`text` 一类和不认识的返回 `None`。
pub fn language_for_fence(info : String) -> String? {
  let info = info.trim().to_owned()
  // 第一个词：空白、`,`、`{`、`;`、`:` 之前
  let mut end = 0
  let mut start = 0
  // 开头的 `{`、`.`（Pandoc、knitr 的 `{.python}`、`{r}`）跳过
  while start < info.length() && (info[start] == '{' || info[start] == '.') {
    start += 1
  }
  end = start
  while end < info.length() {
    match info[end] {
      ' ' | '\t' | ',' | '{' | '}' | ';' | ':' | '=' => break
      _ => end += 1
    }
  }
  let mut word = info.clamped_view(start~, end~).to_owned().to_lower()
  if word.has_prefix("language-") {
    word = word.clamped_view(start=9).to_owned()
  } else if word.has_prefix("lang-") {
    word = word.clamped_view(start=5).to_owned()
  }
  if plain_names.contains(word) {
    return None
  }
  let name = match alias_map.get(word) {
    Some(canonical) => canonical
    None => canonical_name(word)
  }
  if is_known(name) {
    Some(name)
  } else {
    None
  }
}

///|
/// `tokenize` 认识、但名字不够规范的写法换成规范名；其余原样返回。
fn canonical_name(name : String) -> String {
  match name {
    "ts" => "typescript"
    "js" | "ecmascript" => "javascript"
    "sh" | "bash" => "shell"
    "rs" => "rust"
    "py" => "python"
    "yml" => "yaml"
    "mbt" => "moonbit"
    "md" => "markdown"
    "golang" => "go"
    "c++" => "cpp"
    "c#" => "csharp"
    "f#" => "fsharp"
    "objc" => "objective-c"
    "objcpp" => "objective-c++"
    "coffee" => "coffeescript"
    "common-lisp" => "commonlisp"
    "proto" => "protobuf"
    "docker" => "dockerfile"
    "tex" => "latex"
    "wat" => "wast"
    _ => name
  }
}
