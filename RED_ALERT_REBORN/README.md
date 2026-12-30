# Red Alert Reborn — Godot 4.8 Stable (`0.23.0-stage23`)

Modern HD 2D Isometric RTS inspired by classic real-time strategy gameplay, built with **original IP** (**Aegis Alliance** vs **Iron Pact**), **Godot Engine 4.8 Stable**, **GDScript**, and the **Compatibility Renderer (OpenGL ES 3.0)** targeting Android 9+ (API 28+, ARM64 `arm64-v8a`, landscape-locked).

## Current Catalog (`0.23.0-stage23` + P0/P1/P2 Stabilization)
- **48 Units** (`24` Aegis + `24` Iron Pact: ground, naval/sub/amphibious, aircraft/helicopters)
- **42 Buildings** (`19` Aegis + `19` Iron Pact + `4` neutral)
- **41 Weapons** / **14 Warheads** (`14×9` warhead-vs-armor matrix)
- **6 Maps** (`frontier_crossing`, `twin_canyons`, `delta_bastion`, `crescent_delta_128`, `stormwake_theater_192`, `iron_strait_192`)
- **27 Ogg Vorbis Audio Assets** (`13` SFX + `3` music stems + `11` EVA cues)

## Run Locally (Godot 4.8 Stable)
1. Open Godot Engine **4.8 Stable**.
2. Import `RED_ALERT_REBORN/project.godot`.
3. Press **Run** (F5) to launch `res://scenes/main/main.tscn`.

## Validate Assets & Run Automated Headless Tests (`24` Suites)
```bash
python3 RED_ALERT_REBORN/tools/validate_assets.py
gdlint RED_ALERT_REBORN/scripts RED_ALERT_REBORN/tests

# Stage suites (21 suites: Stages 1–9, 11–13, 15–23)
for s in 1 2 3 4 5 6 7 8 9 11 12 13 15 16 17 18 19 20 21 22 23; do
  godot --headless --path RED_ALERT_REBORN -s "res://tests/run_stage${s}_tests.gd"
done

# Stabilization regression suites (P0 / P1 / P2)
godot --headless --path RED_ALERT_REBORN -s res://tests/run_p0_regression_tests.gd
godot --headless --path RED_ALERT_REBORN -s res://tests/run_p1_regression_tests.gd
godot --headless --path RED_ALERT_REBORN -s res://tests/run_p2_regression_tests.gd
```

## Export & Verify Android Debug APK
Requires Godot 4.8 Stable export templates, JDK 17, and Android SDK (`platform-tools`, `platforms;android-36`, `build-tools;36.1.0`, `cmdline-tools;latest`). `export_presets.cfg` keeps `gradle_build/min_sdk=""` and `gradle_build/target_sdk=""` with `use_gradle_build=false` (Godot 4.8 template defaults: `minSdk 24` supporting Android 9+ / API 28+, `targetSdk 36`, `arm64-v8a` only):
```bash
mkdir -p build/android
godot --headless --verbose --path RED_ALERT_REBORN --export-debug "Android" "$PWD/build/android/red-alert-reborn-debug.apk"
unzip -t -q build/android/red-alert-reborn-debug.apk
unzip -l build/android/red-alert-reborn-debug.apk | grep "lib/arm64-v8a/libgodot_android.so"
"$ANDROID_SDK_ROOT/build-tools/36.1.0/apksigner" verify --verbose build/android/red-alert-reborn-debug.apk
```

Or trigger `.github/workflows/godot-android-ci.yml` on GitHub Actions. For signed release APK preparation, see `docs/RELEASE_SIGNING.md` and `.github/workflows/android-release-sign.yml`.
