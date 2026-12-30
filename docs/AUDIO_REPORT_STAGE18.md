# RED ALERT REBORN — Stage 18 Audio Audit & Asset Report

**Date:** `2026-12-29`  
**Project Version:** `0.18.0-stage18`  
**Catalog:** `RED_ALERT_REBORN/data/audio/audio_catalog.json`  
**Bus Layout:** `RED_ALERT_REBORN/default_bus_layout.tres` (`Master`, `Music`, `SFX` w/ `AudioEffectLimiter`, `Voice`)  
**Generator Scripts:** `RED_ALERT_REBORN/tools/generate_audio_assets.py` (13 SFX + 3 Music, unchanged) & `RED_ALERT_REBORN/tools/generate_eva_voices.py` (11 EVA voice cues via free open-source Piper TTS `en_GB-cori-high` + `ffmpeg` `libvorbis`)  
**Stage 18 Status:** **ASSETS COMPLETE (27/27 OGG) / STATIC-VERIFIED** — **13/13 SFX OGGs + 3/3 Music Stem OGGs (unchanged) + 11/11 EVA Voice OGGs present and verified**. Pending Godot 4.8 runtime execution of `run_stage18_tests.gd`, `gdlint`, and real speaker/Android playback test. **Stage 19 NOT started.**

---

## 1. Summary & Android Budget Check

| Category | Required | Present (Real OGG) | Missing | Total Size |
| :--- | :---: | :---: | :---: | :---: |
| **SFX (`sfx/`)** | 13 | **13** | 0 | `95.8 KB` (`0.094 MB`) |
| **Music Stems (`music/`)** | 3 | **3** | 0 | `470.3 KB` (`0.459 MB`) |
| **EVA Voice Announcements (`eva/`)** | 11 | **11** | **0** | `122.8 KB` (`0.120 MB`) |
| **Total** | **27** | **27** | **0** | **`689.0 KB` (`0.673 MB`)** |

- **Target Android OGG Budget:** `12.0 MB`
- **Actual Usage:** `0.673 MB` (**`5.6%`** of budget; **`~11.33 MB`** headroom remaining).
- **Audio Quality & Integrity Checks:** All 27 `.ogg` files passed `OggS` magic-byte check, `ffprobe` Vorbis stream verification, `ffmpeg volumedetect` non-silence/non-clipping check, `silencedetect` check on all 11 EVA clips (`0` internal silences `>0.25s`), and `validate_assets.py` SHA-256 verification across all 39 registered project assets. The 16 pre-existing SFX and music files were **not** regenerated and retain their exact original SHA-256 hashes. Zero Red Alert copyrighted audio was copied; zero silent or dummy placeholder files were created.

---

## 2. Present SFX Assets (13 / 13)

**Source:** Original procedural DSP synthesis via `RED_ALERT_REBORN/tools/generate_audio_assets.py` + `ffmpeg` (`libvorbis -q:a 3`).  
**License:** `Original Project Work — CC-BY-4.0 / Project Owner Owned` (safe for commercial use).

| Key | Path (`res://`) | Duration | Size | Codec / SR / Ch | Mean / Max dB | SHA-256 (prefix) | Status |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :--- |
| `ui_click` | `res://assets/audio/sfx/ui_click.ogg` | `0.08s` | `4.0 KB` | `vorbis / 44100 Hz / 1ch` | `-22.1 / -2.9 dB` | `984aa23e4506` | `present_original_synthesized` |
| `ui_order` | `res://assets/audio/sfx/ui_order.ogg` | `0.16s` | `4.1 KB` | `vorbis / 44100 Hz / 1ch` | `-11.8 / -2.2 dB` | `c54bb8d144a4` | `present_original_synthesized` |
| `ui_error` | `res://assets/audio/sfx/ui_error.ogg` | `0.24s` | `5.7 KB` | `vorbis / 44100 Hz / 1ch` | `-16.2 / -2.9 dB` | `ad9a3604262d` | `present_original_synthesized` |
| `cannon_fire` | `res://assets/audio/sfx/cannon_fire.ogg` | `0.48s` | `7.4 KB` | `vorbis / 44100 Hz / 1ch` | `-17.6 / -0.6 dB` | `7388254755d3` | `present_original_synthesized` |
| `mg_burst` | `res://assets/audio/sfx/mg_burst.ogg` | `0.36s` | `6.6 KB` | `vorbis / 44100 Hz / 1ch` | `-18.5 / -1.3 dB` | `d04b84fc3e5f` | `present_original_synthesized` |
| `missile_launch` | `res://assets/audio/sfx/missile_launch.ogg` | `0.65s` | `8.9 KB` | `vorbis / 44100 Hz / 1ch` | `-16.2 / -1.3 dB` | `afaee46bbc25` | `present_original_synthesized` |
| `arc_zap` | `res://assets/audio/sfx/arc_zap.ogg` | `0.42s` | `7.1 KB` | `vorbis / 44100 Hz / 1ch` | `-14.0 / -1.3 dB` | `d9628fb41005` | `present_original_synthesized` |
| `explosion_inf` | `res://assets/audio/sfx/explosion_inf.ogg` | `0.35s` | `6.4 KB` | `vorbis / 44100 Hz / 1ch` | `-12.3 / -0.5 dB` | `c8017f13fecf` | `present_original_synthesized` |
| `explosion_veh` | `res://assets/audio/sfx/explosion_veh.ogg` | `0.85s` | `10.4 KB` | `vorbis / 44100 Hz / 1ch` | `-10.8 / 0.0 dB` | `ef488bc1856b` | `present_original_synthesized` |
| `explosion_bld` | `res://assets/audio/sfx/explosion_bld.ogg` | `1.35s` | `14.7 KB` | `vorbis / 44100 Hz / 1ch` | `-10.4 / 0.0 dB` | `b9d030eac108` | `present_original_synthesized` |
| `crush_inf` | `res://assets/audio/sfx/crush_inf.ogg` | `0.28s` | `5.9 KB` | `vorbis / 44100 Hz / 1ch` | `-15.9 / -2.1 dB` | `fd6bf64954a2` | `present_original_synthesized` |
| `build_deploy` | `res://assets/audio/sfx/build_deploy.ogg` | `0.72s` | `8.7 KB` | `vorbis / 44100 Hz / 1ch` | `-14.2 / -1.2 dB` | `335de9a279ee` | `present_original_synthesized` |
| `repair_tick` | `res://assets/audio/sfx/repair_tick.ogg` | `0.28s` | `5.9 KB` | `vorbis / 44100 Hz / 1ch` | `-20.7 / -2.4 dB` | `e9357ee18207` | `present_original_synthesized` |

---

## 3. Present Music Stem Assets (3 / 3)

**Source:** Original loopable procedural compositions via `RED_ALERT_REBORN/tools/generate_audio_assets.py` + `ffmpeg` (`libvorbis -q:a 2`).  
**License:** `Original Project Work — CC-BY-4.0 / Project Owner Owned` (safe for commercial use).

| Key | Title | Path (`res://`) | Duration | Size | Codec / SR / Ch | Mean / Max dB | SHA-256 (prefix) | Status |
| :--- | :--- | :--- | :---: | :---: | :---: | :---: | :---: | :--- |
| `menu` | Command Briefing | `res://assets/audio/music/menu.ogg` | `18.00s` | `46.0 KB` | `vorbis / 32000 Hz / 2ch` | `-13.2 / -2.1 dB` | `c267a467097c` | `present_original_synthesized` |
| `ambient` | Frontier Watch | `res://assets/audio/music/ambient.ogg` | `19.20s` | `275.3 KB` | `vorbis / 32000 Hz / 2ch` | `-16.3 / -2.0 dB` | `8aa4155aa73d` | `present_original_synthesized` |
| `combat` | Steel Horizon | `res://assets/audio/music/combat.ogg` | `16.00s` | `149.0 KB` | `vorbis / 32000 Hz / 2ch` | `-17.0 / -1.2 dB` | `e368b0e36127` | `present_original_synthesized` |

---

## 4. Present EVA Voice Assets (11 / 11)

**Status:** `present_piper_public_domain`  
**Source:** Free, offline open-source **Piper TTS** (MIT engine) with the **`en_GB-cori-high`** British English female voice model (`https://huggingface.co/rhasspy/piper-voices`, trained on public-domain LibriVox recordings by Cori Samuel), generated via `RED_ALERT_REBORN/tools/generate_eva_voices.py`. Processed with silence trim, `120 Hz` high-pass, `9.5 kHz` low-pass, `+2.2 dB @ 2.6 kHz` presence EQ, gentle broadcast compression, deterministic RMS/soft-knee peak normalization (`target -15.5 dBFS RMS`, `-1.5 dBFS` ceiling), and encoded to mono Ogg Vorbis (`22050 Hz`, `libvorbis -q:a 4`).  
**License:** `Public Domain (LibriVox / Cori Samuel via Piper TTS en_GB-cori-high)` (`commercial_use: true`, `modification_allowed: true`, `redistribution_allowed: true`).  
**Overlap Safety:** All 11 clips are **`0.72s–1.90s`** long — strictly below `AudioManager.EVA_COOLDOWN_SEC = 2.60s` (minimum **`0.70s`** headroom). `AudioManager.step()` also guards against `_voice_player.playing` so announcements never overlap or truncate each other even after frame hitches.

| Key | Caption | Priority | Path (`res://`) | Duration | Size | Codec / SR / Ch | Mean / Max dB | SHA-256 (prefix) | Status |
| :--- | :--- | :---: | :--- | :---: | :---: | :---: | :---: | :---: | :--- |
| `unit_ready` | `Unit ready.` | 2 | `res://assets/audio/eva/unit_ready.ogg` | `0.72s` | `8.2 KB` | `vorbis / 22050 Hz / 1ch` | `-16.7 / -5.5 dB` | `700a2903b25f` | `present_piper_public_domain` |
| `building_ready` | `Construction complete.` | 3 | `res://assets/audio/eva/building_ready.ogg` | `1.23s` | `11.5 KB` | `vorbis / 22050 Hz / 1ch` | `-16.9 / -4.5 dB` | `3acea641f103` | `present_piper_public_domain` |
| `building_placed` | `Structure deployed.` | 2 | `res://assets/audio/eva/building_placed.ogg` | `1.08s` | `10.5 KB` | `vorbis / 22050 Hz / 1ch` | `-17.1 / -3.2 dB` | `1d82f9236d4b` | `present_piper_public_domain` |
| `building_captured` | `Structure captured!` | 4 | `res://assets/audio/eva/building_captured.ogg` | `1.09s` | `10.6 KB` | `vorbis / 22050 Hz / 1ch` | `-17.5 / -2.9 dB` | `2cb446727fdf` | `present_piper_public_domain` |
| `base_under_attack` | `Warning: base under attack!` | 5 | `res://assets/audio/eva/base_under_attack.ogg` | `1.57s` | `13.4 KB` | `vorbis / 22050 Hz / 1ch` | `-16.4 / -4.3 dB` | `d81a36eef4d5` | `present_piper_public_domain` |
| `low_power` | `Warning: low power.` | 4 | `res://assets/audio/eva/low_power.ogg` | `1.26s` | `10.8 KB` | `vorbis / 22050 Hz / 1ch` | `-16.2 / -6.7 dB` | `26bc15b33999` | `present_piper_public_domain` |
| `insufficient_funds` | `Insufficient funds.` | 2 | `res://assets/audio/eva/insufficient_funds.ogg` | `1.33s` | `11.6 KB` | `vorbis / 22050 Hz / 1ch` | `-16.2 / -2.7 dB` | `a77540e79c31` | `present_piper_public_domain` |
| `harvester_under_attack` | `Harvester under attack!` | 4 | `res://assets/audio/eva/harvester_under_attack.ogg` | `1.26s` | `11.5 KB` | `vorbis / 22050 Hz / 1ch` | `-16.8 / -4.1 dB` | `c229bc711e49` | `present_piper_public_domain` |
| `superweapon_detected` | `Warning: superweapon detected!` | 6 | `res://assets/audio/eva/superweapon_detected.ogg` | `1.90s` | `15.4 KB` | `vorbis / 22050 Hz / 1ch` | `-16.8 / -3.4 dB` | `c7a2badc2884` | `present_piper_public_domain` |
| `victory` | `Mission accomplished.` | 6 | `res://assets/audio/eva/victory.ogg` | `1.13s` | `10.2 KB` | `vorbis / 22050 Hz / 1ch` | `-16.7 / -4.4 dB` | `a65056f158d9` | `present_piper_public_domain` |
| `defeat` | `Mission failed.` | 6 | `res://assets/audio/eva/defeat.ogg` | `0.85s` | `8.9 KB` | `vorbis / 22050 Hz / 1ch` | `-16.3 / -3.8 dB` | `a40056fc3030` | `present_piper_public_domain` |

---

## 5. Reference Audit & Test Verification

- **Production Reference Audit (`res://` across `.gd`, `.tscn`, `.tres`, `.json`):** **0 broken paths** and **0 missing EVA keys** (`catalog_eva` matches `AudioManager.EVA_CAPTIONS` 11/11).
- **AudioManager Wiring (`scripts/core/audio_manager.gd`):** Auto-loads all 27 streams from `audio_catalog.json`, tracks failed loads accurately in `_missing_eva_keys`, enforces `EVA_COOLDOWN_SEC = 2.60s` and guards against `_voice_player.playing` to prevent announcement overlap.
- **Test Note:** `RED_ALERT_REBORN/tests/run_stage11_tests.gd` intentionally invokes `audio.play_sfx("boom", 0.5)` as a synthetic key to exercise the cooldown fallback (left unchanged to preserve Stage 11 tests). `RED_ALERT_REBORN/tests/run_stage18_tests.gd` updated to assert `missing_eva_count == 0`, all 11 EVA `.ogg` files on disk, and cooldown non-overlap.
- **Gameplay Hooks Verified (`scripts/core/main.gd`):** `explosion_inf`, `explosion_veh`, `explosion_bld`, `crush_inf`, `build_deploy`, plus EVA events `base_under_attack`, `building_captured`, `building_placed`, `building_ready`, `unit_ready`.
- **Verification Scope:**
  - **Static / Container-Verified:** `validate_assets.py` (39 assets, SHA-256, license metadata, disk `5.25 MB`), `OggS` magic bytes, `ffprobe` Vorbis check, `ffmpeg volumedetect` & `silencedetect` on all 27 OGG files (16 pre-existing SFX/music untouched + 11 new EVA), `0` broken `res://` refs, Python logic simulation of `AudioManager` (priority order `superweapon_detected` → `base_under_attack` → `unit_ready`, cooldown `2.6s`, and `_voice_player.playing` non-overlap guard).
  - **Pending External Godot 4.8 Runtime:** Executing `tests/run_stage18_tests.gd` inside Godot 4.8 (after import), `gdlint`, real speaker/headset listening mix check, and physical Android audio latency testing (Godot 4.8 / `gdlint` / Android SDK are unavailable in this container).
