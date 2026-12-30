#!/usr/bin/env python3
"""
RED ALERT REBORN — Stage 8 Offline Composite Preview Generator.

Illustrates the Stage 8 Strategic Multi-Layer Iron Pact AI & signing prep
using ONLY existing baked RGBA sprite atlases (+0.00 MB extra texture VRAM):
  - Iron Pact Outpost HQ + rebuilt Armor Depot + expanded Bunker Turrets
  - Threat assessor radius ring around the Iron Pact base
  - Wave 2 multi-prong pincer attack vectors (Primary + Perpendicular Flank)
  - Counter-unit production selection & power-safe reserve HUD callout

IMPORTANT: OFFLINE PIPELINE COMPOSITE PREVIEW — NOT a live Godot runtime screenshot.
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REPO_ROOT = ROOT.parent
MAPS_DIR = ROOT / "data" / "maps"
SPRITES_DIR = ROOT / "assets" / "sprites"
DOCS_DIR = REPO_ROOT / "docs"

sys.path.insert(0, str(ROOT / "tools"))
from bake_isometric_assets import ImageRGBA, load_image_rgba  # noqa: E402
from render_stage2_previews import (  # noqa: E402
    DIR_NE,
    DIR_NW,
    DIR_SE,
    DIR_SW,
    T_BRIDGE,
    T_CLIFF,
    T_DIRT,
    T_GRASS,
    T_ORE,
    T_RAMP,
    T_ROAD,
    T_WATER,
    SimWorld,
    draw_rect_solid,
)
from render_stage3_preview import (  # noqa: E402
    draw_circle,
    draw_health_bar,
    draw_line,
)
from render_stage7_preview import (  # noqa: E402
    draw_dashed_line,
    draw_rect_alpha,
    draw_rect_outline,
    draw_text,
)


def draw_iso_ring(
    img: ImageRGBA,
    sw: SimWorld,
    to_screen,
    cx: float,
    cy: float,
    radius: float,
    col: tuple[int, int, int, int],
    segments: int = 44,
    dashed: bool = True,
) -> None:
    pts: list[tuple[int, int]] = []
    for i in range(segments + 1):
        ang = (i / segments) * math.tau
        wx = max(0.5, min(sw.w - 1.5, cx + math.cos(ang) * radius))
        wy = max(0.5, min(sw.h - 1.5, cy + math.sin(ang) * radius))
        pts.append(to_screen(wx, wy))
    for i in range(segments):
        if dashed and (i % 2 == 1):
            continue
        draw_line(img, pts[i][0], pts[i][1], pts[i + 1][0], pts[i + 1][1], col, 2)


def draw_arrow_head(
    img: ImageRGBA,
    x0: int,
    y0: int,
    x1: int,
    y1: int,
    col: tuple[int, int, int, int],
    size: int = 12,
) -> None:
    ang = math.atan2(y1 - y0, x1 - x0)
    a1 = ang + math.pi * 0.80
    a2 = ang - math.pi * 0.80
    draw_line(
        img, x1, y1, int(x1 + math.cos(a1) * size), int(y1 + math.sin(a1) * size), col, 3
    )
    draw_line(
        img, x1, y1, int(x1 + math.cos(a2) * size), int(y1 + math.sin(a2) * size), col, 3
    )


def main() -> int:
    fc_data = json.loads((MAPS_DIR / "frontier_crossing.json").read_text(encoding="utf-8"))
    meta = json.loads((SPRITES_DIR / "atlases_meta.json").read_text(encoding="utf-8"))
    sw = SimWorld(fc_data)

    W, H = 1280, 720
    canvas = ImageRGBA(W, H)
    draw_rect_solid(canvas, 0, 0, W, H, (14, 18, 24, 255))

    terrain = load_image_rgba(SPRITES_DIR / "terrain_atlas.png")
    ore = load_image_rgba(SPRITES_DIR / "ore_atlas.png")
    buildings = load_image_rgba(SPRITES_DIR / "buildings_atlas.png")
    buildings_s6 = load_image_rgba(SPRITES_DIR / "buildings_stage6_atlas.png")
    van = load_image_rgba(SPRITES_DIR / "vanguard_tank_atlas.png")
    iron = load_image_rgba(SPRITES_DIR / "ironclad_tank_atlas.png")
    inf = load_image_rgba(SPRITES_DIR / "infantry_atlas.png")

    scale = 0.40
    tile_cache = {
        k: terrain.crop(*v).resize_bilinear(
            int(round(v[2] * scale)), int(round(v[3] * scale))
        )
        for k, v in meta["terrain"]["tiles"].items()
    }
    bmeta = meta["buildings"]["buildings"]
    s6meta = meta["buildings_stage6"]["buildings"]

    tw, th = 128.0 * scale, 64.0 * scale
    elev_px = 18.0 * scale
    origin_x, origin_y = W * 0.45, 76.0

    def g2s(wx: float, wy: float, wz: float = 0.0) -> tuple[int, int]:
        sx = (wx - wy) * tw * 0.5 + origin_x
        sy = (wx + wy) * th * 0.5 - wz * elev_px + origin_y
        return int(sx), int(sy)

    # 1. Terrain pass
    for y in range(sw.h):
        for x in range(sw.w):
            z = sw.get_z(x, y)
            sx, sy = g2s(x, y, z)
            idx = y * sw.w + x
            t, v = sw.terrain[idx], sw.vseed[idx]
            if t == T_GRASS:
                key = "grass_wild" if v % 5 == 0 else ("grass_b" if v % 5 <= 2 else "grass_a")
            elif t == T_DIRT:
                key = ("dirt_edge", "dirt_patch_a", "dirt_patch_b")[v % 3]
            elif t == T_ROAD:
                rm = sw.road[idx]
                ne, se = bool(rm & DIR_NE), bool(rm & DIR_SE)
                sw_b, nw = bool(rm & DIR_SW), bool(rm & DIR_NW)
                cnt = ne + se + sw_b + nw
                if cnt >= 3:
                    key = "road_cross"
                elif ne and se:
                    key = "road_curve_ne_se"
                elif se and sw_b:
                    key = "road_curve_se_sw"
                elif sw_b and nw:
                    key = "road_curve_sw_nw"
                elif nw and ne:
                    key = "road_curve_nw_ne"
                elif ne or sw_b:
                    key = "road_nw_se"
                else:
                    key = "road_ne_sw"
            elif t == T_WATER:
                key = "water_a" if (x + y) % 2 == 0 else "water_b"
            elif t == T_BRIDGE:
                key = "bridge_nw_se"
            elif t == T_CLIFF:
                key = "cliff_rock"
            elif t == T_RAMP:
                key = "ramp_nw_se"
            else:
                key = "ore_ground"

            if z > 0:
                wl = tile_cache["cliff_wall_l"]
                wr = tile_cache["cliff_wall_r"]
                canvas.blit_alpha(wl, sx - wl.w // 2, sy + 1)
                canvas.blit_alpha(wr, sx - wr.w // 2, sy + 1)
            sp = tile_cache[key]
            canvas.blit_alpha(sp, sx - sp.w // 2, sy - sp.h // 2)
            if t == T_WATER:
                sm = sw.shore[idx]
                if sm & DIR_NE:
                    sh = tile_cache["shore_ne"]
                    canvas.blit_alpha(sh, sx - sh.w // 2, sy - sh.h // 2)
                if sm & DIR_SE:
                    sh = tile_cache["shore_se"]
                    canvas.blit_alpha(sh, sx - sh.w // 2, sy - sh.h // 2)
                if sm & DIR_SW:
                    sh = tile_cache["shore_sw"]
                    canvas.blit_alpha(sh, sx - sh.w // 2, sy - sh.h // 2)
                if sm & DIR_NW:
                    sh = tile_cache["shore_nw"]
                    canvas.blit_alpha(sh, sx - sh.w // 2, sy - sh.h // 2)
            elif t == T_ORE:
                st = min(3, max(0, sw.ore[idx] // 260))
                ow = int(round(92 * scale))
                osp = ore.crop(st * 128, 0, 128, 128).resize_bilinear(ow, ow)
                canvas.blit_alpha(osp, sx - ow // 2, sy - int(round(68 * scale)))

    # 2. Threat assessor radius ring around Iron Pact outpost HQ (24, 7)
    draw_iso_ring(canvas, sw, g2s, 24.0, 7.0, 9.0, (248, 113, 113, 215), 48, True)

    # Highlight rebuilt depot (green) & expanded bunker (amber)
    draw_iso_ring(canvas, sw, g2s, 20.5, 10.5, 1.55, (74, 222, 128, 235), 24, False)
    draw_iso_ring(canvas, sw, g2s, 22.8, 13.5, 1.0, (251, 191, 36, 235), 20, False)

    # 3. Multi-prong Wave 2 pincer vectors
    p_start = g2s(20.5, 11.5, 0)
    p_primary = g2s(6.5, 22.8, 0)
    p_flank_mid = g2s(18.0, 19.2, 0)
    p_flank_end = g2s(10.8, 25.0, 0)

    draw_dashed_line(canvas, p_start[0], p_start[1], p_primary[0], p_primary[1], (248, 113, 113, 235), 3, 12, 7)
    draw_arrow_head(canvas, p_start[0], p_start[1], p_primary[0], p_primary[1], (248, 113, 113, 255), 14)

    draw_dashed_line(canvas, p_start[0], p_start[1], p_flank_mid[0], p_flank_mid[1], (251, 191, 36, 235), 3, 10, 6)
    draw_dashed_line(canvas, p_flank_mid[0], p_flank_mid[1], p_flank_end[0], p_flank_end[1], (251, 191, 36, 235), 3, 10, 6)
    draw_arrow_head(canvas, p_flank_mid[0], p_flank_mid[1], p_flank_end[0], p_flank_end[1], (251, 191, 36, 255), 14)

    # 4. Depth-sorted buildings & units
    entities = [
        {"d": 6.0 + 23.0, "kind": "bld", "s6": False, "style": "hq_aegis", "pos": (6.0, 23.0), "sc": 0.42, "hp": 1.0},
        {"d": 2.5 + 26.5, "kind": "bld", "s6": False, "style": "power_aegis", "pos": (2.5, 26.5), "sc": 0.36, "hp": 1.0},
        {"d": 9.5 + 24.5, "kind": "bld", "s6": False, "style": "barracks_aegis", "pos": (9.5, 24.5), "sc": 0.36, "hp": 1.0},
        {"d": 24.0 + 7.0, "kind": "bld", "s6": False, "style": "hq_pact", "pos": (24.0, 7.0), "sc": 0.44, "hp": 1.0},
        {"d": 20.5 + 10.5, "kind": "bld", "s6": False, "style": "barracks_pact", "pos": (20.5, 10.5), "sc": 0.38, "hp": 1.0},
        {"d": 19.0 + 10.0, "kind": "bld", "s6": True, "style": "turret_pact", "pos": (19.0, 10.0), "sc": 0.30, "hp": 1.0},
        {"d": 22.8 + 13.5, "kind": "bld", "s6": True, "style": "turret_pact", "pos": (22.8, 13.5), "sc": 0.30, "hp": 1.0},
        # Player armored column (triggers counter-unit Ironclad selection)
        {"d": 10.5 + 20.5, "kind": "van", "pos": (10.5, 20.5), "dir": 6, "hp": 1.0},
        {"d": 12.2 + 21.3, "kind": "van", "pos": (12.2, 21.3), "dir": 6, "hp": 0.94},
        {"d": 8.8 + 19.2, "kind": "inf", "row": 0, "dir": 6, "pos": (8.8, 19.2), "hp": 1.0},
        {"d": 9.6 + 19.0, "kind": "inf", "row": 0, "dir": 6, "pos": (9.6, 19.0), "hp": 1.0},
        # Iron Pact primary prong
        {"d": 16.4 + 14.3, "kind": "iron", "pos": (16.4, 14.3), "dir": 2, "hp": 1.0},
        {"d": 14.2 + 16.1, "kind": "iron", "pos": (14.2, 16.1), "dir": 2, "hp": 0.86},
        {"d": 15.6 + 13.5, "kind": "inf", "row": 2, "dir": 2, "pos": (15.6, 13.5), "hp": 1.0},
        # Iron Pact flank prong
        {"d": 18.8 + 16.8, "kind": "iron", "pos": (18.8, 16.8), "dir": 2, "hp": 1.0},
        {"d": 17.6 + 18.8, "kind": "inf", "row": 2, "dir": 2, "pos": (17.6, 18.8), "hp": 1.0},
        {"d": 16.6 + 19.5, "kind": "inf", "row": 2, "dir": 2, "pos": (16.6, 19.5), "hp": 1.0},
    ]
    entities.sort(key=lambda it: it["d"])

    for it in entities:
        sx, sy = g2s(*it["pos"], 0)
        if it["kind"] == "bld":
            entry = (s6meta if it["s6"] else bmeta)[it["style"]]
            atlas_img = buildings_s6 if it["s6"] else buildings
            sp = atlas_img.crop(*entry["rect"])
            dw = int(entry["rect"][2] * it["sc"])
            dh = int(entry["rect"][3] * it["sc"])
            ax, ay = entry["anchor"]
            canvas.blit_alpha(sp.resize_bilinear(dw, dh), sx - int(dw * ax), sy - int(dh * ay))
        elif it["kind"] == "van":
            col, row = it["dir"] % 4, it["dir"] // 4
            sp = van.crop(col * 256, row * 256, 256, 256).resize_bilinear(58, 58)
            canvas.blit_alpha(sp, sx - 29, sy - 32)
            draw_health_bar(canvas, sx, sy - 26, 26, it["hp"])
        elif it["kind"] == "iron":
            col, row = it["dir"] % 4, it["dir"] // 4
            sp = iron.crop(col * 256, row * 256, 256, 256).resize_bilinear(62, 62)
            canvas.blit_alpha(sp, sx - 31, sy - 34)
            draw_health_bar(canvas, sx, sy - 28, 28, it["hp"])
        else:
            sp = inf.crop(it["dir"] * 128, it["row"] * 128, 128, 128).resize_bilinear(28, 28)
            canvas.blit_alpha(sp, sx - 14, sy - 24)
            draw_health_bar(canvas, sx, sy - 28, 16, it["hp"])

    # 5. Banner & right AI layers panel
    draw_rect_alpha(canvas, 16, 12, 700, 48, (14, 20, 28, 226))
    draw_rect_outline(canvas, 16, 12, 700, 48, (56, 189, 248, 220))
    draw_text(canvas, 30, 21, "STAGE 8: STRATEGIC MULTI-LAYER AI", (226, 232, 240, 255), 2)
    draw_text(canvas, 30, 42, "OFFLINE COMPOSITE PREVIEW - NOT LIVE GODOT RENDER", (251, 191, 36, 255), 1)

    draw_rect_alpha(canvas, 922, 12, 342, 198, (14, 20, 28, 230))
    draw_rect_outline(canvas, 922, 12, 342, 198, (248, 113, 113, 210))
    draw_text(canvas, 938, 26, "IRON PACT AI LAYERS", (248, 113, 113, 255), 2)
    draw_text(canvas, 938, 54, "CADENCE: EASY / NORMAL / HARD", (226, 232, 240, 255), 1)
    draw_text(canvas, 938, 74, "POWER SAFE: NET +40 (ACTIVE)", (74, 222, 128, 255), 1)
    draw_text(canvas, 938, 94, "REBUILD: IRON DEPOT (GREEN)", (74, 222, 128, 255), 1)
    draw_text(canvas, 938, 114, "DEFENSE: +BUNKER (AMBER)", (251, 191, 36, 255), 1)
    draw_text(canvas, 938, 134, "COUNTER: IRONCLAD VS ARMOR", (56, 189, 248, 255), 1)
    draw_text(canvas, 938, 154, "WAVE 2: 2-PRONG PINCER", (248, 113, 113, 255), 1)
    draw_text(canvas, 938, 174, "SIGNING: GITHUB SECRETS PREP", (148, 163, 184, 255), 1)
    draw_text(canvas, 938, 194, "VRAM DELTA: +0.00 MB", (148, 163, 184, 255), 1)

    # 6. Callout tags on battlefield (tight boxes, zero unit overlap)
    draw_rect_alpha(canvas, 902, 290, 116, 17, (14, 20, 28, 220))
    draw_rect_outline(canvas, 902, 290, 116, 17, (248, 113, 113, 200))
    draw_text(canvas, 909, 296, "THREAT RADIUS 9.0", (248, 113, 113, 255), 1)

    draw_rect_alpha(canvas, 392, 412, 92, 17, (14, 20, 28, 220))
    draw_rect_outline(canvas, 392, 412, 92, 17, (248, 113, 113, 200))
    draw_text(canvas, 399, 418, "PRIMARY PRONG", (248, 113, 113, 255), 1)

    draw_rect_alpha(canvas, 368, 562, 80, 17, (14, 20, 28, 220))
    draw_rect_outline(canvas, 368, 562, 80, 17, (251, 191, 36, 200))
    draw_text(canvas, 375, 568, "FLANK PRONG", (251, 191, 36, 255), 1)

    DOCS_DIR.mkdir(parents=True, exist_ok=True)
    out_path = DOCS_DIR / "preview_stage8.png"
    canvas.save_png(out_path)
    print(f"Saved {out_path} ({W}x{H})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
