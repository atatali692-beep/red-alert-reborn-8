# RED ALERT REBORN — Android Performance, Zero-Waste Engineering & Profiling Plan

**Target Engine:** Godot Engine **4.8 Stable** (`gl_compatibility` / OpenGL ES 3.0)  
**Target Platform:** Android 9+ (API 28+), ARM64 (`arm64-v8a`), landscape-locked  
**Constraint:** Support **massive battlefields (`128×128`–`256×256`) and large armies (`150–300+` units)** WITHOUT sacrificing strategic depth or overheating budget phones.

---

## 1. Hardware Target Tiers & Measurable Budgets

| Metric | Low-End Tier *(3 GB RAM, e.g. Snapdragon 460 / Helio G35)* | Mid-Range Tier *(4–6 GB RAM, e.g. Snapdragon 695 / 778G / Dimensity 7050)* | High-End Tier *(8+ GB RAM, e.g. Snapdragon 8 Gen 2+)* |
| :--- | :---: | :---: | :---: |
| **Target FPS (Gameplay)** | **30 FPS locked** (zero drops < 25) | **60 FPS** (1% low ≥ 45) | **60 FPS locked** (90/120 Hz optional) |
| **Sim Tick Rate Default** | `20 Hz` | `30 Hz` | `30 Hz` (`60 Hz` benchmark) |
| **Max Recommended Map** | `128 × 128` (`192` playable w/ Low FX) | `192 × 192` (`256` supported) | `256 × 256` full FX |
| **Active Unit Budget** | 120–150 units | 200–250 units | 300–400 units |
| **CPU Sim Budget / Tick** | `≤ 6.0 ms` | `≤ 4.0 ms` | `≤ 2.5 ms` |
| **Frame Time Total** | `≤ 33.3 ms` | `≤ 16.6 ms` | `≤ 16.6 ms` |
| **Draw Calls / Frame** | `≤ 120` | `≤ 220` | `≤ 350` |
| **Total App RAM (Peak)** | `≤ 650 MB` | `≤ 1.1 GB` | `≤ 1.6 GB` |
| **Texture VRAM (Compressed)** | `≤ 96 MB` | `≤ 192 MB` | `≤ 320 MB` |
| **APK / AAB Download Size** | `≤ 95 MB` *(target `60–90 MB`)* | same | same |
| **Cold Boot to Menu** | `≤ 4.0 s` | `≤ 2.5 s` | `≤ 1.5 s` |
| **Map Load (`192×192`)** | `≤ 3.5 s` | `≤ 1.8 s` | `≤ 1.0 s` |
| **Thermal Soak (30 min)** | No hard throttle / crash | Steady 45–60 FPS | Steady 60 FPS |

---

## 2. Current Bottlenecks Found in Code (`0.9.0-stage9`)

| Bottleneck | File | Impact at `32×32` (Today) | Impact at `256×256` (Disaster!) | Zero-Waste Fix |
| :--- | :--- | :--- | :--- | :--- |
| **Per-cell minimap `draw_rect`** | `minimap_view.gd:150` | 1,024 rects/frame | **65,536 rects/frame!** | Cached `ImageTexture` terrain + 10 Hz overlay (`≤ 6` draw calls) |
| **Per-tile terrain draw loop** | `isometric_renderer.gd:240` | ~300–600 calls/frame | Massive CPU loop + overdraw | Baked `16×16` static chunk meshes (`~12–30` draw calls) + LRU eviction |
| **Unbudgeted sync A*** | `world_manager.gd:359` | Fine for 10 units | 50 units × 65k grid = **multi-second freeze** | Multi-domain HPA* + shared group paths + `≤ 2.0 ms/tick` queue |
| **Full-map ore scan** | `resource_manager.gd:125` | 1,024 checks | 65,536 checks per harvester search | `OreFieldRegistry` spatial cluster index (`O(10)` checks!) |
| **Fog `Image` realloc + full loop** | `fog_manager.gd:84,169` | Minor | GC churn + 65k cell loop every `0.25s` | Persistent `Image` buffer + dirty-rect region updates |
| **Building splash O(B)** | `projectile_manager.gd:131` | Tiny | Slow on big city/base sieges | Separate building `SpatialHash2D` query |
| **HUD polling every `_process`** | `hud_controller.gd:397` | Minor | Unnecessary string allocs + button rebuilds | Signal/dirty-flag UI refresh throttled to `4–8 Hz` for counters |
| **Single non-atlas per-frame calls** | `isometric_renderer.gd` | Moderate | Many texture binds & state switches | Pack into `2048×2048` ETC2/ASTC atlases grouped by render layer |

---

## 3. Zero-Waste Memory & Texture Atlas Strategy

### Sprite Atlas Organization (`ETC2 / ASTC` 4bpp VRAM Compression)
Current baseline: 9 atlases = `4.29 MB` disk / `16.25 MB` raw RGBA / `~2.03 MB` compressed VRAM.  
Projected **full-game** atlas budget (~52 units, ~38 buildings, 4+ biomes, VFX, icons):

| Atlas Group | Layout / Size | Compressed VRAM (ETC2/ASTC) | Loaded When? |
| :--- | :---: | :---: | :--- |
| **Active Biome Terrain** (1 loaded at a time!) | `1 × 2048×2048` | `~4.0 MB` *(unloaded on map switch!)* | Match start |
| **Props / Trees / Bridges / Cliffs** | `1 × 2048×2048` | `~4.0 MB` | Match start (biome subset) |
| **Aegis Buildings & Defenses** (multi-state) | `2 × 2048×2048` | `~8.0 MB` | Always in skirmish/Aegis |
| **Iron Pact Buildings & Defenses** (multi-state) | `2 × 2048×2048` | `~8.0 MB` | Always in skirmish/Pact |
| **Neutral Tech & Civilian Garrisonable** | `1 × 2048×2048` | `~4.0 MB` | Match start |
| **Ground Units (Split Hull + Turret)** | `3 × 2048×2048` | `~12.0 MB` | Per active factions |
| **Aircraft & Naval Units** | `2 × 2048×2048` | `~8.0 MB` | Only on air/naval maps! |
| **VFX (Explosions, Fire, Smoke, Wakes, Beams)** | `1 × 2048×2048` | `~4.0 MB` | Always |
| **UI Icons, Portraits & Theme** | `1 × 2048×2048` | `~4.0 MB` | Always |
| **Fog & Minimap Dynamic R8/RGBA Textures** | `256×256` each | `< 0.5 MB` | Per match |
| **Total Compressed Texture VRAM (Peak)** | — | **`~56.5 MB`** | Well inside **96 MB Low-End** budget! |

*Why this matters:* Lazy loading only the **active biome** + **naval atlas only on coastal maps** saves 20–40 MB VRAM on budget devices. **Important:** `assets/source/` raw JPGs remain ignored via `.gdignore` and NEVER ship in the APK!

### Audio Footprint Budget
- Compressed **OGG Vorbis** for music (`64–96 kbps` stereo, streamed from disk, never fully decoded into RAM!) — ~8–12 MB total for 4–5 tracks.
- Short mono **WAV/OGG** SFX & EVA voice cues (`22–32 kHz` mono) — ~3–5 MB total.
- Max simultaneous SFX pool: **12–16 voices** with **per-sound cooldown (`80–120 ms`)** so 30 tanks firing together sound punchy instead of distorting or spiking CPU.

---

## 4. Zero-Waste CPU & Simulation Scheduling

Never update every system at 60 Hz when 4–10 Hz looks identical:

| System | Update Cadence | Rationale |
| :--- | :---: | :--- |
| Movement interpolation (visual) | **Every render frame** (`lerp(prev_pos, pos, alpha)`) | Silky smooth 60/120 Hz visuals even at 20 Hz sim! |
| Physics / Velocity / Steering | **Fixed sim tick** (`20 / 30 Hz`) | Deterministic, thermal-friendly |
| Combat target acquisition | **Staggered 4–6 ticks** (`(id + tick) % 4`) | Already proven in `combat_manager.gd`; zero spike |
| Fog of War vision update | **`4 Hz`** (`0.25s`) + dirty rects | Instant feel, tiny CPU cost |
| Minimap entity/fog texture | **`10 Hz`** (`0.10s`) | Crisp radar refresh, 6× cheaper than 60 Hz |
| Pathfinding queue budget | **Max `2.0 ms / tick`** | Guarantees zero micro-stutters on 50-unit moves |
| Chunk mesh rebuild cap | **Max `2 chunks / frame`** | Zero hitches during nuke craters or ore depletion |
| Ore regrowth / income window | **`0.1–1.0 Hz`** | Active-cluster list only, never full map scan |
| AI Commander decision brain | **`0.3–1.0 Hz`** staggered per squad | Smart decisions don't need 30 Hz polling |
| HUD text/counter refresh | **`4–8 Hz`** or signal-driven | Eliminates GC string garbage |
| Damage smoke / fire VFX | **`4–5 Hz`** within camera frustum only! | Zero particles spawned offscreen! |

### Object Pooling Targets (Large Battles)
- `ProjectileManager`: **512** pre-allocated flat slots (no per-shot Dictionary alloc inside `step` — convert hot inner fields to typed `PackedFloat32Array` / `PackedVector2Array` if profiling shows GC pressure!).
- `EffectManager`: **384** pooled slots with **priority reserve** (explosions/muzzles always preempt decorative smoke/dust) + **frustum culling BEFORE spawn** (never allocate offscreen particles!).
- `Craters` & `DeathDecals`: **128** ring-buffered (with option to bake permanent craters into ground decal layer/chunks on `High` tier).

---

## 5. Save File, Loading Time & Battery/Thermal Rules

- **Save File Target:** `≤ 500 KB` typical / `≤ 1.5 MB` peak (`256×256` mid-battle with 300 units) via zlib-compressed delta state (only save mutated ore/fog/terrain cells vs base map package!).
- **Loading Time Strategy:**
  - Load `layers.bin.z` + spawn initial entities first; build only **visible camera chunks + 1 ring** synchronously (`< 300 ms`), defer outer chunks across background frames.
  - Display crisp mission briefing / map preview during load.
- **Battery & Thermal Discipline:**
  - Default **30 Hz sim / 60 FPS cap** on mid-range (avoid uncapped 120 FPS burning battery in strategy menus!).
  - Drop to **15 FPS** automatically when app loses focus / paused.
  - Optional **"Battery Saver"** toggle locking 30 FPS + 20 Hz sim + no weather particles.
  - Avoid fullscreen multi-pass post-processing shaders on GLES3 mobile (Tile-based GPUs like Mali/Adreno hate expensive alpha overdraw and full-screen blur!).

---

## 6. Touchscreen Ergonomics & Multi-Aspect UI Scaling

- **Display Scaling:** `window/stretch/mode="canvas_items"`, `aspect="expand"`, landscape sensor-locked (`orientation=4`).
- **Safe Area Handling:** Respect `DisplayServer.get_display_safe_area()` so camera notches, rounded corners, and Android gesture bars NEVER clip minimap, top bar, or sidebar buttons.
- **Minimum Touch Targets:** **`≥ 48 dp`** (at least `48–56 px` at 720p logical height) with clear spacing so thumbs don't mis-tap `Sell` instead of `Repair`!
- **One-Hand / Left-Hand Support:** Settings toggle to swap Sidebar / Minimap sides for left-handed tablet/phone players.
- **Aspect Ratios Tested in CI/QA:** `16:9` (1280×720), `19.5:9` (2340×1080), `20:9` (2400×1080), `16:10` / `4:3` (tablets).

---

## 7. Godot 4.8 Compatibility Renderer Guardrails
- Keep `gl_compatibility` (GLES3) — widest Android GPU coverage (Adreno 5xx/6xx/7xx, Mali-Gxx, PowerVR).
- Test `textures/vram_compression/import_etc2_astc=true` early on **actual hardware** (verify no black textures or alpha premultiply halos on sprite edges!).
- Leverage Godot 4.8 improvements safely where verified in CI: native Control UI sound effects and faster node cleanup.
- **No GPU particle shaders requiring Vulkan/Forward+ compute.** Stick to lightweight `CanvasItem` pooled quads, `MultiMeshInstance2D`, and simple fragment shaders (`fog_of_war`, `water`, subtle team-color mask).

---

## 8. Mandatory Automated Benchmark Suite (CI + Device)

Before approving Stage 13, 15, 21, 25, and 33, execute these reproducible headless + device benchmarks:
1. **`bench_large_map_128`** — `128×128`, 120 units (mixed land), 20 Hz & 30 Hz.
2. **`bench_theater_192`** — `192×192`, 200 units (land + naval + air), full fog + active combat + 8 harvesters.
3. **`bench_epic_256`** — `256×256`, 300 units, 50-unit simultaneous HPA* group move, zoomed out to `0.20` strategic LOD.
4. **Device soak test** — 30-minute continuous Skirmish AI-vs-AI on target 3 GB and 6 GB physical Android phones recording FPS min/avg/1%-low, RAM peak, battery % drop, and skin temperature.
