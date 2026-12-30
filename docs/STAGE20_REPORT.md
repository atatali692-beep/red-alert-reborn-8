# Stage 20 Report — Base Expansion (MCV), Walls, Garrisoning, Capture & Repair Depot

**Date:** `2026-12-29`  
**Version:** `0.20.0-stage20` (`RED_ALERT_REBORN/project.godot`)  
**Repository:** `https://github.com/atatali692-beep/red-alert-reborn-5`  
**Status:** **IMPLEMENTED & LOCALLY VERIFIED (Godot 4.8 Stable + gdlint + validate_assets)** — remote GitHub Actions CI pending push. **Stage 21 NOT started.**

---

## 1. Stage 20 Deliverables Completed

1. **MCV Deploy & HQ Pack-Unpack (`deploy_to_building` / `pack_to_unit`):**
   - `aegis_mcv ↔ aegis_command_hub` and `iron_mcv ↔ iron_outpost_hq` in `data/units/units.json` & `data/buildings/buildings.json`.
   - `UnitManager.deploy_mcv()` checks `WorldManager.can_place_building()` (rejects cliffs/water/occupied tiles), preserves HP ratio, triggers `start_construction_unfold(0.9)`, and emits `mcv_deployed`.
   - `BuildingManager.pack_hq_to_mcv()` restores tile passability immediately, spawns matching MCV, and emits `hq_packed`.

2. **Concrete Walls, Gates & Heavy Crush Rules:**
   - Added `aegis_wall`, `aegis_gate`, `iron_wall`, `iron_gate` (expanded building catalog **`23 → 32`**).
   - `BuildingManager.get_wall_autotile_mask()` computes `N=1, E=2, S=4, W=8` neighbor masks.
   - `set_gate_open()` / `toggle_gate()` dynamically toggle tile passability; renderer draws gate status bar (open green / closed amber).
   - `try_crush_wall()` prevents friendly-wall crushing and lets enemy heavy tanks crush enemy concrete walls and immediately free the tile.

3. **Repair Depot & Neutral Capturable Tech Buildings:**
   - Added `aegis_repair_depot` & `iron_repair_depot` (`step_repair_depots()`: `REPAIR_DEPOT_HP_PER_SEC = 42.0`, `REPAIR_DEPOT_COST_RATIO = 0.25` credit drain, ignores out-of-range vehicles).
   - Added neutral capturable `tech_hospital` (`is_hospital: true`, `passive_heal_infantry: 6.0` globally for capturing faction) and `tech_radar_relay` (`is_radar: true`, `sight_range: 14.0`).

4. **Engineer Repair, Capture & Sabotage:**
   - Refactored `UnitManager.try_engineer_action()` to delegate to `try_engineer_action_detailed(eng_id, target_building_id, buildings, force_sabotage = false)` supporting `"capture"`, `"repair"`, and `"sabotage"` (`max(400.0, max_hp * 0.55)` damage, `engineer_sabotaged` signal).

5. **Garrisonable Civic Structures & Clear-Garrison Warheads:**
   - Added `civ_bunker_house` (`garrisonable: true`, `garrison_capacity: 6`, `capturable: false`).
   - `garrison_unit()` / `ungarrison_all()` / `clear_garrison()` hide occupants from `spatial_hash`, movement, and unit renderer; draws occupancy pip dots above occupied buildings.
   - `CombatManager._step_garrison_fire()` fires occupant lead weapon at `range + 2.0` with multi-slot volley scaling.
   - Added `"clear_garrison": true` to `artillery_he` and `incendiary_warhead`; `ProjectileManager` expels and damages occupants on hit/splash.

6. **Sell/Destroy Infantry Survivors:**
   - Configured `survivor_count` on HQs/Barracks (`2`) and War Factory/Depot (`1`).
   - `BuildingManager.sell_building()` and `apply_damage()` release garrisoned occupants and call `_spawn_survivors()`.

7. **CommandBus, Simulation & Cameo Atlas (`60/64` Slots):**
   - `CommandBus` wired for `"deploy_mcv"`, `"pack_hq"`, `"toggle_gate"`, `"garrison"`, `"ungarrison"`, `"sabotage"` option on `"engineer_action"`, and survivor-aware `"sell_building"`.
   - Split `_execute()` into `_execute()` + `_execute_building_cmd()` so `gdlint` `max-returns` stays clean with zero disabled rules (`disable: []`).
   - `tools/bake_icons_atlas.py` baked 9 new cameos (`60/60` direct icons in existing `1024×1024` `8×8` atlas — **0 extra VRAM**, still `2.53 MB` est. ETC2/ASTC 4bpp).

---

## 2. Files Changed

- `RED_ALERT_REBORN/data/units/units.json`
- `RED_ALERT_REBORN/data/buildings/buildings.json`
- `RED_ALERT_REBORN/data/weapons/weapons.json`
- `RED_ALERT_REBORN/tools/bake_icons_atlas.py`
- `RED_ALERT_REBORN/assets/sprites/icons_atlas.png` & `icons_meta.json`
- `RED_ALERT_REBORN/assets/assets_manifest.json`
- `RED_ALERT_REBORN/scripts/buildings/building_manager.gd`
- `RED_ALERT_REBORN/scripts/units/unit_manager.gd`
- `RED_ALERT_REBORN/scripts/combat/combat_manager.gd`
- `RED_ALERT_REBORN/scripts/combat/projectile_manager.gd`
- `RED_ALERT_REBORN/scripts/core/command_bus.gd`
- `RED_ALERT_REBORN/scripts/core/simulation_manager.gd`
- `RED_ALERT_REBORN/scripts/world/isometric_renderer.gd`
- `RED_ALERT_REBORN/tests/run_stage19_tests.gd`
- `RED_ALERT_REBORN/tests/run_stage20_tests.gd` *(new)*
- `RED_ALERT_REBORN/project.godot`
- `.github/workflows/godot-android-ci.yml`
- `docs/STAGE20_REPORT.md` *(new)*, `docs/PROJECT_STATUS.md`, `docs/AI_HANDOFF.md`, `docs/MASTER_DEVELOPMENT_ROADMAP.md`

*Audio assets (`27` OGG files) and `/gdlintrc` (`disable: []`) were left completely untouched.*

---

## 3. Verification Results (`2026-12-29`)

### Local Verification (Executed in Container)
- `python3 RED_ALERT_REBORN/tools/validate_assets.py` → **`[PASS]`** (`39` registered assets, `6.08 MB` disk, `20.25 MB` raw RGBA VRAM, **`2.53 MB` est. ETC2/ASTC 4bpp**).
- `gdlint RED_ALERT_REBORN/scripts RED_ALERT_REBORN/tests` (root `/gdlintrc`, `disable: []`) → **`Success: no problems found`**.
- **Godot `4.8.stable.official.6b1d9928d` headless:**
  - `--editor --quit` import → **`exit=0`**.
  - **18/18 test suites PASS (`516 passed, 0 failed`):**
    - S1 (`17/17`), S2 (`53/53`), S3 (`27/27`), S4 (`27/27`), S5 (`21/21`), S6 (`23/23`), S7 (`24/24`), S8 (`14/14`), S9 (`13/13`)
    - S11 (`40/40`), S12 (`38/38`), S13 (`22/22`), S15 (`22/22`), S16 (`27/27`), S17 (`23/23`), S18 (`32/32`)
    - S19 (`51/51`), **S20 (`42/42`)**
  - Smoke boot `res://scenes/main/main.tscn --quit-after 5` → **`exit=0`**, **0 script/parse errors**.

### Issues Found & Fixed During Stage 20 Verification
1. `command_bus.gd:_execute` exceeded `gdlint` `max-returns` (15) → split building/Stage 20 intents into `_execute_building_cmd()` using `match`.
2. `run_stage20_tests.gd:63` called nonexistent `rm.reset_credits(...)` → updated to `rm.reset(world, 5000, "aegis_alliance", "iron_pact")`.
3. `run_stage20_tests.gd:110` attempted to deploy `aegis_mcv` on the `build_stage1_map` cliff at `(24, 24)` → moved valid deploy test to open flat ground at `(64, 64)` and added an explicit assertion verifying MCV rejects cliff terrain at `(24, 24)`.

### Pending External Verification
- **Remote GitHub Actions CI (`red-alert-reborn-5`):** Not yet pushed for `0.19.0-stage19` / `0.20.0-stage20`. Earlier baseline CI Run `52595335589` (`fcefa73c8f`, Stages 1–18) remains `conclusion=success`.
- **Android Hardware Profiling:** Physical device frame-time, thermal, RAM, and touch testing still pending.
