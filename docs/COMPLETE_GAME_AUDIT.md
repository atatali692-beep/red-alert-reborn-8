# RED ALERT REBORN — Complete Technical & Gameplay Audit

**Audit Date:** 2026-12-29  
**Auditor Role:** Senior RTS Game Director, Systems Architect, Gameplay Engineer, Technical Artist, Level Designer, AI Engineer & Android Optimization Specialist  
**Repository Audited:** `RED_ALERT_REBORN/` (version `0.9.0-stage9`), `.github/workflows/`, `docs/`  
**Engine Target:** Godot Engine **4.8 Stable** (officially released December 10, 2026), GDScript, `gl_compatibility` (OpenGL ES 3.0)  
**Target Platform:** Android 9+ (API 28+), ARM64 (`arm64-v8a`), landscape-locked  
**Mode:** Read-only audit — **zero gameplay files, scenes, scripts, maps, assets, configs, or workflows were modified.**

---

## 1. Executive Reality Check & Verification Limits

### What Could Be Verified Directly in This Environment
- **Full source code inspection:** All **22 runtime `.gd` files**, **9 test `.gd` files**, **1 scene (`main.tscn`)**, **1 shader (`fog_of_war.gdshader`)**, **8 `data/*.json` files**, **2 `assets/*.json` files**, **`project.godot`**, **`export_presets.cfg`**, and **both GitHub Actions workflows** were read line by line.
- **Asset integrity check:** Executed `python3 RED_ALERT_REBORN/tools/validate_assets.py` (read-only) — **PASS** (`10` registered assets, `4.29 MB` disk, `16.25 MB` raw RGBA VRAM, `~2.03 MB` est. ETC2/ASTC 4bpp).
- **Disk footprint check:** `RED_ALERT_REBORN/assets/source/` = `18 MB` (properly excluded from Godot import via `.gdignore`); `RED_ALERT_REBORN/assets/sprites/` = `4.3 MB`; `docs/` = `12 MB`.
- **Visual inspection:** Inspected offline Python composite previews (`docs/preview_stage9.png`, `docs/preview_stage2_maps.png`).

### What CANNOT Be Verified in This Container
- **Godot 4.8 binary is absent** (`which godot godot4` returned empty). Live engine import, GDScript compilation, `run_stage1..9_tests.gd` execution, shader rendering, and scene boot cannot be executed here.
- **Android SDK / JDK / `adb` / Gradle are absent.** APK compilation, signing, real-device FPS, VRAM, thermal throttling, battery drain, and multi-touch responsiveness cannot be measured here.
- **Live in-engine screenshots do NOT exist in the repository.** Every `docs/preview_stage*.png` image is an **offline Python composite**, not a live Godot 4.8 render.
- **CI claim cross-check:** Existing `docs/PROJECT_STATUS.md` and `docs/TEST_REPORT.md` report that Stages 1–7 passed on GitHub Actions Run `52561785709` (`28.94 MB` debug APK), while **Stages 8–9 tests and post-Stage-9 APK remain unverified even on CI**.

### Honest Overall Completeness Score

| Dimension | Estimated Completion vs. Full RA2-Caliber RTS | Verdict |
| :--- | :---: | :--- |
| Core Simulation Loop & Data Registry | ~35% | Solid clean-room skeleton; missing domains, save/load, MCV, multi-domain combat |
| World, Maps & Large-Scale Architecture | ~8% | **Critically undersized** (32×32–48×48 geometric arenas; zero streaming/chunks baking) |
| Factions, Units & Buildings Content | ~10% | 5 units, 11 buildings (only 1 faction playable; Iron Pact `buildable: false`) |
| Combat, Physics & Ballistics | ~30% | Good armor/verses/prone/crush/LOS math; linear projectiles, no air/naval, fog leaks |
| Economy & Base Expansion | ~25% | Working harvester loop for Aegis only; Iron Pact uses passive credit drip |
| AI Strategic Depth | ~20% | Functional skirmish wave script; omniscient, instant-spawn, no real economy/scouting |
| Naval & Air Warfare | **0%** | Zero code, zero data, zero art, zero pathfinding domains |
| Campaign, Menus, Save/Load & Meta | **0%** | Zero main menu, zero settings, zero campaign, zero save/load, zero statistics |
| Visual Presentation & Art Completeness | ~18% | Clean prototype building/tank sprites; blocky terrain, no biomes/props/animations |
| Audio (Music, SFX, EVA Voice) | **0%** | **Zero** audio files and zero `AudioStreamPlayer` code in the entire repository |
| Android Optimization & Scalability | ~22% | Good pooling/spatial-hash intent; fatal `minimap_view` and tile-loop scaling bombs |
| **Overall Game Completeness** | **~14–18%** | **Early playable vertical-slice prototype, NOT a production RTS** |

---

## 2. Repository Inventory (Actual Counts)

| Category | Count | Details |
| :--- | ---: | :--- |
| Runtime GDScript (`scripts/`) | 22 | `core/` (11), `combat/` (3), `world/` (2), `interface/` (2), `ai/` (1), `buildings/` (1), `units/` (1), `mobile/` (1) |
| Automated Test Scripts (`tests/`) | 9 | `run_stage1_tests.gd` through `run_stage9_tests.gd` (headless `SceneTree` logic/math tests) |
| Scenes (`scenes/`) | 1 | `scenes/main/main.tscn` (7-line root `Node2D`; entire UI & world constructed procedurally in code) |
| Shaders (`shaders/`) | 1 | `shaders/fog_of_war.gdshader` (`canvas_item`, GLES3-compatible) |
| Data JSONs (`data/`) | 8 | `factions.json`, `buildings.json`, `units.json`, `weapons.json`, `stage1_skirmish.json`, 3 maps |
| Asset JSONs (`assets/`) | 2 | `assets_manifest.json`, `atlases_meta.json` (`v1.4.0`) |
| Baked Sprite Atlases (`assets/sprites/`) | 9 | 4.29 MB disk / 16.25 MB raw RGBA VRAM / ~2.03 MB est. ETC2/ASTC 4bpp |
| Raw Source Art (`assets/source/`) | 29 JPGs | 18 MB (ignored by Godot via `.gdignore`) |
| Python Tooling (`tools/`) | 10 | 1 asset baker, 1 validator, 8 offline preview generators |
| Audio Assets | **0** | None anywhere in repo |
| CI Workflows (`.github/workflows/`) | 2 | `godot-android-ci.yml`, `android-release-sign.yml` |

---

## 3. Stage-by-Stage Audit (Stage 0 through Stage 9)

Legend: **IMPLEMENTED** (real code exists & appears sound by inspection), **PARTIAL** (exists but limited/incomplete vs. RTS standards), **BROKEN/BUGGY** (defects confirmed in code), **PLACEHOLDER** (stub/hardcoded/cheated), **DOCUMENTED-ONLY** (claimed in docs beyond what code delivers), **UNVERIFIED RUNTIME** (requires Godot 4.8 / Android).

| Stage | Claimed Scope | Actual Code Status | Verified Gaps / Notes |
| :--- | :--- | :--- | :--- |
| **Stage 0** | Env audit, repo setup, CI | **IMPLEMENTED** | CI workflow well-structured; `android-release-sign.yml:9` has stale default tag `0.8.0-stage8` vs `0.9.0-stage9`. |
| **Stage 1** | Core engine, input, combat, baked atlases | **PARTIAL / UNVERIFIED RUNTIME** | Data-driven registry & fixed-tick loop work cleanly. Vehicles bake unified hull+turret (tracks spin sideways with turret!). Maps & art are prototype-scale. |
| **Stage 2** | 3 JSON maps, elevation, auto-tiles, chunk culling | **PARTIAL / BUGGY** | `DIRT`/`RAMP`/`ORE`/bitmasks exist. **Bugs:** `AStarGrid2D` ignores elevation steps; `dirty_chunks` is consumed and thrown away (zero chunk caching); `map_biome` ignored; maps are tiny `32×32`–`48×48` boxes. |
| **Stage 3** | Formations, scatter, queue, stances, combat, XP | **PARTIAL** | Real combined-arms sorting, scatter, 8-order queue, burst fire, high-ground +12% range/dmg, Veteran/Elite ranks. **Gaps:** `guard_origin` is stored and **never used**; only 3 control groups (`G1–G3`); no patrol/defend/follow/formation picker. |
| **Stage 4** | Economy, harvester loop, build radius, repair/sell, sidebar | **PARTIAL** | Real Aegis harvester mine/unload/regrow loop, credit drain during production, 50% sell, HP repair. **Gaps:** `resource_manager.gd:159` hardcodes `aegis_harvester` only; `find_nearest_ore_cell` does full `O(W×H)` scan; selling last HQ allowed (no MCV). |
| **Stage 5** | Dedicated building art, turret, fog, AI waves | **PARTIAL / BUGGY** | Real powered `aegis_defense_turret`, 3-state fog, AI wave script. **Gaps:** Turret has instant snap (no rotation speed), ignores fog/air/naval; AI cheats with passive credit drip & instant spawning. |
| **Stage 6** | 4-tab sidebar, power meter, Radar Dome, Arc Spire, Bunker | **IMPLEMENTED (UI Basic) / PARTIAL** | Working `Bld`/`Def`/`Inf`/`Veh` tabs, 12-seg power bar, `0..100%` build bar, `has_active_radar()`. **Gaps:** Text-only buttons (zero icons/thumbnails); no tooltips/descriptions/prereq hints; Iron Pact Bunker still `buildable: false`. |
| **Stage 7** | Armor matrix, prone, tank crush, decals, cliff LOS, VFX | **PARTIAL** | 5-class armor/verses matrix (though `light_armor` unused!), prone timer/dmg mult, tank crush + decal, Bresenham cliff LOS, smoke/fire below 55%/35% HP. **Gaps:** Prone just squashes standing sprite vertically; crush ignores elevation; death decals lack faction-specific frames/audio. |
| **Stage 8** | Strategic AI & release signing prep | **PARTIAL / PLACEHOLDER** | Difficulty cadence (`easy`/`normal`/`hard`), threat score, power-safety pause, counter-unit pick, 2-prong flank. **Major gaps:** AI uses **hardcoded cost/power constants**, **instant building placement**, **passive credit drip**, **omniscience (ignores fog)**, zero scouting/retreat/expansion/power-plant building. |
| **Stage 9** | `R8` Fog shader & Radar Dome minimap | **BUGGY / UNVERIFIED RUNTIME** | Shader exists (`fog_of_war.gdshader`). **Confirmed bugs:** (1) Elevation offset (`z=0` assumption in inverse projection); (2) `_fog_node.z_index = 1` dims rings/projectiles/effects; (3) `_fog_bounds_key` ignores `max_elevation`; (4) `fog_manager.gd:84` reallocates `Image` on every upload & loops full `W×H`; (5) `minimap_view.gd` draws `W×H` `draw_rect` calls every frame! |

---

## 4. Deep System-by-System Audit

### 4.1 Core Architecture & Project Setup
- **Files:** `project.godot`, `export_presets.cfg`, `scripts/core/main.gd`, `services.gd`, `game_manager.gd`, `data_registry.gd`, `simulation_manager.gd`, `spatial_hash_2d.gd`.
- **What Exists:** Clean autoload decoupling via `Services` (works in headless tests), fixed-timestep accumulator (`20/30/60 Hz`, max 4 substeps, interpolation alpha exposed), runtime speed (`1.0x/1.5x/2.0x`), pause, victory/defeat check (when all units + buildings hit 0), centralized JSON `DataRegistry` with `compute_damage()`.
- **Functional vs. Incomplete:** Functional core loop. **Missing:** Scene-flow state machine (`Boot → MainMenu → Campaign/Skirmish/Load → Playing → PostMatch`), persistent settings store, save/load serialization, deterministic PRNG seeding (uses `Time` / unseeded paths in spots), replay recorder, multi-faction (>2 teams / alliances / neutral player) support, multiplayer command-buffer seam (commands execute directly instead of going through an intent/command queue).
- **Bug / Debt Note:** `simulation_manager.gd:16` computes `interpolation_alpha` every frame, **but `isometric_renderer.gd` never uses it** — it renders raw `u["pos"]` instead of lerping `prev_pos` to `pos`, causing stepped motion at 20/30 Hz on 60–120 Hz phones!
- **Note on `export_presets.cfg`:** `gradle_build/min_sdk=""` and `target_sdk=""` leave template defaults (`minSdk 24` / `targetSdk 36`). `android-release-sign.yml:9` defaults to `"0.8.0-stage8"` instead of `"0.9.0-stage9"`.

### 4.2 Map Loader & Map Data
- **Files:** `scripts/world/world_manager.gd`, `data/maps/frontier_crossing.json` (32×32), `twin_canyons.json` (40×40), `delta_bastion.json` (48×48), `data/missions/stage1_skirmish.json` (unused legacy fallback).
- **What Exists:** Procedural JSON feature painter (`rect`, `diag_band`, `ellipse`, `line`, `ore_field`, `dirt_scatter`, `cells`). Computes `shore_mask`, `road_mask`, `cliff_edge_mask`, `variant_seed`, `buildable_mask`, and `chunk_bounds` (`8×8`).
- **Real Logic vs. Placeholders:** Real grid allocation and masks, **but the map format is incapable of real RTS maps**. It cannot express natural coastlines, organic rivers, forests, rocks, civilian towns, destructible bridges, neutral tech structures, trigger zones, waypoints, camera scripts, or multi-player (>2) spawn slots.
- **Confirmed Limitations:**
  - **Tiny arenas:** `frontier_crossing` puts frontline units **~9 cells apart**; `twin_canyons` **~17 cells**; `delta_bastion` **~21 cells**.
  - **Single biome:** All 3 maps specify `"biome": "temperate"`; `map_biome` is never read by `isometric_renderer.gd`.
  - **No `ore` vs `gems`**, no **trees/forests**, no **deep vs shallow water**, no **sand/snow/urban/rock** tiles, no **walls/fences**.
  - **No map validation tool** ensuring bases have expansion slots, fair distances, walkable bridges, or naval access.
  - **Only 1 terrain array** (`enum TerrainType`, 8 values) — cannot layer decals/overlays/roads cleanly over base biomes (e.g., snow road vs grass road vs urban asphalt).

### 4.3 Isometric Rendering & Camera
- **Files:** `scripts/world/isometric_renderer.gd`, `scripts/core/camera_manager.gd`, `shaders/fog_of_war.gdshader`.
- **What Exists:** 2:1 dimetric projection (`128×64`, `20 px` per elevation tier), chunk bounding-box cull test, depth-sorted entities (`x + y`), exposure-only cliff skirts, 4-bit shoreline overlays, curved roads, 4-stage ore sprites, placement ghost, build-radius arcs, tactical order lines, rally line, range ring, veterancy badges, recoil shift, hit flash, 16-frame explosion/smoke/fire sprite playback, R8 fog shader.
- **Confirmed Bugs & Visual Weaknesses:**
  1. **Fog shader elevation mismatch (`fog_of_war.gdshader:25-30`):** Inverse-projects `VERTEX` assuming `z = 0`. High-ground plateaus (`z = 1, 2`) shift up by `20–40 px` and read the wrong fog UV.
  2. **Fog Z-order bug (`isometric_renderer.gd:889`):** `_fog_node.z_index = 1` puts the fog quad *on top of* selection rings, tactical order lines, projectiles, explosions, and unit health bars drawn inside `IsometricRenderer._draw()`.
  3. **Fog bounds cache bug (`isometric_renderer.gd:905-917`):** `_fog_bounds_key = Vector2i(world.width, world.height)` omits `max_elevation`.
  4. **Vehicle hull+turret fused (`isometric_renderer.gd:627`):** Draws the whole tank rotated to `turret_angle`. Tracks visibly spin sideways when firing on the move!
  5. **No terrain chunk baking (`isometric_renderer.gd:226`):** `world.consume_dirty_chunks()` discards dirty chunks. Every visible tile is redrawn individually every frame.
  6. **No `interpolation_alpha` smoothing:** Units jump discretely at 20/30 Hz ticks.
  7. **No drop shadows / contact shadows** beneath buildings, tanks, trees, or aircraft.
  8. **No building damage-state art**, construction animation, power-down visual, radar-spin animation, or harvester dump animation.
  9. **Blocky terrain look** (verified in `docs/preview_stage9.png` & `docs/preview_stage2_maps.png`): checkerboard 1-tile river (`water_a`/`water_b`), floating square dirt stamps, identical rigid-grid ore clusters, zero edge feathering/transitions between grass/dirt/sand/cliff.
  10. **Depth-sorting bug risk:** Sorting purely by `pos.x + pos.y` fails for multi-tile `3×3` / `3×2` buildings adjacent to units on diagonal edges (causes clipping/popping).
  11. **Camera (`camera_manager.gd`):** Hard `MIN_ZOOM = 0.45`, `MAX_ZOOM = 1.65`. **On a `192×192` or `256×256` map, zooming out to `0.45` shows only ~20×20 cells — players need strategic zoom (`0.18`–`0.25`) + LOD/icon switch!** Also lacks camera shake (explosions), smooth focus lerp, double-tap center on HQ, and safe-area inset handling for Android notches.

### 4.4 Unit Movement, Pathfinding & Collisions
- **Files:** `scripts/units/unit_manager.gd`, `scripts/world/world_manager.gd`, `scripts/core/spatial_hash_2d.gd`.
- **What Exists:** `AStarGrid2D` octile heuristic, `DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES`, combined-arms formation sorting (vehicles front, infantry back), scatter, 8-order waypoint queue, stuck-detection repath every `1.2s`, soft unit-to-unit separation via `SpatialHash2D`, tank-vs-infantry crush.
- **Confirmed Bugs & Missing Features:**
  1. **BUG — AStar ignores elevation (`world_manager.gd:661-673`):** Paths can cross 2-tier elevation jumps between non-CLIFF tiles, freezing units at `unit_manager.gd:501`.
  2. **BUG — Zero wall sliding (`unit_manager.gd:502-508`):** Blocked diagonal step zeroes the entire move instead of testing X-only or Y-only slide.
  3. **BUG — `guard_origin` never read:** Units chasing enemies never return to guard position; no leash radius.
  4. **BUG — No pathfinding budget / throttling:** Commanding 50 units triggers **50 synchronous full-grid A* searches on a single frame**! On `256×256`, that freezes Android for hundreds of ms or seconds.
  5. **No multi-domain movement:** Only ground `is_walkable_cell`. Zero `INFANTRY`, `VEHICLE`, `NAVAL`, `AMPHIBIOUS`, `SUBMERGED`, or `AIR` locomotion layers.
  6. **No terrain speed modifiers:** Roads, dirt, grass, mud, snow, ramps all use identical cost/speed!
  7. **No formation presets** (line, column, wedge, box, staggered), no **facing alignment on arrival**, no **move-reverse**, no **bridge-awareness** (destructible bridges).
  8. **No `patrol`, `defend/area-guard`, `follow`, `repair`, `capture`, `garrison`, `load/unload` orders.**

### 4.5 Unit Selection & Command Systems
- **Files:** `scripts/core/selection_manager.gd`, `scripts/mobile/mobile_input_controller.gd`.
- **What Exists:** Single tap select/move/attack, double-tap visible same-type, marquee box drag, `Select|Pan` toggle, 2-finger pan/pinch zoom, Attack-Move, Queue mode, Scatter, Guard, Stop, Rally point, **3 control groups (`G1–G3`)** with dead-unit pruning, `filter_selected_by_category()`.
- **Bugs & Gaps:**
  - **Only 3 control groups** (desktop/serious RTS standard is `1–9` or `0–9`; mobile should support at least 5–6 compact groups or assignable squad cards).
  - **No `Select All Army` / `Select Combat` / `Select Idle Harvester` / `Jump to HQ` / `Jump to Last Alert` buttons.**
  - **No right-click context orders on desktop** (right-drag pans instead of issuing move/attack — confusing for desktop testers; right-click tap does nothing).
  - **No minimap tactical orders** (cannot order Attack-Move/Move via minimap).
  - **No selection click-filtering inside building polygons:** `_pick_building` uses a coarse circle (`maxi(fp.x, fp.y) * 34.0`), overlapping nearby units/buildings.
  - **No long-press context ring / radial order menu** for mobile touch ergonomics.
  - **`handle_tap` (`selection_manager.gd:56`) allows tapping fogged/enemy positions without verifying visibility**, and **`_pick_unit` can select/target invisible enemy units hidden under Fog of War!** (Major bug!)

### 4.6 Combat, Weapons, Armor & Projectiles
- **Files:** `scripts/combat/combat_manager.gd`, `projectile_manager.gd`, `effect_manager.gd`, `data/weapons/weapons.json`.
- **What Exists:** Staggered 4-tick acquisition via `SpatialHash2D`, turret turn tracking, burst fire, recoil, high-ground `+12%` range/damage, Bresenham cliff LOS, `Verses` armor table (`infantry`, `light_armor`, `heavy_armor`, `building`, `defense`), `prone_mult`, splash radius, kill XP & Veteran/Elite self-heal/speed/damage/armor buffs.
- **Confirmed Bugs & Missing Features:**
  1. **BUG — Auto-acquire ignores Fog of War:** Units and defense turrets can detect/shoot enemies hidden under unexplored shroud (`combat_manager.gd:90-115, 246-256`).
  2. **BUG — Fallback building scan (`combat_manager.gd:104-114`) ignores LOS and loops all buildings (`O(B)`).**
  3. **BUG — Defense turrets snap instantaneously** (`b["turret_angle"] = ...`), no turret turn speed, no minimum range, no anti-air capability.
  4. **BUG — Linear projectiles (`projectile_manager.gd:91`)** with frozen `target_pos` yet direct hits damage `target_id` even if the target dodged far away. Zero ballistic arcs (artillery/mortars), zero homing missiles, zero laser/beam persistence, zero flak/air-burst, zero torpedoes, zero mind-control/EMP/radiation/fire-over-time status effects!
  5. **BUG — Building splash scans all buildings (`projectile_manager.gd:131`).**
  6. **Zero air-layer or naval-layer targeting masks** (`can_target: ["ground", "air", "naval", "sub"]`).
  7. **Zero `fire_on_move` flag**, zero **minimum range** (artillery), zero **friendly-fire splash** toggle, zero **weapon spread/inaccuracy**, zero **garrison bonus firing**, zero **crate/veterancy pickup**, zero **EMP/slow/burn/heal weapons**.
  8. **Unused armor class:** `light_armor` exists in `weapons.json`, zero units use it.
  9. **Fixed pools:** `MAX_PROJECTILES = 256`, `MAX_EFFECTS = 224`, `MAX_CRATERS = 48`, `MAX_DEATH_DECALS = 48` — fine for small skirmishes, **will silently drop explosions/projectiles in large 200+ unit battles** without priority culling or scaled pools.

### 4.7 Buildings, Placement, Construction & Power
- **Files:** `scripts/buildings/building_manager.gd`, `scripts/core/production_manager.gd`, `data/buildings/buildings.json`.
- **What Exists:** Footprint blocking, flat-elevation placement check, radial build-radius check around friendly structures, power ledger (`low_power` = 50% build speed + offline powered defenses + offline radar), 50% HP-scaled sell, toggleable credit-draining repair, simultaneous `building` + `defense` queues, free harvester on Refinery placement, rally point per producer.
- **Missing Features vs. RA2:**
  - **No Construction Yard / MCV pack-unpack!** Losing HQ is unrecoverable; players cannot build an MCV to expand across a massive map.
  - **No multi-factory speed bonus or primary factory toggle** (`find_producer_building` always picks index 0).
  - **No sell protection/confirmation** for last HQ, no sell-refund unit spawn (RA2 spawns survivors when selling/destroying structures!).
  - **No concrete walls, gates, sandbags, or garrisonable civilian buildings.**
  - **No repair depot / service bay for vehicles, no hospital/medic healing for infantry.**
  - **No naval shipyard, airfield/helipad, tech lab, ore purifier, industrial plant, spy satellite, or superweapons.**
  - **No building capture (Engineers), infiltration (Spies), or C4 demolition.**
  - **No `prereq_any` / OR prerequisites, tech-tier locks, or neutral capture techs (Oil Derrick, Tech Airport, Tech Hospital).**
  - **No build-up / scaffolding / unfold animation** when placed.
  - **Placement rule bug:** `is_within_build_radius` checks Euclidean center distance rather than edge-to-edge adjacency, and **allows building inside unexplored fog**!

### 4.8 Economy & Harvesting
- **Files:** `scripts/core/resource_manager.gd`.
- **What Exists:** Per-faction credit ledger, rolling 60s income/min, Aegis Harvester auto mine/return/unload loop (`MAX_CARGO=500`, `HARVEST_RATE=140/s`, `UNLOAD_RATE=350/s`), manual move override, slow ore regrowth to 75% baseline (capped at 680).
- **Critical Gaps:**
  - **Hardcoded `aegis_harvester` (`resource_manager.gd:159`)** — completely breaks Iron Pact harvesting or any future faction/miner type (should check `is_harvester` flag from `units.json`!).
  - **Full-map `O(W×H)` scan in `find_nearest_ore_cell()`** — fatal on `256×256` maps (65,536 cells per harvester call!).
  - **No Gem fields (high-value secondary resource), no Oil Derricks / passive capture structures, no Ore Storage / Silos, no Ore Purifier (+25%), no Industrial Plant (-25% vehicle cost).**
  - **No harvester docking bays** (multiple harvesters overlap identically at `get_spawn_cell_near`), no anti-stuck docking queue, no mining-radius distribution (all harvesters target the same single cell!), no armed miner / teleport miner / mobile refinery differentiation.
  - **No `force-dump` or `harvest-patch` explicit command.**
  - **Ore regrowth loops entire map every 12s** instead of tracking active ore cells.

### 4.9 AI & Enemy Behavior
- **Files:** `scripts/ai/ai_manager.gd`.
- **What Exists:** `easy`/`normal`/`hard` profiles, threat scoring within `9.0` cells of base, power-safety check, depot rebuild, turret expansion up to cap, counter-unit heuristic (tank vs infantry count), escalating 1- or 2-prong attack waves.
- **Honest Assessment — Why This Is NOT Yet a Real RTS AI:**
  1. **Unfair passive income cheat:** `drip_per_sec` (`14 / 22 / 30 cr/s` = `840–1,800 cr/min`) completely bypasses harvesting/economy! User explicitly asked that difficulty affect *decision-making, not cheating*.
  2. **Instant magical construction:** `_buildings.spawn_building(...)` bypasses production time, placement queues, and power-plant prerequisites.
  3. **Hardcoded unit/building IDs & prices:** `COST_CONSCRIPT`, `COST_BRAWLER`, `COST_DEPOT`, `COST_BUNKER` duplicate `data/*.json` — changes to JSON balance silently desync the AI!
  4. **Full map omniscience:** Reads every player unit/building regardless of Fog of War.
  5. **Zero scouting, zero economy building (no refineries/harvesters/expansions), zero power plants, zero tech progression, zero naval/air, zero superweapons, zero retreating/kiting, zero repair/sell decisions, zero bridge/chokepoint awareness, zero multi-base defense.**
  6. **Single-faction only:** Only works for `iron_pact` (`iron_outpost_hq`, `iron_depot`, etc.).

### 4.10 Fog of War & Minimap
- **Files:** `scripts/core/fog_manager.gd`, `scripts/interface/minimap_view.gd`, `shaders/fog_of_war.gdshader`.
- **What Exists:** Flat `PackedByteArray` 3-state fog (`UNEXPLORED/EXPLORED/VISIBLE`), `0.25s` refresh cadence, `FORMAT_R8` texture shader (`1` GPU draw call concept), `Radar Dome` gating with `NO RADAR` / `LOW PWR` / `ONLINE` states, animated static/scanlines, rolling sweep bar, cooldown-gated combat alert pings, tap-to-jump camera.
- **Confirmed Bugs & Bottlenecks:**
  1. **`minimap_view.gd:150-177` draws `W×H` individual `draw_rect()` calls every frame!** On `128×128` = **16,384 draw calls/frame**; on `256×256` = **65,536 draw calls/frame**! Must be rewritten to an `ImageTexture` updated only when dirty/interval.
  2. **`fog_manager.gd:84` allocates a brand-new `Image` every `0.25s`**, and **lines 169–171 loop full `W×H`** instead of tracking dirty revealed rects / previous vision stamps.
  3. **Fog ignores cliffs/elevation/LOS** (`_stamp_circle` sees right through mountains!).
  4. **Fog is single-player only** (cannot track AI vision for honest non-cheating AI, nor allies/teams for future multiplayer).
  5. **No shroud-re-hide / radar jammer / spy satellite / reveal-power hooks.**
  6. **No enemy-attack / unit-lost / objective / superweapon ping differentiation.**
  7. **Minimap shader/elevation bugs** detailed in §4.3.

### 4.11 UI, Menus, Settings, Audio, Campaign, Save/Load
- **Main Menu / Lobby / Map Select / Faction Select / Difficulty UI:** **MISSING (0%).** App boots straight into `frontier_crossing.json` on `normal` difficulty as `aegis_alliance`. `GameManager.set_ai_difficulty()` exists but has **no UI anywhere**.
- **HUD (`hud_controller.gd`):** Functional prototype built in code with unstyled default Godot theme buttons, **zero unit/building icon thumbnails**, **zero unit portrait/stats inspector**, **zero tooltips/descriptions**, **zero campaign objective tracker**, **zero post-match statistics/timeline**, and **per-frame string formatting + `can_queue_item` polling**.
- **Settings / Accessibility:** **MISSING (0%).** No volume sliders, graphics tier selector, touch sensitivity, pan edge-scroll, HUD scale, left-handed layout toggle, colorblind palettes, or FPS/sim-Hz toggle moved into settings.
- **Audio (Music / SFX / Voice):** **MISSING (0%).** Zero `.ogg`/`.wav`/`.mp3` files; zero `AudioStreamPlayer` nodes; zero sound bus layout (`default_bus_layout.tres`).
- **Save / Load:** **MISSING (0%).** Zero serialization of world, ore, fog, units, buildings, projectiles, queues, AI state, or campaign progression.
- **Campaign / Missions / Objectives / Triggers:** **MISSING (0%).** Only hardcoded eliminate-all victory/defeat check in `simulation_manager.gd:116-129`.

---

## 5. Summary of Verified Bugs (Must Fix Before Scaling Up)

| ID | Severity | File & Line | Defect |
| :--- | :--- | :--- | :--- |
| **BUG-01** | Critical | `minimap_view.gd:150-177` | `W×H` `draw_rect()` every frame; instant mobile GPU/CPU death past `64×64`. |
| **BUG-02** | Critical | `world_manager.gd:661-673` | `AStarGrid2D` ignores `can_step_elevation()`; paths cross 2-tier cliff drops, units freeze. |
| **BUG-03** | Critical | `fog_of_war.gdshader:25-30` & `isometric_renderer.gd:889,905` | Fog shader assumes `z=0` (misaligned on cliffs); `z_index=1` covers VFX/rings/projectiles; `_fog_bounds_key` misses `max_elevation`. |
| **BUG-04** | High | `combat_manager.gd:90-115,246-256` & `selection_manager.gd:329` | Auto-acquire, turrets, and tap-picking see/shoot/select enemies hidden under Fog of War. |
| **BUG-05** | High | `unit_manager.gd:502-508` | Zero wall-sliding when blocked; units stall on diagonal edges/corners. |
| **BUG-06** | High | `resource_manager.gd:125,159` | `find_nearest_ore_cell()` scans full `W×H` map; harvester logic hardcoded to `aegis_harvester`. |
| **BUG-07** | High | `isometric_renderer.gd:627` | Vehicle tracks spin sideways with turret when firing on the move (single fused sprite). |
| **BUG-08** | High | `projectile_manager.gd:91,131` | Frozen `target_pos` still hits moved `target_id`; building splash scans all buildings; no arcs/homing. |
| **BUG-09** | High | `simulation_manager.gd:16` / `isometric_renderer.gd` | `interpolation_alpha` computed but never applied — stepped movement at 20/30 Hz. |
| **BUG-10** | Medium | `unit_manager.gd:101,352,366,528,545` | `guard_origin` stored but never enforced (infinite chase leash). |
| **BUG-11** | Medium | `fog_manager.gd:84,169` | Reallocates `Image` every `0.25s` and scans full `W×H`; ignores cliff LOS. |
| **BUG-12** | Medium | `building_manager.gd:152` | `find_producer_building()` always returns first factory; no multi-factory speed bonus or primary switching. |
| **BUG-13** | Medium | `ai_manager.gd:10-21,130,263` | Hardcoded costs/power, instant spawn, passive credit cheat, full fog omniscience. |
| **BUG-14** | Medium | `android-release-sign.yml:9` | Default version tag `0.8.0-stage8` lags behind `project.godot` `0.9.0-stage9`. |
| **BUG-15** | Medium | `hud_controller.gd:198` / `selection_manager.gd:28` | Only 3 control groups (`1–3`); zero main menu/difficulty/audio UI. |
| **BUG-16** | Low | `weapons.json` | `light_armor` class defined in all warheads, assigned to **0** units. |

---

## 6. Strengths Worth Preserving (Do NOT Rewrite Unnecessarily)

1. **Clean-room original IP & legal discipline:** Zero proprietary EA assets/code; manifest tracks SHA-256 hashes & licensing (`validate_assets.py` passes).
2. **`Services` autoload indirection:** Enables clean headless Godot CI testing without bare singleton compile errors.
3. **Fixed-tick `SimulationManager` (`20/30/60 Hz`):** Strong foundation for determinism, mobile throttling, and future multiplayer lockstep/state sync.
4. **JSON-driven `DataRegistry` & `Verses` armor table:** Properly separates stats from simulation code (once AI removes its hardcoded constants).
5. **Pooled `ProjectileManager` & `EffectManager`:** Zero-allocation pool pattern is right for mobile (just needs priority tiers & dynamic caps).
6. **`SpatialHash2D`:** Clean uniform grid preventing `O(N²)` unit separation and target acquisition.
7. **Core tactical features already wired:** Combined-arms formation sorting, waypoint queue, scatter, prone, tank crush, cliff LOS, high-ground bonus, veterancy promotions, powered defenses/radar gating, repair/sell, free harvester with refinery.
8. **GitHub Actions CI pipeline:** Automated `gdlint`, asset verification, headless tests, and ARM64 debug APK export already built.

---

## 7. Honest Bottom Line

**RED ALERT REBORN is currently a well-structured, clean-room Stage 1–9 prototype (~14–18% complete against a full RA2-caliber RTS).** It has clean GDScript engineering habits and an attractive initial batch of baked unit/building sprites, **but** it lacks massive maps, natural biomes/terrain quality, naval & air warfare, full faction rosters, a real non-cheating AI, audio, menus, campaign/objectives, save/load, and large-map rendering/pathfinding/minimap architecture. Scaling content straight onto the current renderer, A*, minimap, and AI would collapse both visual quality and Android performance. Fix the foundational architecture first (see `WORLD_AND_MAP_ARCHITECTURE.md`, `ANDROID_PERFORMANCE_PLAN.md`, and `MASTER_DEVELOPMENT_ROADMAP.md`).
