# Stage 9 Report — Fog of War `R8` Texture Shader & Radar Dome Minimap

**Date:** 2026-12-29  
**Version Label:** `0.9.0-stage9`  
**Engine:** Godot Engine **4.8 Stable** (`gl_compatibility` / OpenGL ES 3.0)  
**Target Platform:** Android 9+ (API 28+), ARM64 (`arm64-v8a`), landscape-locked (`window/handheld/orientation=4`)

## 1. Features Implemented

### 1. `FORMAT_R8` Fog of War Texture Backing (`RED_ALERT_REBORN/scripts/core/fog_manager.gd`)
- Backed directly by the existing flat `PackedByteArray` (`UNEXPLORED = 0`, `EXPLORED = 1`, `VISIBLE = 2`) with lazy-synced `R8` byte buffer (`0`, `128`, `255`) and `Image.FORMAT_R8` → `ImageTexture`.
- **Zero Waste Engineering:** `sync_fog_texture()` skips GPU uploads whenever `_tex_dirty == false` (`texture_upload_count` only increments when visibility changes).
- Tiny memory footprint: **`32×32 = 1.0 KB`**, **`40×40 = 1.6 KB`**, **`48×48 = 2.25 KB`** (**`+0.00 MB` sprite atlas VRAM**).

### 2. Single-Draw-Call GLES3 Fog Shader (`RED_ALERT_REBORN/shaders/fog_of_war.gdshader` & `isometric_renderer.gd`)
- Added GLES3-compatible (`gl_compatibility`) `canvas_item` shader performing exact inverse 2:1 dimetric mapping from local world coordinates to `R8` UV space (`(grid_pos + 0.5) / map_size`).
- Smooth two-stage `smoothstep` feathering blends deep unexplored shroud (`alpha 0.90`), dim explored fog (`alpha 0.44`), and crisp visible terrain (`alpha 0.0`) in **1 GPU draw call** (replacing up to `2,304` per-tile CPU fog diamond polygons on `48×48` maps).
- Automatically falls back to legacy per-tile polygon fog if shader loading is unavailable (e.g., headless mode).
- Exposed `is_fog_shader_active()` and added `fog_shader_active` / `fog_draw_calls` to `get_render_stats()`.

### 3. Radar Dome Minimap Upgrades (`RED_ALERT_REBORN/scripts/interface/minimap_view.gd`)
- **State helper:** `get_radar_state_label(player_f)` returns `"ONLINE"`, `"LOW PWR"`, or `"NO RADAR"` based on `BuildingManager.has_active_radar()`.
- **Offline static/scanline VFX:** deterministic zero-allocation phosphor grain blocks, horizontal CRT scanlines, rolling interference bar, faint friendly base blips, and a framed high-contrast `NO RADAR` / `LOW PWR` badge. Mobile tap-to-jump camera remains active for safety.
- **Online sweep indicator:** subtle cyan radar sweep bar scrolling across the powered minimap.
- **Cooldown-gated alert pings:** `trigger_radar_ping(world_pos, kind)` renders expanding dual concentric rings (capped pool `MAX_PINGS = 4`, cooldown `PING_COOLDOWN = 3.0s`, lifetime `1.8s`). Automatically fires crimson pings when player buildings take damage via `step_alerts()`.

## 2. Exact Files Changed / Added
- `RED_ALERT_REBORN/shaders/fog_of_war.gdshader` *(new)*
- `RED_ALERT_REBORN/scripts/core/fog_manager.gd`
- `RED_ALERT_REBORN/scripts/world/isometric_renderer.gd`
- `RED_ALERT_REBORN/scripts/interface/minimap_view.gd`
- `RED_ALERT_REBORN/tests/run_stage9_tests.gd` *(new)*
- `RED_ALERT_REBORN/tools/render_stage9_preview.py` *(new)*
- `RED_ALERT_REBORN/project.godot` (`0.9.0-stage9`)
- `RED_ALERT_REBORN/export_presets.cfg` (`0.9.0-stage9`)
- `RED_ALERT_REBORN/README.md`
- `.github/workflows/godot-android-ci.yml` (added Stage 9 test step)
- `docs/preview_stage9.png` *(new offline composite preview)*
- `docs/STAGE9_REPORT.md` *(new)*
- `docs/PROJECT_STATUS.md`, `docs/TEST_REPORT.md`

## 3. Verification Boundary
- **Verified on GitHub Actions CI Run `52561785709` (`e7dcb48a34` — Stage 7 baseline):** `gdlint`, `validate_assets.py`, Godot 4.8 import, Stages 1–7 tests, `main.tscn` boot smoke check, and ARM64 debug APK (`28.94 MB`).
- **Verified Locally for Stage 9:** `validate_assets.py` (`+0.00 MB` atlas VRAM), `render_stage9_preview.py` (inspected `docs/preview_stage9.png`), and static JSON/GDScript/shader/YAML audit (`0` errors in Stage 9 files).
- **Not Yet Verified in Engine (No Local Godot/`gdlint`/SDK):** Stage 8 & Stage 9 `gdlint`, Godot 4.8 `run_stage8_tests.gd` & `run_stage9_tests.gd`, live GLES3 shader rendering on Android hardware, and post-Stage-9 debug APK.

## 4. Next Steps
- Push changes to GitHub to run full Stages 1–9 CI + `main.tscn` boot smoke check + ARM64 debug APK.
- Stopped cleanly before **Stage 10 (Naval Warfare)**.
