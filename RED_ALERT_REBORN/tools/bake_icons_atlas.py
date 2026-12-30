#!/usr/bin/env python3
"""Bake RA2-style Cameo Icon Atlas (1024x1024 RGBA, 8x8 grid of 128x128 icons)
from RED_ALERT_REBORN/assets/source/*.jpg using ImageMagick `convert`.

Strips chroma magenta / outer white backgrounds onto dark tactical steel slate
backdrops with faction-colored borders, subtle radial glows, role badges, and
short bottom nameplates.

Outputs:
  - assets/sprites/icons_atlas.png
  - assets/sprites/icons_meta.json
And updates assets/assets_manifest.json with exact SHA-256 hashes.
"""

from __future__ import annotations

import hashlib
import json
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC_DIR = ROOT / "assets" / "source"
OUT_DIR = ROOT / "assets" / "sprites"
MANIFEST_PATH = ROOT / "assets" / "assets_manifest.json"

CELL = 128
GRID_COLS = 16
GRID_ROWS = 8
ATLAS_W = CELL * GRID_COLS
ATLAS_H = CELL * GRID_ROWS
FONT = "DejaVu-Sans-Bold"

# (id, source_jpg, border_hex, bg_glow, badge_text, badge_bg, modulate_str, label, zoom_pct, bg_mode)
# bg_mode: "magenta" = strip #FF00FF corners; "white" = strip #FFFFFF corners
ICONS: list[tuple[str, str, str, str, str, str, str, str, int, str]] = [
    # --- Aegis Alliance Units (14) ---
    ("aegis_vanguard", "vanguard_hero.jpg", "#38BDF8", "#1E3A5F", "MBT", "#0284C7", "105,112,100", "VANGUARD", 96, "magenta"),
    ("aegis_striker", "striker_hero.jpg", "#38BDF8", "#1E3A5F", "INF", "#0284C7", "106,110,100", "STRIKER", 98, "magenta"),
    ("aegis_harvester", "harvester_hero.jpg", "#FBBF24", "#4A3714", "ORE", "#B45309", "104,112,100", "HARVESTER", 96, "magenta"),
    ("aegis_ifv", "vanguard_hero.jpg", "#60A5FA", "#1B3358", "IFV", "#1D4ED8", "110,98,103", "IFV", 104, "magenta"),
    ("aegis_rocket_trooper", "striker_hero.jpg", "#67E8F9", "#134252", "AT", "#0E7490", "104,118,105", "ROCKET", 106, "magenta"),
    ("aegis_artillery", "vanguard_hero.jpg", "#0EA5E9", "#17344D", "ARTY", "#0369A1", "98,112,97", "MORTAR", 110, "magenta"),
    ("aegis_engineer", "striker_hero.jpg", "#FDE047", "#423B15", "ENG", "#A16207", "110,102,94", "ENGINEER", 100, "magenta"),
    ("aegis_skyguard", "striker_hero.jpg", "#22D3EE", "#124250", "AA", "#0891B2", "104,122,108", "SKYGUARD", 108, "magenta"),
    ("aegis_medic", "striker_hero.jpg", "#34D399", "#114034", "MED", "#047857", "108,114,90", "MEDIC", 102, "magenta"),
    ("aegis_lynx", "vanguard_hero.jpg", "#7DD3FC", "#1B3B54", "SC", "#0284C7", "112,96,101", "LYNX", 112, "magenta"),
    ("aegis_prism_tank", "vanguard_hero.jpg", "#A5F3FC", "#164A5E", "PRSM", "#06B6D4", "116,120,108", "PRISM", 108, "magenta"),
    ("aegis_mobile_aa", "vanguard_hero.jpg", "#22D3EE", "#124250", "AA", "#0E7490", "104,120,106", "TEMPEST", 110, "magenta"),
    ("aegis_apc", "harvester_hero.jpg", "#60A5FA", "#1B3358", "APC", "#1E40AF", "102,82,100", "APC", 104, "magenta"),
    ("aegis_mcv", "harvester_hero.jpg", "#FDE047", "#3D3816", "MCV", "#A16207", "100,115,96", "AEGIS MCV", 98, "magenta"),
    # --- Iron Pact Units (14) ---
    ("iron_brawler", "ironclad_hero.jpg", "#EF4444", "#4A1C1C", "MBT", "#B91C1C", "106,115,100", "IRONCLAD", 96, "magenta"),
    ("iron_conscript", "conscript_hero.jpg", "#EF4444", "#4A1C1C", "INF", "#B91C1C", "106,112,100", "TROOPER", 98, "magenta"),
    ("iron_harvester", "harvester_hero.jpg", "#F97316", "#4A2714", "ORE", "#C2410C", "96,122,82", "HARVESTER", 96, "magenta"),
    ("iron_rocket_trooper", "conscript_hero.jpg", "#FB923C", "#4A2616", "AT", "#C2410C", "104,122,96", "SIEGE INF", 106, "magenta"),
    ("iron_artillery", "ironclad_hero.jpg", "#F97316", "#4A2714", "ARTY", "#C2410C", "98,125,95", "HOWITZER", 110, "magenta"),
    ("iron_engineer", "conscript_hero.jpg", "#FDE047", "#423915", "ENG", "#A16207", "108,108,92", "SAPPER", 100, "magenta"),
    ("iron_flak_trooper", "conscript_hero.jpg", "#FDBA74", "#4A2B18", "AA", "#9A3412", "108,116,92", "FLAK INF", 108, "magenta"),
    ("iron_warhound", "conscript_hero.jpg", "#FCA5A5", "#4D1E22", "SC", "#991B1B", "100,126,102", "WARHOUND", 112, "magenta"),
    ("iron_jackal", "ironclad_hero.jpg", "#FB7185", "#4A1925", "SC", "#BE123C", "112,114,102", "JACKAL", 112, "magenta"),
    ("iron_flak_track", "ironclad_hero.jpg", "#FDBA74", "#4A2B18", "FLK", "#C2410C", "106,110,92", "FLAK TRK", 106, "magenta"),
    ("iron_titan_tank", "ironclad_hero.jpg", "#DC2626", "#421414", "HVY", "#7F1D1D", "94,132,98", "TITAN", 108, "magenta"),
    ("iron_mobile_aa", "ironclad_hero.jpg", "#FB923C", "#4A2616", "AA", "#9A3412", "102,116,90", "KESTREL", 108, "magenta"),
    ("iron_btr", "harvester_hero.jpg", "#F87171", "#4A1E1E", "APC", "#991B1B", "98,124,78", "PACT BTR", 104, "magenta"),
    ("iron_mcv", "harvester_hero.jpg", "#FDE047", "#423214", "MCV", "#991B1B", "94,122,80", "PACT MCV", 98, "magenta"),
    # --- Aegis Alliance Buildings (11) ---
    ("aegis_command_hub", "aegis_command_hub.jpg", "#38BDF8", "#1E3A5F", "HQ", "#0284C7", "105,112,100", "CMD HUB", 96, "magenta"),
    ("aegis_power_core", "aegis_power_core.jpg", "#38BDF8", "#1E3A5F", "PWR", "#0284C7", "105,114,100", "REACTOR", 96, "magenta"),
    ("aegis_barracks", "aegis_barracks.jpg", "#38BDF8", "#1E3A5F", "BAR", "#0369A1", "105,112,100", "BARRACKS", 96, "magenta"),
    ("aegis_refinery", "aegis_refinery.jpg", "#F59E0B", "#4A3614", "REF", "#B45309", "105,112,100", "REFINERY", 96, "white"),
    ("aegis_war_factory", "aegis_war_factory.jpg", "#38BDF8", "#1E3A5F", "FAC", "#1D4ED8", "105,112,100", "FACTORY", 96, "white"),
    ("aegis_defense_turret", "aegis_defense_turret.jpg", "#22D3EE", "#143D4C", "DEF", "#0E7490", "105,112,100", "TURRET", 96, "white"),
    ("aegis_radar_dome", "aegis_radar_dome.jpg", "#60A5FA", "#1B3358", "RDR", "#1D4ED8", "105,114,100", "RADAR", 96, "white"),
    ("aegis_arc_spire", "aegis_arc_spire.jpg", "#67E8F9", "#134252", "ARC", "#0891B2", "108,118,102", "ARC SPIRE", 96, "white"),
    ("aegis_tech_lab", "aegis_radar_dome.jpg", "#A78BFA", "#2E2154", "LAB", "#6D28D9", "104,122,116", "TECH LAB", 106, "white"),
    ("aegis_pillbox", "aegis_defense_turret.jpg", "#93C5FD", "#1B3358", "DEF", "#1E40AF", "108,92,102", "PILLBOX", 108, "white"),
    ("aegis_sam_battery", "aegis_defense_turret.jpg", "#22D3EE", "#124250", "AA", "#0891B2", "102,120,108", "SAM SITE", 104, "white"),
    # --- Iron Pact Buildings (11) ---
    ("iron_outpost_hq", "iron_outpost_hq.jpg", "#EF4444", "#4A1C1C", "HQ", "#B91C1C", "105,114,100", "OUTPOST", 96, "magenta"),
    ("iron_depot", "iron_depot.jpg", "#EF4444", "#4A1C1C", "FAC", "#B91C1C", "105,114,100", "DEPOT", 96, "magenta"),
    ("iron_bunker_turret", "iron_bunker_turret.jpg", "#F97316", "#4A2714", "DEF", "#C2410C", "105,114,100", "BUNKER", 96, "white"),
    ("iron_power_plant", "aegis_power_core.jpg", "#FCA5A5", "#4A1C1C", "PWR", "#B91C1C", "96,120,168", "REACTOR", 96, "magenta"),
    ("iron_barracks", "aegis_barracks.jpg", "#F87171", "#4A1C1C", "BAR", "#B91C1C", "96,120,168", "BARRACKS", 96, "magenta"),
    ("iron_refinery", "aegis_refinery.jpg", "#FB923C", "#4A2616", "REF", "#C2410C", "96,122,168", "REFINERY", 96, "white"),
    ("iron_radar_station", "aegis_radar_dome.jpg", "#FCA5A5", "#4A1C1C", "RDR", "#991B1B", "96,118,168", "RADAR", 96, "white"),
    ("iron_tesla_coil", "aegis_arc_spire.jpg", "#FB923C", "#4A2616", "EMP", "#C2410C", "98,125,168", "STORM COIL", 96, "white"),
    ("iron_tech_lab", "aegis_radar_dome.jpg", "#FB7185", "#4A1925", "LAB", "#9F1239", "94,126,170", "WAR LAB", 106, "white"),
    ("iron_cannon_turret", "iron_bunker_turret.jpg", "#F97316", "#4A2714", "AT", "#9A3412", "100,120,94", "CANNON", 108, "white"),
    ("iron_flak_tower", "iron_bunker_turret.jpg", "#FDBA74", "#4A2B18", "AA", "#C2410C", "108,116,90", "FLAK TWR", 104, "white"),
    # --- Neutral Tech Structure (1) ---
    ("tech_oil_derrick", "aegis_refinery.jpg", "#FDE047", "#423A14", "OIL", "#A16207", "100,115,90", "OIL RIG", 104, "white"),
    # --- Stage 20 Walls, Gates, Repair Depots, Neutral Tech & Garrison (9) ---
    ("aegis_wall", "aegis_defense_turret.jpg", "#94A3B8", "#273449", "WALL", "#475569", "96,42,100", "WALL", 100, "white"),
    ("aegis_gate", "aegis_war_factory.jpg", "#60A5FA", "#1B3358", "GATE", "#1E40AF", "102,88,100", "GATE", 106, "white"),
    ("aegis_repair_depot", "aegis_war_factory.jpg", "#34D399", "#114034", "REP", "#047857", "104,108,86", "REPAIR BAY", 100, "white"),
    ("iron_wall", "iron_bunker_turret.jpg", "#94A3B8", "#332929", "WALL", "#52525B", "94,36,100", "WALL", 100, "white"),
    ("iron_gate", "iron_depot.jpg", "#F87171", "#4A1C1C", "GATE", "#991B1B", "100,104,100", "GATE", 106, "magenta"),
    ("iron_repair_depot", "iron_depot.jpg", "#FB923C", "#4A2714", "REP", "#C2410C", "102,118,92", "SERVICE", 100, "magenta"),
    ("tech_hospital", "aegis_barracks.jpg", "#34D399", "#114034", "HOSP", "#047857", "114,96,86", "HOSPITAL", 102, "magenta"),
    ("tech_radar_relay", "aegis_radar_dome.jpg", "#38BDF8", "#133C55", "RDR", "#0284C7", "110,115,102", "RELAY", 108, "white"),
    ("civ_bunker_house", "iron_outpost_hq.jpg", "#E2E8F0", "#2F3542", "GAR", "#475569", "104,28,100", "CIVIC", 102, "magenta"),
    # --- Stage 21 Naval Units (12) & Coastal Structures (4) ---
    ("aegis_corvette", "vanguard_hero.jpg", "#38BDF8", "#0C2D48", "SEA", "#0284C7", "104,108,112", "CORVETTE", 96, "magenta"),
    ("aegis_destroyer", "vanguard_hero.jpg", "#0EA5E9", "#0B2545", "ASW", "#0369A1", "98,116,110", "DESTROYER", 102, "magenta"),
    ("aegis_aegis_cruiser", "vanguard_hero.jpg", "#22D3EE", "#0E3747", "AA", "#0E7490", "106,120,112", "AA CRUSR", 100, "magenta"),
    ("aegis_carrier", "harvester_hero.jpg", "#A5F3FC", "#0F3A52", "CAP", "#0284C7", "106,104,114", "CARRIER", 96, "magenta"),
    ("aegis_phantom_sub", "vanguard_hero.jpg", "#6366F1", "#1B1E47", "SUB", "#4338CA", "86,122,126", "PHANTOM", 94, "magenta"),
    ("aegis_hover_lander", "harvester_hero.jpg", "#60A5FA", "#163254", "AMP", "#1D4ED8", "104,96,108", "HOVERCRAFT", 98, "magenta"),
    ("iron_patrol_boat", "ironclad_hero.jpg", "#F87171", "#3B1519", "SEA", "#B91C1C", "104,116,96", "GUNBOAT", 96, "magenta"),
    ("iron_ironclad_cruiser", "ironclad_hero.jpg", "#EF4444", "#421414", "ASW", "#991B1B", "98,124,94", "FRIGATE", 102, "magenta"),
    ("iron_flak_barge", "ironclad_hero.jpg", "#FB923C", "#422112", "AA", "#C2410C", "102,118,90", "FLAK BRG", 100, "magenta"),
    ("iron_dreadnought", "ironclad_hero.jpg", "#DC2626", "#3D1010", "CAP", "#7F1D1D", "94,132,96", "DREADNGHT", 96, "magenta"),
    ("iron_kraken_sub", "ironclad_hero.jpg", "#991B1B", "#260F14", "SUB", "#7F1D1D", "84,128,88", "KRAKEN", 94, "magenta"),
    ("iron_assault_barge", "harvester_hero.jpg", "#FCA5A5", "#3E1B1B", "AMP", "#991B1B", "98,122,82", "BARGE", 98, "magenta"),
    ("aegis_shipyard", "aegis_war_factory.jpg", "#0EA5E9", "#0C2D48", "NAV", "#0284C7", "102,112,112", "SHIPYARD", 96, "white"),
    ("iron_dockyard", "iron_depot.jpg", "#EA580C", "#3D1F10", "NAV", "#C2410C", "98,122,94", "DOCKYARD", 96, "magenta"),
    ("aegis_coastal_battery", "aegis_defense_turret.jpg", "#22D3EE", "#0E3747", "TORP", "#0E7490", "100,118,110", "SHORE DEF", 102, "white"),
    ("iron_sea_mine_turret", "iron_bunker_turret.jpg", "#F97316", "#422112", "TORP", "#C2410C", "100,122,92", "SEA GUARD", 102, "white"),
    # --- Stage 22 Airbases (2) & Aircraft / Helicopters (8) ---
    ("aegis_airbase", "aegis_war_factory.jpg", "#38BDF8", "#0F2E4D", "AIR", "#0284C7", "108,112,114", "AIRBASE", 96, "white"),
    ("iron_helipad", "iron_depot.jpg", "#F97316", "#422010", "AIR", "#C2410C", "102,120,96", "HELIPAD", 96, "magenta"),
    ("aegis_falcon", "vanguard_hero.jpg", "#38BDF8", "#0D2B45", "JET", "#0284C7", "112,116,114", "FALCON", 102, "magenta"),
    ("aegis_valkyrie", "vanguard_hero.jpg", "#60A5FA", "#122C4D", "HELI", "#1D4ED8", "108,108,112", "VALKYRIE", 104, "magenta"),
    ("aegis_stratobomber", "harvester_hero.jpg", "#A5F3FC", "#0E3A54", "BOMB", "#0891B2", "110,104,116", "BOMBER", 96, "magenta"),
    ("aegis_carryall", "harvester_hero.jpg", "#93C5FD", "#153252", "DROP", "#1E40AF", "106,96,110", "CARRYALL", 100, "magenta"),
    ("iron_mig_striker", "ironclad_hero.jpg", "#FB923C", "#451A12", "JET", "#C2410C", "106,120,96", "MIG JET", 102, "magenta"),
    ("iron_hind_gunship", "ironclad_hero.jpg", "#EF4444", "#4A1818", "HELI", "#B91C1C", "102,126,94", "HIND", 104, "magenta"),
    ("iron_leviathan_dirigible", "ironclad_hero.jpg", "#DC2626", "#3D1010", "BLMP", "#7F1D1D", "96,134,94", "AIRSHIP", 96, "magenta"),
    ("iron_drop_rotor", "harvester_hero.jpg", "#FCA5A5", "#421B1B", "DROP", "#991B1B", "98,124,84", "DROP HELI", 100, "magenta"),
    # --- Stage 23 Economy Silos & Boosters (4) ---
    ("aegis_silo", "aegis_refinery.jpg", "#FCD34D", "#423714", "SILO", "#B45309", "106,108,104", "ORE SILO", 108, "white"),
    ("iron_silo", "aegis_refinery.jpg", "#FDBA74", "#422514", "SILO", "#C2410C", "98,118,166", "PACT SILO", 108, "white"),
    ("aegis_ore_purifier", "aegis_refinery.jpg", "#38BDF8", "#103554", "+25%", "#0284C7", "112,116,110", "PURIFIER", 98, "white"),
    ("iron_industrial_plant", "iron_depot.jpg", "#FB923C", "#421D12", "-25%", "#C2410C", "104,122,94", "IND PLANT", 98, "magenta"),
]


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def bake() -> None:
    if len(ICONS) > GRID_COLS * GRID_ROWS:
        raise ValueError(f"Too many icons ({len(ICONS)}) for {GRID_COLS}x{GRID_ROWS} atlas")

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    atlas_path = OUT_DIR / "icons_atlas.png"
    meta_path = OUT_DIR / "icons_meta.json"
    meta: dict = {
        "atlas": "icons_atlas.png",
        "cell_size": CELL,
        "grid": GRID_COLS,
        "grid_cols": GRID_COLS,
        "grid_rows": GRID_ROWS,
        "size": [ATLAS_W, ATLAS_H],
        "icons": {},
    }

    inner = CELL - 8  # 120x120 before 2px dark + 2px faction border

    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = Path(tmp)
        tile_paths: list[Path] = []
        for idx, (item_id, src_name, border_hex, bg_glow, badge, badge_bg, mod_str, label, zoom_pct, bg_mode) in enumerate(ICONS):
            src_path = SRC_DIR / src_name
            if not src_path.is_file():
                raise FileNotFoundError(f"Missing source art: {src_path}")

            # Step 1: Extract sprite cleanly onto transparent canvas
            sprite_png = tmp_dir / f"spr_{idx:02d}.png"
            spr_sz = int(inner * zoom_pct / 100)
            if bg_mode == "magenta":
                extract_cmd = [
                    "convert", str(src_path),
                    "-alpha", "set",
                    "-fuzz", "30%",
                    "-fill", "none",
                    "-draw", "color 0,0 floodfill",
                    "-draw", "color 0,100 floodfill",
                    "-transparent", "#FF00FF",
                    "-transparent", "#FE00FE",
                    "-transparent", "#FF00AA",
                    "-transparent", "#F800F8",
                    "-trim", "+repage",
                    "-resize", f"{spr_sz - 6}x{spr_sz - 22}",
                    "-modulate", mod_str,
                    "-sharpen", "0x0.5",
                    "PNG32:" + str(sprite_png),
                ]
            else:
                extract_cmd = [
                    "convert", str(src_path),
                    "-alpha", "set",
                    "-fuzz", "14%",
                    "-fill", "none",
                    "-draw", "color 0,0 floodfill",
                    "-draw", "color 5,5 floodfill",
                    "-trim", "+repage",
                    "-resize", f"{spr_sz - 6}x{spr_sz - 22}",
                    "-modulate", mod_str,
                    "-sharpen", "0x0.5",
                    "PNG32:" + str(sprite_png),
                ]
            subprocess.run(extract_cmd, check=True)

            # Step 2: Build dark tactical steel backdrop + faction glow + sprite + badge + nameplate
            tile_out = tmp_dir / f"tile_{idx:02d}.png"
            badge_left = inner - 44
            cmd = [
                "convert",
                "-size", f"{inner}x{inner}",
                f"radial-gradient:{bg_glow}-#0B1120",
                # Subtle horizontal scanline / radar grid lines
                "-stroke", "rgba(148,163,184,0.09)",
                "-strokewidth", "1",
                "-draw", f"line 0,30 {inner},30 line 0,60 {inner},60 line 0,90 {inner},90 line 30,0 30,{inner} line 60,0 60,{inner} line 90,0 90,{inner}",
                "-stroke", "none",
                # Composite extracted sprite slightly above nameplate
                str(sprite_png),
                "-gravity", "center",
                "-geometry", "+0-6",
                "-composite",
                # Bottom nameplate scrim
                "-fill", "rgba(7,11,20,0.88)",
                "-draw", f"rectangle 0,{inner - 21} {inner},{inner}",
                # Top faction accent bar
                "-fill", border_hex,
                "-draw", f"rectangle 0,0 {inner},3",
                # Corner role badge pill
                "-fill", badge_bg,
                "-stroke", border_hex,
                "-strokewidth", "1",
                "-draw", f"roundrectangle {badge_left},5 {inner - 3},21 3,3",
                "-stroke", "none",
                "-font", FONT,
                "-pointsize", "10",
                "-fill", "#F8FAFC",
                "-gravity", "NorthEast",
                "-annotate", "+7+7", badge,
                # Bottom short label
                "-font", FONT,
                "-pointsize", "10",
                "-fill", "#F1F5F9",
                "-gravity", "South",
                "-annotate", "+0+4", label,
                # Dark steel inner bezel + faction trim outer border
                "-bordercolor", "#0F172A",
                "-border", "2",
                "-bordercolor", border_hex,
                "-border", "2",
                "PNG32:" + str(tile_out),
            ]
            subprocess.run(cmd, check=True)
            tile_paths.append(tile_out)

            col = idx % GRID_COLS
            row = idx // GRID_COLS
            meta["icons"][item_id] = [col * CELL, row * CELL, CELL, CELL]

        # Composite 16x8 grid into one POT 2048x1024 RGBA PNG
        compose_cmd = ["convert", "-size", f"{ATLAS_W}x{ATLAS_H}", "xc:none"]
        for idx, tile_path in enumerate(tile_paths):
            col = idx % GRID_COLS
            row = idx // GRID_COLS
            compose_cmd.extend([
                str(tile_path),
                "-geometry", f"+{col * CELL}+{row * CELL}",
                "-composite",
            ])
        compose_cmd.append("PNG32:" + str(atlas_path))
        subprocess.run(compose_cmd, check=True)

    meta_path.write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8")

    # Update assets_manifest.json with exact SHA-256 hashes
    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    assets = manifest.get("assets", [])

    def upsert(entry: dict) -> None:
        for i, existing in enumerate(assets):
            if existing.get("id") == entry["id"]:
                assets[i] = entry
                return
        assets.append(entry)

    upsert({
        "id": "ui_cameo_icons_atlas",
        "category": "ui_atlas",
        "filename": "assets/sprites/icons_atlas.png",
        "dimensions": [ATLAS_W, ATLAS_H],
        "source": "RED ALERT REBORN offline cameo baking pipeline (tools/bake_icons_atlas.py)",
        "creator": "Red Alert Reborn Original Asset Pipeline",
        "license": "Original Project Work \u2014 CC-BY-4.0 / Project Owner Owned",
        "commercial_use": True,
        "modification_allowed": True,
        "redistribution_allowed": True,
        "attribution": "Original art created exclusively for RED ALERT REBORN.",
        "sha256": sha256_file(atlas_path),
        "origin_status": "original_ai_assisted",
        "source_model_ref": "assets/source/vanguard_hero.jpg",
        "baked_texture_ref": "assets/sprites/icons_atlas.png",
        "created_date": "2026-12-29",
    })
    upsert({
        "id": "ui_cameo_icons_metadata",
        "category": "metadata",
        "filename": "assets/sprites/icons_meta.json",
        "source": "Generated by tools/bake_icons_atlas.py",
        "creator": "Red Alert Reborn Original Asset Pipeline",
        "license": "Original Project Work \u2014 CC-BY-4.0 / Project Owner Owned",
        "commercial_use": True,
        "modification_allowed": True,
        "redistribution_allowed": True,
        "attribution": "Original art created exclusively for RED ALERT REBORN.",
        "sha256": sha256_file(meta_path),
        "origin_status": "original",
        "baked_texture_ref": "assets/sprites/icons_atlas.png",
        "created_date": "2026-12-29",
    })
    manifest["assets"] = assets
    MANIFEST_PATH.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"Baked {len(ICONS)} cameos -> {atlas_path} ({atlas_path.stat().st_size} bytes)")


if __name__ == "__main__":
    bake()
