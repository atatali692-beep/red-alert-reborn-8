# Stage 7 Report — Prone Infantry, Tank Crush, LOS, 5-Class Armor & Damage VFX

**Date:** 2026-12-29  
**Engine Target:** Godot Engine **4.8 Stable** (`gl_compatibility` / OpenGL ES 3.0)  
**Target Platform:** Android 9+ (API 28+), ARM64 (`arm64-v8a`)  
**Version:** `0.7.0-stage7`

## 1. Stage 7 Scope Implemented

Stage 7 implements the combat, infantry/vehicle fidelity, and damage VFX expansion specified in `docs/AI_STUDIO_HANDOFF_READ_ONLY.md` (and `docs/RA2_REFERENCE_STUDY.md` items #6, #13, and #14), preserving all Stages 0–6 systems:

1. **Full 5-Class Armor / Warhead Matrix & `prone_mult`** (`data/weapons/weapons.json`, `data/buildings/buildings.json`):
   - Added `"defense"` armor class multipliers to all 4 warheads (`ap_precision: 0.9`, `kinetic_rifle: 0.15`, `heavy_he: 1.25`, `auto_cannon: 0.2`).
   - Added per-warhead `"prone_mult"` (`ap_precision: 0.5`, `kinetic_rifle: 0.55`, `heavy_he: 0.7`, `auto_cannon: 0.55`).
   - Switched `aegis_defense_turret`, `aegis_arc_spire`, and `iron_bunker_turret` from `"armor": "building"` to `"armor": "defense"`.
2. **Infantry Prone Stance** (`data/units/units.json`, `unit_manager.gd`, `projectile_manager.gd`, `isometric_renderer.gd`):
   - Data-driven `can_prone`, `prone_speed_mult: 0.5`, and `prone_duration: 4.5` across infantry units.
   - Non-lethal hits cause standing infantry to dive prone; follow-up hits multiply incoming damage by the warhead's `prone_mult`.
   - Prone units move at `0.5x` speed, automatically stand back up when `prone_timer` expires, and render crouched (`scale_y = 0.62`) with lower health bars/rank badges and subtle ground shadows.
3. **Tank-Crushes-Infantry** (`data/units/units.json`, `unit_manager.gd`, `main.gd`, `effect_manager.gd`):
   - Data-driven `crush_capable` (`aegis_vanguard`, `iron_brawler`, `aegis_harvester`) and `crushable` (`aegis_striker`, `iron_conscript`).
   - Reuses the existing single `_neighbor_scratch` `SpatialHash2D` query inside `step_movement()` (zero extra allocations or queries).
   - Fast-moving crush-capable vehicles overlapping enemy crushable infantry kill them (`crushed = true`), award crusher XP, emit `unit_crushed`, and spawn a pooled crimson/dust `crush_puff` VFX. Friendly infantry are spared.
4. **Pooled Fallen & Crushed Infantry Death Decals** (`effect_manager.gd`, `main.gd`, `isometric_renderer.gd`):
   - Fixed-size ring buffer (`MAX_DEATH_DECALS = 48`, `lifetime = 18.0s`) reusing rotated, tinted, fading sprites from `infantry_atlas.png`.
5. **Zero-Allocation Line-of-Sight (LOS) Occlusion** (`world_manager.gd`, `combat_manager.gd`):
   - Added integer Bresenham `WorldManager.has_line_of_sight(from_world, to_world) -> bool`.
   - Blocked solely by `CLIFF` cells strictly taller than `max(start_z, end_z)` — low ground cannot shoot through tall cliff ridges, while high-ground units retain clear downward LOS.
   - Enforced in both unit combat and `_step_defense_buildings()`, triggering repathing on explicit `attack` orders when occluded.
6. **Damaged Building Fire/Smoke, Vehicle Smoke & Heavy HE Scorch Craters** (`effect_manager.gd`, `projectile_manager.gd`, `simulation_manager.gd`, `isometric_renderer.gd`):
   - `MAX_EFFECTS` expanded from `192` to `224` with a `POOL_PRIORITY_CAP = 168` (`75%`) reserving `>=25%` of the pool for active combat flashes and explosions.
   - `step_damage_vfx()` emits drifting `smoke` on buildings `<55%` HP, `fire` + `smoke` on critical buildings `<35%` HP (reusing `explosion_atlas.png` frames 2–8), and `smoke` on heavy-damaged vehicles `<45%` HP.
   - `heavy_he` splash detonations (`splash >= 0.80`) drop persistent ground craters via `spawn_crater()` (capped at `MAX_CRATERS = 48`, reusing `crater_decal` from `terrain_atlas.png`).

## 2. Exact Files Changed (Stage 7)

### Modified
- `RED_ALERT_REBORN/data/weapons/weapons.json`
- `RED_ALERT_REBORN/data/units/units.json`
- `RED_ALERT_REBORN/data/buildings/buildings.json`
- `RED_ALERT_REBORN/scripts/world/world_manager.gd`
- `RED_ALERT_REBORN/scripts/units/unit_manager.gd`
- `RED_ALERT_REBORN/scripts/combat/projectile_manager.gd`
- `RED_ALERT_REBORN/scripts/combat/combat_manager.gd`
- `RED_ALERT_REBORN/scripts/combat/effect_manager.gd`
- `RED_ALERT_REBORN/scripts/core/simulation_manager.gd`
- `RED_ALERT_REBORN/scripts/core/main.gd`
- `RED_ALERT_REBORN/scripts/world/isometric_renderer.gd`
- `RED_ALERT_REBORN/project.godot`
- `RED_ALERT_REBORN/export_presets.cfg`
- `RED_ALERT_REBORN/README.md`
- `.github/workflows/godot-android-ci.yml`
- `docs/PROJECT_STATUS.md`
- `docs/TEST_REPORT.md`

### Added
- `RED_ALERT_REBORN/tests/run_stage7_tests.gd`
- `RED_ALERT_REBORN/tools/render_stage7_preview.py`
- `docs/preview_stage7.png` *(offline composite preview — NOT a live Godot runtime screenshot)*
- `docs/STAGE7_REPORT.md`

*(Untouched by design: `docs/AI_STUDIO_HANDOFF_READ_ONLY.md`, `src/App.tsx`, `src/data/researchData.ts`.)*

## 3. Performance & Zero Waste Resource Impact

| Metric | Stage 6 | Stage 7 | Delta |
| :--- | :---: | :---: | :---: |
| Registered Assets | 10 | 10 | `0` |
| Baked Atlas Disk Size | `4.29 MB` | `4.29 MB` | **`+0.00 MB`** |
| Raw RGBA Texture VRAM | `16.25 MB` | `16.25 MB` | **`+0.00 MB`** |
| Est. ETC2/ASTC 4bpp VRAM | `~2.03 MB` | `~2.03 MB` | **`+0.00 MB`** |
| Effect Pool Size | `192` | `224` (`168` ambient cap) | `+32` dicts |
| Death Decal Ring Buffer | — | `48` (`18.0s` TTL) | `+48` dicts |
| Crater Ring Buffer | `48` | `48` | `0` |
| LOS Query Allocation | — | Integer Bresenham | `0 B/call` |
| Crush Check Spatial Query | — | Reuses `_neighbor_scratch` | `0` extra queries |

## 4. Visual Preview

- `docs/preview_stage7.png` — generated via `python3 RED_ALERT_REBORN/tools/render_stage7_preview.py` using only the real baked RGBA sprite atlases. Clearly labeled **OFFLINE COMPOSITE PREVIEW (NOT LIVE GODOT RENDER)**.

## 5. Verification Status

### Verified in Prior GitHub Actions CI Run (`52558022818`, commit `a020098d22`)
- **Stage 1–6 Baseline:** **PASS 27/27 steps** (`gdlint`, `validate_assets.py`, SDK 36, Godot `4.8-stable` import, `run_stage1_tests.gd` – `run_stage6_tests.gd`, ARM64 debug APK export artifact `red-alert-reborn-debug-apk`, `28.92 MB`).

### Executed Locally for Stage 7 (This Container)
- `python3 RED_ALERT_REBORN/tools/validate_assets.py` — **PASS** (`10` assets, `4.29 MB` disk, `16.25 MB` raw VRAM, `~2.03 MB` est. ETC2/ASTC).
- `python3 RED_ALERT_REBORN/tools/render_stage7_preview.py` — **PASS** (`docs/preview_stage7.png` generated & visually inspected).
- Full Python JSON/GDScript static + `gdlint 4.x` mirror audit and Stage 7 logic simulation — see `docs/TEST_REPORT.md` Section 9.

### NOT Yet Verified (Missing Local Godot / `gdlint` / Android SDK)
- Official `gdlint` run on Stage 7 edits.
- Godot `4.8-stable` headless import & `res://tests/run_stage7_tests.gd` (plus Stage 1–6 regression re-run with Stage 7 changes).
- Post-Stage-7 Android ARM64 debug APK export & real-device frame-time / VRAM profiling.
- Live in-engine Godot runtime screenshots.

## 6. Remaining Issues / Next Steps
- Push changes to GitHub so `.github/workflows/godot-android-ci.yml` executes official `gdlint`, Godot `4.8-stable` headless Stages 1–7 tests, and the ARM64 debug APK export.
- Capture live in-engine screenshots and real Android device profiling once tested on hardware.
- Web dossier (`src/App.tsx`, `src/data/researchData.ts`) and read-only handoff doc (`docs/AI_STUDIO_HANDOFF_READ_ONLY.md`) remain at Stage 1 / Stage 6 respectively and can be updated separately if desired.
- Do **not** begin Stage 8 without explicit Project Owner approval.
