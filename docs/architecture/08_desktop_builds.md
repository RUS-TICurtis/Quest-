# Desktop (Windows) Build Architecture & Packaging Guide

_Last Modified: 2026-11-13_

This document specifies the Windows desktop configuration, build script, and packaging pipeline for Quest, aligned with the `Genesis_Player-flutter` reference architecture.

---

## 1. Overview & Architecture

Quest supports native Windows compilation (`windows/`) alongside Android and iOS. The Windows build outputs a high-performance release binary and associated assets, with optional MSIX modern packaging for Windows 10/11 installation.

### Platform Adaptations
Mobile-only hardware features and services are conditionally guarded to ensure safe desktop runtime:
- **Contacts (`DeviceContactsService`)**: Guarded on non-mobile platforms; returns empty list without attempting device contact access.
- **SMS (`SmsService`)**: Guarded with `defaultTargetPlatform != TargetPlatform.android`; returns false for capabilities and permissions.
- **Local Notifications (`AppNotificationService`)**: Bypasses Android/Darwin notification channel initialization on Windows.
- **Authentication (`AuthRepository`)**: Uses browser-based OAuth (`_client.auth.signInWithOAuth(OAuthProvider.google)`) on Windows and desktop rather than native Android/iOS Google Sign-In SDK.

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
3. **Portable Distribution Directory**: Copies runtime binaries (`quest.exe`), Flutter libraries, plugins (`flutter_inappwebview`, `record_windows`, `url_launcher_windows`), and data assets into `dist\quest_windows_portable\`, stripping unnecessary `.pdb` debug symbols to minimize file size.
4. **Archive Generation**: Compresses portable distribution into `dist\quest_windows_portable.zip`.
5. **MSIX Packaging (Optional)**: Executes `dart run msix:create` to produce a signed, sideloadable `.msix` installer in `dist\`.
