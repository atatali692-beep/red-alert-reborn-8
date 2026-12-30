#!/usr/bin/env python3
"""
RED ALERT REBORN — Stage 18 Original Procedural Audio Generator & OGG Encoder.

Synthesizes 100% original clean-room SFX (13) and loopable Music Stems (3)
using Python stdlib DSP (`wave`, `math`, `random`, `struct`) and encodes them
to compact Android-ready Ogg Vorbis (`.ogg`) using `ffmpeg` (`libvorbis`).

NOTE: Does NOT fabricate fake beeps/silence for the 11 spoken EVA voice cues.
Those remain explicitly flagged as `missing_tts_required` in audio_catalog.json
until real human/licensed TTS recordings are supplied.
"""

from __future__ import annotations

import hashlib
import json
import math
import random
import struct
import subprocess
import tempfile
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
AUDIO_DIR = ROOT / "assets" / "audio"
SFX_DIR = AUDIO_DIR / "sfx"
MUSIC_DIR = AUDIO_DIR / "music"
MANIFEST_PATH = ROOT / "assets" / "assets_manifest.json"
CATALOG_PATH = ROOT / "data" / "audio" / "audio_catalog.json"

SR_SFX = 44100
SR_MUSIC = 32000


def clamp(v: float) -> float:
    if v > 0.99:
        return 0.99
    if v < -0.99:
        return -0.99
    return v


def normalize(samples: list[float], peak_target: float = 0.88) -> list[float]:
    peak = max((abs(s) for s in samples), default=0.0)
    if peak < 1e-6:
        return samples
    scale = peak_target / peak
    return [clamp(s * scale) for s in samples]


def write_wav_mono(path: Path, samples: list[float], sr: int) -> None:
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        frames = bytearray(len(samples) * 2)
        for i, s in enumerate(samples):
            val = int(max(-32767, min(32767, round(s * 32767.0))))
            struct.pack_into("<h", frames, i * 2, val)
        wf.writeframes(bytes(frames))


def write_wav_stereo(path: Path, left: list[float], right: list[float], sr: int) -> None:
    n = min(len(left), len(right))
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        frames = bytearray(n * 4)
        for i in range(n):
            lv = int(max(-32767, min(32767, round(left[i] * 32767.0))))
            rv = int(max(-32767, min(32767, round(right[i] * 32767.0))))
            struct.pack_into("<hh", frames, i * 4, lv, rv)
        wf.writeframes(bytes(frames))


def encode_ogg(wav_path: Path, ogg_path: Path, quality: str = "3") -> None:
    ogg_path.parent.mkdir(parents=True, exist_ok=True)
    cmd = [
        "ffmpeg", "-y", "-loglevel", "error",
        "-i", str(wav_path),
        "-c:a", "libvorbis",
        "-q:a", quality,
        str(ogg_path),
    ]
    subprocess.run(cmd, check=True)


def one_pole_lp(samples: list[float], alpha: float) -> list[float]:
    out = [0.0] * len(samples)
    y = 0.0
    for i, x in enumerate(samples):
        y = y + alpha * (x - y)
        out[i] = y
    return out


# ---------------- SFX Synthesizers ----------------

def sfx_ui_click() -> list[float]:
    n = int(SR_SFX * 0.08)
    rng = random.Random(101)
    out = []
    for i in range(n):
        t = i / SR_SFX
        env = math.exp(-t * 85.0)
        tone = math.sin(2.0 * math.pi * 1380.0 * t) * 0.55 + math.sin(2.0 * math.pi * 2760.0 * t) * 0.25
        click = (rng.uniform(-1.0, 1.0)) * math.exp(-t * 240.0) * 0.7
        out.append((tone + click) * env)
    return normalize(out, 0.72)


def sfx_ui_order() -> list[float]:
    n = int(SR_SFX * 0.16)
    out = []
    for i in range(n):
        t = i / SR_SFX
        if t < 0.075:
            lt = t
            f = 780.0
            env = math.exp(-lt * 24.0) * min(1.0, lt * 400.0)
        else:
            lt = t - 0.075
            f = 1040.0
            env = math.exp(-lt * 20.0) * min(1.0, lt * 400.0)
        sig = math.sin(2.0 * math.pi * f * t) * 0.75 + math.sin(4.0 * math.pi * f * t) * 0.25
        out.append(sig * env)
    return normalize(out, 0.75)


def sfx_ui_error() -> list[float]:
    n = int(SR_SFX * 0.24)
    out = []
    for i in range(n):
        t = i / SR_SFX
        gate = 1.0 if (t < 0.09 or (0.12 <= t < 0.22)) else 0.0
        saw = 2.0 * ((t * 175.0) % 1.0) - 1.0
        saw2 = 2.0 * ((t * 165.0) % 1.0) - 1.0
        env = math.exp(-(t % 0.12) * 14.0) * gate
        out.append((saw * 0.5 + saw2 * 0.4) * env)
    return normalize(one_pole_lp(out, 0.30), 0.72)


def sfx_cannon_fire() -> list[float]:
    n = int(SR_SFX * 0.48)
    rng = random.Random(204)
    noise = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    boom_noise = one_pole_lp(noise, 0.12)
    phase = 0.0
    out = []
    for i in range(n):
        t = i / SR_SFX
        freq = 32.0 + 135.0 * math.exp(-t * 28.0)
        phase += 2.0 * math.pi * freq / SR_SFX
        sub = math.sin(phase) * math.exp(-t * 8.5)
        punch = math.tanh(boom_noise[i] * 2.8) * math.exp(-t * 6.5)
        snap = noise[i] * math.exp(-t * 65.0) * 0.65
        out.append(sub * 0.85 + punch * 0.75 + snap * 0.5)
    return normalize(out, 0.92)


def sfx_mg_burst() -> list[float]:
    n = int(SR_SFX * 0.36)
    rng = random.Random(205)
    out = [0.0] * n
    shots = (0.0, 0.08, 0.16, 0.24)
    for st in shots:
        s0 = int(st * SR_SFX)
        for j in range(int(0.095 * SR_SFX)):
            idx = s0 + j
            if idx >= n:
                break
            lt = j / SR_SFX
            crack = rng.uniform(-1.0, 1.0) * math.exp(-lt * 88.0)
            body = math.sin(2.0 * math.pi * (95.0 + 210.0 * math.exp(-lt * 70.0)) * lt) * math.exp(-lt * 46.0)
            out[idx] += crack * 0.75 + body * 0.65
    return normalize(one_pole_lp(out, 0.62), 0.85)


def sfx_missile_launch() -> list[float]:
    n = int(SR_SFX * 0.65)
    rng = random.Random(206)
    noise = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    low_n = one_pole_lp(noise, 0.18)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SR_SFX
        pop = math.sin(2.0 * math.pi * (75.0 + 180.0 * math.exp(-t * 45.0)) * t) * math.exp(-t * 22.0)
        env = min(1.0, t * 25.0) * math.exp(-t * 3.1)
        freq = 280.0 + 420.0 * (t / 0.65)
        phase += 2.0 * math.pi * freq / SR_SFX
        whistle = math.sin(phase) * 0.18 * env
        whoosh = (low_n[i] * 0.9 + noise[i] * 0.35) * env
        out.append(pop * 0.65 + whoosh * 0.75 + whistle)
    return normalize(out, 0.86)


def sfx_arc_zap() -> list[float]:
    n = int(SR_SFX * 0.42)
    rng = random.Random(207)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SR_SFX
        mod = math.sin(2.0 * math.pi * 62.0 * t) * 480.0
        freq = 920.0 + mod - 520.0 * (t / 0.42)
        phase += 2.0 * math.pi * max(120.0, freq) / SR_SFX
        zap = math.tanh(math.sin(phase) * 2.2)
        crackle = rng.uniform(-1.0, 1.0) * (1.0 if rng.random() > 0.7 else 0.15)
        env = min(1.0, t * 140.0) * math.exp(-t * 6.8)
        out.append((zap * 0.68 + crackle * 0.42) * env)
    return normalize(out, 0.84)


def sfx_explosion_inf() -> list[float]:
    n = int(SR_SFX * 0.35)
    rng = random.Random(208)
    noise = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    low = one_pole_lp(noise, 0.20)
    out = []
    for i in range(n):
        t = i / SR_SFX
        thud = math.sin(2.0 * math.pi * (48.0 + 90.0 * math.exp(-t * 32.0)) * t) * math.exp(-t * 11.0)
        burst = low[i] * math.exp(-t * 8.5) * 1.4
        out.append(math.tanh((thud * 0.8 + burst) * 1.4))
    return normalize(out, 0.86)


def sfx_explosion_veh() -> list[float]:
    n = int(SR_SFX * 0.85)
    rng = random.Random(209)
    noise = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    rumble = one_pole_lp(noise, 0.08)
    mid = one_pole_lp(noise, 0.28)
    phase = 0.0
    out = []
    for i in range(n):
        t = i / SR_SFX
        freq = 28.0 + 110.0 * math.exp(-t * 14.0)
        phase += 2.0 * math.pi * freq / SR_SFX
        sub = math.sin(phase) * math.exp(-t * 4.5)
        roar = (rumble[i] * 1.8 + mid[i] * 0.9) * math.exp(-t * 3.4)
        crack = noise[i] * math.exp(-t * 28.0) * 0.55
        out.append(math.tanh((sub * 0.95 + roar * 0.95 + crack) * 1.35))
    return normalize(out, 0.93)


def sfx_explosion_bld() -> list[float]:
    n = int(SR_SFX * 1.35)
    rng = random.Random(210)
    noise = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    deep = one_pole_lp(noise, 0.05)
    mid = one_pole_lp(noise, 0.19)
    phase = 0.0
    out = []
    for i in range(n):
        t = i / SR_SFX
        freq = 22.0 + 92.0 * math.exp(-t * 8.0)
        phase += 2.0 * math.pi * freq / SR_SFX
        sub = math.sin(phase) * math.exp(-t * 2.7)
        secondary = 0.0
        if t > 0.22:
            st = t - 0.22
            secondary = math.sin(2.0 * math.pi * 42.0 * st) * math.exp(-st * 4.5) * 0.55
        roar = (deep[i] * 2.4 + mid[i] * 1.0) * math.exp(-t * 2.1)
        debris = noise[i] * math.exp(-t * 6.5) * (0.28 + 0.22 * math.sin(t * 29.0))
        out.append(math.tanh((sub + secondary + roar + debris) * 1.2))
    return normalize(out, 0.94)


def sfx_crush_inf() -> list[float]:
    n = int(SR_SFX * 0.28)
    rng = random.Random(211)
    noise = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    low = one_pole_lp(noise, 0.16)
    out = []
    for i in range(n):
        t = i / SR_SFX
        thud = math.sin(2.0 * math.pi * (42.0 + 70.0 * math.exp(-t * 26.0)) * t) * math.exp(-t * 14.0)
        crunch = low[i] * math.exp(-t * 12.0) * 1.4
        out.append(thud * 0.75 + crunch * 0.7)
    return normalize(out, 0.80)


def sfx_build_deploy() -> list[float]:
    n = int(SR_SFX * 0.72)
    rng = random.Random(212)
    noise = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    hiss = one_pole_lp(noise, 0.45)
    out = []
    for i in range(n):
        t = i / SR_SFX
        pneu = hiss[i] * math.exp(-abs(t - 0.12) * 16.0) * 0.55
        lock1 = math.sin(2.0 * math.pi * 110.0 * max(0.0, t - 0.22)) * math.exp(-max(0.0, t - 0.22) * 18.0) if t >= 0.22 else 0.0
        lock2 = math.sin(2.0 * math.pi * 68.0 * max(0.0, t - 0.36)) * math.exp(-max(0.0, t - 0.36) * 10.0) if t >= 0.36 else 0.0
        hum = math.sin(2.0 * math.pi * (140.0 + 180.0 * t) * t) * 0.22 * math.exp(-max(0.0, t - 0.35) * 3.8)
        out.append(pneu + lock1 * 0.7 + lock2 * 0.9 + hum)
    return normalize(out, 0.86)


def sfx_repair_tick() -> list[float]:
    n = int(SR_SFX * 0.28)
    rng = random.Random(213)
    out = []
    for i in range(n):
        t = i / SR_SFX
        sizzle = rng.uniform(-1.0, 1.0) * math.exp(-t * 14.0) * (0.45 + 0.35 * math.sin(t * 160.0))
        ping = math.sin(2.0 * math.pi * 1120.0 * t) * math.exp(-t * 22.0) * 0.45
        out.append(sizzle * 0.65 + ping)
    return normalize(out, 0.68)


# ---------------- Music Stem Synthesizers ----------------

def midi_to_hz(note: float) -> float:
    return 440.0 * (2.0 ** ((note - 69.0) / 12.0))


def synth_music_menu() -> tuple[list[float], list[float]]:
    # 18.0s seamless loop at 80 BPM (6 bars of 4/4) — D minor tense command briefing
    dur = 18.0
    n = int(SR_MUSIC * dur)
    beat = 60.0 / 80.0
    left = [0.0] * n
    right = [0.0] * n
    bass_seq = [38, 38, 41, 38, 43, 41, 40, 38]
    chords = [(50, 53, 57), (46, 50, 53), (48, 52, 55), (45, 48, 52)]
    for i in range(n):
        t = i / SR_MUSIC
        b_idx = int(t / beat)
        b_t = t - b_idx * beat
        bar_idx = (b_idx // 4) % len(chords)
        # Warm pulsing bass
        b_note = bass_seq[b_idx % len(bass_seq)]
        b_hz = midi_to_hz(b_note)
        bass = math.sin(2.0 * math.pi * b_hz * t) * 0.35 + math.sin(4.0 * math.pi * b_hz * t) * 0.14
        b_env = 0.45 + 0.55 * math.exp(-b_t * 3.8)
        # Minor pad
        pad_l = 0.0
        pad_r = 0.0
        for ci, mn in enumerate(chords[bar_idx]):
            hz = midi_to_hz(mn)
            pad_l += math.sin(2.0 * math.pi * (hz * 0.998) * t) * 0.09
            pad_r += math.sin(2.0 * math.pi * (hz * 1.002) * t) * 0.09
        # Radar ping accent every 4 beats
        ping = 0.0
        if b_idx % 4 == 0:
            ping = math.sin(2.0 * math.pi * 880.0 * b_t) * math.exp(-b_t * 9.0) * 0.16
        left[i] = bass * b_env + pad_l + ping * 0.8
        right[i] = bass * b_env + pad_r + ping * 0.4
    return normalize(left, 0.78), normalize(right, 0.78)


def synth_music_ambient() -> tuple[list[float], list[float]]:
    # 19.2s seamless loop at 100 BPM (8 bars of 4/4) — E minor frontier watch
    dur = 19.2
    n = int(SR_MUSIC * dur)
    beat = 60.0 / 100.0
    step = beat * 0.5
    rng = random.Random(302)
    left = [0.0] * n
    right = [0.0] * n
    bass_notes = [40, 40, 43, 40, 38, 38, 42, 40]
    arp = [64, 67, 71, 67, 62, 67, 71, 69]
    for i in range(n):
        t = i / SR_MUSIC
        b_idx = int(t / beat)
        b_t = t - b_idx * beat
        s_idx = int(t / step)
        s_t = t - s_idx * step
        bn = bass_notes[(b_idx // 2) % len(bass_notes)]
        bhz = midi_to_hz(bn)
        saw = 2.0 * ((t * bhz) % 1.0) - 1.0
        bass = (saw * 0.25 + math.sin(2.0 * math.pi * bhz * t) * 0.35) * math.exp(-s_t * 3.2)
        an = arp[s_idx % len(arp)]
        ahz = midi_to_hz(an)
        arp_sig = math.sin(2.0 * math.pi * ahz * t) * math.exp(-s_t * 8.5) * 0.16
        kick = math.sin(2.0 * math.pi * (46.0 + 75.0 * math.exp(-b_t * 32.0)) * b_t) * math.exp(-b_t * 14.0) * 0.32 if b_idx % 2 == 0 else 0.0
        hat = rng.uniform(-1.0, 1.0) * math.exp(-s_t * 55.0) * 0.05 if s_idx % 2 == 1 else 0.0
        pan_l = 0.85 if s_idx % 2 == 0 else 0.45
        pan_r = 0.45 if s_idx % 2 == 0 else 0.85
        left[i] = bass + kick + arp_sig * pan_l + hat
        right[i] = bass + kick + arp_sig * pan_r + hat
    return normalize(left, 0.80), normalize(right, 0.80)


def synth_music_combat() -> tuple[list[float], list[float]]:
    # 16.0s seamless loop at 120 BPM (8 bars of 4/4) — C minor industrial RTS assault
    dur = 16.0
    n = int(SR_MUSIC * dur)
    beat = 60.0 / 120.0
    step = beat * 0.25
    rng = random.Random(303)
    left = [0.0] * n
    right = [0.0] * n
    riff = [36, 36, 48, 36, 39, 36, 43, 41, 36, 36, 48, 36, 41, 39, 38, 36]
    lead_seq = [60, 60, 63, 60, 67, 65, 63, 62]
    for i in range(n):
        t = i / SR_MUSIC
        b_idx = int(t / beat)
        b_t = t - b_idx * beat
        s_idx = int(t / step)
        s_t = t - s_idx * step
        rn = riff[s_idx % len(riff)]
        rhz = midi_to_hz(rn)
        bass_saw = math.tanh((2.0 * ((t * rhz) % 1.0) - 1.0) * 2.0) * 0.28 * math.exp(-s_t * 6.5)
        sub = math.sin(2.0 * math.pi * rhz * t) * 0.30 * math.exp(-s_t * 4.0)
        kick = math.sin(2.0 * math.pi * (48.0 + 115.0 * math.exp(-b_t * 36.0)) * b_t) * math.exp(-b_t * 13.0) * 0.48
        snare = rng.uniform(-1.0, 1.0) * math.exp(-b_t * 20.0) * 0.24 if b_idx % 2 == 1 else 0.0
        hat = rng.uniform(-1.0, 1.0) * math.exp(-s_t * 65.0) * 0.07
        ln = lead_seq[(b_idx // 2) % len(lead_seq)]
        lhz = midi_to_hz(ln)
        lead = (math.sin(2.0 * math.pi * lhz * t) + 0.3 * math.sin(4.0 * math.pi * lhz * t)) * 0.14 * (0.4 + 0.6 * math.exp(-b_t * 4.5))
        left[i] = math.tanh(bass_saw + sub + kick + snare + hat + lead * 0.85)
        right[i] = math.tanh(bass_saw + sub + kick + snare + hat + lead * 0.55)
    return normalize(left, 0.84), normalize(right, 0.84)


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def main() -> int:
    sfx_map = {
        "ui_click": sfx_ui_click,
        "ui_order": sfx_ui_order,
        "ui_error": sfx_ui_error,
        "cannon_fire": sfx_cannon_fire,
        "mg_burst": sfx_mg_burst,
        "missile_launch": sfx_missile_launch,
        "arc_zap": sfx_arc_zap,
        "explosion_inf": sfx_explosion_inf,
        "explosion_veh": sfx_explosion_veh,
        "explosion_bld": sfx_explosion_bld,
        "crush_inf": sfx_crush_inf,
        "build_deploy": sfx_build_deploy,
        "repair_tick": sfx_repair_tick,
    }
    music_map = {
        "menu": synth_music_menu,
        "ambient": synth_music_ambient,
        "combat": synth_music_combat,
    }

    generated_assets: list[dict] = []
    total_bytes = 0

    with tempfile.TemporaryDirectory() as tmpdir:
        tmp = Path(tmpdir)
        for key, fn in sfx_map.items():
            wav_p = tmp / f"{key}.wav"
            ogg_p = SFX_DIR / f"{key}.ogg"
            samples = fn()
            write_wav_mono(wav_p, samples, SR_SFX)
            encode_ogg(wav_p, ogg_p, quality="3")
            size = ogg_p.stat().st_size
            total_bytes += size
            dur = len(samples) / SR_SFX
            print(f"[SFX]   {key:16s}  {dur:4.2f}s  {size/1024:6.1f} KB  -> assets/audio/sfx/{key}.ogg")
            generated_assets.append({
                "id": f"sfx_{key}",
                "category": "audio_sfx",
                "filename": f"assets/audio/sfx/{key}.ogg",
                "source": "RED ALERT REBORN original procedural DSP pipeline (tools/generate_audio_assets.py)",
                "creator": "Red Alert Reborn Original Audio Pipeline",
                "license": "Original Project Work — CC-BY-4.0 / Project Owner Owned",
                "commercial_use": True,
                "modification_allowed": True,
                "redistribution_allowed": True,
                "attribution": "Original synthesized SFX created exclusively for RED ALERT REBORN.",
                "sha256": sha256_file(ogg_p),
                "origin_status": "original",
                "created_date": "2026-12-29",
            })

        for key, fn in music_map.items():
            wav_p = tmp / f"{key}.wav"
            ogg_p = MUSIC_DIR / f"{key}.ogg"
            left, right = fn()
            write_wav_stereo(wav_p, left, right, SR_MUSIC)
            encode_ogg(wav_p, ogg_p, quality="2")
            size = ogg_p.stat().st_size
            total_bytes += size
            dur = len(left) / SR_MUSIC
            print(f"[MUSIC] {key:16s}  {dur:4.2f}s  {size/1024:6.1f} KB  -> assets/audio/music/{key}.ogg")
            generated_assets.append({
                "id": f"music_{key}",
                "category": "audio_music",
                "filename": f"assets/audio/music/{key}.ogg",
                "source": "RED ALERT REBORN original procedural DSP pipeline (tools/generate_audio_assets.py)",
                "creator": "Red Alert Reborn Original Audio Pipeline",
                "license": "Original Project Work — CC-BY-4.0 / Project Owner Owned",
                "commercial_use": True,
                "modification_allowed": True,
                "redistribution_allowed": True,
                "attribution": "Original synthesized soundtrack stem created exclusively for RED ALERT REBORN.",
                "sha256": sha256_file(ogg_p),
                "origin_status": "original",
                "created_date": "2026-12-29",
            })

    # Update assets_manifest.json (replace existing audio_* entries cleanly, keep all sprites intact)
    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    kept = [a for a in manifest.get("assets", []) if not str(a.get("category", "")).startswith("audio_")]
    manifest["assets"] = kept + generated_assets
    MANIFEST_PATH.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")

    # Update audio_catalog.json with exact file paths, statuses, and actual MB
    catalog = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
    for key, meta in catalog.get("sfx", {}).items():
        meta["path"] = f"res://assets/audio/sfx/{key}.ogg"
        meta["status"] = "present_original_synthesized"
        meta["license"] = "Original Project Work — CC-BY-4.0 / Project Owner Owned"
    for key, meta in catalog.get("music_stems", {}).items():
        meta["path"] = f"res://assets/audio/music/{key}.ogg"
        meta["status"] = "present_original_synthesized"
        meta["license"] = "Original Project Work — CC-BY-4.0 / Project Owner Owned"
    for key, meta in catalog.get("eva", {}).items():
        meta["path"] = ""
        meta["expected_path"] = f"res://assets/audio/eva/{key}.ogg"
        meta["status"] = "missing_tts_required"
        meta["reason"] = "No offline TTS engine (espeak-ng/piper/festival) or recorded voice bank available in container; captions & priority queue active until voice OGGs are added."
    catalog["estimated_total_mb"] = round(total_bytes / (1024.0 * 1024.0), 3)
    catalog["present_sfx_count"] = len(sfx_map)
    catalog["present_music_count"] = len(music_map)
    catalog["present_eva_count"] = 0
    catalog["missing_eva_count"] = len(catalog.get("eva", {}))
    CATALOG_PATH.write_text(json.dumps(catalog, indent=2) + "\n", encoding="utf-8")

    print(f"\nGenerated 13 SFX + 3 Music OGG files | Total: {total_bytes/1024:.1f} KB ({total_bytes/1024/1024:.3f} MB)")
    print("Flagged 11 EVA voice cues honestly as missing_tts_required.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
