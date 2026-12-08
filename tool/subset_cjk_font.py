#!/usr/bin/env python3
"""从全量霞鹜文楷中裁剪出本应用 UI 需要的字形子集。

用法（仓库根目录）:
    python tool/subset_cjk_font.py

输入: .fontwork/LXGWWenKaiScreen.ttf  (v1.530 官方 Release，OFL 许可)
输出: assets/fonts/LXGWWenKaiScreen-Subset.ttf

字集来源: lib/ 下所有 .dart 里出现过的字符 + 全部可打印 ASCII。
运行时动态内容（如含中文的用户路径）不在此列，由 fontFamilyFallback 回退系统字体渲染。
改了 UI 文案后重跑本脚本即可。
"""

import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCE = ROOT / ".fontwork" / "LXGWWenKaiScreen.ttf"
OUTPUT = ROOT / "assets" / "fonts" / "LXGWWenKaiScreen-Subset.ttf"

chars = {chr(c) for c in range(0x20, 0x7F)}
for dart in (ROOT / "lib").rglob("*.dart"):
    chars.update(dart.read_text(encoding="utf-8"))

text_file = ROOT / ".fontwork" / "charset.txt"
text_file.write_text("".join(sorted(chars)), encoding="utf-8")

subprocess.run(
    [
        sys.executable,
        "-m",
        "fontTools.subset",
        str(SOURCE),
        f"--text-file={text_file}",
        f"--output-file={OUTPUT}",
        "--layout-features=*",
        "--name-IDs=*",
        "--notdef-glyph",
        "--notdef-outline",
        "--recommended-glyphs",
    ],
    check=True,
)

kb = lambda p: p.stat().st_size // 1024  # noqa: E731

# 自检：子集必须真的含有 UI 里出现的字，否则界面上会看到方块
from fontTools.ttLib import TTFont  # noqa: E402

cmap = TTFont(OUTPUT).getBestCmap()
missing = sorted({c for c in chars if c.strip() and ord(c) not in cmap})
assert not missing, f"子集缺字: {''.join(missing[:40])}"

print(f"{len(chars)} 个字符 -> {OUTPUT.relative_to(ROOT)} {kb(OUTPUT)} KB "
      f"(原始 {kb(SOURCE)} KB)")
