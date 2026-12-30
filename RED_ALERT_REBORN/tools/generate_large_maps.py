#!/usr/bin/env python3
"""Generate massive, organic, Red Alert 2-style tactical skirmish maps.

Produces:
  - data/maps/crescent_delta_128.json (128x128)
  - data/maps/stormwake_theater_192.json (192x192)
"""

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MAPS_DIR = ROOT / "data" / "maps"


def build_crescent_delta_128() -> dict:
    return {
        "map_id": "crescent_delta_128",
        "title": "Crescent Delta (Large)",
        "biome": "delta_river",
        "width": 128,
        "height": 128,
        "camera_focus": [22.0, 102.0],
        "player_base_origin": [14, 98],
        "enemy_base_origin": [104, 18],
        "features": [
            {"op": "dirt_scatter", "seed": 107, "count": 210, "radius": 2},
            {"op": "dirt_scatter", "seed": 211, "count": 140, "radius": 1},
            # Sweeping diagonal organic river separating NW and SE theaters
            {
                "op": "organic_river",
                "points": [[6, 6], [34, 40], [64, 64], [94, 88], [122, 122]],
                "half_width": 4.2,
                "wobble_freq": 0.085,
                "wobble_amp": 5.5,
                "seed": 14,
            },
            # Three wide tactical bridge crossings
            {
                "op": "rect", "x": 24, "y": 32, "w": 22, "h": 5,
                "terrain": "bridge", "elevation": 0, "only_on": ["water"]
            },
            {
                "op": "rect", "x": 54, "y": 60, "w": 22, "h": 6,
                "terrain": "bridge", "elevation": 0, "only_on": ["water"]
            },
            {
                "op": "rect", "x": 86, "y": 84, "w": 22, "h": 5,
                "terrain": "bridge", "elevation": 0, "only_on": ["water"]
            },
            # Highway road network connecting bases and all bridges
            {
                "op": "line",
                "points": [[16, 98], [16, 34], [52, 34], [104, 34], [104, 18]],
                "width": 2, "terrain": "road", "keep_bridge": True
            },
            {
                "op": "line",
                "points": [[16, 98], [58, 98], [58, 63], [104, 63], [104, 18]],
                "width": 2, "terrain": "road", "keep_bridge": True
            },
            {
                "op": "line",
                "points": [[58, 98], [104, 86], [104, 63]],
                "width": 2, "terrain": "road", "keep_bridge": True
            },
            # Organic highland plateaus flanking mid-map with broad ramps
            {"op": "rect", "x": 8, "y": 62, "w": 16, "h": 14, "terrain": "cliff", "elevation": 2},
            {"op": "rect", "x": 11, "y": 65, "w": 10, "h": 8, "terrain": "grass", "elevation": 2},
            {"op": "rect", "x": 14, "y": 73, "w": 4, "h": 3, "terrain": "ramp", "elevation": 1},
            {"op": "rect", "x": 104, "y": 50, "w": 16, "h": 14, "terrain": "cliff", "elevation": 2},
            {"op": "rect", "x": 107, "y": 53, "w": 10, "h": 8, "terrain": "grass", "elevation": 2},
            {"op": "rect", "x": 110, "y": 49, "w": 4, "h": 3, "terrain": "ramp", "elevation": 1},
            # Natural ridge pockets
            {"op": "ellipse", "cx": 42, "cy": 106, "rx": 6, "ry": 4, "terrain": "cliff", "elevation": 1},
            {"op": "ellipse", "cx": 86, "cy": 22, "rx": 6, "ry": 4, "terrain": "cliff", "elevation": 1},
            # Rich ore fields: 2 home, 2 natural expand, 2 contested river-flank
            {"op": "ore_field", "cx": 18, "cy": 84, "radius": 5, "richness": 1050},
            {"op": "ore_field", "cx": 36, "cy": 108, "radius": 4, "richness": 980},
            {"op": "ore_field", "cx": 108, "cy": 34, "radius": 5, "richness": 1050},
            {"op": "ore_field", "cx": 90, "cy": 14, "radius": 4, "richness": 980},
            {"op": "ore_field", "cx": 44, "cy": 72, "radius": 5, "richness": 1200},
            {"op": "ore_field", "cx": 84, "cy": 54, "radius": 5, "richness": 1200},
            {"op": "ore_field", "cx": 16, "cy": 69, "radius": 3, "richness": 1300},
            {"op": "ore_field", "cx": 112, "cy": 57, "radius": 3, "richness": 1300},
        ],
    }


def build_stormwake_theater_192() -> dict:
    return {
        "map_id": "stormwake_theater_192",
        "title": "Stormwake Theater (Huge)",
        "biome": "epic_theater",
        "width": 192,
        "height": 192,
        "camera_focus": [28.0, 158.0],
        "player_base_origin": [18, 154],
        "enemy_base_origin": [162, 22],
        "features": [
            {"op": "dirt_scatter", "seed": 313, "count": 420, "radius": 2},
            {"op": "dirt_scatter", "seed": 509, "count": 260, "radius": 1},
            # Twin curving rivers wrapping a huge central island fortress
            {
                "op": "organic_river",
                "points": [[6, 50], [42, 62], [74, 42], [116, 40], [160, 68], [186, 118]],
                "half_width": 4.8,
                "wobble_freq": 0.06,
                "wobble_amp": 7.0,
                "seed": 31,
            },
            {
                "op": "organic_river",
                "points": [[6, 86], [34, 124], [78, 150], [122, 148], [156, 124], [186, 134]],
                "half_width": 4.8,
                "wobble_freq": 0.06,
                "wobble_amp": 7.0,
                "seed": 67,
            },
            # Four major bridge corridors into and out of the central island
            {
                "op": "rect", "x": 58, "y": 32, "w": 8, "h": 28,
                "terrain": "bridge", "elevation": 0, "only_on": ["water"]
            },
            {
                "op": "rect", "x": 122, "y": 32, "w": 8, "h": 28,
                "terrain": "bridge", "elevation": 0, "only_on": ["water"]
            },
            {
                "op": "rect", "x": 58, "y": 130, "w": 8, "h": 32,
                "terrain": "bridge", "elevation": 0, "only_on": ["water"]
            },
            {
                "op": "rect", "x": 122, "y": 126, "w": 8, "h": 34,
                "terrain": "bridge", "elevation": 0, "only_on": ["water"]
            },
            # Central tactical citadel plateau on the island
            {"op": "rect", "x": 80, "y": 80, "w": 32, "h": 32, "terrain": "cliff", "elevation": 2},
            {"op": "rect", "x": 84, "y": 84, "w": 24, "h": 24, "terrain": "grass", "elevation": 2},
            {"op": "rect", "x": 93, "y": 108, "w": 6, "h": 4, "terrain": "ramp", "elevation": 1},
            {"op": "rect", "x": 93, "y": 80, "w": 6, "h": 4, "terrain": "ramp", "elevation": 1},
            {"op": "rect", "x": 80, "y": 93, "w": 4, "h": 6, "terrain": "ramp", "elevation": 1},
            {"op": "rect", "x": 108, "y": 93, "w": 4, "h": 6, "terrain": "ramp", "elevation": 1},
            # Outer scenic ridge formations
            {"op": "ellipse", "cx": 26, "cy": 24, "rx": 14, "ry": 10, "terrain": "cliff", "elevation": 2},
            {"op": "ellipse", "cx": 166, "cy": 168, "rx": 14, "ry": 10, "terrain": "cliff", "elevation": 2},
            # Strategic road ring connecting both bases and island corridors
            {
                "op": "line",
                "points": [[22, 156], [62, 156], [62, 96], [62, 42], [162, 42], [162, 24]],
                "width": 2, "terrain": "road", "keep_bridge": True
            },
            {
                "op": "line",
                "points": [[62, 156], [126, 156], [126, 96], [126, 42]],
                "width": 2, "terrain": "road", "keep_bridge": True
            },
            {
                "op": "line",
                "points": [[62, 96], [126, 96]],
                "width": 2, "terrain": "road", "keep_bridge": True
            },
            # 8 massive ore fields (home, expand, island flanks, center citadel)
            {"op": "ore_field", "cx": 22, "cy": 134, "radius": 6, "richness": 1150},
            {"op": "ore_field", "cx": 42, "cy": 172, "radius": 5, "richness": 1050},
            {"op": "ore_field", "cx": 166, "cy": 46, "radius": 6, "richness": 1150},
            {"op": "ore_field", "cx": 142, "cy": 16, "radius": 5, "richness": 1050},
            {"op": "ore_field", "cx": 54, "cy": 96, "radius": 5, "richness": 1200},
            {"op": "ore_field", "cx": 138, "cy": 96, "radius": 5, "richness": 1200},
            {"op": "ore_field", "cx": 96, "cy": 96, "radius": 6, "richness": 1450},
            {"op": "ore_field", "cx": 96, "cy": 64, "radius": 4, "richness": 1100},
            {"op": "ore_field", "cx": 96, "cy": 128, "radius": 4, "richness": 1100},
        ],
    }


def main() -> None:
    MAPS_DIR.mkdir(parents=True, exist_ok=True)
    maps = [
        ("crescent_delta_128.json", build_crescent_delta_128()),
        ("stormwake_theater_192.json", build_stormwake_theater_192()),
    ]
    for fname, data in maps:
        out_path = MAPS_DIR / fname
        out_path.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
        print(f"Wrote {out_path} ({data['width']}x{data['height']}, {len(data['features'])} features)")


if __name__ == "__main__":
    main()
