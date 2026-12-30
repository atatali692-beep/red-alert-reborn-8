# RED ALERT REBORN — AI Studio Resume & Handoff Guide

**Last Updated:** `2026-12-29`  
**Current Version:** `0.23.0-stage23`  
**GitHub Repository:** `https://github.com/atatali692-beep/red-alert-reborn-5`  
**Current Gate:** **P0, P1, P2, and P3 (Docs/CI/APK Prep) IMPLEMENTED — awaiting GitHub Actions CI (`godot` + `gdlint` + APK verification).** **DO NOT start Stage 24** without Project Owner approval.  
**Primary User Language:** Respond to the Project Owner in clear, concise, friendly **Arabic** (keep GDScript, JSON keys, and code identifiers in **English**).

> **Source of Truth:** `docs/PROJECT_STATUS.md`, `docs/KNOWN_ISSUES.md`, `docs/AI_HANDOFF.md`, `docs/RELEASE_SIGNING.md`, and `RED_ALERT_REBORN/README.md`.

---

## 1. Quick Orientation

- **Game:** **RED ALERT REBORN** — Android-first, offline single-player, 2D isometric/dimetric RTS with original IP (**Aegis Alliance** vs **Iron Pact**, fictional subfactions, 8 team colors).
- **Engine & Renderer:** **Godot Engine 4.8 Stable** (`gl_compatibility` / OpenGL ES 3.0), typed **GDScript**, landscape `1280×720` (`canvas_items`, `expand`).
- **Target Platform:** Android 9+ (API 28+), `arm64-v8a`, `permissions/internet=false`.
- **Current Counts:** `57` `.gd` files, `24` test suites (`21` stage suites + `3` P0/P1/P2 regression suites), `16` JSON files, `48` units, `42` buildings, `41` weapons, `14` warheads, `6` maps, `27` OGG audio assets.

---

## 2. Status Summary (`2026-12-29`)

### Completed Code & Prep
- **Stages 1–18:** Verified in real GitHub Actions CI (`Run 52595335589`, `fcefa73c8f`, `conclusion=success`).
- **Stages 19–23:** Implemented (`docs/STAGE19..23_REPORT.md`); require CI re-run alongside P0–P2 changes.
- **P0 Stabilization:** Fixed `iron_strait_192.json` spawn schema, procedural naval rendering (`_draw_naval_unit`), production refunds & producer validation, full `14×9` warhead-vs-armor matrix, contextual touch controls, and stealth/garrison/embarked visibility & targeting leaks (`run_p0_regression_tests.gd`).
- **P1 Core Parity:** Biome alias mapping (`tropical`/`strait` → `archipelago`), `iron_conscript` prerequisite → `iron_barracks`, carved deep coastal harbors & stepped ramps in `iron_strait_192.json`, deduplicated/sorted production cameos with `REQ:` labels (`run_p1_regression_tests.gd`).
- **P2 Mobile UX / AI / Save-Load:** Backwards-compatible v1 `SaveManager` round-trip (`gate_open`, garrison links, transport passengers, `altitude`/`air_state`, bounds checks), `AIManager` exclusions (harvesters/garrisoned/embarked/naval), dynamic building footprints, scrollable top bar & `Harv` button (`run_p2_regression_tests.gd`).
- **P3 Docs / CI / APK Prep:** Synced `export_presets.cfg` (`version/name="0.23.0-stage23"`), `android-release-sign.yml` (`default: "0.23.0-stage23"`), `RED_ALERT_REBORN/README.md`, `docs/PROJECT_STATUS.md`, `docs/KNOWN_ISSUES.md`; added P0–P2 suites and `unzip`/`arm64-v8a`/`apksigner` APK verification steps to CI workflows.

### Verification Boundary (Honest Status)
- **Local container only has `python3`:** `validate_assets.py` (**PASS**, `39` assets, `6.66 MB` disk, `3.03 MB` est. ETC2/ASTC) and static Python syntax/YAML/ID checks (**PASS**).
- **NOT executed in this container:** `gdlint`, Godot `4.8-stable` headless execution of the `24` test suites, and Android APK export/signature verification. Do **not** claim they passed until GitHub Actions runs on the updated branch.

---

## 3. Queued Post-P3 Owner Requests (NOT Started Yet)

1. **No mid-match map cycling:** Remove/gate `_map_btn` during active gameplay (`hud_controller.gd:209-211`, `main.gd:144`).
2. **True RA2-style entry screen:** Stop preloading/rendering the battlefield behind the menu (`main.gd:172-178`); add **Load Game** (with saved timestamps from `SaveManager`), **Settings**, and **Exit** screens (`main_menu_overlay.gd`).
3. **Closed camera bounds & zoom floor:** Fix `camera_manager.gd` (`MIN_ZOOM=0.18`, `margin_px=180.0`, center-only `_clamp_pos`) so the camera viewport never reveals outside the map.
4. **Larger maps & >2 factions/teams:** Current skirmish lobby only supports 2 commanders (`_p_faction` + `_e_faction`). Design multi-slot teams/alliances and larger contiguous maps after owner approval.

---

## 4. Immediate Next Steps
1. Get owner approval to push/sync changes and run `.github/workflows/godot-android-ci.yml` (all `24` suites + `gdlint` + ARM64 APK verification).
2. Review and implement the **Post-P3 Owner Requests** above before considering **Stage 24**.
