# Stage 22 Report — Aircraft, Helicopters, Airbases & Pure Anti-Air Layer

**Date:** `2026-12-29`  
**Version:** `0.22.0-stage22` (`RED_ALERT_REBORN/project.godot`)  
**Repository:** `https://github.com/atatali692-beep/red-alert-reborn-5`  
**Status:** **IMPLEMENTED & LOCALLY VERIFIED (Godot 4.8 Stable + gdlint + validate_assets)** — remote GitHub Actions CI pending push. **Stage 23 NOT started.**

---

## 1. Stage 22 Deliverables Completed

1. **Aircraft Weapons & Pure Anti-Air Isolation (`data/weapons/weapons.json`, `35 → 41` weapons):**
   - Added explicit `"air": 0.0` multipliers to surface-only warheads (`ap_precision`, `kinetic_rifle`, `heavy_he`, `artillery_he`, `incendiary_warhead`) and `"air": 0.85` to `auto_cannon`.
   - Restricted `aegis_sam_turret` and `iron_flak_turret` strictly to `"target_layers": ["air"]`.
   - Added **6** air weapons: `falcon_strike_missile`, `mig_napalm_rocket`, `valkyrie_chain_gun`, `hind_rotary_cannon`, `stratobomber_payload`, and `dirigible_siege_bomb`.

2. **Airbases & Helipads (`data/buildings/buildings.json`, `36 → 38` buildings):**
   - Added `aegis_airbase` (`3×2`, `produces: "air"`, `air_pad_capacity: 4`, prereq `aegis_radar_dome`) and `iron_helipad` (`2×2`, `produces: "air"`, `air_pad_capacity: 4`, prereq `iron_radar_station`).
   - Added 4-pad capacity assignment, release on aircraft death / airbase sell / capture / destruction, and `"air"` multi-factory build speed scaling in `BuildingManager`.

3. **Full Air Combat & Transport Rosters (`data/units/units.json`, `40 → 48` units):**
   - **Aegis Alliance (`4`):** `aegis_falcon` (strike jet, `max_ammo: 2`), `aegis_valkyrie` (hover gunship), `aegis_stratobomber` (heavy carpet-bomb airship), `aegis_carryall` (`5`-slot air transport / light-vehicle airlift).
   - **Iron Pact (`4`):** `iron_mig_striker` (napalm strike jet, `max_ammo: 2`), `iron_hind_gunship` (rocket/cannon gunship), `iron_leviathan_dirigible` (incendiary siege airship), `iron_drop_rotor` (`5`-slot assault rotor transport).

4. **Cameo Atlas & HUD Production Integration (`bake_icons_atlas.py`, `production_manager.gd`, `hud_controller.gd`):**
   - Baked **10** new air cameos into `2048×1024` POT atlas (**`86/86` direct icons**, `42` spare slots remaining).
   - Added `"air"` tab to `ProductionManager.TABS` (`building`, `defense`, `infantry`, `vehicle`, `naval`, `air`) docking newly built aircraft onto Airbase/Helipad pads.
   - Added `Air` production tab button and responsive layout in `HudController`.

5. **AirLayer Simulation, Rendering, Fog, Combat & Selection:**
   - `UnitManager` & `SimulationManager`: altitude climb/descent, `"parked"` / `"takeoff"` / `"airborne"` / `"circling"` / `"returning"` / `"rearming"` state machine, pad ammo refill & light repair, direct over-water/over-cliff flight paths, domain-isolated local separation, light-vehicle airlift + safe walkable-land disembark checks, and `air_unit_crashed` signal.
   - `CombatManager` & `ProjectileManager`: `target_layers` filtering across direct hits, splash damage, bridges, and buildings (preventing pure-AA splash or turrets from harming ground units/structures and preventing ground HE splash from harming aircraft), projectile vertical `start_z -> target_z` interpolation, cliff-ignoring air/AA LOS, and post-salvo auto-RTB.
   - `IsometricRenderer` & `SelectionManager`: dedicated `_draw_air_layer` pass (`RenderLayer.AIR`) with projected ground shadows, elevated isometric jet/helicopter/airship silhouettes, spinning rotors, afterburners, ammo pips, spiraling `air_crash` explosion VFX (`EffectManager`), and altitude-aware unit tap/marquee picking.
   - `FogManager`: airborne units bypass `cliff_los_enabled` blocking so scout/strike aircraft reveal terrain behind cliffs.

---

## 2. Verification Results (`2026-12-29`)

- `python3 RED_ALERT_REBORN/tools/validate_assets.py` → **`[PASS]`** (`39` registered assets, `6.57 MB` disk, `24.25 MB` raw RGBA VRAM, **`3.03 MB` est. ETC2/ASTC 4bpp**).
- `gdlint RED_ALERT_REBORN/scripts RED_ALERT_REBORN/tests` (root `/gdlintrc`, `disable: []`) → **`Success: no problems found`**.
- **Godot `4.8.stable.official.6b1d9928d` headless:**
  - `--editor --quit` import → **`exit=0`**.
  - **20/20 test suites PASS (`617 passed, 0 failed`):** Stages `1..9`, `11..13`, `15..21` (`575/575`) + **Stage 22 (`42/42`)**.
  - Smoke boot `res://scenes/main/main.tscn --quit-after 5` → **`exit=0`**, **0 script/parse errors**.
- **CI Workflow Updated:** `.github/workflows/godot-android-ci.yml` now executes `run_stage22_tests.gd`.
- **Pending External Verification:** Pushing `0.22.0-stage22` to `red-alert-reborn-5` to trigger remote GitHub Actions CI + Android APK export, plus physical Android device profiling.
