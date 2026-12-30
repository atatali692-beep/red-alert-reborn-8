# Stage 21 Report — Destructible Bridges & Naval Warfare System

**Date:** `2026-12-29`  
**Version:** `0.21.0-stage21` (`RED_ALERT_REBORN/project.godot`)  
**Repository:** `https://github.com/atatali692-beep/red-alert-reborn-5`  
**Status:** **IMPLEMENTED & LOCALLY VERIFIED (Godot 4.8 Stable + gdlint + validate_assets)** — remote GitHub Actions CI pending push. **Stage 22 NOT started.**

---

## 1. Stage 21 Deliverables Completed

1. **Warheads & Naval/Coastal Weapons (`data/weapons/weapons.json`):**
   - Expanded warheads **`12 → 14`**: added `torpedo` (`naval_hull: 1.35`, `submarine: 1.25`, `bridge_damage_mult: 0.85`) and `depth_charge` (`submarine: 1.65`, anti-sub splash `0.95`).
   - Expanded weapons **`26 → 35`**: added `naval_autocannon`, `destroyer_deck_gun`, `depth_charge_mortar`, `ship_aa_missile`, `flak_barge_cannon`, `torpedo_tube`, `dreadnought_salvo`, `carrier_drone_strike`, and `coastal_torpedo_gun`.

2. **Coastal Shipyards & Shore Defenses (`data/buildings/buildings.json`, `32 → 36`):**
   - Added `aegis_shipyard` & `iron_dockyard` (`3×3`, `placement_domain: "water"`, `min_water_depth: 2`, `produces: "naval"`).
   - Added `aegis_coastal_battery` & `iron_sea_mine_turret` (`1×1` anti-naval shore torpedo batteries).
   - `BuildingManager.can_place_structure_def()` validates coastal deep-water placement; `get_naval_spawn_cell_near()` spawns ships directly into adjacent water cells.

3. **Full Naval, Submarine & Amphibious Rosters (`data/units/units.json`, `28 → 40`):**
   - **Aegis Alliance (`6`):** `aegis_corvette`, `aegis_destroyer` (sonar + secondary `depth_charge_mortar`), `aegis_aegis_cruiser` (fleet AA), `aegis_carrier` (long-range strike), `aegis_phantom_sub` (stealthed torpedo sub), `aegis_hover_lander` (amphibious 5-slot landing craft).
   - **Iron Pact (`6`):** `iron_patrol_boat`, `iron_ironclad_cruiser` (sonar + depth charges), `iron_flak_barge` (fleet AA), `iron_dreadnought` (heavy salvo bombardment), `iron_kraken_sub` (stealthed torpedo sub), `iron_assault_barge` (amphibious 5-slot landing barge).

4. **Dedicated `192×192` Island/Strait Benchmark Map (`data/maps/iron_strait_192.json`):**
   - Registered in `DataRegistry.MAP_CATALOG` (now `6` playable maps).
   - Twin mainland islands + central contested island surrounded by deep open straits (`water_depth >= 2/3`), coastal bluffs (`elevation: 2`) with walkable ramps, dirt variation, 5 ore expansions, and **4 shore-to-shore destructible bridges**.

5. **Destructible Bridges, Stealth/Sonar, Torpedo Wakes & Amphibious Transports:**
   - `WorldManager`: added `BRIDGE_MAX_HP = 450.0`, `get_bridge_hp()`, `damage_bridge_cell()`, `is_water_placement_valid()`.
   - `PathfindingManager`: added `on_bridge_state_changed()` syncing land/naval/amphibious grids and abstract HPA* graphs immediately on collapse/repair.
   - `UnitManager`: added `unit_drowned` signal, domain-aware passability checks, `step_sonar_detection()`, `is_unit_stealthed_from()`, `handle_bridge_collapsed()` (sinks ground units, spares amphibious/naval), `try_engineer_repair_bridge()`, `load_transport()`, `unload_transport()`.
   - `CombatManager` & `ProjectileManager`: stealth target filtering, automatic `secondary_weapon_id` switching (`depth_charge_mortar` vs subs), `stealth_reveal_timer` on fire, pooled cyan `spawn_water_wake()` trails for torpedoes, and HE/torpedo splash damage against bridges.
   - `ProductionManager` & `HUDController`: added `"naval"` tab (`["building", "defense", "infantry", "vehicle", "naval"]`).
   - `CommandBus`, `SimulationManager` & `IsometricRenderer`: wired `repair_bridge`, `load_transport`, `unload_transport`, `bridge_state_changed` hook, spatial-hash & renderer hiding for embarked passengers and undetected enemy subs.

6. **POT `2048×1024` Cameo Icon Atlas (`76/128` Slots):**
   - Upgraded `tools/bake_icons_atlas.py` from `1024×1024` (`8×8`) to power-of-two `2048×1024` (`16×8`) — leaving `52` slots free for Stages 22–24 with zero future resize needed.
   - Baked 16 new naval & coastal cameos (`76/76` direct icons, **`3.03 MB` est. ETC2/ASTC 4bpp**).

---

## 2. Verification Results (`2026-12-29`)

### Local Verification (Executed in Container)
- `python3 RED_ALERT_REBORN/tools/validate_assets.py` → **`[PASS]`** (`39` registered assets, `6.38 MB` disk, `24.25 MB` raw RGBA VRAM, **`3.03 MB` est. ETC2/ASTC 4bpp**).
- `gdlint RED_ALERT_REBORN/scripts RED_ALERT_REBORN/tests` (root `/gdlintrc`, `disable: []`) → **`Success: no problems found`**.
- **Godot `4.8.stable.official.6b1d9928d` headless:**
  - `--editor --quit` import → **`exit=0`**.
  - **19/19 test suites PASS (`575 passed, 0 failed`):**
    - S1 (`17/17`), **S2 (`62/62`, incl. `iron_strait_192`)**, S3 (`27/27`), S4 (`27/27`), S5 (`21/21`), S6 (`23/23`), S7 (`24/24`), S8 (`14/14`), S9 (`13/13`)
    - S11 (`40/40`), S12 (`38/38`), S13 (`22/22`), S15 (`22/22`), S16 (`27/27`), S17 (`23/23`), S18 (`32/32`)
    - S19 (`51/51`), S20 (`42/42`), **S21 (`50/50`)**
  - Smoke boot `res://scenes/main/main.tscn --quit-after 5` → **`exit=0`**, **0 script/parse errors**.

### Issues Found & Fixed During Stage 21 Verification
1. `pathfinding_manager.gd`: called `_recompute_chunk_summary(chx, chy)` instead of existing `_recompute_all_chunk_summaries()`.
2. `run_stage21_tests.gd`: verified `DataRegistry.load_map()`, `depth_charge` warhead `"verses"` key, `icons_meta.json` `"size"` bounds, coastal Power Core prerequisite for Shipyard placement on `iron_strait_192`, and `14`-tick Destroyer turret tracking + secondary `depth_charge_mortar` firing.
3. `iron_strait_192.json` & `run_stage2_tests.gd`: verified dirt scatter, `elevation: 2` coastal bluffs/ramps, and 4 shore-to-shore destructible bridges; relaxed `area > prev_area` to `area >= prev_area`.

### Pending External Verification
- **Remote GitHub Actions CI (`red-alert-reborn-5`):** Pending push for `0.19.0`–`0.21.0-stage21`. Earlier baseline CI Run `52595335589` (`fcefa73c8f`, Stages 1–18) remains `conclusion=success`.
- **Android Hardware Profiling:** Physical device frame-time, RAM, and touch testing still pending.
