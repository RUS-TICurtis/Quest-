# Changelog

_Last Modified: 2026-12-04_

## 2026-12-04 — Emoji Picker Migration (`emojis: ^3.3.0`)
- Replaced `emoji_picker_flutter: ^4.5.4` (and its internal `implementation_imports`) with `emojis: ^3.3.0` (Unicode 18.0) in [`pubspec.yaml`](pubspec.yaml).
- Rebuilt [`AppEmojiPicker`](lib/features/interaction/messaging/presentation/app_emoji_picker.dart) with category tabs, live keyword search, persisted recents, long-press skin-tone selection, and grapheme-safe backspace.

## 2026-12-04 — Enable Realtime Publication for `chat_messages` & Immediate Room Sync
- Added [`20261204030000_chat_messages_realtime.sql`](supabase/migrations/20261204030000_chat_messages_realtime.sql) adding `public.chat_messages` to `supabase_realtime` with `REPLICA IDENTITY FULL` on `chat_messages` and `chat_participants`.
- Updated [`openRoom`](lib/features/interaction/messaging/data/chat_repository.dart) to immediately fetch the latest 50 messages (`_fetchLatestRoomMessages`) and update `chatRoomsBox` on incoming Realtime `INSERT`s.

## 2026-12-04 — Real-Time Read Receipts, Scoped Chat Realtime, Typing Presence & Pagination
- Added [`20261204020000_chat_realtime_receipts.sql`](supabase/migrations/20261204020000_chat_realtime_receipts.sql) with `client_id` deduplication on `chat_messages`, `unread_count` & `lastReadAt` on `chat_participants`, atomic `create_chat_with_participants` and `mark_chat_read` RPCs, and Realtime publication for `chat_participants` and `chat_rooms`.
- Upgraded [`SupabaseChatRepository`](lib/features/interaction/messaging/data/chat_repository.dart), [`chat_provider.dart`](lib/features/interaction/messaging/data/chat_provider.dart), [`chat_screen.dart`](lib/features/interaction/messaging/presentation/chat_screen.dart), and [`chat_app_bar.dart`](lib/features/interaction/messaging/presentation/widgets/chat_app_bar.dart) with room-scoped Realtime (`openRoom`/`closeRoom`), live blue double-check read receipts, Realtime Presence typing indicators (`isPeerTypingProvider`), and scroll-up pagination (`loadOlderMessages`).

## 2026-12-04 — Desktop Google OAuth Loopback Pipeline
- Added [`desktop_oauth_server.dart`](lib/features/identity/auth/data/desktop_oauth_server.dart) & [`desktop_oauth_server_stub.dart`](lib/features/identity/auth/data/desktop_oauth_server_stub.dart) and wired them into [`auth_repository.dart`](lib/features/identity/auth/data/auth_repository.dart) so Windows/macOS/Linux Google Sign-In & Sign-Up receive the PKCE callback on `http://127.0.0.1:<port>/auth/callback` and exchange it via `getSessionFromUrl()`.

## 2026-12-04 — Agora Binary Size Trimming (Windows & Android)
- Stripped 15 unused optional Agora AI/beauty/extension DLLs in [`build_windows.ps1`](build_windows.ps1) (~37 MB saved) while keeping core RTC audio & video intact.
- Excluded the corresponding 15 unused `libagora_*_extension.so` libraries via `packaging.jniLibs.excludes` in [`android/app/build.gradle.kts`](android/app/build.gradle.kts).

## 2026-12-04 — Windows PC Build Readiness
- Updated [`windows/runner/main.cpp`](windows/runner/main.cpp) window title from `"quest"` to `"Quest"`.
- Added `microphone` and `webcam` capabilities to `msix_config` in [`pubspec.yaml`](pubspec.yaml) for Windows Agora RTC Stages & 1:1 calls.
- Added `-SkipAnalyze` switch to [`build_windows.ps1`](build_windows.ps1) and aligned [`08_desktop_builds.md`](docs/architecture/08_desktop_builds.md) with actual output paths (`build\windows_dist\`).
- Guarded `permission_handler` mobile runtime prompts in [`stage_audio_service.dart`](lib/core/audio/stage_audio_service.dart) and [`call_provider.dart`](lib/features/interaction/calls/data/call_provider.dart) to Android/iOS for safe Windows desktop execution.

## 2026-12-04 — Agora RTC Integration (Stages + 1:1 Voice/Video Calls)
- **Agora RTC SDK & Permissions**:
  - Added `agora_rtc_engine: ^6.5.2` and `permission_handler: ^12.0.3` to [`pubspec.yaml`](pubspec.yaml) and `MODIFY_AUDIO_SETTINGS` / `BLUETOOTH_CONNECT` to [`AndroidManifest.xml`](android/app/src/main/AndroidManifest.xml).
  - Wired real `RtcEngine` (`createAgoraRtcEngine`, `onAudioVolumeIndication`, `muteLocalAudioStream`, `setClientRole`) in [`stage_audio_service.dart`](lib/core/audio/stage_audio_service.dart).
- **1:1 User-to-User Voice & Video Calls**:
  - Added [`20261204010000_call_sessions.sql`](supabase/migrations/20261204010000_call_sessions.sql) (`call_sessions` table, participant RLS, Realtime publication).
  - Upgraded [`stage-token`](supabase/functions/stage-token/index.ts) to mint official Agora `AccessToken2` tokens via `npm:agora-token@2.0.5` for both `stage_id` and `call_id`.
  - Built [`call_models.dart`](lib/features/interaction/calls/data/call_models.dart), [`call_repository.dart`](lib/features/interaction/calls/data/call_repository.dart), [`call_provider.dart`](lib/features/interaction/calls/data/call_provider.dart), [`call_screen.dart`](lib/features/interaction/calls/presentation/call_screen.dart), [`incoming_call_overlay.dart`](lib/features/interaction/calls/presentation/widgets/incoming_call_overlay.dart), and [`call_type_sheet.dart`](lib/features/interaction/calls/presentation/widgets/call_type_sheet.dart).
  - Wired `/call/:id` in [`app_router.dart`](lib/core/router/app_router.dart), global ringing in [`main_shell.dart`](lib/core/shell/main_shell.dart), and the DM call button in [`chat_screen.dart`](lib/features/interaction/messaging/presentation/chat_screen.dart).

## 2026-12-04 — Stage 2 Audit Remediation: Security Lockdown, Offline Sync & Doc Alignment
- **Supabase RLS & RPC Lockdown**:
  - Added [`20261204000000_security_rls_lockdown.sql`](supabase/migrations/20261204000000_security_rls_lockdown.sql) replacing permissive `WITH CHECK (true)` / `USING (true)` policies on `communities`, `events`, `stories`, `leaderboard`, `radar_nodes`, `stage_rooms`, `daily_quests`, `videos`, `user_trust_scores`, `beacons`, `chat_participants`, and `video_engagement_events`.
  - Added atomic `public.join_beacon(p_beacon_id, p_user_avatar)` RPC and updated [`radar_repository.dart`](lib/features/world/radar/data/radar_repository.dart) to eliminate read-modify-write races.
  - Hardened `public.award_xp()` against guest/unauthenticated callers and pinned `SET search_path = public` on `SECURITY DEFINER` functions.
- **Edge Function & Client Env Hardening**:
  - Created [`cortex-ai`](supabase/functions/cortex-ai/index.ts) Edge Function proxy so `GEMINI_API_KEY` stays server-side; updated [`CortexAiService`](lib/features/interaction/messaging/data/cortex_ai_service.dart) and added `GEMINI_API_KEY` to `Env._forbiddenSecretKeys` in [`env.dart`](lib/core/env/env.dart) and [`env_security_test.dart`](test/env_security_test.dart).
  - Hardened [`stage-token`](supabase/functions/stage-token/index.ts) (blocks guests, binds `uid` to `user.id`, verifies `stage_rooms.hostId`, removes hardcoded fallback secrets), [`submit-report`](supabase/functions/submit-report/index.ts) (requires JWT, binds reporter to `user.id`), and added `verifyCronOrServiceSecret` to [`_shared/supabase.ts`](supabase/functions/_shared/supabase.ts), [`notify-trending`](supabase/functions/notify-trending/index.ts), and [`story-cleanup`](supabase/functions/story-cleanup/index.ts).
- **Offline Messaging Sync Fixes**:
  - Refactored [`SupabaseChatRepository`](lib/features/interaction/messaging/data/chat_repository.dart) with shared `_sendPayloadToRemote()` (preserving attachments, links, and metadata in `_syncOutbox`), `_isSyncingOutbox` + `flushOutbox` recursion guard, `tempId` vs server UUID deduplication, and `NetworkInfo.onConnectivityChanged` reconnect flushing.
- **Routing, Cleanup & Documentation**:
  - Fixed broken `/quests` hero route in [`explore_screen.dart`](lib/features/interaction/explore/presentation/explore_screen.dart) to `/home`.
  - Removed root `.bak`, crash log, and malformed temp files; aligned [`03_directory_inventory.md`](docs/architecture/03_directory_inventory.md) and [`07_feature_modules.md`](docs/architecture/07_feature_modules.md) with the verified codebase.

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
