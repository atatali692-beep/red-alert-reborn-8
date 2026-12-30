#!/usr/bin/env python3
"""
RED ALERT REBORN — Stage 18 EVA Voice Generator & OGG Encoder (Free / Offline).

Generates the 11 English female military-announcer EVA voice cues using the
free, open-source Piper TTS engine and the Public Domain `en_GB-cori-high`
voice model (LibriVox recordings by Cori Samuel), applies subtle broadcast
presence EQ & deterministic RMS/peak normalization via `ffmpeg` + stdlib DSP,
and encodes compact mono Ogg Vorbis (`.ogg`) files into `assets/audio/eva/`.

Does NOT touch or regenerate the 13 SFX or 3 music stem files.

Requirements (local generation only; not bundled in the Godot game):
  - `piper` binary + `en_GB-cori-high.onnx` & `.onnx.json`
    (https://github.com/rhasspy/piper / https://huggingface.co/rhasspy/piper-voices)
  - `ffmpeg` built with `libvorbis`
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import re
import struct
import subprocess
import tempfile
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CATALOG_PATH = ROOT / "data" / "audio" / "audio_catalog.json"
EVA_DIR = ROOT / "assets" / "audio" / "eva"

SAMPLE_RATE = 22050
LENGTH_SCALE = 1.02
NOISE_SCALE = 0.45
NOISE_W = 0.40
SENTENCE_SILENCE = 0.08
TARGET_RMS_DB = -15.5
PEAK_CEILING_DB = -1.5
OGG_QUALITY = "4"


def normalize_wav(
    in_wav: Path,
    out_wav: Path,
    target_rms_db: float = TARGET_RMS_DB,
    peak_ceiling_db: float = PEAK_CEILING_DB,
) -> None:
    with wave.open(str(in_wav), "rb") as wf:
        params = wf.getparams()
        raw = wf.readframes(params.nframes)
    samples = [s / 32768.0 for (s,) in struct.iter_unpack("<h", raw)]
    if not samples:
        raise ValueError(f"Empty WAV: {in_wav}")

    active = [s for s in samples if abs(s) > 0.008]
    ref = active if len(active) > 100 else samples
    rms = math.sqrt(sum(s * s for s in ref) / len(ref))
    target_rms = 10.0 ** (target_rms_db / 20.0)
    peak_ceil = 10.0 ** (peak_ceiling_db / 20.0)
    gain = target_rms / max(rms, 1e-6)

    knee = peak_ceil * 0.72
    headroom = peak_ceil - knee
    out: list[float] = []
    for s in samples:
        v = s * gain
        av = abs(v)
        if av > knee:
            v = math.copysign(
                knee + headroom * math.tanh((av - knee) / max(headroom, 1e-6)), v
            )
        out.append(max(-peak_ceil, min(peak_ceil, v)))

    sr = params.framerate
    fi = min(int(sr * 0.008), len(out) // 4)
    fo = min(int(sr * 0.024), len(out) // 4)
    for i in range(fi):
        out[i] *= i / max(1, fi)
    for i in range(fo):
        out[-(i + 1)] *= i / max(1, fo)

    with wave.open(str(out_wav), "wb") as wf:
        wf.setparams(params)
        buf = bytearray(len(out) * 2)
        for i, v in enumerate(out):
            struct.pack_into(
                "<h", buf, i * 2, int(max(-32767, min(32767, round(v * 32767.0))))
            )
        wf.writeframes(bytes(buf))


def generate_all(piper_bin: Path, model_path: Path) -> None:
    catalog = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
    eva_entries = catalog.get("eva", {})
    EVA_DIR.mkdir(parents=True, exist_ok=True)

    af = (
        "silenceremove=start_periods=1:start_threshold=-40dB:start_silence=0.02,"
        "areverse,silenceremove=start_periods=1:start_threshold=-40dB:start_silence=0.05,areverse,"
        "highpass=f=120,lowpass=f=9500,"
        "equalizer=f=2600:t=q:w=1.3:g=2.2,"
        "acompressor=threshold=-20dB:ratio=3.5:attack=6:release=110:makeup=1dB"
    )

    with tempfile.TemporaryDirectory(prefix="rar_eva_") as tmp:
        tmp_dir = Path(tmp)
        for key, meta in eva_entries.items():
            text = meta["caption"]
            raw_wav = tmp_dir / f"{key}_raw.wav"
            flt_wav = tmp_dir / f"{key}_flt.wav"
            nrm_wav = tmp_dir / f"{key}_nrm.wav"
            ogg_path = EVA_DIR / f"{key}.ogg"

            subprocess.run(
                [
                    str(piper_bin),
                    "--model",
                    str(model_path),
                    "--output_file",
                    str(raw_wav),
                    "--length_scale",
                    str(LENGTH_SCALE),
                    "--noise_scale",
                    str(NOISE_SCALE),
                    "--noise_w",
                    str(NOISE_W),
                    "--sentence_silence",
                    str(SENTENCE_SILENCE),
                ],
                input=text.encode("utf-8"),
                check=True,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            subprocess.run(
                [
                    "ffmpeg",
                    "-y",
                    "-v",
                    "error",
                    "-i",
                    str(raw_wav),
                    "-af",
                    af,
                    "-ac",
                    "1",
                    "-ar",
                    str(SAMPLE_RATE),
                    str(flt_wav),
                ],
                check=True,
            )
            normalize_wav(flt_wav, nrm_wav)
            subprocess.run(
                [
                    "ffmpeg",
                    "-y",
                    "-v",
                    "error",
                    "-i",
                    str(nrm_wav),
                    "-c:a",
                    "libvorbis",
                    "-q:a",
                    OGG_QUALITY,
                    str(ogg_path),
                ],
                check=True,
            )
            vol = subprocess.run(
                ["ffmpeg", "-i", str(ogg_path), "-af", "volumedetect", "-f", "null", "-"],
                capture_output=True,
                text=True,
                check=False,
            ).stderr
            m = re.search(r"mean_volume:\s*([-\d.]+)\s*dB", vol)
            x = re.search(r"max_volume:\s*([-\d.]+)\s*dB", vol)
            sha = hashlib.sha256(ogg_path.read_bytes()).hexdigest()[:12]
            print(
                f"[OK] {key:24s} mean={m.group(1) if m else '?'}dB "
                f"max={x.group(1) if x else '?'}dB sha256={sha}"
            )


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate Stage 18 EVA voice OGGs via Piper TTS.")
    parser.add_argument("--piper", type=Path, required=True, help="Path to piper binary")
    parser.add_argument("--model", type=Path, required=True, help="Path to en_GB-cori-high.onnx")
    args = parser.parse_args()
    generate_all(args.piper, args.model)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
