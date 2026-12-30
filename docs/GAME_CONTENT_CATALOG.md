# RED ALERT REBORN — Complete Game Content Catalog & Design Blueprint

**Purpose:** Full inventory comparing **what exists today** (`0.9.0-stage9`) against the **complete planned content ecosystem** for an original, deeply asymmetric, Red Alert 2-caliber RTS.  
**Core Rule:** No unit or building exists as filler. Every entry has a **distinct role, counter triangle position, prerequisite, and production cost** (balanced symmetrically in strategic value, asymmetric in flavor & tactics).

---

## 1. Current Inventory vs. Target Content Summary

| Category | Current (`0.9.0-stage9`) | Target Core Release (2 Factions) | Future Expansion (3rd Faction Ready) |
| :--- | :---: | :---: | :---: |
| Playable Factions | **1** (`iron_pact` unplayable!) | **2** (`Aegis Alliance`, `Iron Pact`) | 3 (`+ Solar Directorate` / stealth-mobility) |
| Buildings (Aegis) | 8 | 19 (+ walls/gates) | +18 |
| Buildings (Iron Pact) | 3 (all `buildable: false`) | 19 (+ walls/gates) | — |
| Neutral Capturable Techs | 0 | 5 (Oil, Hospital, Radar, Shipyard, Armory) | +2 |
| Ground Infantry | 2 (1 each) | 14 (7 Aegis + 7 Iron Pact) | +7 |
| Vehicles, Tanks & Arty | 3 (2 Aegis, 1 Iron Pact) | 18 (9 Aegis + 9 Iron Pact) | +9 |
| Aircraft & Helicopters | **0** | 8 (4 Aegis + 4 Iron Pact) | +4 |
| Naval Ships & Subs | **0** | 12 (6 Aegis + 6 Iron Pact) | +6 |
| **Total Units** | **5** | **52** (balanced & distinct) | +26 |
| Armor Classes | 5 (`light_armor` unused) | **11** (infantry, armored inf, light, med, heavy, building, defense, wall, air, naval, sub) | same |
| Warheads | 4 | **11** (SA, AP, HE, Flak/AA, Energy/Beam, Electric/Arc, Fire, EMP, Torpedo, Siege, Super) | +1 |

---

## 2. Faction Design & True Asymmetry

| Pillar | Aegis Alliance *(Blue / Precision & Tech)* | Iron Pact *(Crimson / Heavy Industry & Siege)* |
| :--- | :--- | :--- |
| **Philosophy** | Mobility, precision optics, chained energy defenses, air/naval versatility, shields & tactical utility | Thick reactive armor, heavy splash cannons, brute economy discounts, overwhelming siege & area denial |
| **Economy Identity** | Fast **Phase Harvester** (short return burst / rapid dump) + **Ore Purifier** (`+25%` harvest yield) | Armed **Siege Harvester** (auto-cannon self-defense, high HP) + **Industrial Plant** (`-25%` vehicle/naval cost) |
| **Power & Defense** | Compact Reactors, Precision Rail Turret, Chained **Arc Lance Spire** (links nearby spires!) | Heavy Thermal Reactors (high output, explodes when destroyed!), **Iron Bunker** (garrisonable/cannon), **Siege Howitzer Turret** & Flak Battery |
| **Signature Tier-3** | **Prism/Focus Tank** (long-range beam + refracted splash), **Stealth Mirage Tank**, **Aircraft Carrier** | **Titan Dual-Barrel Tank** (AA rockets + heavy twin cannons, self-repair), **Kirov Heavy Airship**, **Ballistic Dreadnought** |
| **Superweapons** | **Orbital Storm Array** (localized lightning/EMP storm) + **Tactical Relocation Matrix** (short-range army warp!) | **Tactical Nuke Silo** (massive splash + radiation crater) + **Overdrive Aegis Shield** (temporary armor invulnerability pulse!) |
| **Optional 3rd Faction (P3)** | *Solar Directorate (Gold/Teal):* Stealth, bio-repair, light fast hover units, mobile base mining, disruption towers |

---

## 3. Complete Building Ecosystem

*(Status tag: `[EXISTS]` = already in `buildings.json` & sprites; `[REWORK]` = exists but needs logic/art/playability fix; `[NEW]` = missing.)*

| Role | Aegis Alliance | Iron Pact | Cost / Tier | Key Gameplay Role | Status |
| :--- | :--- | :--- | :--- | :--- | :---: |
| **Construction Yard** | `aegis_command_hub` (3×3) | `iron_outpost_hq` (3×3) | Free/MCV · T0 | Grants core build radius; packs back into MCV | `[REWORK]` |
| **Power Plant** | `aegis_power_core` (2×2, +150) | `iron_thermal_plant` (2×2, +220) | $600–800 · T1 | Power supply; Pact variant explodes damaging nearby units | Aegis `[EXISTS]`, Pact `[NEW]` |
| **Ore Refinery** | `aegis_refinery` (3×2) | `iron_refinery` (3×2) | $2000 · T1 | Resource drop-off + **free faction Harvester** | Aegis `[EXISTS]`, Pact `[NEW]` |
| **Ore Storage / Silo** | `aegis_silo` (1×1) | `iron_silo` (1×1) | $400 · T1 | Overflow storage / passive interest buffer / cheap build-crawl | `[NEW]` |
| **Barracks** | `aegis_barracks` (2×2) | `iron_barracks` (2×2) | $500 · T1 | Trains infantry; multi-barracks speeds training | Aegis `[EXISTS]`, Pact `[NEW]` |
| **War Factory** | `aegis_war_factory` (3×2) | `iron_depot` (3×2) | $2000 · T2 | Builds ground & amphibious vehicles + MCV | Aegis `[EXISTS]`, Pact `[REWORK]` |
| **Naval Shipyard** | `aegis_shipyard` (3×3 water) | `iron_dockyard` (3×3 water) | $1000 · T2 | Coastal placement (`water_depth ≥ 2`); builds/repairs naval | `[NEW]` |
| **Airfield / Helipad** | `aegis_airbase` (3×2) | `iron_helipad` (2×2) | $1000–1200 · T2 | Houses 4 jets/rearms OR builds gunships & heavy airships | `[NEW]` |
| **Radar / Intel** | `aegis_radar_dome` (2×2) | `iron_radar_tower` (2×2) | $1000 · T2 | Unlocks live minimap; reveals alerts; prerequisite for Tech Lab | Aegis `[EXISTS]`, Pact `[NEW]` |
| **Service / Repair Bay** | `aegis_service_depot` (3×2) | `iron_repair_yard` (3×2) | $800 · T2 | Auto-repairs friendly vehicles parked on pad for credits | `[NEW]` |
| **Tech Lab** | `aegis_tech_lab` (3×2) | `iron_war_lab` (3×2) | $2000 · T3 | Unlocks apex units, economy boosters & Superweapons | `[NEW]` |
| **Economy Booster** | `aegis_ore_purifier` (2×2) | `iron_industrial_plant` (3×2) | $2500 · T3 | Purifier: `+25%` ore income; Plant: `-25%` vehicle/naval cost | `[NEW]` |
| **Wall / Gate** | `aegis_barrier` (1×1) | `iron_wall` (1×1) | $100 · T1 | Blocks infantry/engineers/small arms; crushes vs heavy | `[NEW]` |
| **Anti-Infantry Def** | `aegis_pillbox` (1×1) | `iron_bunker_turret` (1×1) | $500–700 · T1 | Low/zero-power defense strong vs infantry swarms | Pact `[REWORK]`, Aegis `[NEW]` |
| **Anti-Armor Def** | `aegis_defense_turret` (1×1) | `iron_cannon_turret` (1×1) | $600–800 · T2 | Powered turret effective vs tanks/vehicles | Aegis `[EXISTS]`, Pact `[NEW]` |
| **Anti-Air Def** | `aegis_sam_battery` (1×1) | `iron_flak_tower` (1×1) | $800–1000 · T2 | High-range AA missile / flak burst defense | `[NEW]` |
| **Tier-3 Heavy Def** | `aegis_arc_spire` (1×1) | `iron_siege_artillery` (2×2) | $1200–2000 · T3 | Arc Spire chains beams; Pact long-range shell bunker | Aegis `[EXISTS]`, Pact `[NEW]` |
| **Superweapon 1 (Off.)** | `aegis_storm_array` (3×3) | `iron_nuke_silo` (3×3) | $5000 · T3 | Cooldown map-wide strike; global warning siren | `[NEW]` |
| **Superweapon 2 (Util.)** | `aegis_warp_matrix` (3×3) | `iron_shield_core` (3×3) | $2500 · T3 | Teleport strike group OR temporary armor invulnerability | `[NEW]` |

### Neutral Capturable Tech Buildings (Engineer Capture)
1. **Oil Derrick** — Lump cash bonus (`+$1000`) + steady passive credit trickle (`+20 cr/s`).
2. **Tech Hospital** — Passively heals all owned infantry across the map.
3. **Tech Radar Outpost** — Grants large permanent vision circle + reveals stealth nearby.
4. **Tech Machine Shop** — Passively self-repairs all owned vehicles slowly.
5. **Tech Airfield / Outpost** — Drops periodic paratrooper / reinforcement squad or unlocks forward landing pad.

---

## 4. Complete Military Unit Classification

### 4.1 Infantry (Trained at Barracks)
| Role | Aegis Alliance | Iron Pact | Cost | Strengths / Counters | Status |
| :--- | :--- | :--- | :---: | :--- | :---: |
| **Basic Rifle** | `aegis_striker` | `iron_conscript` | $150–200 | Cheap garrison/meatshield; strong vs infantry, weak vs armor/crush | `[EXISTS]` |
| **Anti-Tank (AT)** | `aegis_lancer` | `iron_tankbuster` | $300 | Shoulder rail/RPG vs tanks & buildings; prone resistant | `[NEW]` |
| **Anti-Air (AA)** | `aegis_skyguard` | `iron_flak_trooper` | $300–350 | Stinger/flak vs aircraft + light armor; protects columns | `[NEW]` |
| **Engineer** | `aegis_engineer` | `iron_sapper` | $500 | Captures neutral/enemy buildings, instant-repairs friendly & bridges; zero combat | `[NEW]` |
| **Scout / Detector** | `aegis_recon_drone` (bio/hound) | `iron_warhound` | $200 | Fast; massive sight; **detects stealth/spies**; instant-kills infantry | `[NEW]` |
| **Medic / Support** | `aegis_field_medic` | `iron_incendiary` (garrison clear) | $350 | Aegis heals infantry nearby; Pact flamer clears garrisoned buildings | `[NEW]` |
| **Commando / Hero** | `aegis_spectre` (Limit 1) | `iron_juggernaut` (Limit 1) | $1200–1500 | Elite specialist: anti-infantry + C4 buildings/bridges (or heavy minigun armor) | `[NEW]` |

### 4.2 Vehicles, Tanks, Artillery & Support (Built at War Factory)
| Role | Aegis Alliance | Iron Pact | Cost | Armor | Strengths / Counters | Status |
| :--- | :--- | :--- | :---: | :---: | :--- | :---: |
| **Harvester** | `aegis_harvester` | `iron_siege_harvester` | $1400 | Heavy | Gathers Ore/Gems; Pact version mounts self-defense autocannon | Aegis `[EXISTS]`, Pact `[NEW]` |
| **Scout / Fast Raider** | `aegis_lynx` (Buggy) | `iron_jackal` (Trike) | $450–500 | **Light** | Very fast flanker, harvester raider, reveals fog, detects stealth | `[NEW]` |
| **Light AA / IFV** | `aegis_ifv` (Modular) | `iron_flak_track` (Transport) | $600 | **Light** | Fast anti-air + carries infantry (Aegis adapts turret to passenger!) | `[NEW]` |
| **Armored Transport** | `aegis_apc` (Amphibious) | `iron_btr` (Amphibious) | $650 | Medium | Carries 5 infantry across rivers/shores; fires ports | `[NEW]` |
| **Main Battle Tank** | `aegis_vanguard` | `iron_brawler` | $850–950 | Heavy | Core frontline armor; crush-capable; independent hull/turret! | `[REWORK]` |
| **Heavy / Apex Tank** | `aegis_prism_tank` | `iron_titan_tank` | $1200–1750 | Light/Heavy | Aegis: long-range refracting beam vs buildings/swarms. Pact: twin cannon + AA + self-repair | `[NEW]` |
| **Artillery / Siege** | `aegis_mortar_carrier` | `iron_v4_rocket` | $900–1100 | Light | **Parabolic arc / long-range siege** (`min_range`), demolishes defenses; weak vs flankers | `[NEW]` |
| **Special Vehicle** | `aegis_mirage_tank` | `iron_emp_crawler` | $1000–1100 | Light/Med | Mirage disguises as terrain prop for ambushes; EMP disables tanks/power temporarily | `[NEW]` |
| **MCV** | `aegis_mcv` | `iron_mcv` | $3000 | Heavy | Unpacks into new Construction Yard for continental expansion | `[NEW]` |

### 4.3 Aircraft & Helicopters (Built at Airbase / Helipad)
| Role | Aegis Alliance | Iron Pact | Cost | Air Behavior & Counters | Status |
| :--- | :--- | :--- | :---: | :--- | :---: |
| **Strike Jet** | `aegis_falcon` | `iron_mig_striker` | $1200 | Fast fixed-wing sortie (limited ammo, lands to rearm); surgical tank/def strike | `[NEW]` |
| **Attack Helicopter** | `aegis_valkyrie` | `iron_hind_gunship` | $1100 | Hovering gunship; strafes tanks/harvesters; countered by AA infantry/flak | `[NEW]` |
| **Heavy Bomber / Airship** | `aegis_stratobomber` | `iron_leviathan_dirigible` | $2000 | Slow juggernaut carpet-bombing bases; must be intercepted by AA/fighters | `[NEW]` |
| **Transport Chopper** | `aegis_carryall` | `iron_drop_rotor` | $800 | Carries 5 infantry or 1 light vehicle across oceans & cliffs! | `[NEW]` |

### 4.4 Naval Units (Built at Shipyard — `water_depth ≥ 2`)
| Role | Aegis Alliance | Iron Pact | Cost | Naval Role & Counters | Status |
| :--- | :--- | :--- | :---: | :--- | :---: |
| **Fast Gunboat / Scout** | `aegis_corvette` | `iron_patrol_boat` | $600 | Anti-infantry/anti-sub scout; cheap sea map control | `[NEW]` |
| **Destroyer / Frigate** | `aegis_destroyer` | `iron_ironclad_cruiser` | $1000 | Anti-ship cannon + **depth-charge sonar vs submarines** | `[NEW]` |
| **AA Cruiser** | `aegis_aegis_cruiser` | `iron_flak_barge` | $1200 | Heavy long-range fleet air defense (hard-counters air raids) | `[NEW]` |
| **Siege Capital Ship** | `aegis_carrier` (launches drones!) | `iron_dreadnought` (salvo missiles!) | $2000 | Long-range shore bombardment; kills coastal defenses & HQs; weak vs subs | `[NEW]` |
| **Stealth Submarine** | `aegis_phantom_sub` | `iron_kraken_sub` | $1000–1200 | **Submerged stealth** firing **torpedoes**; invisible without sonar/destroyers | `[NEW]` |
| **Amphibious Landing** | `aegis_hover_lander` | `iron_assault_barge` | $900 | Crosses ocean & beach (`water_depth 0–3`), transports 5 units/tanks for D-Day landings | `[NEW]` |

---

## 5. Complete Armor & Warhead Matrix Expansion

Current `weapons.json` has **5 armors** (`light_armor` unused!) and **4 warheads**. Expand to **11 armors × 11 warheads**:
- **Armors:** `infantry_unarmored`, `infantry_flak`, `infantry_heavy`, `light_armor`, `medium_armor`, `heavy_armor`, `building_steel`, `defense_concrete`, `wall`, `aircraft`, `naval_hull`, `submarine` (plus `bridge` treated as `defense_concrete`).
- **Warheads:** `small_arms`, `armor_piercing`, `high_explosive`, `flak_aa`, `rail_precision`, `arc_electric`, `incendiary_fire`, `emp_disable`, `torpedo`, `siege_rocket`, `superweapon`.
- **New `weapons.json` schema fields:** `target_layers` (`["ground"]`, `["air"]`, `["naval", "sub"]`), `projectile_behavior` (`linear`, `arc`, `homing`, `beam`, `chain_beam`, `torpedo`, `flak_burst`), `min_range`, `fire_on_move`, `status_effect` (`burn`, `emp`, `slow`, `radiation`, `heal`), `friendly_fire`, `spread`.

---

## 6. Explicit Balance Guardrails
1. **No universal unit:** Every apex unit has a clear hard/soft counter (e.g., Titan Tanks fear Air/Artillery/EMP; Dreadnoughts fear Submarines/Jets; Airships fear AA Cruisers/Flak).
2. **Harvesters protected economically:** First Refinery always includes free Harvester; losing harvesters hurts tempo without instantly bricking matches thanks to backup ore/silos/derricks.
3. **Mobile match pacing target:** Standard `128×128` 1v1 skirmish = **12–22 minutes**; Epic `192×192`/`256×256` theater = **25–45 minutes** (with mid-match save/resume!).
4. **Tech clarity:** Every unit & building displays concise 1-line role badge (`Anti-Armor`, `Anti-Air`, `Siege`, `Stealth`) and cost/power/prereq hint directly in the sidebar.
