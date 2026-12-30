# Known Issues, Risks & Limitations

| ID | Category | Issue / Limitation | Severity | Mitigation / Next Step |
| :--- | :--- | :--- | :--- | :--- |
| KI-001 | Environment | Godot 4 binary is not installed in this current container | High | Execute project import, `24` GDScript tests, and exports via GitHub Actions CI or local workstation |
| KI-002 | Environment | Android SDK, JDK, Gradle, and `adb` are unavailable here | High | Use `.github/workflows/godot-android-ci.yml` for APK builds & `apksigner`/`unzip` verification; test on real devices |
| KI-003 | Environment | Workspace is not connected to a GitHub remote and `gh` CLI is absent | Medium | Export/sync repository to GitHub manually or via workspace integration |
| KI-004 | Research | No original retail RA2 / Yuri's Revenge archives inspected | Medium | All format details rely on public modding specs (ModEnc, Shikadi, PPM); no asset extraction attempted |
| KI-005 | Legal / Scope | Official Red Alert 2 source code remains closed-source | Info | Clean-room Godot 4 architecture built from public documentation and original code |
| KI-006 | Performance | 60 FPS target with 120–200 units on Android hardware is unverified | High | Profile on mid-range and budget physical Android hardware using Godot Profiler |
| KI-007 | Mobile UX | Multi-unit box selection can conflict with single-finger camera drag | Medium | Two-finger pan / pinch zoom + explicit one-hand mode toggle (`Select | Pan`) |
| KI-008 | CI Compliance | Release signing workflow prepared; owner keystore & secrets not yet added | Medium | Follow `docs/RELEASE_SIGNING.md` and add the 4 GitHub Secrets before running `android-release-sign.yml` |
| KI-009 | Documentation | Resolved in repo (`2026-12-29`): `README.md`, `export_presets.cfg` (`0.23.0-stage23`), `android-release-sign.yml` (`0.23.0-stage23`), `PROJECT_STATUS.md`, and `AI_HANDOFF.md` synced | Resolved | Verify during next GitHub Actions run |
| KI-010 | Verification | Live in-engine Godot screenshots & Android hardware profiling cannot execute inside this container | High | Validate via Godot 4.8 desktop / GitHub Actions CI + real Android device |
| KI-011 | Art Fidelity | Some units use baked compass sprites / procedural rendering (incl. P0 naval hulls) | Medium | Plan art polish pass after stabilization and APK profiling |
| KI-012 | CI Workflow | Resolved in repo (`2026-12-29`): `.github/workflows/godot-android-ci.yml` runs all `21` stage suites + `run_p0..p2_regression_tests.gd` + `unzip`/`arm64-v8a`/`apksigner` APK verification | Resolved | Awaiting GitHub Actions execution |
| KI-013 | UX | Resolved in repo (`2026-12-29`): `_map_btn` removed from `hud_controller.gd`, `map_cycle_requested` disconnected in `main.gd`, `_cycle_map()` blocked while match active | Resolved | Awaiting GitHub Actions / Godot 4.8 verification |
| KI-014 | UX | Resolved in repo (`2026-12-29`): `main.gd` boots directly to RA2-style `MainMenuOverlay` without loading map behind menu; added **Resume**, **Save Game**, **Load Game** (with dates & delete), **Settings**, and **Exit** | Resolved | Awaiting GitHub Actions / Godot 4.8 verification |
| KI-015 | Camera | Resolved in repo (`2026-12-29`): `camera_manager.gd` enforces dynamic `min_zoom` floor + zero-margin full-viewport clamping; `isometric_renderer.gd` draws `_draw_diamond_ocean_skirt()` covering all 4 diamond corners | Resolved | Awaiting GitHub Actions / Godot 4.8 verification |
| KI-016 | Gameplay (Post-P3) | Resolved in repo (`2026-12-29`): 2–4 player Free-For-All (no alliances) added across `GameManager`, `AIManager`, `SimulationManager`, `Main`, `SaveManager`, `MinimapView`, `MainMenuOverlay`; added ocean-bordered `crown_archipelago_224.json` + 4P `spawn_points` on `crescent_delta_128`, `stormwake_theater_192`, `iron_strait_192` (`run_ffa_map_tests.gd`) | Resolved | Awaiting GitHub Actions / Godot 4.8 verification |
| KI-017 | Balance / Tests | `iron_depot` prerequisite kept HQ-only in P1 to avoid breaking `tests/run_stage8_tests.gd:171-190` | Low | Update `iron_depot` prereq alongside `run_stage8_tests.gd` during balance pass |
| KI-018 | Environment | `gdlint` (`gdtoolkit`) is not installed in this container | Medium | Run via `.github/workflows/godot-android-ci.yml` on push |
