#!/usr/bin/env python3
"""
RED ALERT REBORN — Stage 9 Offline Composite Preview Generator.

Demonstrates Stage 9 Fog of War R8 texture shader (smooth bilinear feathering,
1 GPU draw call) & Radar Dome Minimap gating (NO RADAR / LOW PWR / ONLINE
with CRT scanlines, static grain, sweep line, and expanding combat alert ping).

Uses ONLY existing baked RGBA sprite atlases (+0.00 MB extra texture VRAM).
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
    blend_px,
    draw_circle,
    draw_health_bar,
    draw_line,
)
from render_stage7_preview import (  # noqa: E402
    draw_rect_alpha,
    draw_rect_outline,
    draw_text,
)


def smoothstep(edge0: float, edge1: float, x: float) -> float:
    t = max(0.0, min(1.0, (x - edge0) / max(1e-6, edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def build_r8_fog(w: int, h: int) -> list[float]:
    grid = [0.0] * (w * h)
    # Previously explored central corridor (128 / 255)
    for y in range(h):
        for x in range(w):
            if math.hypot(x - 16.0, y - 16.5) <= 9.2:
                grid[y * w + x] = 128.0 / 255.0
    # Live visible circles around player base + forward vanguard scout
    for cx, cy, rad in [(6.0, 23.0, 9.0), (10.5, 24.5, 6.2), (12.8, 19.8, 7.6)]:
        r2 = rad * rad
        for y in range(h):
            for x in range(w):
                if (x - cx) ** 2 + (y - cy) ** 2 <= r2:
                    grid[y * w + x] = 1.0
    return grid


def sample_r8_bilinear(grid: list[float], w: int, h: int, gx: float, gy: float) -> float:
    fx = max(0.0, min(w - 1.001, gx))
    fy = max(0.0, min(h - 1.001, gy))
    x0, y0 = int(fx), int(fy)
    tx, ty = fx - x0, fy - y0
    v00 = grid[y0 * w + x0]
    v10 = grid[y0 * w + x0 + 1]
    v01 = grid[(y0 + 1) * w + x0]
    v11 = grid[(y0 + 1) * w + x0 + 1]
    vx0 = v00 * (1.0 - tx) + v10 * tx
    vx1 = v01 * (1.0 - tx) + v11 * tx
    return vx0 * (1.0 - ty) + vx1 * ty


def draw_ring_outline(
    img: ImageRGBA, cx: int, cy: int, radius: float, col: tuple[int, int, int, int], segs: int = 28
) -> None:
    for i in range(segs):
        a0 = (i / segs) * math.tau
        a1 = ((i + 1) / segs) * math.tau
        draw_line(
            img,
            int(cx + math.cos(a0) * radius),
            int(cy + math.sin(a0) * radius),
            int(cx + math.cos(a1) * radius),
            int(cy + math.sin(a1) * radius),
            col,
            2,
        )


def draw_minimap_card(
    canvas: ImageRGBA,
    sw: SimWorld,
    fog_grid: list[float],
    x: int,
    y: int,
    mw: int,
    mh: int,
    mode: str,
) -> None:
    draw_rect_alpha(canvas, x, y, mw, mh, (10, 14, 18, 245))
    if mode == "ONLINE":
        cw, ch = mw / sw.w, mh / sw.h
        for gy in range(sw.h):
            for gx in range(sw.w):
                t = sw.terrain[gy * sw.w + gx]
                if t == T_WATER:
                    col = [30, 96, 148]
                elif t == T_CLIFF:
                    col = [108, 96, 86]
                elif t == T_ROAD:
                    col = [112, 112, 112]
                elif t == T_BRIDGE:
                    col = [164, 158, 142]
                elif t == T_DIRT:
                    col = [112, 92, 62]
                elif t == T_RAMP:
                    col = [152, 132, 96]
                elif t == T_ORE:
                    col = [224, 174, 46]
                else:
                    col = [62, 88, 52]
                fv = fog_grid[gy * sw.w + gx]
                if fv < 0.2:
                    col = [8, 10, 16]
                elif fv < 0.8:
                    col = [int(c * 0.52) for c in col]
                draw_rect_solid(
                    canvas,
                    int(x + gx * cw),
                    int(y + gy * ch),
                    max(1, int(cw + 1)),
                    max(1, int(ch + 1)),
                    (col[0], col[1], col[2], 255),
                )
        # Friendly blips
        for bx, by in [(6, 23), (3, 27), (10, 25), (10, 21)]:
            draw_rect_solid(canvas, int(x + bx * cw - 2), int(y + by * ch - 2), 6, 6, (82, 158, 255, 255))
        # Animated sweep bar
        sweep_x = x + int(mw * 0.62)
        draw_rect_alpha(canvas, sweep_x - 12, y, 12, mh, (56, 208, 245, 28))
        draw_line(canvas, sweep_x, y, sweep_x, y + mh, (96, 234, 255, 165), 2)
        # Expanding crimson combat alert ping
        px_p, py_p = int(x + 12.8 * cw), int(y + 19.8 * ch)
        draw_ring_outline(canvas, px_p, py_p, 16.0, (255, 78, 72, 235))
        draw_ring_outline(canvas, px_p, py_p, 8.0, (255, 110, 96, 210))
        # Camera viewport frame
        draw_rect_outline(canvas, x + 28, y + 66, 98, 62, (242, 248, 255, 220))
        draw_rect_outline(canvas, x, y, mw, mh, (74, 222, 128, 235))
    else:
        # Offline CRT static grain + scanlines
        is_low = mode == "LOW PWR"
        gw, gh = mw / 18.0, mh / 18.0
        for i in range(18):
            gx_i = (i * 7 + (3 if is_low else 1)) % 18
            gy_i = (i * 5 + (2 if is_low else 4)) % 18
            draw_rect_alpha(canvas, int(x + gx_i * gw), int(y + gy_i * gh), int(gw), int(gh), (92, 144, 164, 34))
        for sy in range(y + 3, y + mh, 6):
            draw_line(canvas, x, sy, x + mw, sy, (72, 118, 134, 52), 2)
        band_y = y + int(mh * (0.64 if is_low else 0.34))
        draw_rect_alpha(canvas, x, band_y, mw, 10, (82, 158, 184, 55))
        # Faint friendly HQ dot
        cw, ch = mw / sw.w, mh / sw.h
        draw_rect_alpha(canvas, int(x + 6 * cw - 2), int(y + 23 * ch - 2), 5, 5, (62, 132, 218, 128))
        # Crisp centered badge
        badge_col = (255, 184, 56, 245) if is_low else (158, 220, 245, 240)
        bw, bh = 104, 26
        bx0, by0 = x + (mw - bw) // 2, y + (mh - bh) // 2
        draw_rect_alpha(canvas, bx0, by0, bw, bh, (8, 12, 18, 228))
        draw_rect_outline(canvas, bx0, by0, bw, bh, badge_col)
        tx_off = bx0 + (bw - len(mode) * 12) // 2 + 1
        draw_text(canvas, tx_off, by0 + 8, mode, badge_col, 2)
        draw_rect_outline(canvas, x, y, mw, mh, badge_col)


def main() -> int:
    fc_data = json.loads((MAPS_DIR / "frontier_crossing.json").read_text(encoding="utf-8"))
    meta = json.loads((SPRITES_DIR / "atlases_meta.json").read_text(encoding="utf-8"))
    sw = SimWorld(fc_data)
    fog_grid = build_r8_fog(sw.w, sw.h)

    W, H = 1280, 720
    canvas = ImageRGBA(W, H)
    draw_rect_solid(canvas, 0, 0, W, H, (12, 16, 22, 255))

    terrain = load_image_rgba(SPRITES_DIR / "terrain_atlas.png")
    ore = load_image_rgba(SPRITES_DIR / "ore_atlas.png")
    buildings = load_image_rgba(SPRITES_DIR / "buildings_atlas.png")
    buildings_s6 = load_image_rgba(SPRITES_DIR / "buildings_stage6_atlas.png")
    van = load_image_rgba(SPRITES_DIR / "vanguard_tank_atlas.png")
    inf = load_image_rgba(SPRITES_DIR / "infantry_atlas.png")

    scale = 0.42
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
    origin_x, origin_y = 545.0, 58.0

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
                wl, wr = tile_cache["cliff_wall_l"], tile_cache["cliff_wall_r"]
                canvas.blit_alpha(wl, sx - wl.w // 2, sy + 1)
                canvas.blit_alpha(wr, sx - wr.w // 2, sy + 1)
            sp = tile_cache[key]
            canvas.blit_alpha(sp, sx - sp.w // 2, sy - sp.h // 2)
            if t == T_ORE:
                st = min(3, max(0, sw.ore[idx] // 260))
                ow = int(round(92 * scale))
                osp = ore.crop(st * 128, 0, 128, 128).resize_bilinear(ow, ow)
                canvas.blit_alpha(osp, sx - ow // 2, sy - int(round(68 * scale)))

    # 2. Visible player base + radar dome + scout units
    entities = [
        {"d": 6 + 23, "kind": "bld", "s6": False, "style": "hq_aegis", "pos": (6.0, 23.0), "sc": 0.44},
        {"d": 2.5 + 26.5, "kind": "bld", "s6": False, "style": "power_aegis", "pos": (2.5, 26.5), "sc": 0.36},
        {"d": 10.5 + 24.5, "kind": "bld", "s6": False, "style": "barracks_aegis", "pos": (10.5, 24.5), "sc": 0.36},
        {"d": 9.8 + 20.6, "kind": "bld", "s6": True, "style": "radar_aegis", "pos": (9.8, 20.6), "sc": 0.40},
        {"d": 12.8 + 19.8, "kind": "van", "pos": (12.8, 19.8), "dir": 6},
        {"d": 11.4 + 19.2, "kind": "inf", "pos": (11.4, 19.2), "dir": 6},
        {"d": 13.6 + 18.9, "kind": "inf", "pos": (13.6, 18.9), "dir": 6},
    ]
    entities.sort(key=lambda it: it["d"])
    for it in entities:
        sx, sy = g2s(*it["pos"], 0)
        if it["kind"] == "bld":
            entry = (s6meta if it["s6"] else bmeta)[it["style"]]
            atlas = buildings_s6 if it["s6"] else buildings
            sp = atlas.crop(*entry["rect"])
            dw, dh = int(entry["rect"][2] * it["sc"]), int(entry["rect"][3] * it["sc"])
            ax, ay = entry["anchor"]
            canvas.blit_alpha(sp.resize_bilinear(dw, dh), sx - int(dw * ax), sy - int(dh * ay))
        elif it["kind"] == "van":
            col, row = it["dir"] % 4, it["dir"] // 4
            sp = van.crop(col * 256, row * 256, 256, 256).resize_bilinear(60, 60)
            canvas.blit_alpha(sp, sx - 30, sy - 33)
            draw_health_bar(canvas, sx, sy - 26, 28, 0.94)
        else:
            sp = inf.crop(it["dir"] * 128, 0, 128, 128).resize_bilinear(28, 28)
            canvas.blit_alpha(sp, sx - 14, sy - 24)
            draw_health_bar(canvas, sx, sy - 28, 16, 1.0)

    # 3. Single-pass R8 Fog of War shader simulation (bilinear smoothstep feathering)
    hw, hh = tw * 0.5, th * 0.5
    for py in range(62, H - 10):
        dy = (py - origin_y) / hh
        for px in range(10, 960):
            dx = (px - origin_x) / hw
            gx = (dx + dy) * 0.5
            gy = (dy - dx) * 0.5
            if gx < -0.5 or gy < -0.5 or gx > sw.w - 0.5 or gy > sw.h - 0.5:
                continue
            fv = sample_r8_bilinear(fog_grid, sw.w, sw.h, gx, gy)
            unexp_w = 1.0 - smoothstep(0.08, 0.44, fv)
            exp_w = (1.0 - smoothstep(0.56, 0.92, fv)) * (1.0 - unexp_w)
            alpha = int(round(230 * unexp_w + 114 * exp_w))
            if alpha > 2:
                blend_px(canvas, px, py, (6, 9, 14, alpha))

    # 4. Top banner
    draw_rect_alpha(canvas, 14, 12, 920, 48, (12, 18, 26, 232))
    draw_rect_outline(canvas, 14, 12, 920, 48, (56, 189, 248, 220))
    draw_text(canvas, 28, 21, "STAGE 9: R8 FOG SHADER AND RADAR DOME MINIMAP", (226, 232, 240, 255), 2)
    draw_text(canvas, 28, 42, "OFFLINE COMPOSITE PREVIEW - NOT LIVE GODOT RENDER", (251, 191, 36, 255), 1)

    # Bottom-left shader metrics badge
    draw_rect_alpha(canvas, 14, 650, 444, 54, (12, 18, 26, 226))
    draw_rect_outline(canvas, 14, 650, 444, 54, (56, 189, 248, 200))
    draw_text(canvas, 26, 661, "FOG SHADER: 1 GPU DRAW CALL (FORMAT R8)", (56, 189, 248, 255), 1)
    draw_text(canvas, 26, 676, "TEXTURE: 32X32 (1 KB) - LAZY DIRTY UPLOAD", (226, 232, 240, 255), 1)
    draw_text(canvas, 26, 691, "ATLAS VRAM DELTA: +0.00 MB", (74, 222, 128, 255), 1)

    # 5. Right column: 3 live Radar Dome minimap states
    draw_rect_alpha(canvas, 962, 12, 304, 696, (12, 18, 26, 235))
    draw_rect_outline(canvas, 962, 12, 304, 696, (78, 108, 136, 235))
    draw_text(canvas, 982, 26, "RADAR MINIMAP STATES", (226, 232, 240, 255), 2)

    draw_text(canvas, 988, 60, "1. NO RADAR DOME", (158, 220, 245, 255), 1)
    draw_minimap_card(canvas, sw, fog_grid, 988, 74, 252, 178, "NO RADAR")

    draw_text(canvas, 988, 274, "2. DOME LOW POWER", (255, 184, 56, 255), 1)
    draw_minimap_card(canvas, sw, fog_grid, 988, 288, 252, 178, "LOW PWR")

    draw_text(canvas, 988, 488, "3. ONLINE + SWEEP + PING", (74, 222, 128, 255), 1)
    draw_minimap_card(canvas, sw, fog_grid, 988, 502, 252, 178, "ONLINE")

    DOCS_DIR.mkdir(parents=True, exist_ok=True)
    out_path = DOCS_DIR / "preview_stage9.png"
    canvas.save_png(out_path)
    print(f"Saved {out_path} ({W}x{H})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
