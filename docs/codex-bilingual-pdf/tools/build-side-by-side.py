#!/usr/bin/env python3
r"""build-side-by-side.py — 将原文 PDF 与译文 PDF 合成为左右分栏双语 PDF。

左侧为原文、右侧为译文（可用 --swap 交换）。每半区以整页 XObject 方式
嵌入，不重排任何内容，结构极简，兼容 Zotero 内置 PDF.js 等严格渲染器。

用法:
    python build-side-by-side.py <原文.pdf> <译文.pdf> <输出.pdf> [--swap]

依赖:
    pymupdf。以下任一方式满足:
    1) 常规 Python: pip install pymupdf
    2) 翻译引擎自带便携 Python 直接运行（本脚本会自动探测引擎的
       site-packages, 支持 C:\cbr 短路径与 Zotero profile 默认路径两种
       安装位置, 无需任何手动配置）。

说明:
    译文 PDF 请使用引擎输出的 mono 版（纯译文页，与原文章节一一对应）。
    两份 PDF 页数不一致时，以较长者为准，缺页的一侧留白。
"""
from __future__ import annotations

import argparse
import glob
import os
import sys

try:
    import fitz  # pymupdf
except ImportError:
    # 自动探测翻译引擎便携包自带的 site-packages
    _patterns = [
        r"C:\cbr\.tools\*\pdf2zh\site-packages",
        os.path.expanduser(
            r"~\AppData\Roaming\Zotero\Zotero\Profiles\*"
            r"\codex-bilingual-runtime\.tools\*\pdf2zh\site-packages"
        ),
    ]
    for _pattern in _patterns:
        for _path in sorted(glob.glob(_pattern), key=len):
            sys.path.insert(0, _path)
    import fitz  # noqa: E402


def main() -> int:
    parser = argparse.ArgumentParser(description="Merge original and translated PDFs side by side")
    parser.add_argument("original", help="原文 PDF 路径")
    parser.add_argument("translated", help="译文 PDF 路径（mono 版）")
    parser.add_argument("output", help="输出 PDF 路径")
    parser.add_argument("--swap", action="store_true", help="译文放左侧（默认译文在右）")
    args = parser.parse_args()

    src = fitz.open(args.original)
    tr = fitz.open(args.translated)
    out = fitz.open()
    n = max(len(src), len(tr))

    for i in range(n):
        rect_src = src[i].rect if i < len(src) else None
        rect_tr = tr[i].rect if i < len(tr) else None
        present = [r for r in (rect_src, rect_tr) if r is not None]
        if not present:
            continue
        height = max(r.height for r in present)
        width = sum(r.width for r in present)
        page = out.new_page(width=width, height=height)
        halves = [(tr, rect_tr), (src, rect_src)] if args.swap else [(src, rect_src), (tr, rect_tr)]
        x = 0.0
        for doc, rect in halves:
            if rect is None:
                continue
            page.show_pdf_page(fitz.Rect(x, 0, x + rect.width, height), doc, i)
            x += rect.width

    out.save(args.output, garbage=3, deflate=True)
    print(f"OK: {args.output} ({len(out)} pages)")
    src.close()
    tr.close()
    out.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
