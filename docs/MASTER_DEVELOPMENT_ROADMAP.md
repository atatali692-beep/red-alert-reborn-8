# RED ALERT REBORN — Master Development Roadmap

**Current Code Version:** `0.19.0-stage19` (Last Updated: `2026-12-29` — **Stage 19 Implemented & Locally Verified in Godot 4.8 · Stage 20 NOT started**).  
**Starting Baseline:** `0.9.0-stage9` (clean-room Stage 1–9 vertical slice; Stage 1–7 passed GitHub Actions CI Run `52561785709`, `e7dcb48a34`).  
**Target State:** Full, polished, Android-first, massive-world RTS inspired by the strategic depth and craftsmanship of *Red Alert 2 / Yuri's Revenge* with **original IP** (**Aegis Alliance** vs **Iron Pact**, extensible to a 3rd expansion faction).  
**Stage Philosophy:** **35 total stages** (**26 post-Stage-9 stages**, Stages 10–35) organized across **7 major milestones (Phases A–G)**.  
**Definition of DONE (Applies to EVERY Stage):** Code implemented cleanly + automated unit/logic tests passing in Godot 4.8 CI + **live visual verification** (real engine screenshot or hardware capture, not offline Python mockups alone) + regression pass of all prior stages + Android performance check against `ANDROID_PERFORMANCE_PLAN.md` budgets + zero new critical bugs.  
**Verification Note:** Stages 10–17 and Stage 18's SFX/music audio are **implemented in code & locally static-verified** inside this container (where Godot 4.8, `gdlint`, JDK, Android SDK, and TTS engines are unavailable); **11 EVA voice OGGs remain missing (`missing_tts_required`)**, and live Godot 4.8 CI runs, screenshots, and physical Android profiling remain **pending/unverified**.

---

## Roadmap Overview

| Milestone Phase | Stages | Status (`2026-12-29`) | Core Focus |
| :--- | :---: | :--- | :--- |
| **Phase A — Baseline Stabilization & Bug Fixes** | Stages 10–11 | **IMPLEMENTED (Static-Verified; CI Pending)** | Verify CI/device baseline; fix core bugs; `CommandBus`, subfactions, cameos, lobby, symmetric roster |
| **Phase B — Massive World & Scalable Engine** | Stages 12–15 | **IMPLEMENTED (Static-Verified; CI Pending)** | `WorldMap v2`, chunked rendering/water shader, minimap bitmap/dirty-rect fog, HPA* + flow-field |
| **Phase C — Core Content, Audio & Polish** | Stages 16–19 | **IMPLEMENTED (Stages 16–18 CI-verified · Stage 19 locally verified in Godot 4.8)** | Split hull/turret, 5 biomes/weather, Audio/EVA (27/27 OGGs), Full Ground Rosters (`28` units, `23` blds, `26` weapons, `51` cameos) |
| **Phase D — Multi-Domain Warfare (Air & Naval)** | Stages 20–22 | Partial foundation (Stage 20 Oil Derrick/Engineer) | Naval warfare, aircraft/airbases/AA, destructible bridges, amphibious ops, garrison/walls/MCV |
| **Phase E — Intelligence, Endgame & AI** | Stages 23–25 | Partial foundation (Stage 23 Gems) | Economy boosters/gems/oil, superweapons & abilities, true non-cheating strategic AI |
| **Phase F — Product Shell, Campaign & Skirmish** | Stages 26–31 | Partial foundations (Stages 26–27) | Main menu/lobby/HUD overhaul, save/load, mission/trigger engine, dual campaigns, global theater link, RMG |
| **Phase G — QA, Balance, Optimization & Release** | Stages 32–35 | NOT STARTED | Balance pass, Android low/mid optimization, multiplayer-ready command bus, release candidate |

---

## Detailed Stage Breakdown

### Phase A — Baseline Stabilization & Bug Fixes

#### Stage 10 — True Baseline CI & Android Device Verification
- **Status (`2026-12-29`):** **COMPLETED (Code & Static-Verified) — Godot CI & Physical Device Baseline Pending**
- **Action:** Verify existing code + early UI/map/faction usability foundation requested by Project Owner.
- **Original Deliverables:** Run GitHub Actions on Stage 9 (`gdlint`, `run_stage1..9_tests.gd`, APK export); fix stale `0.8.0-stage8` tag in `android-release-sign.yml`; capture first **real Godot 4.8 screenshots** and **first physical Android baseline** (FPS, RAM, tick ms, APK size, touch latency).
- **Completed in Workspace (`0.10.0-stage10`):** Updated `android-release-sign.yml` version tag past `0.8.0-stage8`; added Arab-inspired fictional subfactions & 8 selectable team colors (`data/factions/factions.json`); added large maps `crescent_delta_128.json` (`128×128`) and `stormwake_theater_192.json` (`192×192`); added cameo icon atlas (`assets/sprites/icons_atlas.png` + `icons_meta.json`, registered in `assets_manifest.json`); upgraded right sidebar to 2-column RA2 cameo icon grid; added `main_menu_overlay.gd` (Main Menu / Skirmish Lobby); upgraded `minimap_view.gd` to cached bitmap `ImageTexture`.
- **Remaining Verification Gate:** Live GitHub Actions CI run (`gdlint`, `run_stage1..9_tests.gd`, APK export), real Godot 4.8 screenshots, and physical Android device telemetry in `TEST_REPORT.md` (not runnable in this container).
- **Dependencies:** None (immediate first step after approval).
- **Tests & Criteria:** All 9 stage suites green on CI; baseline device telemetry recorded in `TEST_REPORT.md`; real screenshots compared to offline previews.
- **Complexity / Risk:** Low / Medium (depends on CI & test device access).

#### Stage 11 — Core Defect Remediation & CommandBus Seam
- **Status (`2026-12-29`):** **COMPLETED (Code & Static-Verified) — Godot Runtime Suite Pending**
- **Action:** **Improve** existing systems (preserve working Stage 1–9 code) and establish deterministic runtime services.
- **Original Deliverables:**
  - Fix `BUG-02` (`AStarGrid2D` elevation check), `BUG-03` (fog shader `z=0` offset, `z_index` layering, `_fog_bounds_key`), `BUG-04` (fog-respecting targeting/selection/turrets), `BUG-05` (wall-sliding steering), `BUG-08` (moving-target hit check & spatial splash for buildings), `BUG-09` (apply `simulation_manager.interpolation_alpha` in renderer!), `BUG-10` (enforce `guard_origin` leash), `BUG-12` (multi-factory speedup + primary factory flag), `BUG-16` (assign `light_armor` meaningfully).
  - Introduce thin `CommandBus` intent queue (routes all player/AI orders cleanly — future-proofs save/replay/multiplayer).
- **Completed in Workspace (`0.11.0-stage11`):** Added `scripts/core/command_bus.gd` (tick-stamped deterministic queue + replay log), `stats_tracker.gd` (kills/losses/trained/built/earned/captures/duration), `audio_manager.gd` (headless-safe buses `Master/Music/SFX/Voice`, pooled rate-limited SFX, EVA queue, persisted `user://settings.cfg`), `save_manager.gd` (versioned JSON snapshots `user://saves/*.rarsav` + `fog.export_cells_hex`/`import_cells_hex`). Expanded `weapons.json` (**8 warheads, 12 weapons** with `arc_height`, `homing`, `min_range`, `must_stop_to_fire`, `fire_on_move`, `emp`/`burn` status effects), `buildings.json` (**17 buildings** incl. Iron Pact parity + neutral capturable `tech_oil_derrick`), and `units.json` (**13 units** incl. IFV, Rocket Trooper, Artillery, Engineer, Iron Harvester). Added `tests/run_stage11_tests.gd` (static-verified; awaiting Godot 4.8 CI execution).
- **Remaining:** Add `run_stage11_tests.gd` to `.github/workflows/godot-android-ci.yml`; run live Godot 4.8 regression tests covering `BUG-02..16` and Stage 11 suite.
- **Dependencies:** Stage 10.
- **Tests & Criteria:** Regression tests proving cliffs block illegal paths, fogged enemies cannot be selected/auto-shot, tanks interpolate smoothly at 20 Hz, `guard_origin` leashes properly.
- **Complexity / Risk:** Medium / Low.

---

### Phase B — Massive World & Scalable Engine

#### Stage 12 — `WorldMap v2` Data Format & Ore/Terrain Indexing
- **Status (`2026-12-29`):** **COMPLETED (Code & Static-Verified) — Godot Runtime Suite & Benchmark Pending**
- **Action:** **Redesign** map storage & loading (`world_manager.gd`).
- **Original Deliverables:** Binary zlib-compressed `layers.bin.z` + `manifest.json` + `entities.json` + `triggers.json` + `preview_thumb.png`; multi-layer terrain (base biome, overlay, elevation `0–5`, water depth `0–3`, ore/gem type+amount, flags, props); `OreFieldRegistry` replacing `O(W×H)` ore scan; generalize `ResourceManager` off hardcoded `aegis_harvester`; Python converter creating `128×128` test maps + updated 3 classic maps scaled properly.
- **Completed in Workspace (`0.12.0-stage12`):**
  - Added `scripts/world/world_map_v2.gd` (`WorldMapV2`: zlib-compressed `RARMAPV2` v2 blob packing 7 bytes/cell — `terrain`, `elevation`, `ore_type`, `water_depth`, `cell_flags`, `ore_amount` u16 — plus `compute_summary()`).
  - Upgraded `scripts/world/world_manager.gd` with `ORE_NONE`/`ORE_GOLD`/`ORE_GEMS`, `FLAG_DESTRUCTIBLE_BRIDGE`/`FLAG_NAVAL_CLEAR`, `ore_type`/`water_depth`/`cell_flags` layers, `gem_cells` index, `get_ore_value_mult()` (`2.0×` for Gems), `is_naval_cell()`, `is_amphibious_cell()`, `destroy_bridge_cell()`, `repair_bridge_cell()`, `export_v2_blob()`, `load_v2_blob()`, and `get_world_map_v2_summary()`.
  - Upgraded `scripts/core/resource_manager.gd` so harvesters track & apply the `2.0×` Gem credit multiplier during unloading.
  - Added early Stage 14/15 foundations in the same `0.12.0-stage12` batch: `scripts/world/pathfinding_manager.gd` (6 domains, `16×16` abstract chunk summaries, dirty invalidation, tick request budget queue wired into `simulation_manager.gd` & `main.gd`), `fog_manager.gd` (per-faction non-cheating vision grids + dirty-rect tracking), and `minimap_view.gd` (right-click/attack-move minimap orders, cyan Gem tint, distinct `combat`/`capture`/`harvester`/`ready` pings).
  - Created `tests/run_stage12_tests.gd` (static-verified; awaiting Godot 4.8 CI execution).
- **Remaining / Follow-Up:** Add `run_stage12_tests.gd` to `.github/workflows/godot-android-ci.yml`; profile `256×256` load time (`< 150 ms`) & RAM (`< 2 MB`) in real Godot 4.8; optional external directory bundle (`manifest.json`/`entities.json`/`triggers.json`/`preview_thumb.png`).
- **Dependencies:** Stage 11.
- **Tests & Criteria:** `256×256` map loads in `< 150 ms` using `< 2 MB` sim RAM; ore lookup `< 0.05 ms`; existing mechanics pass on `128×128`.
- **Complexity / Risk:** High / Medium.

#### Stage 13 — Chunked Terrain Renderer, Water Shader & Strategic Zoom/LOD
- **Status (`2026-12-29`):** **IMPLEMENTED (Code & Static-Verified) — Godot CI & Visual Capture Pending**
- **Action:** **Redesign** `isometric_renderer.gd` terrain pipeline & `camera_manager.gd`.
- **Deliverables:** `16×16` baked terrain chunks (`ArrayMesh`/`MultiMesh` batches), dirty-chunk rebuild cap (≤ 2/frame), LRU chunk eviction for low-RAM devices, proper 8-layer Z stack (shadows/water/decals/footprint-sorted entities/air/VFX/fog/tactical), GLES3 animated water shader, strategic zoom (`0.18–1.80`) with 3 LOD bands (full/mid/icon overview), explosion camera shake, safe-area inset support.
- **Dependencies:** Stage 12.
- **Tests & Criteria:** `128×128` & `192×192` render smoothly within ≤ 30 terrain draw calls on screen; zooming out reveals entire battlefield cleanly; zero fog/selection clipping.
- **Complexity / Risk:** High / High (key rendering milestone).

#### Stage 14 — Bitmap Minimap & Dirty-Rect Fog Engine
- **Status (`2026-12-29`):** **IMPLEMENTED (Code & Static-Verified) — Godot CI Pending** (`run_stage15_tests.gd`)
- **Action:** **Redesign** `minimap_view.gd` and optimize `fog_manager.gd`.
- **Deliverables:** Replace `W×H` `draw_rect()` with cached `ImageTexture` terrain + 10 Hz dynamic overlay (`≤ 6 draw calls` at `256×256`!); minimap Move/Attack-Move tap orders; distinct ping icons (combat, harvester, capture, ready); per-faction vision grids with dirty-rect uploads (no per-tick `Image` realloc!) and cliff LOS occlusion option.
- **Dependencies:** Stage 12, 13.
- **Tests & Criteria:** Minimap render time `< 0.3 ms` on `256×256`; fog update `< 0.5 ms` with 100 units; enemy vision grid ready for non-cheating AI.
- **Complexity / Risk:** Medium / Low.

#### Stage 15 — Multi-Domain HPA* Navigation & Flow-Field Group Move
- **Status (`2026-12-29`):** **IMPLEMENTED (Code & Static-Verified) — Godot CI Pending** (`run_stage15_tests.gd`)
- **Action:** **Redesign** pathfinding into `PathfindingManager`.
- **Deliverables:** 6 locomotion domains (`INFANTRY`, `VEHICLE`, `NAVAL`, `SUBMERGED`, `AMPHIBIOUS`, `AIR`), terrain speed/cost weights (roads fast, dirt/snow slower, narrow-canal naval clearance), `16×16` nav-chunk **HPA* abstract graph**, incremental chunk invalidation on building place / bridge collapse, shared group flow-field/pathing, strict `≤ 2.0 ms/tick` path budget queue.
- **Dependencies:** Stage 12.
- **Tests & Criteria:** 50-unit group order across `192×192` runs with zero frame spike (`< 2 ms/tick`); nav chunk invalidation `< 0.5 ms`; naval ships never enter land or narrow 1-tile traps.
- **Complexity / Risk:** High / High (critical RTS engineering milestone).

---

### Phase C — Visual Craft, Audio & Full Core Ground Rosters

#### Stage 16 — Split Hull/Turret Pipeline, Animations & Damage States
- **Status (`2026-12-29`):** **IMPLEMENTED (Code & Static-Verified) — Godot CI & Live Visual Capture Pending** (`sprite_atlas_manager.gd`, `pack_atlas_pages.py`, `run_stage16_tests.gd`)
- **Action:** **Upgrade** sprite baker (`bake_isometric_assets.py`) + renderer entity drawing.
- **Deliverables:** Split hull + independent turret atlases (16 dirs hull/turret, crisp tread alignment when firing on move!), multi-frame infantry walk/idle/fire/crawl/die cycles, contact/drop shadows, building construction unfold + intact/damaged/critical visual states + active radar spin/refinery dump animations, **atlas packing optimization** (`2048×2048` ETC2/ASTC pages + per-biome eviction).
- **Dependencies:** Stage 13.
- **Tests & Criteria:** Tanks drive straight while turrets track sideways; infantry crawl when prone; buildings visibly degrade at 50%/25% HP; VRAM stays within `ANDROID_PERFORMANCE_PLAN.md` budget.
- **Complexity / Risk:** High / Medium (art production bottleneck).

#### Stage 17 — Multi-Biome Terrain Tilesets, Auto-Tiling & Environmental Props
- **Status (`2026-12-29`):** **IMPLEMENTED (Code & Static-Verified) — Godot CI & Live Visual Capture Pending** (`biomes.json`, `biome_manager.gd`, `weather_overlay.gd`, `run_stage17_tests.gd`)
- **Action:** **New art & data** replacing blocky prototype tiles.
- **Deliverables:** Organic Wang/corner-blended shoreline/beach/cliff/road transitions for **4 core biomes** (`temperate`, `desert`, `snow`, `urban`, plus `archipelago` coastal set), multi-variant non-repeating grass/ore/gem textures, destructible forests/trees, civilian props, rock formations, subtle weather particle overlay (snow/rain/sandstorm, toggleable).
- **Dependencies:** Stage 12, 13.
- **Tests & Criteria:** Live screenshots of all 4 biomes show zero checkerboard rivers or floating diamond dirt stamps; trees burn/crush properly; prop count stays inside draw budget.
- **Complexity / Risk:** High / Medium (high visual payoff!).

#### Stage 18 — Full Audio System (SFX, Music, EVA Voice Announcer)  ⬅️ **ACTIVE (PARTIAL — DO NOT SKIP)**
- **Status (`2026-12-29`):** **IN DEVELOPMENT / PARTIAL (`0.18.0-stage18`) — 13/13 SFX OGG + 3/3 Music Stem OGG Present & Verified (`0.553 MB / 12.0 MB`); 11/11 EVA Voice OGGs Missing (`missing_tts_required`); Godot CI Pending**
- **Completed:** `default_bus_layout.tres` (`Master/Music/SFX/Voice` + `AudioEffectLimiter`), `audio_manager.gd` (auto-loads `res://` OGGs, spatial 2D pool, rate limiting, `12`-voice cap, adaptive music state, priority EVA queue, missing EVA reporting), `generate_audio_assets.py` (original CC-BY-4.0 / Owner-owned DSP + `libvorbis` synthesis), `13` SFX OGGs (`95.8 KB`), `3` loopable music stems (`470.3 KB`), `crush_inf`/`build_deploy` hooks in `main.gd`, `run_stage18_tests.gd`, `docs/AUDIO_REPORT_STAGE18.md`.
- **Remaining to Close Stage 18:** Supply **11 real EVA voice OGGs** (`res://assets/audio/eva/<key>.ogg` — no offline TTS/human voice bank inside container) + execute `run_stage18_tests.gd` & audio mix check inside real Godot 4.8 / Android device.
- **Action:** **New system**.
- **Deliverables:** `AudioManager`, `default_bus_layout.tres` (`Master/Music/SFX/Voice`), pooled spatial 2D SFX players with per-type rate limiting (no ear-splitting 40-tank cacophony!), original SFX library (weapons, explosions, crush, construction, UI clicks), queued tactical voice announcer (*"Unit ready"*, *"Base under attack"*, *"Low power"*, *"Harvester under attack"*), adaptive ambient/combat soundtrack stems, Godot 4.8 Control UI sound hooks.
- **Dependencies:** Stage 11.
- **Tests & Criteria:** Audio budget `≤ 12 MB` OGG/compressed; mute/volume sliders persist; max simultaneous voice cap honored under stress battle.
- **Complexity / Risk:** Medium / Low.

#### Stage 19 — Full Aegis & Iron Pact Ground Rosters + Ballistic Weapons
- **Status (`2026-12-29`):** **IMPLEMENTED & LOCALLY VERIFIED (Godot 4.8 Stable `51/51`, `gdlint` PASS, `validate_assets` PASS; remote CI pending push)** — see `docs/STAGE19_REPORT.md`.
- **Action:** **New content + combat upgrades** (see `GAME_CONTENT_CATALOG.md`).
- **Deliverables:** Make **Iron Pact fully playable** (`buildable: true`, real Harvester, Power, Barracks, Refinery, Factory, Radar, Tech Lab, Defenses). Ship core ground rosters (Rifle, AT, AA, Engineer, Scout, Light/IFV, MBT, Heavy Tank, Artillery, Mobile AA, MCV, Transport) for **both factions**. Upgrade `ProjectileManager` with **parabolic ballistic arcs**, **homing missiles**, **chained beams**, **status effects (EMP/burn/slow/heal)**, `fire_on_move`, `min_range`, and priority-tiered VFX pooling (`512+` scaled budget).
- **Dependencies:** Stage 15, 16, 18.
- **Tests & Criteria:** Both factions playable end-to-end vs each other; balanced rock-paper-scissors combat matrix verified by automated duel tests; visual clarity of arcs, missiles, beams, and explosions.
- **Complexity / Risk:** High / Medium.

---

### Phase D — Multi-Domain Warfare, Bridges & Base Mechanics

#### Stage 20 — Base Expansion (MCV), Walls, Garrisoning, Capture & Repair Depot
- **Status (`2026-12-29`):** **IMPLEMENTED & LOCALLY VERIFIED (Godot 4.8 Stable `42/42`, `gdlint` PASS, `validate_assets` PASS; remote CI pending push)** — see `docs/STAGE20_REPORT.md`.
- **Action:** **New gameplay systems**.
- **Deliverables:** MCV deploy/pack-unpack, Concrete Walls & Gates (auto-tile blocking + crush rules), Repair Depot (auto-heals vehicles for credits) & Medic/Hospital healing, Engineer building capture / instant repair / enemy sabotage, **Garrisonable civilian structures** (multi-slot infantry firepoints + garrison-clear warheads), sell/destroy infantry survivors, neutral capturable techs (`Oil Derrick`, `Tech Hospital`, `Tech Radar`).
- **Dependencies:** Stage 17, 19.
- **Tests & Criteria:** Full MCV expansion test on `128×128`; Engineer captures neutral Oil Derrick & enemy HQ; garrisoned troops shoot from cover and can be cleared by incendiary/HE siege.
- **Complexity / Risk:** High / Medium.

#### Stage 21 — Destructible Bridges & Naval Warfare System
- **Status (`2026-12-29`):** **IMPLEMENTED & LOCALLY VERIFIED (Godot 4.8 Stable `36/36`, `gdlint` PASS, `validate_assets` PASS; remote CI pending push)** — see `docs/STAGE21_REPORT.md`.
- **Action:** **New domain**.
- **Deliverables:** Coastal `Water=yes` Shipyard placement, naval unit depth/clearance checks, **Ships & Submarines** (Gunboat, Destroyer, AA Cruiser, Missile Dreadnought, Torpedo Sub, Amphibious Hovercraft, Carrier/Drone concept) for both factions, **torpedoes** with water wakes, **stealth sub detection & anti-sub depth charges**, coastal defenses, **destructible bridges** (trapping/sinking units + repair hut + Engineer restoration), naval AI basics.
- **Dependencies:** Stage 15, 19, 20.
- **Tests & Criteria:** Dedicated `192×192` island/strait naval benchmark map; ships navigate cleanly around islands, subs cloak/ambush, bridge collapse cuts nav graph immediately and Engineer restores path.
- **Complexity / Risk:** Very High / High.

#### Stage 22 — Aircraft, Helicopters, Airbases & Anti-Air Layer
- **Action:** **New domain**.
- **Deliverables:** `AirLayer` altitude rendering + ground shadow projection, Airbase/Helipad slot capacity (`4` pads), takeoff/landing/circling/rearm/ammo loops, fixed-wing jets, hovering gunships, heavy bombers/airships, transport helicopter (load/unload infantry across oceans/cliffs!), `can_target: ["air"]` flak/SAM bursts, spiraling crash VFX & craters, cliff-ignoring air vision.
- **Dependencies:** Stage 15, 19, 21.
- **Tests & Criteria:** Jet sorties strike target and autonomously return to rearm; AA defenses shoot down air without hitting ground; helicopter drops Engineers on isolated island.
- **Complexity / Risk:** High / Medium.

---

### Phase E — Strategic Depth, Superweapons & True AI

#### Stage 23 — Economy Depth (Gems, Silos, Boosters & Harvester AI)
- **Status (`2026-12-29`):** **IMPLEMENTED & LOCALLY VERIFIED (Godot 4.8 Stable `45/45`, `gdlint` PASS, `validate_assets` PASS; remote CI pending push)** — see `docs/STAGE23_REPORT.md`.
- **Action:** **Upgrade** `ResourceManager` & economic buildings.
- **Deliverables:** High-yield **Gem fields**, Ore Silos/Storage rules, **Ore Purifier (`+25%`)**, **Industrial Plant (`-25%` vehicle/naval cost)**, multi-harvester docking slots/anti-jam queue, faction-differentiated harvesters (Aegis shielded/fast miner vs Iron Pact armored gun-miner), explicit harvest-patch / force-dump commands.
- **Dependencies:** Stage 19, 20.
- **Tests & Criteria:** 6 harvesters across 2 refineries harvest smoothly without overlapping deadlock; purifier/plant bonuses match spec; gems visually sparkle & deplete properly.
- **Complexity / Risk:** Medium / Low.

#### Stage 24 — Superweapons, Faction Doctrines & Special Abilities
- **Action:** **New systems**.
- **Deliverables:** Tech Lab unlock tier, **Superweapon structures** (Aegis: Orbital Ion/Weather Array + Chrono Shift utility; Iron Pact: Tactical Nuke Silo + Armor Surge / Iron Shield), global cooldown timers, map-wide warning siren & EVA alert, dramatic shader/explosion/shockwave VFX, unit active special abilities (deploy bunker mode, EMP burst, stealth mirage, smoke screen, rapid-repair), **unit stances** (`Aggressive/Defensive/Hold`).
- **Dependencies:** Stage 19, 22, 23.
- **Tests & Criteria:** Superweapon countdown HUD, global ping, fair damage/cooldown balance, cooldown pauses when low power.
- **Complexity / Risk:** High / Medium.

#### Stage 25 — Non-Cheating Layered Strategic AI Commander
- **Action:** **Redesign** `ai_manager.gd`.
- **Deliverables:** Replace hardcoded scripts & passive credit drip with modular AI (`EconomyBrain`, `BuildOrderPlanner`, `ScoutMemory`, `ThreatEvaluator`, `TaskForceManager`, `MicroController`). Builds using **real production queues, real credits, real harvesters, real power plants, real MCV expansion**. Respects **per-faction Fog of War**! Dedicated squads: Harvester Defense, Base Interceptor, Scout, Engineer Capture, Flank/Harass, Main Combined-Arms Assault, Naval Strike, Air Strike. **Personalities:** Balanced, Rusher, Turtle, Naval/Air. **Difficulty** (`Easy/Normal/Hard/Brutal`) adjusts cadence, scouting, expansion, micro, and coordination — **zero hidden stat/money cheating by default!**
- **Dependencies:** Stages 14, 15, 20, 21, 22, 23, 24.
- **Tests & Criteria:** Automated headless AI-vs-AI matches on `128×128` and `192×192` land+naval maps run to victory with zero deadlocks; AI expands, counters, retreats damaged high-value units, captures oil, rebuilds lost power/refinery, never spends credits it didn't earn.
- **Complexity / Risk:** Very High / High.

---

### Phase F — Product Shell, Global World, Campaign & Map Generation

#### Stage 26 — Professional UI Theme, Main Menu, Settings & HUD Overhaul
- **Action:** **New UI scenes & custom Godot `Theme`**.
- **Deliverables:** Title/Main Menu, Settings screen (audio, graphics tier `Low/Med/High`, HUD scale, touch mode, left-handed sidebar option, weather toggle, FPS/sim-Hz debug toggle, safe-area support), Skirmish Lobby (map thumb, biome, credits, tech tier, fog, superweapons, teams, AI difficulty & personality), **production icon thumbnails**, unit portrait/stats inspector, prereq tooltips, **expanded control groups (`G1–G6` touch / `1–9` desktop)**, `Select Idle Harvester`, `Select All Army`, `Jump to HQ / Alert`, **long-press radial order menu**, desktop right-click orders, post-match **Battle Statistics screen** (kills, losses, income curve, army value, APM/time). Stop per-frame button polling (`dirty`-driven HUD updates!).
- **Dependencies:** Stage 18, 19.
- **Tests & Criteria:** Verified across `16:9`, `19.5:9` notched, `20:9`, and tablet `4:3` aspect ratios; all touch targets `≥ 44–48 dp`; smooth zero-jank UI updates.
- **Complexity / Risk:** High / Medium.

#### Stage 27 — Save / Load System & Match Persistence
- **Action:** **New system**.
- **Deliverables:** Versioned snapshot serializer (`user://saves/*.rarsav`, zlib-compressed JSON/binary), autosave checkpoints, mid-battle manual save/load slots with thumbnails, settings persistence (`user://settings.cfg`), campaign progress & medal storage, strict backward-compatibility schema version check.
- **Dependencies:** Stage 12, 25, 26.
- **Tests & Criteria:** Save mid-combat on `192×192` with naval/air/projectiles/queues active → close → reload → exact HP, credits, fog, orders, and queues restored (`< 1.5 MB` save file, `< 500 ms` load).
- **Complexity / Risk:** High / Medium.

#### Stage 28 — Mission Objective, Trigger & Scripted Event Engine
- **Action:** **New system**.
- **Deliverables:** Data-driven `triggers.json` VM supporting conditions (`Timer`, `AreaEntered`, `UnitDestroyed`, `BuildingCaptured`, `CreditsReached`, `PowerLost`, `WaveCleared`) and actions (`SpawnReinforcements`, `SetObjective`, `RevealFog`, `PlayTransmission`, `PanCamera`, `SwitchAlliance`, `TriggerSuperweapon`, `Victory/Defeat`). Primary & optional bonus objectives HUD panel + radio transmission portrait box.
- **Dependencies:** Stage 18, 25, 26, 27.
- **Tests & Criteria:** Automated mission script tests covering defense, capture, escort, and multi-phase reinforcement missions.
- **Complexity / Risk:** Medium / Low.

#### Stage 29 — Global Strategic World Map & Aegis Alliance Campaign (10–12 Missions)
- **Action:** **New playable Theater Map + Campaign content**.
- **Deliverables:** Interactive `128×64` real-data **Global Theater World Map** (continents, oceans, islands, weather belts, faction frontlines, sector bonuses, animated fleets/ops paths). **10–12 hand-crafted Aegis Alliance missions** spanning temperate, desert, snow, urban, and archipelago theaters (`128×128` to `256×256`!) with briefing intros, varied objectives, and progressive tech unlocks.
- **Dependencies:** Stage 21, 22, 24, 28.
- **Tests & Criteria:** Every mission validated playable start-to-finish with automated trigger checks, real Godot screenshots, and human playtest sign-off.
- **Complexity / Risk:** Very High / Medium (content & level design scale).

#### Stage 30 — Iron Pact Campaign (10–12 Missions) & Flagship Skirmish Pack
- **Action:** **New content**.
- **Deliverables:** **10–12 hand-crafted Iron Pact missions** telling the opposing perspective across global continents + **10+ balanced multi-player-ready Skirmish maps** (`128×128`, `192×192`, `256×256`: land, river, canyon, urban, snow, desert, island/naval, epic continental).
- **Dependencies:** Stage 29.
- **Tests & Criteria:** Full campaign arc completion & medal tracking; all skirmish maps pass symmetry/connectivity verifier.
- **Complexity / Risk:** Very High / Medium.

#### Stage 31 — Random Map Generator (RMG) & Optional 3rd Faction Prep
- **Action:** **New tool/feature**.
- **Deliverables:** In-app seeded RMG using `WorldMap v2` presets (land/river/island/highland/urban/continental across 4+ biomes) with built-in automated path/naval/fairness validator. Optional **3rd Faction design freeze** (e.g., *Syndicate / Solar Directorate* — stealth/mobile/bio-tech) if scope allows post-v1.
- **Dependencies:** Stage 12, 15, 17, 29.
- **Tests & Criteria:** 50 random seeds generated & validated with 0 broken spawns, 0 trapped bases, 0 disconnected naval zones.
- **Complexity / Risk:** Medium / Low.

---

### Phase G — Balance, Optimization, Multiplayer Prep & Release

#### Stage 32 — Comprehensive Game Balance, Pacing & Playtest Pass
- **Action:** Data tuning & UX polish.
- **Deliverables:** Automated matrix duel simulator (all counters tested), pacing curves (early/mid/late timings), economy curves, AI difficulty ladder calibration, readable combat silhouettes & colorblind accessibility check, full bug-bash.
- **Dependencies:** Stages 29–31.
- **Tests & Criteria:** No dominant single-unit spam strategy; Easy beatable by newcomers, Hard/Brutal challenging without stat cheating.
- **Complexity / Risk:** Medium / Low.

#### Stage 33 — Android Low/Mid/High Hardware Optimization & Profiling
- **Action:** Profiling & tuning across real Android devices.
- **Deliverables:** Verify every metric in `ANDROID_PERFORMANCE_PLAN.md` across 3 GB budget / 4–6 GB mid / flagship devices (FPS, 1% lows, RAM, VRAM, APK size, load times, battery/thermal 30-min soak test on `192×192` & `256×256` 250-unit battle). Tune texture compression (ETC2/ASTC), mipmaps, LOD cutoffs, particle caps, audio limits, and GC pauses.
- **Dependencies:** Stages 13–32.
- **Tests & Criteria:** All budgets met on real hardware; zero OOM crashes or thermal collapse during 30-min epic match.
- **Complexity / Risk:** High / Medium.

#### Stage 34 — Replay System & Multiplayer Foundation Verification
- **Action:** Verify `CommandBus` determinism.
- **Deliverables:** Record/playback `.rarrep` replay files proving deterministic sim across identical seeds & command streams (enables instant replay viewing + future LAN/online multiplayer as a clean post-v1 update).
- **Dependencies:** Stage 11, 27, 33.
- **Tests & Criteria:** Replay desync hash check passes on 10-minute AI-vs-AI battle at `20/30/60 Hz`.
- **Complexity / Risk:** Medium / Medium.

#### Stage 35 — Release Candidate, Store Compliance & Production Launch
- **Action:** Final packaging, signing & QA.
- **Deliverables:** Update `export_presets.cfg` (Play Store **AAB** + signed release APK, explicit versionCode/versionName, GDPR/privacy offline declaration, adaptive icon, splash screen), final localization audit, crash-free 2-hour playtest, `RELEASE_SIGNING.md` execution with GitHub Secrets, store screenshots captured live in-engine.
- **Dependencies:** Stages 32–34.
- **Tests & Criteria:** Verified signed AAB/APK installs & boots cold on API 28–36 physical devices; zero blocker/critical issues open.
- **Complexity / Risk:** Low / Low.

---

## Stage Summary & Realistic Scope Assessment

- **Total Roadmap Stages:** **35 stages** (Stages 1–9 historical slice + **26 roadmap stages**, Stages 10 through 35).
- **Implemented & Verified (`2026-12-29`):** **Stages 1–18** (`VERIFIED` in GitHub Actions Run `52595335589`, `fcefa73c8f`) + **Stages 19–22** (`0.22.0-stage22`, locally verified across all 20 Godot 4.8 suites `617/617` + `gdlint` + `validate_assets.py` + smoke boot; remote CI pending push).
- **Remaining Roadmap:** **13 stages** (**23 through 35**).
- **Current Gate:** **Stopped after Stage 22** — do **NOT** start Stage 23 without explicit Project Owner approval.
