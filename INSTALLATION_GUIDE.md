# LUTANGAI v1.0.0 — Installation Guide

Complete instructions for installing **LUTANGAI v1.0.0 (`1.0.0+1`)** on **Android**, **Windows**, and **Web**, plus keystore/credential security and platform support notes.

---

## 1. Verified Release Artifacts

All release artifacts built from `lutangai_flutter` (`GameConstants.gameVersion = 'v1.0.0'`, `pubspec.yaml` `1.0.0+1`) are staged under `release/` and verified against `release/SHA256SUMS.txt`:

| Platform | Artifact | Size | Notes |
| --- | --- | --- | --- |
| **Android (Universal APK)** | `release/android/LUTANGAI-v1.0.0-android-universal.apk` *(from `build/app/outputs/flutter-apk/app-release.apk`)* | 58.08 MB | Includes `arm64-v8a`, `armeabi-v7a`, and `x86_64`. Signed with `CN=LUTANGAI` RSA-2048 v2 scheme. |
| **Android (Modern Phones)** | `release/android/LUTANGAI-v1.0.0-android-arm64-v8a.apk` | 22.50 MB | Recommended for 64-bit Android phones and tablets (Android 7.0+ / API 24+). |
| **Android (32-bit ARM)** | `release/android/LUTANGAI-v1.0.0-android-armeabi-v7a.apk` | 20.18 MB | For older 32-bit Android devices. |
| **Android (x86_64)** | `release/android/LUTANGAI-v1.0.0-android-x86_64.apk` | 23.98 MB | For x86_64 emulators / Chromebooks. |
| **Android App Bundle** | `release/android/LUTANGAI-v1.0.0-android.aab` *(from `build/app/outputs/bundle/release/app-release.aab`)* | 55.88 MB | Google Play Console upload bundle, signed with `CN=LUTANGAI`. |
| **Windows x64 (Portable)** | `release/windows/LUTANGAI-v1.0.0-windows-x64-portable.zip` | ~15–20 MB zip (~33.61 MB unpacked) | Self-contained 64-bit portable runtime (`lutangai.exe`, DLLs, `data/`, docs). |
| **Windows x64 (Installer Script)** | `deploy/windows/lutangai.iss` | *(source script)* | Inno Setup 6 script; `.exe` setup binary is not compiled on this host because `iscc` is not installed. |
| **Flutter Web** | `build/web/` *(also archived in `release/web/LUTANGAI-v1.0.0-web.zip`)* | 44.93 MB (109 files) | Static SPA + CanvasKit + assets ready for `server/index.mjs`, Caddy/Nginx, Docker, Firebase Hosting, or Vercel. |

Verify integrity on Windows PowerShell with:
```powershell
Get-Content .\release\SHA256SUMS.txt
Get-FileHash .\release\android\LUTANGAI-v1.0.0-android-arm64-v8a.apk -Algorithm SHA256
```

---

## 2. Installing on Android (API 24+ / Android 7.0 through Android 16)

### Requirements
- Android 7.0 (API 24) or higher (targeted/compiled against Android SDK 36).
- Landscape orientation (`sensorLandscape` immersive fullscreen).
- Permissions requested: `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, `CHANGE_WIFI_MULTICAST_STATE`, `VIBRATE`.

### Option A: Sideload directly on Phone / Tablet
1. Copy `LUTANGAI-v1.0.0-android-arm64-v8a.apk` (or `LUTANGAI-v1.0.0-android-universal.apk` if unsure of CPU) to your device.
2. Open the APK from your device's **Files** manager.
3. If prompted, allow **Install unknown apps** for your file manager.
4. If an older **debug** build is installed (`com.lutangai.game`), uninstall it first because release and debug APKs use different signing keys.

### Option B: Install via USB (`adb`)
```powershell
adb devices
adb install -r .\release\android\LUTANGAI-v1.0.0-android-arm64-v8a.apk
```

### Option C: Google Play Store Distribution
Upload `release/android/LUTANGAI-v1.0.0-android.aab` to your Google Play Console internal/closed/production track (enroll in **Play App Signing** and back up your upload keystore externally).

### Signing Key & Credential Protection
- Release signing config is read from `android/key.properties` pointing to `android/keystore/lutangai-release.jks` (`alias = lutangai`).
- **Both `android/key.properties` and `**/*.jks` / `**/*.keystore` are git-ignored by `android/.gitignore`.**
- Never commit signing keys, keystores, or passwords to version control. Back up `lutangai-release.jks` and its credentials to an encrypted offline password vault.
- Use `android/key.properties.example` as a template when setting up a clean CI/build machine.

---

## 3. Installing on Windows (Windows 10 / 11 x64)

### Requirements
- 64-bit Windows 10 (19045+) or Windows 11 (`x64`).
- OpenGL/Direct3D capable GPU drivers.
- Microsoft Visual C++ 2015–2022 Redistributable (x64) *(already present on most Windows 10/11 systems; install from Microsoft if launching on a minimal VM reports missing `VCRUNTIME140.dll`)*.

### Portable ZIP Installation
1. Download or copy `release/windows/LUTANGAI-v1.0.0-windows-x64-portable.zip`.
2. Right-click -> **Extract All...** into any writable folder (e.g. `C:\Games\LUTANGAI\`).
   - Keep `lutangai.exe`, `flutter_windows.dll`, all plugin `.dll` files, and the `data\` folder together in the same folder.
3. Double-click **`lutangai.exe`** to launch.
4. If Windows Defender Firewall prompts on your first LAN host session, check both **Private** and **Public** networks and click **Allow access** so Wi-Fi/hotspot devices can join port `8080`.

### Optional Inno Setup Installer Compilation
If you install [Inno Setup 6](https://jrsoftware.org/isinfo.php) (`iscc.exe`) on a Windows build machine:
```powershell
flutter build windows --release
iscc .\deploy\windows\lutangai.iss
```
This outputs `release/windows/LUTANGAI-v1.0.0-windows-x64-setup.exe`.

---

## 4. Installing / Launching on Web

1. Host `build/web/` behind HTTPS using `server/index.mjs` + TLS/Caddy/Nginx or any static SPA host (see `DEPLOYMENT_GUIDE.md`).
2. Open the HTTPS URL in a modern Chromium, Edge, Firefox, or Safari browser (landscape viewport recommended).
3. **Install as a PWA (optional):** Chromium/Edge/Android Chrome display an **Install LUTANGAI** option in the address bar using `web/manifest.json` (`display: fullscreen`, `orientation: landscape`).

---

## 5. Unsupported Platforms & Documented Limitations

| Item | Status & Reason |
| --- | --- |
| **iOS / iPadOS** | **Not built / Unsupported from this host.** Requires macOS + Xcode + CocoaPods + Apple Developer signing (see `IOS_BUILD.md`). |
| **macOS / Linux Desktop** | **Not built.** Targets not compiled or tested on this Windows host. |
| **Windows `.exe` Installer** | **Script ready, binary not generated.** `deploy/windows/lutangai.iss` is included, but `iscc` / `makensis` are not installed on this workstation; portable `.zip` is built and verified instead. |
| **Public Cloud URL** | **Not pushed.** Verified locally over `https://127.0.0.1` + `wss://127.0.0.1/ws` and `http://127.0.0.1:9190`; requires your own domain/cloud account (Caddy/Fly/Render/Firebase/Vercel) for public internet access. |
| **Physical Mobile Hardware & 2-Device RF LAN** | **Unverified on physical phones.** Android APK runtime and cleartext `ws://` were verified on the Android 16 x86_64 emulator; multi-device Wi-Fi/hotspot RF testing, physical touch latency, device audio/haptics, and Android 7–11 physical devices require real hardware tests. |
