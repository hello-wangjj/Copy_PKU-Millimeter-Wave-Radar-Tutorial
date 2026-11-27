"""PDF 文字层探查 + 图注/图片定位脚本。

用途：为 ColoRadar 论文底稿校勘与报告裁图提供可复核的坐标证据。
输出：
  1. page_text.txt            —— 逐页原生文字层（pymupdf get_text），用于与 OCR 底稿交叉核对
  2. figure_anchors.json      —— 每个 Figure/Table 图注所在文本块 bbox 与所在页
  3. 控制台打印每页嵌入图片 rect，用于裁剪框取并集
"""

import json
import re
from pathlib import Path

import pymupdf

ROOT = Path(__file__).resolve().parent
PDF = ROOT.parent / "ColoRadar_arXiv_2103.04510.pdf"

CAP_RE = re.compile(r"^\s*(Figure|Table)\s+(\d+)\.")

CAPTIONS = {"Figure 1.", "Figure 2.", "Figure 3.", "Figure 4.", "Figure 5.",
            "Figure 6.", "Figure 7.", "Table 1.", "Table 2."}
ITEM_LABELS = {"(a)", "(b)", "(c)", "(d)", "(e)", "(f)", "f"}


def main() -> None:
    doc = pymupdf.open(PDF)
    texts: list[str] = []
    anchors: list[dict] = []

    for pno in range(doc.page_count):
        page = doc[pno]
        texts.append(f"\n\n========== PAGE {pno + 1} ==========\n" + page.get_text())

        for blk in page.get_text("blocks"):
            x0, y0, x1, y1, txt = blk[0], blk[1], blk[2], blk[3], blk[4]
            head = txt.strip()
            if not head:
                continue
            m = CAP_RE.match(head)
            if not m:
                continue
            tag = f"{m.group(1)} {m.group(2)}."
            if tag not in CAPTIONS:
                continue
            anchors.append({
                "tag": tag,
                "page": pno + 1,
                "block_bbox": [round(x0, 2), round(y0, 2), round(x1, 2), round(y1, 2)],
                "text": head[:160].replace("\n", " "),
            })

    (ROOT / "page_text.txt").write_text("".join(texts), encoding="utf-8")
    (ROOT / "figure_anchors.json").write_text(
        json.dumps(anchors, ensure_ascii=False, indent=2), encoding="utf-8"
    )

    print(f"pages={doc.page_count}")
    print("\n--- caption anchors (page, block bbox) ---")
    for a in anchors:
        print(f"  {a['tag']:10s} p{a['page']:<2d} {a['block_bbox']}  | {a['text'][:70]}")

    print("\n--- embedded image rects per page ---")
    for pno in range(doc.page_count):
        page = doc[pno]
        rects = []
        for info in page.get_image_info(xrefs=True):
            b = info["bbox"]
            rects.append([round(v, 2) for v in b])
        print(f"  p{pno + 1}: {rects}")

    print("\n--- drawings (vector art, no image xref) per page ---")
    for pno in range(doc.page_count):
        page = doc[pno]
        d = page.get_drawings()
        print(f"  p{pno + 1}: {len(d)} drawing paths")


if __name__ == "__main__":
    main()
