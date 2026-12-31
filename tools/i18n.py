#!/usr/bin/env python3
"""Translation tooling for Hopernova (see scripts/i18n.gd).

  tools/i18n.py keys              list every English key the scripts use
  tools/i18n.py check             each i18n/<code>.json against the keys: missing, stale,
                                  placeholders (%s %d %%, in the same order) and line breaks
  tools/i18n.py fonts <src-dir>   cut assets/fonts/NotoSans*-subset.ttf from the full Noto
                                  fonts in <src-dir> to the characters the translations use

Keys are found in I18n.t("...") and I18n.k("...") calls, and in every text literal on a line
that ends with "# i18n" (constant tables translated where they are shown). `check` exits
non-zero on any problem. `fonts` needs fontTools: uv run --with fonttools tools/i18n.py fonts DIR
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPTS = ROOT / "scripts"
I18N = ROOT / "i18n"
FONTS = ROOT / "assets" / "fonts"

LIT = re.compile(r'"((?:[^"\\]|\\.)*)"')
CALL = re.compile(r'I18n\.[tk]\(\s*"((?:[^"\\]|\\.)*)"\s*\)')
PLACEHOLDER = re.compile(r"%(?:%|[-+0#]*\d*(?:\.\d+)?[dsfx])")

# The same line metrics as the symbol fonts (per 1000 em): Godot sizes a line by the
# tallest font in the fallback chain.
ASCENT, DESCENT = 1069, 293

# Script fonts: language, output name, source file, variable-font weight (None: static).
SCRIPT_FONTS = [
    ("ar", "NotoSansArabic-subset.ttf", "NotoSansArabic-SemiBold.ttf", None),
    ("hi", "NotoSansDevanagari-subset.ttf", "NotoSansDevanagari-SemiBold.ttf", None),
    ("zh", "NotoSansSC-subset.ttf", "NotoSansSC[wght].ttf", 600),
    ("ja", "NotoSansJP-subset.ttf", "NotoSansJP[wght].ttf", 600),
    ("ko", "NotoSansKR-subset.ttf", "NotoSansKR[wght].ttf", 600),
]


def unescape(s: str) -> str:
    return s.encode("utf-8").decode("unicode_escape").encode("latin-1").decode("utf-8")


def is_text(s: str) -> bool:
    if "_" in s or "://" in s:
        return False
    return re.search(r"[A-Z]", s) is not None or re.search(r"[A-Za-z]+ [A-Za-z]+", s) is not None


def keys() -> list:
    found = set()
    for path in sorted(SCRIPTS.rglob("*.gd")):
        for line in path.read_text(encoding="utf-8").splitlines():
            if line.lstrip().startswith("#"):
                continue
            for m in CALL.finditer(line):
                found.add(unescape(m.group(1)))
            if line.rstrip().endswith("# i18n"):
                code = line.split("# i18n")[0]
                for m in LIT.finditer(code):
                    if is_text(m.group(1)):
                        found.add(unescape(m.group(1)))
    return sorted(found)


def languages() -> list:
    src = (SCRIPTS / "i18n.gd").read_text(encoding="utf-8")
    block = src.split("const LANGUAGES")[1].split("]\n")[0]
    return re.findall(r'\["([a-z]+)", "([^"]+)"\]', block)


def check() -> int:
    want = keys()
    problems = 0
    for code, _name in languages():
        if code == "en":
            continue
        path = I18N / f"{code}.json"
        if not path.exists():
            print(f"{code}: no {path.name}")
            problems += 1
            continue
        data = json.loads(path.read_text(encoding="utf-8"))
        missing = [k for k in want if not str(data.get(k, "")).strip()]
        stale = [k for k in data if k not in want]
        for k in missing:
            print(f"{code}: missing  {k!r}")
        for k in stale:
            print(f"{code}: stale    {k!r}")
        for k, v in data.items():
            if k not in want or not v:
                continue
            if PLACEHOLDER.findall(k) != PLACEHOLDER.findall(v):
                print(f"{code}: placeholders differ  {k!r} -> {v!r}")
                problems += 1
            if k.count("\n") != v.count("\n"):
                print(f"{code}: line breaks differ  {k!r}")
                problems += 1
        problems += len(missing) + len(stale)
    print(f"{len(want)} keys, {len(languages()) - 1} translations, {problems} problems")
    return 1 if problems else 0


def fonts(src_dir: str) -> int:
    from fontTools import subset
    from fontTools.ttLib import TTFont
    from fontTools.varLib import instancer

    names = "".join(n for _c, n in languages())
    for code, out_name, src_name, weight in SCRIPT_FONTS:
        text = names + "0123456789%/:().,!?-—•… "
        path = I18N / f"{code}.json"
        if path.exists():
            text += "".join(json.loads(path.read_text(encoding="utf-8")).values())
        font = TTFont(str(Path(src_dir) / src_name))
        if weight is not None:
            font = instancer.instantiateVariableFont(font, {"wght": weight})
        opts = subset.Options()
        opts.layout_features = ["*"]
        opts.name_IDs = ["*"]
        opts.notdef_outline = True
        opts.hinting = False
        sub = subset.Subsetter(opts)
        sub.populate(text=text)
        sub.subset(font)
        upm = font["head"].unitsPerEm
        asc, desc = round(ASCENT * upm / 1000), round(DESCENT * upm / 1000)
        hhea, os2 = font["hhea"], font["OS/2"]
        hhea.ascent, hhea.descent, hhea.lineGap = asc, -desc, 0
        os2.sTypoAscender, os2.sTypoDescender, os2.sTypoLineGap = asc, -desc, 0
        os2.usWinAscent, os2.usWinDescent = asc, desc
        os2.fsSelection |= 1 << 7  # USE_TYPO_METRICS
        out = FONTS / out_name
        font.save(str(out))
        print(f"{out_name}: {len(font.getGlyphOrder())} glyphs, {out.stat().st_size // 1024} KB")
    return 0


def main() -> int:
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "keys":
        print(json.dumps(keys(), ensure_ascii=False, indent=1))
        return 0
    if cmd == "check":
        return check()
    if cmd == "fonts" and len(sys.argv) > 2:
        return fonts(sys.argv[2])
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main())
