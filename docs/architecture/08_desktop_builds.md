# Desktop (Windows) Build Architecture & Packaging Guide

_Last Modified: 2026-12-04_

This document specifies the Windows desktop configuration, build script, and packaging pipeline for Quest.

---

## 1. Overview & Architecture

Quest supports native Windows compilation (`windows/`) alongside Android and iOS. The Windows build outputs a high-performance release binary and associated assets, with optional MSIX modern packaging for Windows 10/11 installation.

### Platform Adaptations
Mobile-only hardware features and services are conditionally guarded to ensure safe desktop runtime:
- **Local Notifications (`AppNotificationService`)**: Bypasses Android/Darwin notification channel initialization on Windows.
- **Authentication (`AuthRepository` & `desktop_oauth_server.dart`)**: Uses a local loopback HTTP callback server (`http://127.0.0.1:<port>/auth/callback`) with `signInWithOAuth(OAuthProvider.google)` and `getSessionFromUrl()` on Windows, macOS, and Linux rather than native Android/iOS Google Sign-In SDK.
- **Permissions (`QuestStageAudioService` & `CallController`)**: Guards `permission_handler` mobile runtime prompts to Android/iOS so Windows uses native OS microphone/camera privacy controls for Agora RTC Stages and 1:1 calls.
- **Media Compression (`MediaCompressor`)**: Bypasses mobile-only `v_video_compressor` / `flutter_image_compress` on Windows and uploads directly.

---

## 2. Configuration (`pubspec.yaml`)

Desktop MSIX packaging is configured via the `msix` package:

```yaml
dev_dependencies:
  msix: ^3.18.0

msix_config:
  display_name: Quest
  publisher_display_name: RUS-TICurtis
  identity_name: com.quest.quest
  publisher: CN=RUS-TICurtis
  msix_version: 1.0.0.0
  logo_path: windows/runner/resources/app_icon.ico
  capabilities: internetClient, privateNetworkClientServer
  languages: en-US
```

---

## 3. Build & Packaging Script (`build_windows.ps1`)

The release pipeline is automated through `build_windows.ps1`.

### Usage
```powershell
# Standard Portable Release Build + Zip
.\build_windows.ps1

# Portable Release + Sideloadable / Certified MSIX Package
.\build_windows.ps1 -CreateMsix

# Skip code analysis
.\build_windows.ps1 -SkipAnalyze
```

### Pipeline Stages
1. **Verification (`flutter analyze`)**: Ensures zero errors and zero warnings before compilation.
2. **Flutter Windows Release Build (`flutter build windows --release`)**: Compiles native C++ runner, Flutter engine, and Dart AOT snapshots into `build\windows\x64\runner\Release\`.
3. **Portable Distribution Directory**: Copies runtime binaries (`quest.exe`), Flutter libraries, plugins, and data assets into `build\windows_dist\Quest_Windows_Portable\`, stripping `.pdb` debug symbols and unused optional Agora AI/beauty/extension DLLs to minimize file size.
4. **Archive Generation**: Compresses portable distribution into `build\windows_dist\Quest_Windows_x64_Portable.zip`.
5. **MSIX Packaging (Optional)**: Executes `dart run msix:create` to produce a signed, sideloadable `.msix` installer in `build\windows_dist\`.
