"""由 gpui-kit 的主题源码生成 kit 包的 `theme_color.mbt`、`palette.mbt`、
`default_theme.mbt`。

用法（在仓库根目录，gpui-kit 取自 https://github.com/longbridge/gpui-kit ，
现有文件按提交 3a368a7 生成）：

    uv run python -I scripts/gen_kit_theme.py <gpui-kit>/crates/component/src/theme kit
    moon fmt
"""
import json
import re
import sys

src, out = sys.argv[1], sys.argv[2]
schema = open(f"{src}/schema.rs").read()
colors_json = json.load(open(f"{src}/default-colors.json"))
themes_json = json.load(open(f"{src}/default-theme.json"))

# ---- config fields: (field, key) ----
block = schema[schema.index("pub struct ThemeConfigColors") :]
block = block[: block.index("\n}\n")]
fields = []
rename = None
for line in block.splitlines():
    line = line.strip()
    m = re.match(r'#\[serde\(rename = "([^"]+)"', line)
    if m:
        rename = m.group(1)
        continue
    m = re.match(r"(?:pub(?:\(crate\))? )?([a-z_0-9]+): Option<", line)
    if m:
        fields.append((m.group(1), rename or m.group(1)))
        rename = None
key_of = dict(fields)

# ---- apply_config body ----
body = schema[schema.index("pub(crate) fn apply_config(") :]
body = body[body.index("apply_background_color!(background);") :]
body = body[: body.index("// TODO: Apply default fallback colors to highlight.")]
# join multi-line macro calls
calls = re.findall(
    r"(apply_(background_)?color!\((.*?)\);|let (\w+) = (.*?);)", body, re.S
)


def tokenize(s):
    return re.findall(r"[A-Za-z_][A-Za-z_0-9]*|\d+\.\d*|\d+|[().,{}]|\S", s)


class P:
    def __init__(self, s):
        self.t = tokenize(s)
        self.i = 0

    def peek(self):
        return self.t[self.i] if self.i < len(self.t) else None

    def next(self):
        tok = self.t[self.i]
        self.i += 1
        return tok

    def expect(self, tok):
        got = self.next()
        assert got == tok, (got, tok, self.t)

    def expr(self):
        tok = self.peek()
        if tok == "if":
            self.next()
            # if config.mode.is_dark() { a } else { b }
            cond = []
            while self.peek() != "{":
                cond.append(self.next())
            assert "".join(cond) == "config.mode.is_dark()", cond
            self.expect("{")
            a = self.expr()
            self.expect("}")
            self.expect("else")
            self.expect("{")
            b = self.expr()
            self.expect("}")
            return f"(if is_dark {{ {a} }} else {{ {b} }})"
        if tok in ("self", "tokens"):
            self.next()
            self.expect(".")
            base = "self." + self.next()
            if tok == "tokens":
                # 回退值里的 `tokens.x` 取的是令牌，只会单独出现，不带方法调用
                assert self.peek() is None, self.t
        elif re.match(r"\d", tok):
            base = self.next()
            if "." not in base:
                base += ".0"
            return base
        else:
            name = self.next()
            base = {
                "transparent": "transparent",
                "active_darken": "active_darken",
                "hover_opacity": "hover_opacity",
                "button_background": "button_background",
            }[name]
        while self.peek() == ".":
            self.next()
            method = self.next()
            self.expect("(")
            args = []
            while self.peek() != ")":
                args.append(self.expr())
                if self.peek() == ",":
                    self.next()
            self.expect(")")
            if method == "opacity":
                base = f"{base}.opacity({args[0]})"
            elif method in ("blend", "mix_oklab", "darken", "lighten"):
                base = f"{method}({base}, {', '.join(args)})"
            elif method == "into":
                pass
            else:
                raise ValueError(method)
        return base


lines = []
for whole, kind, args, var, value in calls:
    if var:
        if var in ("active_darken", "hover_opacity", "transparent"):
            continue
        assert var == "button_background", var
        lines.append(f"  let button_background = {P(value).expr()}")
        continue
    is_background = kind == "background_"
    args = " ".join(args.split())
    token_fallback = None
    if ", fallback = " in args:
        field, fallback = args.split(", fallback = ", 1)
        fallback = fallback.strip().rstrip(",")
        fb = P(fallback).expr()
        if re.fullmatch(r"tokens\.[a-z_0-9]+", fallback):
            token_fallback = "tokens." + fallback.split(".", 1)[1]
    else:
        field, fb = args, f"defaults.{args}"
    field = field.strip().rstrip(",")
    key = key_of[field]
    if is_background:
        if token_fallback is None:
            token_fallback = f"ThemeToken::solid({fb})"
        lines.append(f'  tokens.{field} = config.token("{key}", {token_fallback})')
        lines.append(f"  self.{field} = tokens.{field}.color")
    else:
        lines.append(f'  self.{field} = config.color("{key}", {fb})')
        lines.append(f"  tokens.{field} = ThemeToken::solid(self.{field})")

# ---- ThemeColor fields (order of the Rust struct) ----
tc = open(f"{src}/theme_color.rs").read()
tc = tc[tc.index("pub struct ThemeColor {") :]
tc = tc[: tc.index("\n}\n")]
tc_fields = re.findall(r"pub ([a-z_0-9]+): Hsla", tc)
config_key = {f: k for f, k in fields}

w = []
w.append("// 由 gpui-kit 的 `theme/schema.rs`、`theme_color.rs` 生成（Apache-2.0），不要手改。")
w.append("// 生成脚本：scripts/gen_kit_theme.py。")
w.append("")
w.append("///|")
w.append("/// 主题里的全部颜色。每个字段注释里是主题配置里对应的键，没给时按")
w.append("/// `ThemeColor::apply_config` 里的规则从别的颜色推出来。")
w.append("#derive(Eq, Debug)")
w.append("pub(all) struct ThemeColor {")
for f in tc_fields:
    w.append(f'  /// 配置键 `{config_key[f]}`')
    w.append(f"  mut {f} : @scene.Rgba")
w.append("}")
w.append("")
w.append("///|")
w.append("/// 所有颜色都是透明黑，推导默认主题时的起点。")
w.append("pub fn ThemeColor::zero() -> ThemeColor {")
w.append("  {")
for f in tc_fields:
    w.append(f"    {f}: @scene.transparent,")
w.append("  }")
w.append("}")
w.append("")
w.append("///|")
w.append("/// 复制一份：`ThemeColor` 是引用类型，要留快照时用它。")
w.append("pub fn ThemeColor::copy(self : ThemeColor) -> ThemeColor {")
w.append("  {")
for f in tc_fields:
    w.append(f"    {f}: self.{f},")
w.append("  }")
w.append("}")
w.append("")
w.append("///|")
w.append("/// 主题令牌：和 `ThemeColor` 同样的字段，每个字段是 `ThemeToken`——代表色加")
w.append("/// 实际用来画的背景，背景可以是渐变。组件画底色时读令牌，画文字、边框等纯色时")
w.append("/// 读 `ThemeColor`；主题文件里只有底色类的键可以写成渐变，`ThemeColor` 里对应的")
w.append("/// 字段始终是代表色（渐变的起点色）。")
w.append("#derive(Eq, Debug)")
w.append("pub(all) struct ThemeTokens {")
for f in tc_fields:
    w.append(f"  mut {f} : ThemeToken")
w.append("}")
w.append("")
w.append("///|")
w.append("/// 每个字段都是对应颜色的纯色令牌。")
w.append("pub fn ThemeTokens::from_colors(colors : ThemeColor) -> ThemeTokens {")
w.append("  {")
for f in tc_fields:
    w.append(f"    {f}: ThemeToken::solid(colors.{f}),")
w.append("  }")
w.append("}")
w.append("")
w.append("///|")
w.append("/// 复制一份：`ThemeTokens` 是引用类型，要留快照时用它。")
w.append("pub fn ThemeTokens::copy(self : ThemeTokens) -> ThemeTokens {")
w.append("  {")
for f in tc_fields:
    w.append(f"    {f}: self.{f},")
w.append("  }")
w.append("}")
w.append("")
w.append("///|")
w.append("/// 编辑之后让令牌和 `colors` 重新一一对应，参数是编辑前两者的样子。")
w.append("///")
w.append("/// 在 `colors` 上改过的字段以它为准：令牌对不上这个颜色时，令牌变成这个纯色，")
w.append("/// 丢掉它原有的渐变（调用者要的就是这个纯色）。只在令牌上改过的字段把它的代表色")
w.append("/// 写回 `colors`。两边都被设成同一个颜色的字段（应用主题配置就是这样）保留令牌，")
w.append("/// 所以主题文件里的渐变不会丢；没改过的字段也保留。")
w.append("pub fn ThemeTokens::reconcile(")
w.append("  self : ThemeTokens,")
w.append("  colors : ThemeColor,")
w.append("  colors_before : ThemeColor,")
w.append("  tokens_before : ThemeTokens,")
w.append(") -> Unit {")
for f in tc_fields:
    w.append(f"  if colors.{f} != colors_before.{f} {{")
    w.append(f"    if self.{f}.color != colors.{f} {{")
    w.append(f"      self.{f} = ThemeToken::solid(colors.{f})")
    w.append("    }")
    w.append(f"  }} else if self.{f} != tokens_before.{f} {{")
    w.append(f"    colors.{f} = self.{f}.color")
    w.append("  }")
w.append("}")
w.append("")
w.append("///|")
w.append("/// 按 `config` 设置全部颜色，并返回对应的令牌：配置里有的用配置的，没有的按规则")
w.append("/// 从已经定下的颜色推出来，没有规则的取 `defaults`。顺序和 gpui-kit 相同，后面的")
w.append("/// 规则会用到前面刚定下的颜色。")
w.append("///")
w.append("/// 底色类的键可以写成 `linear-gradient(...)`：令牌记下渐变，`self` 里只记起点色。")
w.append("/// 其余的键只认纯色。底色类字段的回退值是 `tokens.x` 时沿用那个令牌（包括它的")
w.append("/// 渐变），否则是回退颜色的纯色令牌。")
w.append("pub fn ThemeColor::apply_config(")
w.append("  self : ThemeColor,")
w.append("  config : ThemeConfig,")
w.append("  defaults : ThemeColor,")
w.append(") -> ThemeTokens {")
w.append("  let is_dark = config.mode is Dark")
w.append("  let active_darken : Float = if is_dark { 0.2 } else { 0.1 }")
w.append("  let hover_opacity : Float = 0.9")
w.append("  let transparent = @scene.transparent")
w.append("  let tokens = ThemeTokens::from_colors(defaults)")
w.extend(lines)
w.append("  // 选中的行、表格行和推出来的选区颜色保持半透明；渐变的每个色标各自钳，")
w.append("  // 主题自己给的选区底色原样使用")
w.append("  let list_active = clamp_token(")
w.append('    config.colors.get("list.active.background"),')
w.append("    self.list_active,")
w.append("    tokens.list_active.background,")
w.append("    0.2,")
w.append("  )")
w.append("  self.list_active = list_active.color")
w.append("  tokens.list_active = list_active")
w.append("  let table_active = clamp_token(")
w.append('    config.colors.get("table.active.background"),')
w.append("    self.table_active,")
w.append("    tokens.table_active.background,")
w.append("    0.2,")
w.append("  )")
w.append("  self.table_active = table_active.color")
w.append("  tokens.table_active = table_active")
w.append('  if config.colors.get("selection.background").bind(parse_theme_token) is None {')
w.append("    let selection = clamp_token(None, self.selection, tokens.selection.background, 0.3)")
w.append("    self.selection = selection.color")
w.append("    tokens.selection = selection")
w.append("  }")
w.append("  tokens")
w.append("}")
open(f"{out}/theme_color.mbt", "w").write("\n".join(w) + "\n")

# ---- palette ----
p = []
p.append("// Tailwind 调色板，由 gpui-kit 的 `theme/default-colors.json` 生成（scripts/gen_kit_theme.py），不要手改。")
p.append("")
p.append("///|")
p.append("/// 色阶的下标：50、100、200 ... 900、950。")
p.append("let palette_scales : Array[Int] = [50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950]")
p.append("")
p.append("///|")
p.append("/// Tailwind 调色板里 `name` 色系的各级颜色（0xRRGGBB），没有这个色系时为 `None`。")
p.append("fn palette_row(name : String) -> Array[UInt]? {")
p.append("  match name {")
for name, value in colors_json.items():
    if not isinstance(value, list):
        continue
    by_scale = {entry["scale"]: entry["hex"] for entry in value}
    hexes = []
    for scale in [50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950]:
        hexes.append("0x" + by_scale[scale][1:].upper() + "U")
    p.append(f'    "{name}" => Some([{", ".join(hexes)}])')
p.append("    _ => None")
p.append("  }")
p.append("}")
open(f"{out}/palette.mbt", "w").write("\n".join(p) + "\n")

# ---- default themes ----
d = []
d.append("// gpui-kit 的默认浅色、深色主题，由 `theme/default-theme.json` 生成（scripts/gen_kit_theme.py），不要手改。")
for theme in themes_json["themes"]:
    mode = theme["mode"]
    ident = "default_light_colors" if mode == "light" else "default_dark_colors"
    d.append("")
    d.append("///|")
    d.append(f'/// “{theme["name"]}”的颜色配置。')
    d.append(f"fn {ident}() -> Map[String, String] {{")
    d.append("  {")
    for k, v in theme["colors"].items():
        d.append(f'    "{k}": "{v}",')
    d.append("  }")
    d.append("}")
    extra = {k: v for k, v in theme.items() if k not in ("colors", "highlight", "name", "mode", "is_default")}
    if any(v is not None for v in extra.values()):
        d.append(f"// 其它设置：{json.dumps(extra, ensure_ascii=False)}")
open(f"{out}/default_theme.mbt", "w").write("\n".join(d) + "\n")
print(len(tc_fields), "fields;", len(lines), "rules")
