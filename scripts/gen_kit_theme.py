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
calls = re.findall(r"(apply_(?:background_)?color!\((.*?)\);|let (\w+) = (.*?);)", body, re.S)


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
for whole, args, var, value in calls:
    if var:
        if var in ("active_darken", "hover_opacity", "transparent"):
            continue
        assert var == "button_background", var
        lines.append(f"  let button_background = {P(value).expr()}")
        continue
    args = " ".join(args.split())
    if ", fallback = " in args:
        field, fallback = args.split(", fallback = ", 1)
        fb = P(fallback).expr()
    else:
        field, fb = args, f"defaults.{args}"
    field = field.strip().rstrip(",")
    lines.append(f'  self.{field} = config.color("{key_of[field]}", {fb})')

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
w.append("/// 按 `config` 设置全部颜色：配置里有的用配置的，没有的按规则从已经定下的")
w.append("/// 颜色推出来，没有规则的取 `defaults`。顺序和 gpui-kit 相同，后面的规则会")
w.append("/// 用到前面刚定下的颜色。")
w.append("pub fn ThemeColor::apply_config(")
w.append("  self : ThemeColor,")
w.append("  config : ThemeConfig,")
w.append("  defaults : ThemeColor,")
w.append(") -> Unit {")
w.append("  let is_dark = config.mode is Dark")
w.append("  let active_darken : Float = if is_dark { 0.2 } else { 0.1 }")
w.append("  let hover_opacity : Float = 0.9")
w.append("  let transparent = @scene.transparent")
w.extend(lines)
w.append("  // 选中的行、表格行和推出来的选区颜色保持半透明")
w.append("  self.list_active = clamp_alpha(self.list_active, 0.2)")
w.append("  self.table_active = clamp_alpha(self.table_active, 0.2)")
w.append('  if config.colors.get("selection.background").bind(parse_color) is None {')
w.append("    self.selection = clamp_alpha(self.selection, 0.3)")
w.append("  }")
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
