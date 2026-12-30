# Android Release Keystore Signing Setup (`KI-008`)

This document describes how to prepare and run signed ARM64 release APK builds for **Red Alert Reborn** using `.github/workflows/android-release-sign.yml`.

> **Security Rule:** Never commit `.keystore`, `.jks`, passwords, or key aliases into Git. All signing values are injected exclusively via **GitHub Repository Secrets**.

## 1. Generate a Release Keystore (Locally)
```bash
keytool -genkeypair -v \
  -keystore red-alert-reborn-release.keystore \
  -alias rar_release \
  -keyalg RSA \
  -keysize 2048 \
  -validity 10000
```
Back up `red-alert-reborn-release.keystore` and its passwords in a secure password manager — losing it prevents updating existing installs on Google Play or user devices.

## 2. Encode the Keystore as Base64
- **Linux / macOS:** `base64 -w 0 red-alert-reborn-release.keystore` (on macOS omit `-w 0`)
- **PowerShell:** `[Convert]::ToBase64String([IO.File]::ReadAllBytes("red-alert-reborn-release.keystore"))`

## 3. Add GitHub Repository Secrets
Open **GitHub → Repository → Settings → Secrets and variables → Actions → New repository secret** and add:

| Secret Name | Value |
| :--- | :--- |
| `ANDROID_KEYSTORE_BASE64` | Single-line Base64 output from Step 2 |
| `ANDROID_KEYSTORE_PASSWORD` | Keystore password chosen in Step 1 |
| `ANDROID_KEY_ALIAS` | Key alias (e.g. `rar_release`) |
| `ANDROID_KEY_PASSWORD` | Key password (recommended to match keystore password for Godot's `GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD` env var) |

## 4. Run Signed Release Export
1. Go to **GitHub → Actions → Android Release Signed APK (Manual Prep)**.
2. Click **Run workflow** (it runs only via `workflow_dispatch`, so normal push CI stays green on debug APKs).
3. Download the verified artifact `red-alert-reborn-release-apk`.

Note: Because Godot 4.8 `--export-release` reads `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `GODOT_ANDROID_KEYSTORE_RELEASE_USER`, and `GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD`, the workflow passes those via environment variables and always removes `${RUNNER_TEMP}/release.keystore` in an `if: always()` cleanup step.
