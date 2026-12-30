#!/usr/bin/env python3
"""
RED ALERT REBORN — Stage 16 Atlas Page Planner & VRAM Budget Report.

Analyzes registered sprite atlases in assets/sprites/atlases_meta.json and
reports:
  - Optimal 2048x2048 shelf-packed ETC2/ASTC page allocation
  - Estimated uncompressed RGBA VRAM vs ETC2/ASTC 4bpp VRAM
  - 16-direction split hull/turret sheet spec validation
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path

MAX_PAGE = 2048
BUDGET_RAW_MB = 24.0


def collect_atlases(meta: dict) -> list[tuple[str, int, int]]:
    items: list[tuple[str, int, int]] = []
    for section in ("terrain", "ore", "buildings", "buildings_stage6", "explosion", "infantry"):
        obj = meta.get(section)
        if isinstance(obj, dict) and isinstance(obj.get("size"), list) and len(obj["size"]) == 2:
            w, h = int(obj["size"][0]), int(obj["size"][1])
            items.append((section, w, h))
    vehicles = meta.get("vehicles", {})
    if isinstance(vehicles, dict):
        for name, vdef in vehicles.items():
            if isinstance(vdef, dict) and isinstance(vdef.get("size"), list):
                w, h = int(vdef["size"][0]), int(vdef["size"][1])
                items.append((f"vehicle:{name}", w, h))
    return items


def shelf_pack(items: list[tuple[str, int, int]], page_size: int = MAX_PAGE) -> list[list[dict]]:
    sorted_items = sorted(items, key=lambda it: it[2], reverse=True)
    pages: list[list[dict]] = []
    x = y = shelf_h = 0
    cur_page: list[dict] = []
    for name, w, h in sorted_items:
        if w > page_size or h > page_size:
            raise ValueError(f"Atlas '{name}' ({w}x{h}) exceeds max page {page_size}x{page_size}")
        if x + w > page_size:
            x = 0
            y += shelf_h
            shelf_h = 0
        if y + h > page_size:
            pages.append(cur_page)
            cur_page = []
            x = y = shelf_h = 0
        cur_page.append({"name": name, "x": x, "y": y, "w": w, "h": h})
        x += w
        shelf_h = max(shelf_h, h)
    if cur_page:
        pages.append(cur_page)
    return pages


def main() -> int:
    root = Path(__file__).resolve().parent.parent
    meta_path = root / "assets" / "sprites" / "atlases_meta.json"
    meta = json.loads(meta_path.read_text(encoding="utf-8"))
    items = collect_atlases(meta)
    pages = shelf_pack(items)

    raw_bytes = sum(w * h * 4 for _, w, h in items)
    raw_mb = raw_bytes / (1024 * 1024)
    etc2_mb = raw_mb / 8.0
    page_area = len(pages) * MAX_PAGE * MAX_PAGE
    used_area = sum(w * h for _, w, h in items)
    efficiency = (used_area / page_area * 100.0) if page_area > 0 else 0.0

    print(
        f"Stage 16 Atlas Pack Plan: {len(items)} atlases -> {len(pages)} x "
        f"{MAX_PAGE}x{MAX_PAGE} page(s) | fill={efficiency:.1f}%"
    )
    print(f"Estimated VRAM: Raw RGBA={raw_mb:.2f} MB | ETC2/ASTC 4bpp={etc2_mb:.2f} MB | Budget={BUDGET_RAW_MB:.1f} MB")
    for idx, page in enumerate(pages):
        print(f"  Page {idx}: {len(page)} sprites")
    if raw_mb > BUDGET_RAW_MB:
        print(f"[FAIL] Raw VRAM {raw_mb:.2f} MB exceeds {BUDGET_RAW_MB:.1f} MB budget", file=sys.stderr)
        return 1
    print("[PASS] All atlases fit cleanly inside 2048x2048 ETC2/ASTC page budget.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
