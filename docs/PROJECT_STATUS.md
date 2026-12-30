# Project Status Tracker

**Last Updated:** 2026-12-29  
**Current Version:** `0.23.0-stage23` (`RED_ALERT_REBORN/project.godot`, `RED_ALERT_REBORN/export_presets.cfg`, `.github/workflows/android-release-sign.yml`)  
**Repository URL:** `https://github.com/atatali692-beep/red-alert-reborn-5`  
**Pinned Engine:** Godot Engine **4.8 Stable** (`gl_compatibility` / OpenGL ES 3.0)  
**Target Platform:** Android 9+ (API 28+), ARM64 (`arm64-v8a`), 3 GB RAM min / 4 GB preferred  
**Current Gate:** **Stage 23 + Stabilization Passes P0, P1, P2 & P3 (Docs/CI/APK Prep) IMPLEMENTED** — **STOPPED before Stage 24 & post-P3 UX/Camera/Multi-Team tasks pending owner approval.**

> **Verification Honesty Key:**  
> - **VERIFIED (CI):** Stages 1–18 passed inside real GitHub Actions Godot 4.8 + Android SDK runner (`Run 52595335589`, `fcefa73c8f`, `conclusion=success`).  
> - **HISTORICAL (Prior Container):** Prior `0.23.0-stage23` Stage 19–23 suites were previously recorded as passing locally inside an earlier Godot 4.8 container (`docs/STAGE19..23_REPORT.md`).  
> - **STATICALLY CHECKED ONLY (Current Container):** **P0, P1, P2, and P3** edits were checked via Python (`validate_assets.py`, JSON/YAML/delimiter/invariant checks). **`godot`/`godot4` and `gdlint` are NOT installed in this container**, so all 24 GDScript test suites (including `run_p0..p2_regression_tests.gd`), `gdlint`, and Android APK export/verification are **PENDING GitHub Actions CI**.

Allowed Status Values: `NOT STARTED` | `RESEARCHING` | `IN DEVELOPMENT` | `IMPLEMENTED` | `TESTING` | `VERIFIED` | `BLOCKED`

## Repository Metrics (`RED_ALERT_REBORN/` as of `0.23.0-stage23` + P0–P3)

- **GDScript Files:** `59` total (`26` headless test suites: `run_stage1..9_tests.gd`, `run_stage11..13_tests.gd`, `run_stage15..23_tests.gd`, `run_p0..p2_regression_tests.gd`, `run_menu_camera_tests.gd`, `run_ffa_map_tests.gd`).
- **JSON Files:** `17` total (`7` maps incl. `iron_strait_192.json` & `crown_archipelago_224.json`, `factions.json`, `units.json`, `buildings.json`, `weapons.json`, `biomes.json`, `audio_catalog.json`, `stage1_skirmish.json`, `assets_manifest.json`, `atlases_meta.json`, `icons_meta.json`).
- **Content Catalog (`0.23.0-stage23`):** **`48` units** (`24` Aegis + `24` Iron Pact), **`42` buildings** (`19` Aegis + `19` Iron Pact + `4` neutral), **`41` weapons**, **`14` warheads** (`14×9` matrix completed in P0), **`90/90` direct cameo icons** (`2048×1024` `16×8` POT atlas).
- **Audio Assets (`assets/audio/`):** **`27` real Ogg Vorbis files** (`13/13` SFX + `3/3` music stems + `11/11` EVA cues).
- **Asset Manifest (`validate_assets.py`):** **PASS** — **`39` registered assets**, **`6.66 MB` disk**, `24.25 MB` uncompressed RGBA VRAM (baked PNGs), **`3.03 MB` est. ETC2/ASTC 4bpp**.

## Stage & Stabilization Status Table

| Phase / Stage | Deliverable | Implementation Status | Verification Level | Notes |
| :--- | :--- | :--- | :--- | :--- |
| Stages 1–18 | Core RTS baseline through full 27-OGG audio | IMPLEMENTED | **VERIFIED (CI)** | GitHub Actions Run `52595335589` (`fcefa73c8f`) |
| Stages 19–23 (`0.23.0-stage23`) | Ground rosters, MCV/Garrison, Naval, Airbases, Economy Depth | IMPLEMENTED | **PENDING CI RE-RUN** | Prior local container results in `STAGE19..23_REPORT.md`; re-run after P0–P2 edits |
| **P0 Stabilization** | `iron_strait_192` schema, naval rendering, production refunds, `14×9` warhead matrix, touch controls, visibility/target leaks | IMPLEMENTED | **STATIC ONLY (Python)** | `run_p0_regression_tests.gd` added to CI; Godot/gdlint pending |
| **P1 Core Parity** | Biome aliases, `iron_conscript` prereq, `iron_strait_192` coastal harbors & ramps, deduplicated sorted production cameos | IMPLEMENTED | **STATIC ONLY (Python)** | `run_p1_regression_tests.gd` added to CI; Godot/gdlint pending |
| **P2 UX / AI / Save** | Save v1 gate/garrison/transport/air round-trip + bounds checks, AI squad/threat/counter/footprint filters, scrollable top bar & `Harv` button | IMPLEMENTED | **STATIC ONLY (Python)** | `run_p2_regression_tests.gd` added to CI; Godot/gdlint pending |
| **P3 Docs / CI / APK Prep** | Synced `export_presets.cfg`, `README.md`, `PROJECT_STATUS.md`, `AI_HANDOFF.md`, `KNOWN_ISSUES.md`; added P0–P2 tests & APK `apksigner`/`unzip` verification in CI | IMPLEMENTED | **STATIC ONLY (Python)** | Awaiting push to trigger GitHub Actions |
| **Post-P3 UX / FFA / Maps** | RA2 entry screen without preloading map, Load/Save (dated)/Settings/Exit, map-lock, closed camera bounds + ocean diamond skirt, 2–4P Free-For-All (no alliances), `crown_archipelago_224.json` + 4P spawns on large maps | IMPLEMENTED | **STATIC ONLY (Python)** | `run_menu_camera_tests.gd` & `run_ffa_map_tests.gd` added to CI; Godot/gdlint pending |
| **Stages 24–35** | Superweapons, True AI, Campaigns, RMG, Balance, Profiling, Release | **NOT STARTED** | — | **Paused — do NOT start Stage 24 without owner approval** |

## Verification Breakdown (`2026-12-29`)

### 1. Verified in Real GitHub Actions CI (`red-alert-reborn-5`)
- **Stages 1–18 baseline:** Run `52595335589` (`fcefa73c8f`) → **`conclusion=success`**.

### 2. Executed in Current Container (`Python` only)
- `python3 RED_ALERT_REBORN/tools/validate_assets.py` → `[PASS]` (`39` assets, `6.66 MB` disk, `3.03 MB` est. ETC2/ASTC).
- Python JSON/YAML/GDScript delimiter, indentation, catalog-ID, and invariant checks across P0, P1, P2, and P3 edits → `[PASS]`.

### 3. Pending External Execution (Not Installed Here)
- `gdlint RED_ALERT_REBORN/scripts RED_ALERT_REBORN/tests`.
- Godot `4.8-stable` headless import, `main.tscn` boot smoke test, and **24/24** test suites (`run_stage1..9`, `11..13`, `15..23`, `run_p0..p2_regression_tests.gd`).
- Android ARM64 Debug APK export, `unzip -t`, `arm64-v8a` binary check, and `apksigner verify` in `.github/workflows/godot-android-ci.yml`.
- Physical Android device profiling (FPS, RAM, VRAM, tick ms, thermal/battery, audio latency).
