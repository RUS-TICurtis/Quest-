# Changelog

_Last Modified: 2026-11-04_

## 2026-11-04 — MVP Pivot: Remove VLC, Enable Offline-First Startup, Restore SMS & Group Texting
- **Device Contacts & Dynamic User Discovery**:
  - Added READ_CONTACTS and WRITE_CONTACTS to AndroidManifest.xml.
  - Added lutter_contacts: ^2.6.0 and built DeviceContactsService (lib/core/contacts/device_contacts_service.dart).
  - Upgraded UserDiscoveryScreen with segmented tabs for discovering real Supabase network profiles and device contacts for SMS texting with active runtime permission prompts.
- **Massive APK Size Reduction (~43 MB Saved)**:
  - Completely purged `v_chat_bubbles: ^2.2.0` and its transitively bundled `v_chat_voice_player` / `flutter_vlc_player` / `libvlc.so` native binaries.
  - Implemented lightweight, custom-built, production-grade chat bubble widgets ([`custom_chat_bubbles.dart`](lib/features/interaction/messaging/presentation/widgets/bubbles/custom_chat_bubbles.dart), [`bubble_types.dart`](lib/features/interaction/messaging/presentation/widgets/bubbles/bubble_types.dart)).
  - Re-architected continuous message grouping algorithm ([`message_grouping.dart`](lib/features/interaction/messaging/data/models/message_grouping.dart)) and decoupled domain models ([`chat_bubble_models.dart`](lib/features/interaction/messaging/data/models/chat_bubble_models.dart)).
  - Cleaned up [`chat_screen.dart`](lib/features/interaction/messaging/presentation/chat_screen.dart), [`chat_provider.dart`](lib/features/interaction/messaging/data/chat_provider.dart), and [`chat_repository.dart`](lib/features/interaction/messaging/data/chat_repository.dart).
- **Offline-First Launch & Resilience**:
  - Guarded `Supabase.initialize()` in [`lib/main.dart`](lib/main.dart) with non-blocking error handling so the application opens cleanly without an internet connection.
  - Upgraded [`lib/core/network/network_info.dart`](lib/core/network/network_info.dart) with reactive `isOnlineProvider` stream listener (`Connectivity().onConnectivityChanged`).
  - Added persistent, non-intrusive offline status banner in [`lib/core/shell/main_shell.dart`](lib/core/shell/main_shell.dart) notifying users that messages and actions will sync upon reconnecting.
- **SMS & Group SMS Integration**:
  - Added `telephony: ^0.2.0` dependency and declared telephony permissions (`SEND_SMS`, `READ_SMS`, `RECEIVE_SMS`, `READ_PHONE_STATE`) in [`AndroidManifest.xml`](android/app/src/main/AndroidManifest.xml).
  - Built [`SmsService`](lib/core/sms/sms_service.dart) for sending single SMS and dispatching Group SMS to comma/semicolon-delimited phone lists.
  - Built [`SmsInboxNotifier`](lib/core/sms/sms_provider.dart) and quick-action bottom sheet [`SmsComposeSheet`](lib/core/sms/presentation/sms_compose_sheet.dart).
- **Quality & Static Verification**:
  - Full codebase `flutter analyze` verified with **0 warnings and 0 errors**.
