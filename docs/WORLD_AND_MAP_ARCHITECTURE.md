# RED ALERT REBORN — Global World & Massive Battlefield Architecture

**Purpose:** Technical blueprint for transforming RED ALERT REBORN from tiny `32×32`–`48×48` arenas into a **massive, strategically rich, playable world** running smoothly on Android (`gl_compatibility` / GLES3).

---

## 1. Two-Tier Playable World Architecture

Instead of stretching one flat grid to absurd sizes (which wastes RAM and kills mobile UX), separate the experience into **two tightly linked playable layers**:

### Layer A — Global Strategic World Map (Theater Layer)
A genuine **world-scale strategic map** built from **real terrain/region data** (NOT a painted static image):
- **Grid Representation:** `128 × 64` or `160 × 80` strategic cells encoding real biome, elevation, landmass ID, ocean depth, river corridors, resource richness, and political control (Aegis / Iron Pact / Contested / Neutral).
- **Geography (Original Fictional Earth-Scale Continents):**
  - **Northwestern Continent (Valeria / Aegis Heartland):** Temperate plains, coastal industrial ports, pine forests, alpine ridge chokepoints.
  - **Eastern Continent (Krasnograd / Iron Pact Core):** Vast steppes, tundra/snow basins, rugged iron mountains, wide river deltas.
  - **Southern Equatorial Continent (Sovereign Dunes):** Deserts, oasis rivers, canyon fortresses, rich deep-crust gem belts.
  - **Central Ocean & Archipelago (Stormwake Isles):** Multiple strategic islands, shipping straits, deep-water submarine routes, oil platform hubs.
  - **Polar North / Glacial Rim:** Ice shelves, frozen straits (passable/destructible ice concepts), radar/research outposts.
- **Interactive Strategic Mechanics:**
  - Each territory/sector links directly to a real **Tactical Battle Map** (`128×128` to `256×256`!) with matching biome, coastline direction, adjacent territory bonuses (e.g., controlling Oil Archipelago grants extra starting credits; controlling Radar Ridge grants early intel reveal; controlling Shipyard Port grants starting naval assets).
  - Campaign progression moves frontlines dynamically across continents, seas, and islands with visible fleet/army paths and contested flashpoints.
  - Can also power a future **World Domination / Conquest Mode** (optional P3) on top of the exact same data!

### Layer B — Massive Tactical Battlefields
Each individual mission/skirmish takes place on a **massive playable isometric grid**:

| Map Tier | Dimensions (Cells) | Total Cells | Ideal Use Case | Base Distance | Est. Raw Terrain Bytes* |
| :--- | :---: | :---: | :--- | :---: | :---: |
| **Compact Duel** | `64 × 64` | 4,096 | Fast 1v1 mobile match, tutorial | 45–60 cells | ~64 KB |
| **Standard Skirmish** | `128 × 128` | 16,384 | Core 2–4p balanced RTS battles | 85–120 cells | ~256 KB |
| **Large Theater** | `192 × 192` | 36,864 | Epic 4–6p land + air + naval | 130–180 cells | ~576 KB |
| **Massive Continental** | `256 × 256` | 65,536 | 6–8p / major campaign operations | 180–240 cells | ~1.0 MB |

*\*Raw compact SoA layers (`terrain:u8`, `biome:u8`, `elev:u8`, `water_depth:u8`, `ore:u16`, `flags:u8`, `shore/road/cliff_masks:u8`, `prop_id:u16`, `region_id:u8`, `buildable:u8`, `variant:u8` ≈ 16 bytes/cell).*  
**Memory verdict:** Even a **`256 × 256`** map's *entire simulation state* takes only **~1.0–1.5 MB RAM**! The bottleneck is NOT map-data RAM — it is **draw calls, pathfinding CPU, minimap redraws, ore searches, and fog uploads**.

---

## 2. Recommended Target Map Sizes & Performance Verdict

- **Adopt `128 × 128` as the NEW standard skirmish size** (4× the width and **16× the area** of current `32×32` `frontier_crossing`!).
- **Adopt `192 × 192` as the flagship Large / Naval / Campaign Theater size** (plenty of room for continents, oceans, straits, islands, multiple bases, and 200+ units).
- **Support `256 × 256` on Mid/High Android (4+ GB RAM)** as "Epic / Massive" tier once chunk baking, HPA*, and bitmap minimap are implemented & profiled on hardware.
- **Keep `64 × 64` or `80 × 80`** only for tutorials, tight urban missions, or ultra-low-end quick-play.
- **Deprecate `32×32` / `40×40` / `48×48`** as primary skirmish maps (keep legacy files only for regression testing until migrated).

### Spatial Design Principles for Every Tactical Map
- **Minimum Base Separation:** `85+ cells` on `128×128`; `130+ cells` on `192×192`; `180+ cells` on `256×256` (so early scouts take 20–40 seconds to cross, not 4 seconds!).
- **Resource Layout:**
  - 1 safe "natural" Ore field near HQ + 1 slightly exposed forward Ore/Gem expansion + 2–4 contested high-yield **Gem fields** & **Neutral Oil Derricks** along flanks and center.
- **Multiple Attack Corridors (Never 1-lane funnels):** Minimum **3 distinct routes** (e.g., main highway bridge, secondary flanking canyon/ford, coastal/amphibious or air corridor).
- **Terrain Landmarks:** Wide organic rivers (`6–12 cells` wide so naval ships can actually maneuver and pass each other!), natural coves for Shipyards, elevation plateaus with wide ramps (`3–4 cells` so tank columns don't jam!), forest belts creating cover/chokepoints, open plains for sweeping tank engagements, destructible bridges.
- **Dedicated Playable Border:** 2–4 unplayable framing cells around perimeter for reinforcement spawn lanes and clean camera clamping.

---

## 3. Large-Map Data Format (`WorldMap v2` — Replace Primitive Ops)

Current JSON ops (`rect`, `diag_band`, `ellipse`) cannot author natural continents or `256×256` maps cleanly. Replace with a **hybrid compact map format** (`.rarmap` = JSON header + compressed/base64 binary layers, or chunked `.tres` resource):

```text
map_package/
  manifest.json        # metadata, title, biome, size, players, spawn points, rules, lighting
  layers.bin.z         # zlib-compressed flat binary arrays (16 bytes/cell SoA):
                       #   base_terrain (u8): grass, dirt, sand, snow, urban_pavement, rock, seabed
                       #   overlay_type (u8): road, concrete, bridge, railroad, ford, rubble
                       #   elevation    (u8): 0..5 tiers
                       #   water_depth  (u8): 0=land, 1=shallows(amphib), 2=coastal(shipyard), 3=deep(sub/naval)
                       #   ore_type     (u8): none, ore, gem
                       #   ore_amount   (u16): 0..65535
                       #   flags        (u8): passable_ground, passable_water, buildable, cliff_wall, ramp
                       #   prop_id      (u16): index into prop catalog (trees, rocks, wrecks, lamps)
                       #   variant      (u8): visual variation seed
  entities.json        # placed neutral buildings, bridges (HP/hut link), civilian towns, start bases
  triggers.json        # regions, waypoints, campaign scripts, AI hints (expansion/choke/naval zones)
  preview_thumb.png    # pre-rendered 128×128 / 256×256 minimap thumbnail for fast lobby browsing
```

**Size win:** A zlib-compressed `256 × 256` `layers.bin.z` typically compresses from `1.0 MB` down to **`~60–180 KB`** on disk — tiny APK footprint and **< 50 ms load time** on mobile!

---

## 4. Rendering Architecture for Massive Isometric Maps (GLES3)

### Chunk-Based Baked Terrain (`16 × 16` cells per chunk)
- On `128×128`: `8 × 8 = 64 chunks`. On `256×256`: `16 × 16 = 256 chunks`.
- At normal zoom on a 1280×720–2400×1080 phone, only **6–16 chunks** intersect the camera frustum!
- **Bake each chunk into static vertex geometry (`ArrayMesh` / `MeshInstance2D` or `TileMapLayer`-style batched `MultiMeshInstance2D`):**
  - Ground diamonds, cliff skirts, shore foam overlays, roads, and static props inside a chunk collapse from **256 draw calls → 1–2 draw calls per chunk**!
  - Total terrain draw calls on screen: **~12–30** regardless of whether the map is `64×64` or `256×256`!
- **Dirty-Chunk Rebuilds:** When ore depletes, a bridge collapses, a crater lands, or terrain transforms, **only that single chunk** (plus neighbors for shoreline/cliff auto-tile updates) is rebaked — and capped to **max 2 chunk rebuilds/frame** to prevent hitches!
- **Separate Dynamic Overlay Layers (correct Z ordering!):**
  1. `TerrainChunks` (`z = 0`) — baked opaque terrain + cliffs + shoreline base
  2. `AnimatedWaterLayer` (`z = 1`) — GLES3 water shader (scrolling ripples + shore foam, 1 draw call per visible chunk or 1 world water quad!)
  3. `GroundDecalsLayer` (`z = 2`) — craters, scorch marks, dead decals, roads/build-grid overlay
  4. `EntityYSortLayer` (`z = 3`) — depth-sorted buildings, trees/props, ground units, naval ships, contact shadows (sort key accounts for **footprint anchor**, fixing multi-tile popping!)
  5. `AirLayer` (`z = 4`) — flying jets, helicopters, airships, air projectiles (above buildings & terrain, shadows drawn in layer 2!)
  6. `ProjectileAndVFXLayer` (`z = 5`) — shells, beams, explosions, smoke, muzzle flashes
  7. `FogOfWarLayer` (`z = 6`) — **elevation-aware** shroud/fog mask (or masked world overlay below tactical rings!)
  8. `TacticalSelectionLayer` (`z = 7`) — selection rings, health bars, rally/order lines, placement ghost (**NEVER darkened by fog!**)

### Strategic Zoom & LOD (Crucial on `192×192` / `256×256`)
- Extend `CameraManager` zoom range from `[0.45, 1.65]` → **`[0.18, 1.80]`** (scaled dynamically by map size / device tier).
- **3 LOD Bands:**
  - **Close/Normal (`zoom ≥ 0.45`):** Full baked HD sprites, animations, smoke, debris, shadows, health bars.
  - **Tactical Mid (`0.28 ≤ zoom < 0.45`):** Simplified entity shadows off, distant decorative props hidden, particle density halved.
  - **Strategic Overview (`zoom < 0.28`):** Units smoothly swap to crisp faction silhouette icons/markers + simplified terrain chunks (no tile-level noise aliasing, ultra-low GPU cost) — letting commanders oversee an entire continent at a glance!

### Chunk Streaming Strategy (Memory Safety)
- Keep compact **simulation data** (`~1.0–1.5 MB` for `256×256`) always resident in RAM so AI, pathfinding, and economy work across the whole battlefield.
- Build **GPU chunk meshes** lazily only for chunks inside `camera_rect + 1 chunk prefetch margin`, with an **LRU cache** evicting farthest chunks on low-RAM Android devices (`3 GB` tier keeps ≤ 48 active baked chunks; `6+ GB` keeps all).

---

## 5. Multi-Domain Pathfinding & Large-Map Navigation

A single flat `AStarGrid2D` fails catastrophically on `192×192`–`256×256` maps. Replace with a **3-tier Navigation System**:

1. **Multi-Domain Passability Bitmasks (per cell):**
   - `DOMAIN_INFANTRY` (land, ramps, bridges, shallow fords, walkable rubble)
   - `DOMAIN_VEHICLE` (land, ramps ≥1 tier, bridges, wide clearance flag; slower in dirt/snow, faster on road)
   - `DOMAIN_NAVAL` (coastal + deep water only; respects **clearance radius** so Dreadnoughts don't jam in 1-tile canals!)
   - `DOMAIN_SUBMERGED` (deep water only, ignores surface booms/mines if specified)
   - `DOMAIN_AMPHIBIOUS` (land + water + beaches/shallows; cannot climb cliffs)
   - `DOMAIN_AIR` (direct great-circle steering + soft separation; bypasses terrain/buildings entirely!)
2. **Hierarchical Pathfinding (HPA*) for Long Distances:**
   - Partition map into `16 × 16` **nav chunks**.
   - Precompute border **portals** (passable entry spans) per domain and connect them in a tiny **abstract graph** (on `256×256`, only ~600–1,200 nodes instead of 65,536!).
   - Long-distance orders (e.g., base-to-base across `200` cells) solve on the abstract graph in **`< 0.2 ms`**, then refine locally only for the current & next chunk!
   - When a building is placed or a **bridge collapses**, invalidate **only the 1–2 affected nav chunks** — never rebuild the entire 65k-cell grid!
3. **Flow Fields / Shared Group Paths for Large Armies:**
   - When moving a squad of 15–50 units to the same area, compute **one shared path / local flow field** and offset unit arrival slots — eliminating 50× redundant A* spikes!
4. **Hard Time Budget Queue:**
   - Cap pathfinding work to **`≤ 2.0 ms / tick`** via a FIFO priority queue (urgent combat/evade first, idle/harvester lower). Units start steering smoothly toward the coarse waypoint immediately while exact path refines.
5. **Elevation-Correct Edges + Wall-Sliding:**
   - Fix BUG-02: edges validate `abs(elev_a - elev_b) <= 1` or ramp tile (and road/ramp movement cost weights).
   - Fix BUG-05: local steering tests tangent sliding (`X-only`, `Y-only`, repulsion vector from building edge) instead of stopping dead.

---

## 6. Resource, Terrain & Fog Indexing for Large Maps

- **Ore/Gem Spatial Index (`OreFieldRegistry`):** Maintain pre-indexed clusters of active ore/gem cells updated only when ore mutates. Harvesters query nearest non-depleted cluster in **`O(clusters)` (~10 checks) instead of `O(65,536)`**!
- **Dynamic Fog Texture + Dirty Rects:**
  - `256 × 256` `FORMAT_R8` texture = **only `64 KB` VRAM!**
  - Track each faction's active vision stamps as a list of cell rects; update only changed tiles + push via cached `Image` (`_fog_image.set_pixel` or fast `PackedByteArray` region copy) rather than reallocating a new `Image` every tick.
  - Precompute **cliff elevation occlusion mask** per cell / ray-lite step so high ridges legitimately block ground sight (aircraft fly over and grant cliff-ignoring vision!).
- **Minimap Bitmap Cache:**
  - Maintain a `W × H` (or capped `256 × 256`) `ImageTexture` terrain buffer updated **only on map load or dirty terrain/ore/bridge events**.
  - Composite fog overlay + entity pixels into a tiny dynamic `ImageTexture` at **`10 Hz`** (NOT 60 Hz!).
  - Draw **1 textured quad + camera box + alert rings** → **~4 draw calls total**, even on `256 × 256`!

---

## 7. Random Map Generator (RMG) & Validation Pipeline

Build an **offline deterministic Python/GDScript generator** (producing valid `WorldMap v2` packages) supporting:
- Biomes: `temperate`, `desert`, `snow`, `urban`, `archipelago`, `volcanic`.
- Presets: `continental_divide`, `island_hopping`, `twin_rivers`, `highland_fortress`, `urban_grid`, `resource_bowl`.
- **Automated Playability Verifier (mandatory gate):**
  - Verifies **ground connectivity** between all starting bases (or amphibious/bridge paths on islands).
  - Verifies **naval connectivity** for maps flagged `naval_capable`.
  - Checks **fairness symmetry** (base-to-natural-ore distance, open build area ≥ `18×18` cells per base, travel distance to center).
  - Guarantees **minimum `3` tactical lanes** and zero stuck spawn points.
