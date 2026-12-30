# Stage 8 Report — Strategic Multi-Layer AI & Release Keystore Signing Prep

**Date:** 2026-12-29  
**Version Label:** `0.8.0-stage8`  
**Engine:** Godot Engine **4.8 Stable** (`gl_compatibility` / OpenGL ES 3.0)  
**Target Platform:** Android 9+ (API 28+), ARM64 (`arm64-v8a`), landscape-locked (`window/handheld/orientation=4`)

## 1. Features Implemented

### Multi-Layer Strategic AI (`RED_ALERT_REBORN/scripts/ai/ai_manager.gd`)
1. **Difficulty Scaling via Decision Cadence (no stat cheats):**
   - `DIFFICULTY_PROFILES` (`easy`, `normal`, `hard`) scale decision interval (`3.5s` / `2.5s` / `1.6s`), first wave delay, wave interval (`24s` / `18s` / `13.5s`), passive credit drip (`14` / `22` / `30` per sec), unit cap (`10` / `14` / `18`), max wave size (`4` / `6` / `8`), turret cap (`1` / `3` / `3`), and rebuild toggle.
   - Default `"normal"` preserves Stage 5 compatibility (`MAX_AI_UNITS = 14`, `DECISION_INTERVAL = 2.5`, `WAVE_INTERVAL = 18.0`, `PASSIVE_DRIP_PER_SEC = 22.0`).
   - Wired safely through `GameManager.ai_difficulty` / `set_ai_difficulty()` and `main.gd` (`ai.setup(..., ai_diff)`).
2. **Threat Assessor (`assess_threat`):**
   - Scans living AI structures (detecting any damaged building) and player units within `THREAT_RADIUS = 9.0` cells.
   - Weights vehicles (`2.2`) higher than infantry (`1.0`), producing a threat score, weighted threat centroid, `in_danger`, and `damaged_building` flags.
3. **Power Safety, Economy Reserve & Build Orders (`_step_build_order`):**
   - Detects `low_power` or net power `< 20` and sets `power_safe_pause = true`, halting new power-draining builds.
   - Rebuilds destroyed `iron_depot` (`cost: 1600`, `2×2`, drain `40`) when HQ is alive, net power `>= 40`, and credits allow, using `BuildingManager.can_place_structure()` spiral ring search oriented toward threats.
   - Builds defensive `iron_bunker_turret` (`cost: 700`, `1×1`, drain `20`) toward threat/player directions up to difficulty cap (`max_turrets`).
   - Preserves an economy reserve (`ECONOMY_RESERVE_CREDITS = 450`) when `iron_depot` is missing and `>= 2` AI units are alive so reinforcements don't starve rebuilds.
4. **Counter-Unit Producer (`choose_counter_unit`):**
   - Counts player `vehicle` vs `infantry` ratio: counters heavy-armor pressure (`p_veh > p_inf`) with `iron_brawler` (when funded), large infantry swarms (`p_inf >= 4` and `p_inf >= p_veh * 2`) with cost-effective `iron_conscript`, and alternates on balanced armies.
5. **Multi-Prong Attack Squads & Intercept Defense:**
   - Base danger dispatches up to `4` idle/guard defenders (or `2` emergency units) to intercept at `threat["pos"]`.
   - From Wave 2 onward (`wave_count >= 2` and `wave_size >= 4`), attack waves split into **2 distinct prongs**: primary prong targeting the player base and flank prong approaching from a perpendicular offset snapped via `WorldManager.find_nearest_walkable()`.

### Release Keystore Signing Prep (`KI-008`)
- Added **`.github/workflows/android-release-sign.yml`** (`workflow_dispatch` manual trigger only) requiring GitHub Secrets (`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`), decoding to `${RUNNER_TEMP}` with `if: always()` cleanup, exporting via `--export-release`, verifying with `apksigner verify`, and uploading `red-alert-reborn-release-apk`.
- Added **`docs/RELEASE_SIGNING.md`** documenting keystore generation, Base64 encoding, and secret setup. Zero credentials committed.

### Zero Waste Engineering
- Reuses member scratch buffers (`_enemy_ids_buf`, `_defenders_buf`, `_squad_a_buf`, `_squad_b_buf`) to avoid per-tick array allocations.
- No new textures or sprites added: **`+0.00 MB` texture VRAM delta**.

## 2. Exact Files Changed / Added
- `RED_ALERT_REBORN/scripts/ai/ai_manager.gd`
- `RED_ALERT_REBORN/scripts/core/game_manager.gd`
- `RED_ALERT_REBORN/scripts/core/main.gd`
- `RED_ALERT_REBORN/tests/run_stage8_tests.gd` *(new)*
- `RED_ALERT_REBORN/tools/render_stage8_preview.py` *(new)*
- `RED_ALERT_REBORN/project.godot` (`0.8.0-stage8`)
- `RED_ALERT_REBORN/export_presets.cfg` (`0.8.0-stage8`)
- `RED_ALERT_REBORN/README.md`
- `.github/workflows/godot-android-ci.yml` (added Stage 8 test step)
- `.github/workflows/android-release-sign.yml` *(new)*
- `docs/RELEASE_SIGNING.md` *(new)*
- `docs/preview_stage8.png` *(new offline composite preview)*
- `docs/STAGE8_REPORT.md` *(new)*
- `docs/PROJECT_STATUS.md`, `docs/TEST_REPORT.md`, `docs/KNOWN_ISSUES.md`

## 3. Verification Boundary
- **Verified on GitHub Actions CI Run `52561785709` (`e7dcb48a34` — Stage 7 baseline):** `gdlint`, `validate_assets.py`, Godot 4.8 import, Stages 1–7 tests, `main.tscn` boot smoke test, and ARM64 debug APK (**`28.94 MB`**).
- **Verified Locally for Stage 8:** `validate_assets.py`, `render_stage8_preview.py`, and full Python JSON/GDScript/YAML static audit (`0` errors, `+0.00 MB` VRAM).
- **Not Yet Executed in Engine (No Local Godot/`gdlint`/SDK):** Stage 8 `gdlint`, Godot 4.8 `run_stage8_tests.gd` execution, post-Stage-8 debug APK, and manual signed release APK (requires owner GitHub Secrets).

## 4. Remaining Issues / Next Steps
- Push changes to GitHub to run Stage 8 CI (`run_stage8_tests.gd` + Stages 1–7 + `main.tscn` smoke test + debug APK).
- Before cutting a signed release, add the 4 GitHub Repository Secrets per `docs/RELEASE_SIGNING.md` and run `Android Release Signed APK (Manual Prep)`.
- Stopped cleanly before **Stage 9**.
