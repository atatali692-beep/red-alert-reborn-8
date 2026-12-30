#!/usr/bin/env python3
"""
RED ALERT REBORN — Stage 7 Offline Composite Preview Generator.

Uses ONLY existing baked RGBA sprite atlases (0.00 MB extra texture VRAM):
  - terrain_atlas.png (incl. crater_decal for heavy HE scorch craters)
  - infantry_atlas.png (standing, prone crouch 0.62x height, fallen/crushed decals)
  - vanguard_tank_atlas.png & ironclad_tank_atlas.png
  - buildings_atlas.png & buildings_stage6_atlas.png
  - explosion_atlas.png (frames 2-8 reused for drifting damaged-building fire)

Showcases Stage 7 additions on Frontier Crossing:
  1. Prone infantry crouched with lower health bars & subtle ground shadows
  2. Vanguard tank crushing an enemy trooper (crimson crush puff + flattened decal)
  3. Fallen infantry death decals fading on the battlefield
  4. Damaged Aegis Barracks emitting smoke (<55% HP) & critical Ironclad Depot burning (<35% HP)
  5. Heavy-damaged Ironclad tank trailing dark smoke (<45% HP)
  6. Persistent heavy HE scorch crater decals on the ground
  7. Elevated CLIFF ridge occluding Line-of-Sight (blocked red vs clear cyan rays)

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

FONT_5X5: dict[str, list[str]] = {
    "A": [" ### ", "#   #", "#####", "#   #", "#   #"],
    "B": ["#### ", "#   #", "#### ", "#   #", "#### "],
    "C": [" ####", "#    ", "#    ", "#    ", " ####"],
    "D": ["#### ", "#   #", "#   #", "#   #", "#### "],
    "E": ["#####", "#    ", "#### ", "#    ", "#####"],
    "F": ["#####", "#    ", "#### ", "#    ", "#    "],
    "G": [" ####", "#    ", "#  ##", "#   #", " ####"],
    "H": ["#   #", "#   #", "#####", "#   #", "#   #"],
    "I": [" ### ", "  #  ", "  #  ", "  #  ", " ### "],
    "J": ["  ###", "   # ", "   # ", "#  # ", " ##  "],
    "K": ["#   #", "#  # ", "###  ", "#  # ", "#   #"],
    "L": ["#    ", "#    ", "#    ", "#    ", "#####"],
    "M": ["#   #", "## ##", "# # #", "#   #", "#   #"],
    "N": ["#   #", "##  #", "# # #", "#  ##", "#   #"],
    "O": [" ### ", "#   #", "#   #", "#   #", " ### "],
    "P": ["#### ", "#   #", "#### ", "#    ", "#    "],
    "Q": [" ### ", "#   #", "# # #", "#  # ", " ## #"],
    "R": ["#### ", "#   #", "#### ", "#  # ", "#   #"],
    "S": [" ####", "#    ", " ### ", "    #", "#### "],
    "T": ["#####", "  #  ", "  #  ", "  #  ", "  #  "],
    "U": ["#   #", "#   #", "#   #", "#   #", " ### "],
    "V": ["#   #", "#   #", "#   #", " # # ", "  #  "],
    "W": ["#   #", "#   #", "# # #", "## ##", "#   #"],
    "X": ["#   #", " # # ", "  #  ", " # # ", "#   #"],
    "Y": ["#   #", " # # ", "  #  ", "  #  ", "  #  "],
    "Z": ["#####", "   # ", "  #  ", " #   ", "#####"],
    "0": [" ### ", "#  ##", "# # #", "##  #", " ### "],
    "1": ["  #  ", " ##  ", "  #  ", "  #  ", " ### "],
    "2": ["#### ", "    #", " ### ", "#    ", "#####"],
    "3": ["#### ", "    #", " ### ", "    #", "#### "],
    "4": ["#  # ", "#  # ", "#####", "   # ", "   # "],
    "5": ["#####", "#    ", "#### ", "    #", "#### "],
    "6": [" ### ", "#    ", "#### ", "#   #", " ### "],
    "7": ["#####", "   # ", "  #  ", " #   ", " #   "],
    "8": [" ### ", "#   #", " ### ", "#   #", " ### "],
    "9": [" ### ", "#   #", " ####", "    #", " ### "],
    "-": ["     ", "     ", " ### ", "     ", "     "],
    ":": ["     ", "  #  ", "     ", "  #  ", "     "],
    "/": ["    #", "   # ", "  #  ", " #   ", "#    "],
    ".": ["     ", "     ", "     ", "     ", "  #  "],
    " ": ["     ", "     ", "     ", "     ", "     "],
    "(": ["   # ", "  #  ", "  #  ", "  #  ", "   # "],
    ")": [" #   ", "  #  ", "  #  ", "  #  ", " #   "],
    "<": ["   ##", " ##  ", "#    ", " ##  ", "   ##"],
    "%": ["##  #", "## # ", "  #  ", " # ##", "#  ##"],
    "+": ["     ", "  #  ", " ### ", "  #  ", "     "],
}


def draw_rect_alpha(
    img: ImageRGBA, x: int, y: int, w: int, h: int, col: tuple[int, int, int, int]
) -> None:
    x0, y0 = max(0, x), max(0, y)
    x1, y1 = min(img.w, x + w), min(img.h, y + h)
    for py in range(y0, y1):
        for px in range(x0, x1):
            blend_px(img, px, py, col)


def draw_rect_outline(
    img: ImageRGBA, x: int, y: int, w: int, h: int, col: tuple[int, int, int, int]
) -> None:
    draw_rect_alpha(img, x, y, w, 1, col)
    draw_rect_alpha(img, x, y + h - 1, w, 1, col)
    draw_rect_alpha(img, x, y, 1, h, col)
    draw_rect_alpha(img, x + w - 1, y, 1, h, col)


def draw_text(
    img: ImageRGBA, x: int, y: int, text: str, col: tuple[int, int, int, int], scale: int = 2
) -> None:
    cx = x
    for ch in text.upper():
        glyph = FONT_5X5.get(ch, FONT_5X5[" "])
        for ry, row in enumerate(glyph):
            for rx, bit in enumerate(row):
                if bit == "#":
                    draw_rect_alpha(img, cx + rx * scale, y + ry * scale, scale, scale, col)
        cx += 6 * scale


def draw_dashed_line(
    img: ImageRGBA,
    x0: int,
    y0: int,
    x1: int,
    y1: int,
    col: tuple[int, int, int, int],
    thickness: int = 2,
    dash: int = 10,
    gap: int = 7,
) -> None:
    dist = max(1.0, math.hypot(x1 - x0, y1 - y0))
    step = dash + gap
    pos = 0.0
    while pos < dist:
        t0 = pos / dist
        t1 = min(1.0, (pos + dash) / dist)
        sx = int(x0 + (x1 - x0) * t0)
        sy = int(y0 + (y1 - y0) * t0)
        ex = int(x0 + (x1 - x0) * t1)
        ey = int(y0 + (y1 - y0) * t1)
        draw_line(img, sx, sy, ex, ey, col, thickness)
        pos += step


def blit_tinted_alpha(
    dst: ImageRGBA, src: ImageRGBA, x: int, y: int, tint: tuple[float, float, float, float]
) -> None:
    tr, tg, tb, ta = tint
    for sy in range(src.h):
        dy = y + sy
        if dy < 0 or dy >= dst.h:
            continue
        for sx in range(src.w):
            dx = x + sx
            if dx < 0 or dx >= dst.w:
                continue
            off = (sy * src.w + sx) * 4
            r, g, b, a = src.data[off : off + 4]
            if a == 0:
                continue
            na = int(a * ta)
            if na > 0:
                blend_px(dst, dx, dy, (int(r * tr), int(g * tg), int(b * tb), na))


def blit_decal_rotated(
    dst: ImageRGBA,
    src: ImageRGBA,
    cx: int,
    cy: int,
    dw: int,
    dh: int,
    angle: float,
    tint: tuple[float, float, float, float],
) -> None:
    sp = src.resize_bilinear(dw, dh)
    cos_a = math.cos(-angle)
    sin_a = math.sin(-angle)
    rad = int(math.hypot(dw, dh) * 0.52) + 2
    hw, hh = dw * 0.5, dh * 0.5
    tr, tg, tb, ta = tint
    for oy in range(-rad, rad + 1):
        dy = cy + oy
        if dy < 0 or dy >= dst.h:
            continue
        for ox in range(-rad, rad + 1):
            dx = cx + ox
            if dx < 0 or dx >= dst.w:
                continue
            sx = int(ox * cos_a - oy * sin_a + hw)
            sy = int(ox * sin_a + oy * cos_a + hh)
            if 0 <= sx < dw and 0 <= sy < dh:
                off = (sy * dw + sx) * 4
                r, g, b, a = sp.data[off : off + 4]
                if a > 0:
                    blend_px(
                        dst, dx, dy, (int(r * tr), int(g * tg), int(b * tb), int(a * ta))
                    )


def draw_smoke_plume(img: ImageRGBA, x: int, y: int, scale: float = 1.0) -> None:
    puffs = [
        (0, 0, 14 * scale, 165),
        (int(10 * scale), int(-20 * scale), 19 * scale, 145),
        (int(22 * scale), int(-42 * scale), 24 * scale, 120),
        (int(36 * scale), int(-64 * scale), 28 * scale, 92),
    ]
    for ox, oy, rad, alpha in puffs:
        draw_circle(img, x + ox, y + oy, rad, (36, 38, 42, alpha))


def draw_ellipse_shadow(
    img: ImageRGBA, cx: int, cy: int, rx: float, ry: float, col: tuple[int, int, int, int]
) -> None:
    irx, iry = int(rx) + 1, int(ry) + 1
    for oy in range(-iry, iry + 1):
        for ox in range(-irx, irx + 1):
            if (ox / rx) ** 2 + (oy / ry) ** 2 <= 1.0:
                blend_px(img, cx + ox, cy + oy, col)


def main() -> int:
    fc_data = json.loads((MAPS_DIR / "frontier_crossing.json").read_text(encoding="utf-8"))
    meta = json.loads((SPRITES_DIR / "atlases_meta.json").read_text(encoding="utf-8"))
    sw = SimWorld(fc_data)

    # Inject a visible mid-field elevated cliff ridge (z=2) to demonstrate Stage 7 LOS occlusion
    for cy_r in range(15, 19):
        for cx_r in (13, 14):
            idx_r = cy_r * sw.w + cx_r
            sw.terrain[idx_r] = T_CLIFF
            sw.elev[idx_r] = 2

    terrain = load_image_rgba(SPRITES_DIR / "terrain_atlas.png")
    ore = load_image_rgba(SPRITES_DIR / "ore_atlas.png")
    buildings = load_image_rgba(SPRITES_DIR / "buildings_atlas.png")
    buildings_s6 = load_image_rgba(SPRITES_DIR / "buildings_stage6_atlas.png")
    van = load_image_rgba(SPRITES_DIR / "vanguard_tank_atlas.png")
    iron = load_image_rgba(SPRITES_DIR / "ironclad_tank_atlas.png")
    inf = load_image_rgba(SPRITES_DIR / "infantry_atlas.png")
    expl = load_image_rgba(SPRITES_DIR / "explosion_atlas.png")

    tile_cache = {k: terrain.crop(*v) for k, v in meta["terrain"]["tiles"].items()}
    bmeta = meta["buildings"]["buildings"]
    s6meta = meta["buildings_stage6"]["buildings"]
    crater_sp = tile_cache["crater_decal"]

    W, H = 1280, 720
    canvas = ImageRGBA(W, H)
    draw_rect_solid(canvas, 0, 0, W, H, (14, 18, 24, 255))

    def g2s(wx: float, wy: float, wz: float = 0.0) -> tuple[int, int]:
        cx, cy = 14.0, 17.5
        sx = (wx - wy - (cx - cy)) * 56.0 + W * 0.49
        sy = (wx + wy - (cx + cy)) * 28.0 - wz * 18.0 + H * 0.56
        return int(sx), int(sy)

    # 1. Terrain pass (with raised cliff skirts)
    for y in range(sw.h):
        for x in range(sw.w):
            z = sw.get_z(x, y)
            sx, sy = g2s(x, y, z)
            if sx < -140 or sx > W + 140 or sy < -100 or sy > H + 120:
                continue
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
                canvas.blit_alpha(tile_cache["cliff_wall_l"], sx - 64, sy + 2)
                canvas.blit_alpha(tile_cache["cliff_wall_r"], sx - 64, sy + 2)
            canvas.blit_alpha(tile_cache[key], sx - 64, sy - 32)
            if t == T_WATER:
                sm = sw.shore[idx]
                if sm & DIR_NE:
                    canvas.blit_alpha(tile_cache["shore_ne"], sx - 64, sy - 32)
                if sm & DIR_SE:
                    canvas.blit_alpha(tile_cache["shore_se"], sx - 64, sy - 32)
                if sm & DIR_SW:
                    canvas.blit_alpha(tile_cache["shore_sw"], sx - 64, sy - 32)
                if sm & DIR_NW:
                    canvas.blit_alpha(tile_cache["shore_nw"], sx - 64, sy - 32)
            elif t == T_ORE:
                st = min(3, max(0, sw.ore[idx] // 260))
                sp = ore.crop(st * 128, 0, 128, 128).resize_bilinear(92, 92)
                canvas.blit_alpha(sp, sx - 46, sy - 68)

    # 2. Persistent heavy HE scorch crater decals (from terrain_atlas.png crater_decal)
    for cx_c, cy_c, sc in [
        (10.0, 17.6, 0.92),
        (16.8, 16.5, 0.98),
        (18.0, 15.8, 0.78),
        (12.6, 21.8, 0.88),
    ]:
        sx_c, sy_c = g2s(cx_c, cy_c, 0)
        dw, dh = int(128 * sc), int(64 * sc)
        canvas.blit_alpha(crater_sp.resize_bilinear(dw, dh), sx_c - dw // 2, sy_c - dh // 2)

    # 3. Fallen / crushed infantry death decals (reusing infantry_atlas.png)
    decals = [
        {"pos": (11.7, 20.1), "dir": 1, "aegis": False, "crushed": True, "alpha": 0.88},
        {"pos": (10.3, 21.0), "dir": 5, "aegis": True, "crushed": False, "alpha": 0.78},
        {"pos": (17.5, 16.4), "dir": 3, "aegis": False, "crushed": False, "alpha": 0.82},
    ]
    for dc in decals:
        sx_d, sy_d = g2s(*dc["pos"], 0)
        row = 0 if dc["aegis"] else 2
        frame = inf.crop(dc["dir"] * 128, row * 128, 128, 128)
        dw, dh = (56, 30) if dc["crushed"] else (50, 46)
        ang = 1.48 if dc["crushed"] else 1.28
        tint = (0.58, 0.24, 0.22, dc["alpha"]) if dc["crushed"] else (0.56, 0.56, 0.58, dc["alpha"])
        blit_decal_rotated(canvas, frame, sx_d, sy_d - 4, dw, dh, ang, tint)

    # 3b. Crush dust/impact puff tucked beneath rear tank tread
    sx_cr, sy_cr = g2s(11.7, 20.1, 0)
    draw_circle(canvas, sx_cr, sy_cr - 2, 16.0, (176, 48, 42, 130))
    draw_circle(canvas, sx_cr - 10, sy_cr + 4, 11.0, (124, 92, 68, 108))

    # 4. Depth-sorted buildings, tanks, standing & prone infantry
    entities = [
        {"d": 8.4 + 21.2, "kind": "bld", "atlas": "b", "style": "barracks_aegis", "pos": (8.4, 21.2), "scale": 0.70, "hp": 0.46},
        {"d": 10.6 + 18.8, "kind": "inf", "row": 0, "dir": 6, "pos": (10.6, 18.8), "hp": 0.52, "prone": True},
        {"d": 9.7 + 19.8, "kind": "inf", "row": 0, "dir": 6, "pos": (9.7, 19.8), "hp": 0.96, "prone": False},
        {"d": 11.4 + 19.4, "kind": "van", "pos": (11.4, 19.4), "dir": 6, "hp": 0.88},
        {"d": 11.9 + 16.6, "kind": "inf", "row": 2, "dir": 2, "pos": (11.9, 16.6), "hp": 0.41, "prone": True},
        {"d": 15.8 + 14.8, "kind": "iron", "pos": (15.8, 14.8), "dir": 2, "hp": 0.34},
        {"d": 18.2 + 12.4, "kind": "bld", "atlas": "b", "style": "barracks_pact", "pos": (18.2, 12.4), "scale": 0.72, "hp": 0.27},
        {"d": 19.8 + 14.6, "kind": "bld", "atlas": "s6", "style": "turret_pact", "pos": (19.8, 14.6), "scale": 0.48, "hp": 0.92},
        {"d": 11.8 + 23.0, "kind": "bld", "atlas": "s6", "style": "radar_aegis", "pos": (11.8, 23.0), "scale": 0.62, "hp": 1.0},
    ]
    entities.sort(key=lambda it: it["d"])

    for it in entities:
        sx, sy = g2s(*it["pos"], 0)
        if it["kind"] == "bld":
            use_s6 = it["atlas"] == "s6"
            entry = (s6meta if use_s6 else bmeta)[it["style"]]
            atlas_img = buildings_s6 if use_s6 else buildings
            sp = atlas_img.crop(*entry["rect"])
            dw = int(entry["rect"][2] * it["scale"])
            dh = int(entry["rect"][3] * it["scale"])
            ax, ay = entry["anchor"]
            canvas.blit_alpha(sp.resize_bilinear(dw, dh), sx - int(dw * ax), sy - int(dh * ay))
            if it["hp"] < 0.99:
                draw_health_bar(canvas, sx, sy - int(dh * 0.78), 58, it["hp"])
        elif it["kind"] == "van":
            col, row = it["dir"] % 4, it["dir"] // 4
            sp = van.crop(col * 256, row * 256, 256, 256).resize_bilinear(126, 126)
            canvas.blit_alpha(sp, sx - 63, sy - 70)
            draw_health_bar(canvas, sx, sy - 48, 42, it["hp"])
        elif it["kind"] == "iron":
            col, row = it["dir"] % 4, it["dir"] // 4
            sp = iron.crop(col * 256, row * 256, 256, 256).resize_bilinear(134, 134)
            canvas.blit_alpha(sp, sx - 67, sy - 75)
            draw_health_bar(canvas, sx, sy - 52, 44, it["hp"])
        else:
            frame = inf.crop(it["dir"] * 128, it["row"] * 128, 128, 128)
            sz_i = 58
            if it["prone"]:
                draw_ellipse_shadow(canvas, sx, sy - 2, 20.0, 9.0, (12, 16, 20, 120))
                sp = frame.resize_bilinear(int(sz_i * 1.04), int(sz_i * 0.62))
                canvas.blit_alpha(sp, sx - int(sz_i * 0.52), sy - int(sz_i * 0.54))
                draw_health_bar(canvas, sx, sy - int(sz_i * 0.68), 26, it["hp"])
            else:
                draw_ellipse_shadow(canvas, sx, sy - 2, 12.0, 6.0, (12, 16, 20, 100))
                sp = frame.resize_bilinear(sz_i, sz_i)
                canvas.blit_alpha(sp, sx - sz_i // 2, sy - int(sz_i * 0.90))
                draw_health_bar(canvas, sx, sy - int(sz_i * 0.98), 26, it["hp"])

    # 5. Damaged building smoke (<55% HP), critical fire (<35% HP), and heavy-damaged vehicle smoke
    sx_b1, sy_b1 = g2s(8.4, 21.2, 0)
    draw_smoke_plume(canvas, sx_b1 - 10, sy_b1 - 66, 1.05)

    sx_b2, sy_b2 = g2s(18.2, 12.4, 0)
    draw_smoke_plume(canvas, sx_b2 + 12, sy_b2 - 74, 1.25)
    fire_f1 = expl.crop(3 * 128, 0, 128, 128).resize_bilinear(76, 76)
    fire_f2 = expl.crop(1 * 128, 128, 128, 128).resize_bilinear(58, 58)
    blit_tinted_alpha(canvas, fire_f1, sx_b2 - 38, sy_b2 - 96, (1.0, 0.85, 0.6, 0.92))
    blit_tinted_alpha(canvas, fire_f2, sx_b2 - 6, sy_b2 - 82, (1.0, 0.78, 0.45, 0.86))

    sx_iv, sy_iv = g2s(15.8, 14.8, 0)
    draw_smoke_plume(canvas, sx_iv + 6, sy_iv - 34, 0.78)

    # 6. Line-of-Sight demonstration rays (red blocked at cliff ridge vs cyan clear sight)
    p_src = g2s(11.4, 19.4, 0)
    p_wall = g2s(13.5, 17.5, 2)
    p_dst = g2s(15.8, 14.8, 0)
    draw_dashed_line(canvas, p_src[0], p_src[1] - 26, p_wall[0], p_wall[1] - 12, (248, 113, 113, 235), 3)
    draw_dashed_line(canvas, p_wall[0], p_wall[1] - 12, p_dst[0], p_dst[1] - 26, (248, 113, 113, 95), 2)
    draw_circle(canvas, p_wall[0], p_wall[1] - 12, 8.0, (239, 68, 68, 255))
    draw_circle(canvas, p_wall[0], p_wall[1] - 12, 4.0, (255, 240, 240, 255))

    p_st = g2s(9.7, 19.8, 0)
    p_sp = g2s(11.9, 16.6, 0)
    draw_dashed_line(canvas, p_st[0] + 10, p_st[1] - 28, p_sp[0], p_sp[1] - 14, (56, 189, 248, 215), 2)

    # 8. Clear top banner & legend (explicitly labeled OFFLINE COMPOSITE PREVIEW)
    draw_rect_alpha(canvas, 14, 12, W - 28, 44, (14, 20, 28, 224))
    draw_rect_outline(canvas, 14, 12, W - 28, 44, (78, 108, 136, 240))
    draw_text(canvas, 28, 28, "STAGE 7 - OFFLINE COMPOSITE PREVIEW (NOT LIVE GODOT RENDER)", (230, 242, 252, 255), 2)

    draw_rect_alpha(canvas, 14, H - 84, 540, 70, (14, 20, 28, 218))
    draw_rect_outline(canvas, 14, H - 84, 540, 70, (78, 108, 136, 230))
    draw_text(canvas, 26, H - 70, "PRONE INFANTRY / TANK CRUSH / DEATH DECALS / HE CRATERS", (147, 197, 253, 255), 1)
    draw_text(canvas, 26, H - 52, "RED DASH: CLIFF LOS BLOCKED   CYAN DASH: CLEAR LOS", (252, 165, 165, 255), 1)
    draw_text(canvas, 26, H - 34, "SMOKE (<55% BLD / <45% VEH)   FIRE (<35% BLD)   +0.00 MB VRAM", (253, 186, 116, 255), 1)

    out_path = DOCS_DIR / "preview_stage7.png"
    canvas.save_png(out_path)
    print(f"Saved offline Stage 7 composite -> {out_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
