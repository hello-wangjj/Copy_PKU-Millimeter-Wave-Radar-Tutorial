"""从原始 PDF 精确裁剪论文插图（报告用图源）。

规范（paper-analyzer 7.4）：
  - 水平锚 = 图注所在「文本块」的宽度，不用 search_for 的小命中框；
  - 垂直范围 = 图注块上沿 → 图注块下沿；
  - 图内容区 = 与图注水平重叠、且完全位于图注上方的嵌入图 rect 的并集；
  - 矢量图（Figure 7 的目录树）改用 drawings 的 rect 并集；
  - 输出同时打印 图号 → 页码 → clip 坐标 映射，便于事后与原始 PDF 复核。
"""

import json
from pathlib import Path

import pymupdf

ROOT = Path(__file__).resolve().parent
PDF = ROOT.parent / "ColoRadar_arXiv_2103.04510.pdf"
ASSETS = ROOT / "assets"
ANCHORS = json.loads((ROOT / "figure_anchors.json").read_text(encoding="utf-8"))

DPI = 220
PAD = 2.0          # 裁剪框外扩（pt）
COLUMN_GAP = 300.0  # 同一栏判据：图注与图片左边距差上限（pt）


def upper_bound(pno: int, cap: list[float]) -> float:
    """返回本页同栏、该图注之上最近一条其他图注的下沿（裁剪下界，防止吞掉上一张图）。"""
    cx0, cy0, cx1, _ = cap
    lower = 0.0
    for b in ANCHORS:
        if b["page"] != pno:
            continue
        bx0, _, bx1, by1 = b["block_bbox"]
        if bx1 < cx0 or bx0 > cx1:            # 不同栏，忽略
            continue
        if by1 < cy0 and by1 > lower:
            lower = by1
    return lower


def figure_rects(page: "pymupdf.Page", cap: list[float], pno: int) -> list[list[float]]:
    """返回与图注水平重叠、且完全在图注上方（但不越过上一张图注）的嵌入图 rect。"""
    cx0, cy0, cx1, cy1 = cap
    floor = upper_bound(pno, cap)
    out = []
    for info in page.get_image_info(xrefs=True):
        x0, y0, x1, y1 = info["bbox"]
        if y1 > cy0 + 1:                      # 必须在图注上方
            continue
        if y0 < floor - 1:                    # 不得越过上一张图注
            continue
        if x1 < cx0 - 5 or x0 > cx1 + 5:      # 必须与图注水平重叠
            continue
        out.append([x0, y0, x1, y1])
    return out


def drawing_rects(page: "pymupdf.Page", cap: list[float]) -> list[list[float]]:
    """矢量图版：收与图注同栏、位于图注上方的 drawing 包围盒。"""
    cx0, cy0, cx1, cy1 = cap
    out = []
    for d in page.get_drawings():
        r = d["rect"]
        x0, y0, x1, y1 = r.x0, r.y0, r.x1, r.y1
        if y1 > cy0 + 1 or y0 < 50:           # 排除页眉横线与图注下方内容
            continue
        if x1 < cx0 - 5 or x0 > cx1 + 40:     # 同栏判据放宽 40pt（树形右侧引出线）
            continue
        out.append([x0, y0, x1, y1])
    return out


def main() -> None:
    ASSETS.mkdir(exist_ok=True)
    doc = pymupdf.open(PDF)
    mapping = []

    for a in ANCHORS:
        tag = a["tag"]
        if not tag.startswith("Figure"):
            continue
        pno = a["page"] - 1
        page = doc[pno]
        cap = a["block_bbox"]

        rects = figure_rects(page, cap, a["page"])
        kind = "raster"
        if not rects:
            rects = drawing_rects(page, cap)
            kind = "vector"

        if not rects:
            print(f"  !! {tag} p{a['page']}: 未找到图内容区，跳过")
            continue

        ux0 = min(r[0] for r in rects)
        uy0 = min(r[1] for r in rects)
        ux1 = max(r[2] for r in rects)
        uy1 = max(r[3] for r in rects)

        # 水平方向扩展到图注文本块宽度（跨栏图必须吃满整幅）
        x0 = min(ux0, cap[0]) - PAD
        x1 = max(ux1, cap[2]) + PAD
        y0 = uy0 - PAD
        y1 = cap[3] + PAD

        clip = pymupdf.Rect(x0, y0, x1, y1) & page.rect
        name = f"{tag.replace(' ', '').replace('.', '').lower()}.png"
        pix = page.get_pixmap(clip=clip, dpi=DPI)
        pix.save(ASSETS / name)

        mapping.append({
            "tag": tag, "page": a["page"], "kind": kind,
            "n_rects": len(rects), "file": f"assets/{name}",
            "clip_pt": [round(v, 2) for v in clip],
            "px": [pix.width, pix.height],
        })
        print(f"  {tag} p{a['page']} [{kind}, {len(rects)} rects] "
              f"clip={[round(v,1) for v in clip]} -> {name} {pix.width}x{pix.height}px")

    (ROOT / "crop_map.json").write_text(
        json.dumps(mapping, ensure_ascii=False, indent=2), encoding="utf-8"
    )
    print(f"\n共导出 {len(mapping)} 张图 -> {ASSETS}")


if __name__ == "__main__":
    main()
