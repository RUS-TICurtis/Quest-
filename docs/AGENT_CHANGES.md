# Agent Changes Changelog

## 2026-12-04 — Chat Pipelines Refinement, Forwarding, Voice Note Timer & App-Wide Text Capitalization
- **Secure Chat Profile Tap, 3-Dots Menu & Theme Alignment (`chat_provider.dart`, `chat_repository.dart`, `chat_app_bar.dart`, `chat_screen.dart`)**: Added `otherUserId` to `ChatThread` and passed `localRoom.otherUserId` so tapping a DM header or "View profile" navigates to `/profile/${thread.otherUserId}` instead of the room UUID; added "Room info" / "AI Coach info" modal fallback for groups/channels; guarded `ai_coach` against deletion in the 3-dots menu and `_confirmDeleteChat`; replaced hardcoded `0xFF0E1621`/`0xFF17212B`/`0xFF2AABEE`/`0xFF6C5CE7` colors with `context.colors.*`.
- **Unified Forwarding Pipeline (`forward_target_sheet.dart`, `chat_message_context_menu.dart`, `chat_screen.dart`, `in_app_share_sheet.dart`)**: Created `ForwardTargetSheet` supporting multi-target forwarding of single/multiple `ChatMessage`s to existing chats, groups, channels, or newly searched Quest users (`profiles` lookup + `getOrCreateRoomForUser`); added **Forward** to `ChatMessageContextMenu` and wired `onForwardSelected` in `ChatScreen`; fixed `InAppShareSheet` to preserve `LocalChatRoom.avatarUrl`.
- **In-Chat Emojis & Voice Note Duration (`chat_message_context_menu.dart`, `whatsapp_text_field.dart`, `chat_repository_interface.dart`, `chat_repository.dart`, `chat_provider.dart`, `chat_screen.dart`)**: Added `+` full-emoji reaction button on `ChatMessageContextMenu` opening `AppEmojiPicker`; added live voice-note recording bar & elapsed `Timer` (`LucideIcons.mic` when empty, Cancel/Send controls) in `WhatsAppTextField`; plumbed real `durationSeconds` through `ChatNotifier.sendVoiceNote`, `ChatRepositoryInterface.sendVoiceNote`, and `ChatRepository.sendVoiceNote` (replacing hardcoded `0:05`).
- **App-Wide `TextField` / `TextFormField` Capitalization**: Standardized `textCapitalization` across 46 fields in 25 files (`TextCapitalization.words` for person/group/channel/event/stage/meetup names, `TextCapitalization.none` for email/password/handle fields, and `TextCapitalization.sentences` for all other inputs).
- **DM Username/Metadata Persistence & Cortex AI Turn Ordering (`chat_repository.dart`, `cortex_ai_service.dart`)**: Fixed `sendMessage` and `getOrCreateRoomForUser` in `ChatRepository` to preserve/populate `name`, `avatarUrl`, `userHandle`, and `otherUserId` on `LocalChatRoom` instead of wiping metadata or falling back to `'Chat'`; fixed `CortexAiService.generateResponse` to exclude the synthetic `cortex_welcome` model turn and enforce strict `user` → `model` alternation required by Gemini REST APIs, with `gemini-2.5-flash` → `gemini-2.0-flash` fallback and explicit auth error reporting.
- **Living Docs**: Updated `docs/architecture/07_feature_modules.md` and `docs/AGENT_CHANGES.md`.

---

## 2026-12-04 — Lucide Icons Migration, Draggable/Resizable Media Overlays, Story HLS Streaming & Home Feed Preview
- **Iconography & Create Camera Tab**: Replaced `cupertino_icons` with `lucide_icons_flutter`, updated `MainShell` Create tab icon to `LucideIcons.camera`, and migrated Material/Cupertino icons across 89+ Dart files (including `QuestIcons`) to `LucideIcons.*`.
- **Draggable & Pinch-Resizable Media Overlays**: Added `MediaOverlayItem` (`media_overlay_item.dart`) and `DraggableMediaOverlay` (`draggable_media_overlay.dart`) to `MediaEditPreviewScreen`, supporting 1-finger drag, 2-finger pinch-to-resize and rotate, double-tap caption pill style cycling, and drag-to-trash deletion.
- **Home Feed Preview & Dynamic AI Coach**: Added `HomeFeedPreviewStrip` (Instagram-style horizontal thumbnail strip deep-linking to `/feed?index=i`) and `HomeAiCoachCard` (quest/streak-aware Cortex AI prompts) to `HomeScreen`.
- **Story Streaming & Sender Local Copy**: Replaced `sv.StoryItem.pageVideo` (which downloaded full MP4s via `DefaultCacheManager`) with `StoryStreamVideoPlayer` streaming adaptive Mux HLS (`.m3u8`) for viewers; added `localMediaPath` on `CachedStory`/`StoryItem` and `persistSenderStoryMedia` in `LocalDatabaseService` so senders play their own uploaded story directly from disk without re-downloading, with automatic file deletion on 24h expiry (`pruneExpiredStories`) or user deletion (`deleteStoryFromCache`); switched `stories_bar.dart` to `CachedNetworkImage` thumbnails; added compressed video temp file cleanup in `MediaServiceGateway.uploadVideo`; and made `eventsVideoPoolProvider`/`storiesVideoPoolProvider` `autoDispose` with `trimToCurrent()`.
- **Chat List Time, Room Metadata & Reactions**: Added `_formatThreadListTime` and `_copyRoomWith` in `chat_repository.dart` (preserving `roomType`, `avatarUrl`, `userHandle`, `otherUserId` across `markThreadRead`, `clearHistory`, `editMessage`), updated `toggleReaction` to track `userIds`, and themed reaction pills in `custom_chat_bubbles.dart`.

---

## 2026-12-03 — Architecture SMS Cleanup, Share Pipeline Auto-Dismiss, Stories Sync & Chat List Metadata/Receipts
- **Architecture & Docs SMS Removal**: Removed remaining SMS/telephony references from `docs/architecture/03_directory_inventory.md`, `07_feature_modules.md`, `08_desktop_builds.md`, `08_platform_notes.md`, and `android/build.gradle.kts`, while preserving historical entries in `docs/CHANGELOG.md` and `docs/AGENT_CHANGES.md`.
- **Sharing Pipeline Auto-Dismiss (`share_experience_screen.dart`)**: Captured `GoRouter` before async gaps, guarded `AppNotificationService` calls against platform exceptions, used `addStoryLocally` with enriched user metadata after `publish-experience` succeeds, and routed via `router.go(...)` unconditionally when `mounted`.
- **Stories Parsing & Grouping (`stories_provider.dart`, `stories_bar.dart`)**: Added `profiles` fallback in `StoryItem.fromJson` for `authorName`/`authorAvatar`/`caption` and grouped `StoriesBar` circles by `authorId ?? authorName`.
- **Chat List Identity, Last Message & Receipt States (`local_chat_room.dart`, `chat_repository.dart`, `messages_screen.dart`)**: Added backwards-compatible `avatarUrl`, `userHandle`, and `otherUserId` to `LocalChatRoom`; persisted resolved profile metadata during `_syncThreads`; computed live `subtitle`/`time` from the latest message; displayed `@username` on DM tiles; and rendered status-aware receipt icons (`pending`, `sent`, `delivered`, `read`, `error`).

---

## 2026-12-02 — Option A Staging Pipeline Migration (`Quest` ↔ `Quest_backend`)
- Added `supabase/migrations/20261202010000_events_staging_columns.sql` adding `source`, `external_url`, `ghana_region`, `latitude`, `longitude`, `starts_at`, and `UNIQUE (source, external_url)` on `public.events` so `Quest_backend` can idempotently publish approved events.
- Updated `docs/architecture/11_database_schema_reference.md` and `docs/AGENT_CHANGES.md`.

---

## 2026-12-02 — Post-SMS Codebase Audit Remediation: Schema/RLS Unification, Streaming/Buffering & Pipeline Fixes

### Summary of Changes
- **SMS/Contacts Dead-Code & Permission Removal**: Deleted `lib/core/sms/`, `lib/core/contacts/device_contacts_service.dart`, and `lib/features/interaction/connect/presentation/user_discovery_screen.dart`; removed `READ_CONTACTS`/`WRITE_CONTACTS` from `AndroidManifest.xml`; removed 6 unused packages from `pubspec.yaml`; fixed `NewMessageScreen._loadQuestUsers()`, `OAuthConsentScreen`, `ChatMessage`, and `bubble_types.dart`.
- **Unified Chat Routing & Rich Messaging**: Added `/connect/dm/:userId` and `/connect/context/:contextId` in `app_router.dart`; fixed `ChatState.getThreadById` returning `threads.first`; added `getOrCreateContextRoom` and DM-only filtering in `ChatRepository`; upgraded `CortexAiService` to `gemini-2.0-flash` SSE streaming; added `ChatVideoPlayerDialog`, real `DateSeparatorChip`, and backwards-compatible Hive fields in `LocalChatRoom`/`LocalChatMessage`.
- **Supabase Schema, RLS & Edge Function Unification**: Added `supabase/migrations/20261202000000_audit_remediation.sql` and updated `send-message`, `interact-video`, `delete-experience`, `sign-media-upload`, `like-video`, `story-cleanup`, `admin-moderate-video`, `creator-application-review`, `delete-account`, `mux-webhook`, `sync-mux-status`, `update-creator-video`, and `CreatorVideosNotifier` to standardize on `public.videos` and proper auth/RLS.
- **Video Pool, Buffering & Streaming Uploads**: Added generation-guarded async init, `ref.onDispose`, list reset detection, and Wi-Fi-only preload check to `FeedVideoPool`; added `TikTokScrollPhysics`, unique `VisibilityDetector` keys, and buffering overlay to `VideoFeed`; fixed `FeedNotifier.doFetch` pagination end condition (`nextCursor == null`) and `markVideoSeen`; switched `MuxService` and `CloudinaryService` to streaming file I/O with Dio timeouts and temp file cleanup.
- **Feature & Platform Polish**: Cleaned up `CreateScreen` timer (`01:00`) and removed dead Effects/Portrait-retouch/Save-to-device stubs; wired `Stories` `authorId` and `markAsSeen`; aligned `Stage` broadcast/listen channel `stage_$stageId` and removed fake volume simulation timer; wired `ExploreScreen` to `GlobalSearchRepository.getTrending()`; wired real `Clipboard.setData` in `CommunityDetailScreen`; fixed `EventDetailScreen` missing-ID check and `EventsScreen` controller disposal; omitted client `beacon_` IDs on `RadarRepository.createBeacon`; cleared Hive media caches in `SettingsScreen`; added iOS camera/mic/photo `Info.plist` keys; added `test/audit_remediation_test.dart`.

---

## 2026-11-14 — Snapchat-Style Media Edit Canvas & Dedicated "Send To" Distribution Pipeline

### Files Modified / Created
- `lib/features/interaction/create/data/models/create_submission_payload.dart` (Extended payload with `overlayCaption`, `overlayColor`, `stickers`, and `isMuted` properties).
- `lib/core/router/app_router.dart` (Registered `/edit-media` route with root navigator key and added to `_guestRestrictedPrefixes`).
- `lib/features/interaction/create/presentation/create_screen.dart` (Routed captured/picked photos and videos to `/edit-media`, while keeping text experiences routed directly to `/share-experience`).
- `lib/features/interaction/create/presentation/media_edit_preview_screen.dart` (New interactive full-screen preview canvas with audio mute toggle, caption editor, sticker drawer, and "Send To" pill button).
- `lib/features/interaction/create/presentation/widgets/edit/`:
  - `edit_top_bar.dart` (Close/discard, audio mute, caption tool, sticker picker buttons)
  - `edit_sticker_drawer.dart` (Emoji/sticker bottom sheet picker)
  - `edit_caption_overlay.dart` (Interactive text banner with color palette swatches)
  - `edit_bottom_bar.dart` (Save to device & Snapchat-style "Send To" / "Next" floating pill)
- `lib/features/interaction/create/presentation/widgets/share_media_thumbnail_card.dart` (New compact media thumbnail summary card with type badge, aspect ratio label, overlay caption, and edit button).
- `lib/features/interaction/create/presentation/share_experience_screen.dart` (Refactored from monolithic inlined video player to clean "Send To" distribution hub).
- `docs/architecture/07_feature_modules.md`
- `docs/AGENT_CHANGES.md`

### 1. Two-Step Creation & Publishing Architecture
- **Step 1 (Capture)**: Capturing photo/video in `CreateScreen` now immediately transitions to `MediaEditPreviewScreen` (`/edit-media`).
- **Step 2 (Edit Canvas)**: Creators preview photos or looping videos, add styled caption banners, toggle audio mute, add emoji stickers, and hit the signature "Send To" pill button.
- **Step 3 ("Send To" Hub)**: `ShareExperienceScreen` now focuses strictly on distribution (tagging people, linking active Quests for XP rewards, target communities/guilds, and story/feed destination toggles), featuring a high-density thumbnail card with an instant "Edit" shortcut.
- **Text Continuity**: Text experiences continue bypassing the media edit canvas directly into `ShareExperienceScreen`.

---

## 2026-11-14 — Mux & Cloudinary Pipeline Stabilization, Video Feed Aspect Ratio Fit, Runtime Exception Fixes & User Discovery Expansion

### Files Modified
- `supabase/.env.local` -> Deployed 7 server secrets to Supabase Edge Functions vault (`MUX_TOKEN_ID`, `MUX_TOKEN_SECRET`, `CLOUDINARY_CLOUD_NAME`, `CLOUDINARY_API_KEY`, `CLOUDINARY_API_SECRET`, `IMAGEKIT_PUBLIC_KEY`, `IMAGEKIT_PRIVATE_KEY`).
- `lib/core/media/media_service_gateway.dart` (Routed all image uploads across feed, profile, and chat directly to Cloudinary; purged unused ImageKit service field).
- `lib/core/video/presentation/video_feed.dart` (Replaced `BoxFit.cover` zoom with `Center(child: AspectRatio(...))` to preserve natural video dimensions without 9:16 cropping or distortion).
- `lib/features/interaction/create/presentation/share_experience_screen.dart` (Added strict client upload guard: throws explicit network error if Mux and Cloudinary both fail, prohibiting raw on-device sandbox paths from poisoning Postgres).
- `lib/features/interaction/messaging/presentation/new_message_screen.dart` (Fixed `c.phones.any` closure type mismatch exception `(dynamic) => dynamic is not (Never) => bool`; ensured all Quest users in `profiles` load cleanly; wrapped tiles in `Material`).
- `lib/features/interaction/connect/presentation/user_discovery_screen.dart` (Fixed `phones.any` closure mismatch; wrapped `ListTile`s in `Material` to resolve invisible splash warnings; ordered users by `created_at` DESC; forwarded recipient metadata).
- `lib/features/interaction/messaging/presentation/widgets/new_message/`:
  - `new_message_actions_card.dart` (Added `Material` ancestor for action item ink splashes)
  - `message_yourself_card.dart` (Added `Material` ancestor for note card)
  - `contact_item_tile.dart` (Wrapped tile in transparent `Material`; forwarded recipient query parameters)
- Database: Executed linked SQL deletion to clean up historical `/data/user/0/...` local sandbox paths from the `videos` table.
- `docs/architecture/07_feature_modules.md`
- `docs/AGENT_CHANGES.md`

### 1. Mux & Cloudinary Backend Pipeline Stabilization
- Deployed server secrets to the remote Supabase project vault via `supabase secrets set`. `sign-media-upload` now successfully generates Mux direct upload URLs and Cloudinary signatures for authenticated sessions.
- Purged dead local file path rows (`/data/user/0/...`) from Postgres that were triggering "Video unavailable" in the feed.
- Strengthened `share_experience_screen.dart` to throw an actionable error if uploads fail, preventing corrupted rows from being submitted to `publish-experience`.

### 2. Video Feed Natural Aspect Ratio
- Replaced `FittedBox(fit: BoxFit.cover)` with `Center(child: AspectRatio(aspectRatio: controller.value.aspectRatio, ...))` in `VideoFeed`.
- Widescreen 16:9, square 1:1, and 4:3 videos now display their complete frame with centered letterboxing/pillarboxing, rather than being forcefully stretched or zoomed into a cropped 9:16 viewport.

### 3. Connect User Discovery & Exception Elimination
- Fixed runtime crash: `type '(dynamic) => dynamic' is not a subtype of type '(Never) => bool' of 'test'` caused by dynamic `.any()` calls on device contact phone collections.
- Fixed Flutter warning: `ListTile background color or ink splashes may be invisible` across all contact cards by ensuring appropriate `Material` ancestors.
- All users from the `profiles` table now surface in the directory without arbitrary restrictions.

---

## 2026-11-14 — Cortex AI Coach Activation & "New Message" (Telegram + WhatsApp) UI/UX Modularization

### Files Modified / Created
- `lib/core/env/env.dart` (Configured `geminiApiKey` accessor)
- `lib/features/interaction/messaging/data/cortex_ai_service.dart` (High-performance Gemini AI coach implementation with actionable prompts and suggestions)
- `lib/features/interaction/messaging/data/chat_repository.dart` (Wired `cortex_ai_service`, seeded `ai_coach` initial thread & welcome message, integrated dynamic suggestions)
- `lib/features/interaction/messaging/presentation/new_message_screen.dart` (Slimmed from 702 lines to <250 lines)
- `lib/features/interaction/messaging/presentation/widgets/new_message/`:
  - `new_message_search_bar.dart` (Telegram-style rounded search bar pill)
  - `new_message_actions_card.dart` (Action card with New Group, New Channel, New Contact with QR scanner, New Community, New Event, New Status)
  - `message_yourself_card.dart` (WhatsApp-style "USER_NAME (You)" personal notes space)
  - `contact_item_tile.dart` (Polished contact list tiles with avatars, initials, and Telegram-style last seen metadata)
  - `add_contact_dialog.dart` (Direct conversation / contact entry modal)
- `docs/architecture/07_feature_modules.md`
- `docs/AGENT_CHANGES.md`

### 1. Cortex AI Coach Integration
- Configured Gemini API securely via `Env.geminiApiKey` loaded from `.env`.
- Persona: High-performance guide and coach with broad philosophical, technical, fitness, and habit-mastery range, strictly grounded in actionable momentum and clarity.
- Dynamic suggestions: Auto-extracts `[SUGGESTIONS: ...]` from Gemini responses and injects them directly into `AiSuggestionsBar` in `ChatScreen`.
- Auto-initialization: Automatically seeds the `ai_coach` thread in local Hive storage with a personalized welcome message if missing.

### 2. "New Message" / Contact Selection Experience
- Modeled after Telegram (header, pill search, contact grouping, sort toggle, FAB) and WhatsApp (personal "Message yourself" space, QR code scanner affordance, comprehensive creation shortcuts).
- Kept strictly to Quest's brand colors (`questBlue`, emerald, gold, surface, textPrimary).
- Modularized into 5 dedicated subcomponents under `lib/features/interaction/messaging/presentation/widgets/new_message/` targeting <250-300 lines per file.

---

## 2026-11-14 — Auth Pipeline Stabilization (Google Sign-In Loop Fix), Feature Wiring & Mock Data Purge

### Files Modified / Created / Deleted
- `lib/features/identity/auth/data/auth_provider.dart` (Fixed Google Sign-In intent loop)
- `lib/features/identity/auth/data/auth_repository.dart` (Hardened `hasCompletedProfile` detection)
- `lib/features/identity/profile/data/user_provider.dart` (Multi-factor `onboardingCompleted` validation)
- `lib/features/identity/leaderboard/data/leaderboard_repository.dart` (Wired live guild rankings from `communities` table)
- `lib/features/society/events/data/events_repository.dart` (Added `addEvent` backend persistence & removed `MockEventsRepository`)
- `lib/features/society/events/data/events_provider.dart` (Wired `addEvent()` to Supabase persistence)
- `lib/features/society/communities/data/communities_repository.dart` (Purged `MockCommunitiesRepository`)
- `lib/features/society/communities/data/community_posts_provider.dart` (Replaced mock posts with live Supabase query)
- `lib/features/interaction/home/data/stories_repository.dart` (Purged `MockStoriesRepository`)
- `lib/features/interaction/notifications/data/notifications_provider.dart` (Created live notifications provider & model)
- `lib/features/interaction/notifications/presentation/notifications_screen.dart` (Fully wired interactive notifications screen)
- `lib/features/interaction/feed/presentation/feed_screen.dart` (De-slopt empty feed messaging)
- `lib/core/router/app_router.dart` (Routed `/connect/ai_coach` to live `ChatScreen` Cortex thread & removed dead coming-soon placeholder)
- `lib/features/economy/` (Completely deleted unreferenced mock prototype directory)
- `docs/architecture/07_feature_modules.md`
- `docs/AGENT_CHANGES.md`

---

### 1. Google Sign-In & Onboarding Redirection Pipeline Fix
- **Root Cause**:
  1. `auth_provider.dart` had an artificial barrier that rejected Google sign-ins with `GoogleAuthOutcome.noAccount` and signed out users if an account was considered "new", while rejecting Google sign-ups if an account was considered "existing".
  2. `hasCompletedProfile()` and `UserState.fromJson()` strictly required a boolean `onboarding_completed == true` in Postgres. Returning users whose `onboarding_completed` flag was null or false (e.g. accounts created via OAuth or before migration) were flagged as un-onboarded, forcing GoRouter's redirect guard to send them back to `/onboarding`.
  3. In `/onboarding`, the user was unable to proceed because their username was already owned by their account (`UsernameTakenException`).
- **Fix**:
  1. Updated `hasCompletedProfile()` in `auth_repository.dart` to verify whether the user has a chosen username, archetypes, or progression (`level > 1`).
  2. Updated `UserState.fromJson()` in `user_provider.dart` to recognize existing accounts with established usernames or archetypes as fully onboarded.
  3. Streamlined `continueWithGoogle()` in `auth_provider.dart` to seamlessly log in returning users directly to `/home`, and only route truly unestablished profiles to `/onboarding`.

### 2. Feature Wiring & Real Backend Connections
- **Guild Leaderboard**: Replaced hardcoded dummy data with a live Supabase query against `communities`, ordered by member count and activity.
- **Event Creation (`addEvent`)**: Added `addEvent(Event)` to `EventsRepository` and `SupabaseEventsRepository`, persisting events to Postgres.
- **AI Coach Route**: Connected `/connect/ai_coach` directly to `ChatScreen(threadId: 'ai_coach', recipientName: 'Cortex AI Guide')`.
- **Notifications Screen**: Created `NotificationModel` and `notificationsProvider` wired to the Supabase `notifications` table, featuring read status toggling, swipe-to-delete, and route navigation.
- **Community Posts**: Replaced hardcoded mock posts with a live query to `community_posts` with user profile joins.

### 3. Dead Mock Purge
- Deleted `lib/features/economy/` (unreferenced prototype commerce/wallet mocks).
- Removed `MockCommunitiesRepository`, `MockEventsRepository`, and `MockStoriesRepository`.

---

## 2026-11-14 — Codebase Modularization (<1000 Lines Enforced), Publishing Pipeline Fix & Telegram/WhatsApp "New Message" Synthesis

### Files Modified / Created
- `lib/features/interaction/create/presentation/create_screen.dart` (Modularized to 972 lines)
- `lib/features/interaction/create/presentation/share_experience_screen.dart` (Modularized to 868 lines & pipeline fix)
- `lib/features/interaction/messaging/data/chat_repository.dart` (Modularized to 969 lines)
- `lib/features/interaction/messaging/data/chat_repository_interface.dart` (Extracted abstract interface)
- `lib/features/interaction/messaging/presentation/chat_screen.dart` (Modularized to 858 lines)
- `lib/features/interaction/messaging/presentation/new_message_screen.dart` (Telegram & WhatsApp synthesis in Quest palette)
- `lib/features/world/radar/presentation/radar_screen.dart` (Modularized to 647 lines)
- `lib/features/interaction/explore/presentation/user_search_screen.dart` (Modularized to 577 lines)
- `lib/features/interaction/explore/presentation/widgets/search_community_card.dart` (Resolved model imports)
- `lib/features/interaction/explore/presentation/widgets/search_event_card.dart` (Resolved model imports)
- `lib/features/interaction/explore/presentation/widgets/search_quest_card.dart` (Resolved model imports)
- `lib/features/interaction/explore/presentation/widgets/search_user_card.dart` (Resolved model imports)
- `lib/features/interaction/create/presentation/widgets/`:
  - `quest_picker_sheet.dart`
  - `community_picker_sheet.dart`
  - `tag_people_picker_sheet.dart`
  - `share_media_preview.dart`
  - `publish_destinations_selector.dart`
  - `sound_picker_sheet.dart`
  - `effects_picker_sheet.dart`
  - `text_experience_canvas.dart`
  - `camera_toolbar.dart`
  - `camera_top_bar.dart`
  - `camera_viewfinder.dart`
- `lib/features/interaction/messaging/presentation/widgets/`:
  - `chat_app_bar.dart`
  - `chat_attachment_sheet.dart`
  - `chat_message_context_menu.dart`
  - `create_poll_dialog.dart`
  - `chat_banner_overlays.dart`
- `lib/features/world/radar/presentation/widgets/`:
  - `radar_beacon_card.dart`
  - `radar_member_card.dart`
  - `radar_check_in_bar.dart`
  - `drop_beacon_sheet.dart`
- `docs/architecture/07_feature_modules.md`
- `docs/AGENT_CHANGES.md`

---

### 1. Zero Files Over 1,000 Lines (Repository-wide)
- Audited all Dart source files across `lib/` and modularized every file exceeding 1,000 lines down to self-contained sub-widgets, sheets, and decoupled domain interfaces.
- Line count results:
  - `create_screen.dart`: **972 lines** (down from 1,664)
  - `share_experience_screen.dart`: **868 lines** (down from 1,652)
  - `chat_repository.dart`: **969 lines** (down from 1,036)
  - `chat_screen.dart`: **858 lines** (down from 1,501)
  - `radar_screen.dart`: **647 lines** (down from 1,339)
  - `user_search_screen.dart`: **577 lines** (down from 1,061)
- Verified with PowerShell search: **0 files >1000 lines** remaining in the entire codebase.

### 2. Publishing Pipeline Fix
- **Problem**: In `share_experience_screen.dart`, after a successful video/photo upload and publish, the flow remained frozen on the share screen or threw an unmounted context error (`FlutterError: Looking up a deactivated widget's ancestor is unsafe`) from an iterative `while (Navigator.canPop()) pop()` loop.
- **Fix**: Replaced the dangerous multi-pop loop with deterministic `if (context.mounted) { context.go('/feed'); }`. Ensured `_isUploading = false` resets cleanly in all cases, guaranteeing buttons never get trapped in a disabled loading state.

### 3. Telegram & WhatsApp UX Inspiration for "New Message" (`NewMessageScreen`)
- Synthesized the best UX patterns from Telegram and WhatsApp into `NewMessageScreen`, strictly adhering to Quest's design tokens and theme:
  - **Header**: Shows total contacts count (`"${count} contacts"`) and alphabetical / last seen sort toggle action.
  - **Rounded Search Pill**: Instant contact filtering with clear action.
  - **Action Card**:
    - "New Group" (Quest Blue)
    - "New Channel" (Emerald)
    - "New Community" (Gold)
    - "New Event" (Purple / Violet)
    - "New Status" (Coral)
  - **Message Yourself (Personal Space)**: Dedicated self-chat / Saved Messages tile with "You" badge chip for personal notes, drafts, and cloud storage.
  - **Contacts & Explorers**: Colorful avatar palette, verified usernames, last seen metadata, and fast haptic tap feedback.
  - **FAB**: Add contact / direct phone or handle dialog.

### 4. Code Quality & Static Analysis
- Fixed all 18 warnings and import issues in the extracted widgets.
- `flutter analyze` verified clean with **0 warnings and 0 errors**.

---

## 2026-11-14 — Agent Rule & Skill: Mandatory Modularization & Reusable Component Extraction

### Files Modified / Created
- `.agents/rules/modular-components.md` (Created)
- `.agents/skills/modular-components/SKILL.md` (Created)
- `.agents/AGENTS.md` (Modified)
- `docs/architecture/03_engineering_overview.md` (Modified)
- `docs/AGENT_CHANGES.md` (Modified)

---

### Modularization & Component Decomposition Standards
- **Problem**: Monolithic screen and feature files were growing in line count, leading to inlined widgets, duplicated logic, and low code reusability.
- **Fix**:
  - Implemented `.agents/rules/modular-components.md` (`trigger: always_on`) to enforce automatic component extraction, screen slimming (< 250–300 lines target), and dedicated files for reusable UI, sheets, dialogs, formatters, and utilities.
  - Authored `.agents/skills/modular-components/SKILL.md` providing directory standards (`lib/core/widgets/` vs `presentation/widgets/`), anti-patterns, and pre-turn verification checklists.
  - Updated `.agents/AGENTS.md` and `docs/architecture/03_engineering_overview.md` to establish component modularization as a permanent repository rule.

---

## 2026-11-14 — Full-Screen New Message Screen (Telegram Replica in Quest Palette), Textfield Simplification & UI De-cluttering

### Files Modified / Created
- `lib/features/interaction/messaging/presentation/new_message_screen.dart` (Created)
- `lib/features/interaction/connect/presentation/connect_screen.dart`
- `lib/features/interaction/messaging/presentation/chat_screen.dart`
- `lib/features/interaction/messaging/presentation/whatsapp_text_field.dart`
- `lib/core/router/app_router.dart`
- `docs/architecture/05_navigation_routing.md`
- `docs/architecture/07_feature_modules.md`
- `docs/AGENT_CHANGES.md`
- `lib/features/interaction/messaging/presentation/widgets/new_chat_sheet.dart` (Deleted)

---

### 1. Full-Screen "New Message" Screen (`NewMessageScreen`)
- **Problem**: Starting a conversation popped a half-height modal bottom sheet with redundant multi-line descriptive text, diverging from Telegram and WhatsApp's full-screen contact selection flow.
- **Fix**:
  - Implemented `NewMessageScreen` as a full-screen route (`/connect/new_message` & `/connect/user_discovery`).
  - Top Bar: Back arrow, "New Message" title, sort toggle action (`Icons.sort_rounded` / `Icons.sort_by_alpha_rounded`).
  - Search Bar: Pill-shaped rounded search container (`"Search Contacts"`).
  - Top Inset Action Card: Cleanly rendered "New Group" (Quest Blue icon) and "New Channel" (Emerald icon) without multi-line subtitles.
  - Subheader: Compact indicator (`"Sorted by last seen time"` / `"Sorted alphabetically"`).
  - Contacts List: Merges Quest network profiles and device contacts with distinctive avatar palettes, semibold display names, and clean status subtitles.
  - Floating Action Button: Circular `person_add_rounded` action in `colors.questBlue` to quickly message or invite any phone contact or handle.

### 2. UI De-cluttering & Textfield Hint Simplification
- **Problem**: Composer textfields displayed verbose placeholders (`"Message..."`, `"Type a message"`).
- **Fix**:
  - Standardized hint text to a single clean word: `'Message'` in `WhatsAppTextField` and `ChatScreen`.
  - Replaced hardcoded Telegram night colors (`0xFF17212B`, `0xFF2AABEE`) in `ChatScreen` with Quest's adaptive theme palette (`context.colors.surface`, `context.colors.questBlue`, `context.colors.textPrimary`, `context.colors.textMuted`).
  - Removed unreferenced `new_chat_sheet.dart`.

---

## 2026-11-14 — Connect & Messaging System Overhaul: Stories, Discovery, Telegram-Style Chat Management, Profile Media & Android Hardening

### Files Modified / Created
- `android/app/src/main/AndroidManifest.xml`
- `lib/core/router/app_router.dart`
- `lib/core/storage/local_storage_service.dart`
- `lib/features/interaction/messaging/data/chat_repository.dart`
- `lib/features/interaction/messaging/data/chat_provider.dart`
- `lib/features/interaction/messaging/presentation/messages_screen.dart`
- `lib/features/interaction/messaging/presentation/chat_screen.dart`
- `lib/features/interaction/home/presentation/widgets/story_viewer_modal_v2.dart`
- `lib/features/interaction/home/presentation/story_creator/story_creator_screen.dart`
- `lib/features/identity/profile/presentation/member_profile_screen.dart`
- `lib/features/identity/profile/presentation/profile_screen.dart`
- `lib/features/identity/profile/presentation/manage_videos_screen.dart`
- `lib/features/identity/profile/data/creator_videos_provider.dart`
- `lib/features/interaction/create/presentation/share_experience_screen.dart`
- `lib/features/society/communities/presentation/community_detail_screen.dart`
- `lib/features/society/events/presentation/event_detail_screen.dart`
- `lib/features/world/radar/presentation/radar_screen.dart`
- `lib/shared/models/creator_video.dart`
- `supabase/functions/publish-experience/index.ts`
- `docs/architecture/05_navigation_routing.md`
- `docs/architecture/06_state_management.md`
- `docs/architecture/07_feature_modules.md`
- `CODEBASE_DOCUMENTATION.md`
- `docs/AGENT_CHANGES.md`

---

### 1. Android Native Messaging & Permission Hardening
- **Problem**: `AndroidManifest.xml` requested dangerous restricted SMS permissions (`SEND_SMS`, `READ_SMS`, `RECEIVE_SMS`, `READ_PHONE_STATE`), violating Google Play Developer Policies and triggering security blocks.
- **Fix**: Removed all restricted background telephony permissions from `AndroidManifest.xml`. Quest is completely transitioned to native IP messaging powered by Supabase Realtime and Hive local cache, retaining standard OS URI intents (`sms:`) for external sharing without privileged permissions.

### 2. Universal Navigation & Deep Linking Unification
- **Problem**: Several discovery screens (`MemberProfileScreen`, `CommunityDetailScreen`, `EventDetailScreen`, `RadarScreen`) attempted to navigate to unmapped routes like `/messages/t1` or `/messages/1`, causing runtime routing exceptions.
- **Fix**:
  - Re-routed all conversation access across Member Profile, Communities, Events, and World Radar to canonical `/connect/:id`.
  - Added backward-compatible GoRouter redirects from `/messages` to `/connect` and `/messages/:id` to `/connect/:id`.
  - Linked `ChatScreen` header (avatar and display name) directly to the recipient's public profile (`/profile/:id`) with tactile feedback.

### 3. Telegram-Style Conversation Management & Thread State
- **Problem**: Chat threads could not be pinned, muted, marked as unread, or deleted with persistent ordering.
- **Fix**:
  - Added persistent keys in `LocalStorageService` (`pinned_chat_thread_ids`, `muted_chat_thread_ids`, `marked_unread_chat_thread_ids`).
  - Added repository and provider methods: `togglePinThread`, `toggleMuteThread`, `markThreadUnread`, `deleteThread`, and `clearHistory`.
  - Threads now strictly order pinned conversations to the top, followed by last message timestamp descending.
  - Implemented interactive bottom sheet actions on `MessagesScreen` with active toggle states and an `AlertDialog` confirmation for deleting threads.

### 4. Interactive Individual Chat Capabilities
- **Problem**: Message composer lacked rich media attachment picking, poll creation, message editing, and header management actions.
- **Fix**:
  - Added media gallery picker (`ImagePicker`) with progress indicators uploading via `MediaServiceGateway`.
  - Built an interactive modal poll creator supporting questions and multiple options.
  - Added message context actions: Edit own message (`editMessage`) with active composer preview banner and update flow; Clear history; and Delete chat.
  - Added header options menu with Mute toggle, Clear history, and Delete chat.

### 5. Interactive Stories & Social Engagement
- **Problem**: Story viewer reply input only displayed a mock SnackBar, reactions were non-interactive, and users could not delete their own stories.
- **Fix**:
  - Wired story viewer reply input to an interactive bottom sheet dispatching real in-app messages to the story author via `ChatRepository` and opening their thread.
  - Added active emoji reaction pills dispatching reactions to the author.
  - Added author profile navigation from the story header.
  - Added confirmation dialog for authors to delete active stories (`deleteStory`).
  - Updated `StoryCreatorScreen` to use the authenticated user's profile avatar and set `isMe: true`.

### 6. Profile Creator Video & Thumbnail Fallback Engine
- **Problem**: Video uploads without explicit thumbnails assigned `.mp4` URLs to `thumbnail_url`, causing Flutter image renderers to crash. Video metadata (title/description) could not be edited, visibility could not be altered, and newly published experiences did not appear on profiles without manual refresh.
- **Fix**:
  - In `publish-experience` edge function: Stopped assigning `.mp4` URLs to `thumbnail_url`, automatically defaulting to Mux static thumbnails (`https://image.mux.com/${muxPlaybackId}/thumbnail.jpg`).
  - In `CreatorVideo`: Added `visibility` field and `effectiveThumbnailUrl` with local file and Mux image fallback.
  - In `creatorVideosProvider`: Added `addVideoLocally()`, `updateVideoMetadata()`, and `updateVideoVisibility()`.
  - In `ManageVideosScreen`: Added "Edit Details" dialog, "Change Visibility" bottom sheet (Public, Followers Only, Private), and visibility chips.
  - In `ShareExperienceScreen`: Called `addVideoLocally` on both live and fallback publishing flows so videos immediately populate the creator profile.

---

## 2026-11-13 — Camera Aspect Ratio Picker (4:5 Default), Centered Shutter with Mode Color Differentiation, Chat Recipient Identity Resolution, Create Pipeline Unstuck & Feed Like Persistence

### Files Modified / Created
- `lib/features/interaction/create/presentation/create_screen.dart`
- `lib/features/interaction/create/data/models/create_submission_payload.dart`
- `lib/features/interaction/create/presentation/share_experience_screen.dart`
- `lib/app.dart`
- `lib/core/media/media_compressor.dart`
- `lib/core/storage/local_storage_service.dart`
- `lib/features/interaction/feed/data/feed_repository.dart`
- `lib/features/interaction/messaging/data/chat_repository.dart`
- `lib/features/interaction/messaging/presentation/chat_screen.dart`
- `docs/architecture/06_state_management.md`

---

### 1. Camera Aspect Ratio Picker & Viewfinder Framing (4:5 Default)
- **Problem**: The camera forced a rigid 9:16 vertical ratio with awkward cutouts, with no aspect ratio controls for content creators.
- **Fix**:
  - Implemented aspect ratio selector in `create_screen.dart` with options: `4:5` (Default), `9:16`, `1:1`, and `Full`.
  - Added an Aspect Ratio button in the right vertical floating toolbar with live ratio indicator badge that cycles smoothly on tap.
  - Framed the viewfinder via `_buildAspectFramedPreview()` with dark matte letterboxing and smooth `16px` rounded corners.
  - Attached `aspectRatio` and `aspectRatioLabel` to `CreateSubmissionPayload` across photo, video, and text capture modes.

---

### 2. Centered Shutter Button, Mode Color Differentiation & Sparkles Removal
- **Problem**: The shutter button was off-center due to an asymmetric bottom row (44px gallery thumbnail on left vs 112px 3-avatar filter cluster on right), and had no visual differentiation between photo, shorts, and video modes.
- **Fix**:
  - Replaced the bottom row with a strictly symmetrical 3-column layout: 72px left column (Gallery Add button), `Expanded` center column (Shutter button), and 72px right column (Flip camera button).
  - Removed the filter avatar sparkle icons near the shutter button.
  - Differentiated shutter button trigger and progress ring colors based on the selected mode:
    - **Photo**: Crisp Pure White (`Colors.white`).
    - **Short**: Vibrant Sunset Coral (`#FFFF5E3A`).
    - **Video**: Deep Crimson (`#FFEF4444`).
    - **Post**: Quest Blue (`#FF2563EB`).

---

### 3. Chat Labeling & Identity Resolution Fixes
- **Problem**: Chat rooms displayed generic labels like `'Discussion'` or raw phone numbers rather than the recipient's real name and username.
- **Fix**:
  - In `chat_repository.dart`: Updated `_syncThreads()` for 1:1 chat rooms (`isGroup != true`) to lookup the other participant in `chat_participants` joined with `profiles(name, username, avatar_url)`.
  - In `chat_repository.dart` `sendMessage()`: Removed hardcoded `'Discussion'` fallback and resolved names from cached profiles.
  - In `chat_screen.dart` `_loadUserProfile()`: Resolved the other participant's `userId` when given a room UUID, and performed phone number lookups against `profiles.phone_number`.
  - In `chat_screen.dart`: Displayed the recipient's name in bold and `@username` beneath, with one-tap navigation to their public profile (`/profile/:id`).

---

### 4. Create Pipeline Sharing Screen Stuck Fix & Root Snackbar
- **Problem**: After sharing media via `share_experience_screen.dart`, the screen remained stuck, and the success snackbar failed to render because the local `ScaffoldMessenger` unmounted immediately upon route transition.
- **Fix**:
  - Attached `scaffoldMessengerKey: rootScaffoldMessengerKey` in `app.dart` to dispatch persistent app-wide floating snackbars.
  - Added platform guards in `media_compressor.dart` to prevent hangs on desktop/web platforms.
  - Added upload timeouts so the pipeline never hangs indefinitely.
  - On publish completion: unwound the navigation stack (`while (Navigator.of(context).canPop()) Navigator.of(context).pop();`) and navigated cleanly to `/home`, dispatching a celebratory green floating snackbar (`🎉 Experience Shared Successfully!`).

---

### 5. Feed Video Liking Persistence & Account Isolation
- **Problem**: Feed video likes failed to persist across app sessions or feed reloads because `getFeed()` did not query user reactions or local storage, and likes reset to `isLiked = false`.
- **Fix**:
  - Added `keyLikedVideoIds` set accessors in `LocalStorageService` to track liked videos per account.
  - In `FeedRepository.getFeed()`: Queried `video_reactions` for the authenticated user (and local storage for offline), mapping `isLiked: likedSet.contains(v.id)` across all video sources (edge function, direct DB, and cached).
  - In `FeedRepository.likeVideo()`: Optimistically updated local storage set, incremented Hive like counts, and wrote/deleted reactions in Supabase `video_reactions`.
  - Purged liked video storage on account switch and logout in `LocalStorageService.clearProfile()`.

---

## 2026-11-13 — Story Playback & Sync Fixes, Multi-Account Session Isolation & Desktop (Windows) Build Architecture

### Files Modified / Created
- `lib/features/interaction/home/data/stories_repository.dart`
- `lib/features/interaction/home/presentation/widgets/story_viewer_modal_v2.dart`
- `lib/features/interaction/home/presentation/widgets/stories_bar.dart`
- `lib/features/interaction/create/presentation/share_experience_screen.dart`
- `lib/core/storage/local_database_service.dart`
- `lib/core/storage/local_storage_service.dart`
- `lib/features/identity/profile/data/user_provider.dart`
- `lib/features/identity/auth/data/auth_provider.dart`
- `lib/features/identity/auth/data/auth_repository.dart`
- `lib/core/sms/sms_service.dart`
- `lib/core/contacts/device_contacts_service.dart`
- `lib/core/services/app_notification_service.dart`
- `pubspec.yaml`
- `build_windows.ps1` *(new)*
- `docs/architecture/06_state_management.md`
- `docs/architecture/08_desktop_builds.md` *(new)*

---

### 1. Story Playback & Supabase Persistence Fixes
- **Problem**:
  1. Tapping one's own story failed with a black screen or crashed during playback. Newly captured stories use local file paths (e.g. `/data/user/0/.../REC_xxx.mp4`), whereas `story_view` package's `StoryVideo.url` relies on `DefaultCacheManager().getFileStream()`, which treats local filesystem paths as HTTP URLs and throws `CacheException`.
  2. Newly published stories failed to show up for other users because `share_experience_screen.dart` only invoked `addStoryLocally`, skipping repository upload. Furthermore, `SupabaseStoriesRepository.getStories` only queried the legacy `stories` table while the backend `publish-experience` edge function inserts stories into the unified `videos` table (`video_type = 'story'`).
- **Fix**:
  - Implemented `_StoryLocalVideoPlayer` inside `story_viewer_modal_v2.dart` wrapping `VideoPlayerController.file(File(rawMedia))`, allowing local story videos to initialize and stream instantly with progress bar syncing.
  - Added support for local image stories using `sv.StoryItem.pageProviderImage(FileImage(File(rawMedia)))`.
  - Switched Mux stream playback in `story_viewer_modal_v2.dart` to progressive MP4 (`https://stream.mux.com/${s.muxPlaybackId}/high.mp4`) for reliable, smooth buffering.
  - Updated `SupabaseStoriesRepository.getStories()` to query both `videos` (where `video_type = 'story'`) and `stories` with user profile joins, merging, deduplicating, caching locally, and filtering by 24h.
  - Updated `share_experience_screen.dart` to call `ref.read(storiesProvider.notifier).addStory(story)`, persisting new stories to Supabase.
  - Updated "My Story" button in `stories_bar.dart` so a single tap opens and plays the full-screen story viewer directly, while long-press opens `MyStatusModal` for managing updates and viewers.

---

### 2. Multi-Account Session Isolation & Data Persistence Cleansing
- **Problem**: When a user signed out and logged in with a different account (or switched accounts), cached Hive boxes and `SharedPreferences` from the previous account persisted on screen and in storage, leaking private profile information, chat rooms, messages, stories, and feed videos.
- **Fix**:
  - Added `clearUserSessionData()` to `LocalDatabaseService` that wipes `chatRoomsBox`, `chatMessagesBox`, `storyBox`, `profileBox`, and `feedVideoBox`.
  - Updated `LocalStorageService` to tag cached profiles with `profile_user_id` and wipe them on logout.
  - Added strict profile matching in `UserNotifier.build()`: if cached profile `userId` doesn't match active `authUserId`, cache is rejected immediately.
  - Added account switch detection in `AuthProvider`: on `signOut()` and `authStateChanges` user change (`lastKnownUserId != newUserId`), all local session data is cleared and Riverpod providers (`userProvider`, `chatProvider`, `storiesProvider`, `creatorVideosProvider`, `feedControllerProvider`) are invalidated.

---

### 3. Desktop (Windows) Build Architecture & Platform Guards
- **Problem**: The project needed desktop build and packaging support matching `Genesis_Player-flutter`, and mobile-only plugins (`telephony`, `flutter_contacts`, `flutter_local_notifications`, `google_sign_in`) caused compilation or runtime failures on Windows.
- **Fix**:
  - Added `msix: ^3.18.0` to `pubspec.yaml` dev_dependencies and configured `msix_config` (identity: `com.quest.quest`, publisher: `RUS-TICurtis`, display name: `Quest`, icon: `windows/runner/resources/app_icon.ico`).
  - Created `build_windows.ps1` replicating the release build pipeline:
    - Code quality check (`flutter analyze`)
    - Native release build (`flutter build windows --release`)
    - Portable directory generation stripping `.pdb` debug symbols
    - Compressed portable zip generation
    - Optional sideloadable MSIX packaging (`-CreateMsix`)
  - Added desktop platform guards (`defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS` / `defaultTargetPlatform == TargetPlatform.windows`) across `SmsService`, `DeviceContactsService`, `AppNotificationService`, and `AuthRepository` (which uses Supabase OAuth on Windows/Linux).

---

## 2026-11-13 — Chat Chronological Sorting, Clean Timestamps, Per-Bubble SMS/Online Badges & Android Restricted Permissions Handling

### Files Modified
- `lib/features/interaction/messaging/data/chat_repository.dart`
- `lib/features/interaction/messaging/data/chat_provider.dart`
- `lib/features/interaction/messaging/presentation/chat_screen.dart`
- `lib/features/interaction/messaging/presentation/widgets/bubbles/custom_chat_bubbles.dart`
- `lib/features/interaction/messaging/presentation/widgets/bubbles/bubble_types.dart`
- `lib/core/sms/sms_service.dart`
- `docs/architecture/06_state_management.md`

---

### 1. Chronological Message Sorting Fix
- **Problem**: In `SupabaseChatRepository._buildThreadsFromLocal`, local messages were sorted descending (`b.createdAt.compareTo(a.createdAt)`). Because `ListView.builder` in `ChatScreen` renders top-down with forward scrolling, newest messages appeared at the very top and older messages appeared at the bottom.
- **Fix**: Changed the sort to chronological ascending (`a.createdAt.compareTo(b.createdAt)`). The oldest messages now sit at the top of the chat view and newer messages appear progressively towards the bottom.

---

### 2. Microsecond ISO Timestamp Formatter
- **Problem**: Message bubble timestamps rendered raw ISO date strings with full microseconds (e.g., `2026-11-13 11:35:30.044520`).
- **Fix**: Added `_formatMessageTime(raw)` helper in `SupabaseChatRepository` that converts timestamps into 12-hour format (e.g. `11:35 AM`), automatically adjusting to local device time. In addition, enhanced `ChatScreen` with dynamic `_formatDateChip` that inserts date chips (`Today`, `Yesterday`, or formatted date like `Nov 10, 2026`) at day boundaries between consecutive messages.

---

### 3. Per-Bubble Origin Badges (`[📱 SMS]` / `[⚡ Online]`) & Top Switch Pill Removal
- **Problem**: The top AppBar switch pill button was redundant and forced manual mode switching. The user requested inline tags/subscripts inside the message bubbles indicating whether each message was sent/received via SMS or Online.
- **Fix**:
  - Removed the `[⚡ Online | 📱 SMS]` toggle pill from `ChatScreen`'s AppBar actions.
  - Added `final bool isSms;` to `ChatMessage`, `TextMessageBubble`, `ImageMessageBubble`, `FileMessageBubble`, and `BubbleMetaRow`.
  - In `BubbleMetaRow`, added a compact inline badge right next to the timestamp:
    - `📱 SMS`: Green-tinted capsule badge (`Icons.textsms_rounded` + `"SMS"`).
    - `⚡ Online`: Sky blue-tinted capsule badge (`Icons.bolt_rounded` + `"Online"`).
  - Outgoing SMS messages are now saved to Hive with `type: 'sms'` and thread roomId resolution.

---

### 4. SMS Delivery Resilience & Android Restricted Settings Guidance
- **Problem**: Android 13/14/15 enforces "Restricted settings" on sideloaded/debug APKs, disabling `SEND_SMS` permissions by default ("App was denied access. Access to this permission can put your personal and financial info at risk..."). When `SEND_SMS` is restricted, `Telephony` background dispatch fails. With `allowExternalAppFallback: false`, messages were dropped silently.
- **Fix**:
  - Updated `SmsService.sendSingleSms` to default `allowExternalAppFallback = true` so that if direct background cellular dispatch fails or permissions are restricted, the device automatically falls back to the native SMS intent composer prefilled with recipient and body so messages are never lost.
  - Added `requestSmsPermissions` check in `SmsService.requestPermissions()`.
  - Added an in-app guidance modal `_showSmsRestrictedSettingsGuide()` in `ChatScreen` that clearly instructs users how to unlock Android 13/14's Restricted Settings via App Info > 3 dots (⋮) > "Allow restricted settings" > Permissions > SMS > Allow.

---

## 2026-11-13 — Creator Video Portfolio Management, Feed Interaction Engine & Camera UI Overhaul

### Files Modified / Created
- `lib/features/identity/profile/data/creator_videos_provider.dart` *(new)*
- `lib/features/identity/profile/presentation/manage_videos_screen.dart` *(new)*
- `lib/features/identity/profile/presentation/profile_screen.dart`
- `lib/features/interaction/feed/data/feed_repository.dart`
- `lib/features/interaction/feed/presentation/feed_screen.dart`
- `lib/features/interaction/create/presentation/create_screen.dart`
- `lib/core/router/app_router.dart`
- `docs/architecture/05_navigation_routing.md`
- `docs/architecture/06_state_management.md`

---

### 1. Creator Uploaded Videos Management on Profile
- **Problem**: Creators had no mechanism on their profile to review, analyze metrics, or manage their uploaded feed experiences.
- **Fix**:
  - Implemented `creatorVideosProvider` (`CreatorVideosNotifier`) in `lib/features/identity/profile/data/creator_videos_provider.dart` to fetch the user's uploaded videos from Supabase `creator_videos` and `videos` with local cache fallback.
  - Added a horizontal scrolling carousel on `ProfileScreen` displaying up to 5 uploaded video cards with view counts, like counts, and duration badges, plus a "+ Create Video" empty state.
  - Added a "View More" card and header action linking to `ManageVideosScreen` (`/profile/videos`).
  - Created `ManageVideosScreen` providing an aggregate creator analytics overview (Total Videos, Total Views, Total Likes, Total Comments, Total Shares), sort filters (All, Most Viewed, Most Liked), individual video cards with metrics, share sheet integration, and video deletion with confirmation dialogs.

---

### 2. Feed Video Liking, Comments & Sharing Fixes
- **Problem**: Liking, commenting, and sharing in the feed were completely blocked by restrictive `_promptSignIn` guards even for guest/offline sessions, and video likes failed to persist to Supabase `video_reactions`.
- **Fix**:
  - Removed disruptive `_promptSignIn` blocking dialogs on feed action buttons.
  - Added double-tap on feed videos with an animated popping heart overlay and tactile haptic feedback.
  - Updated `FeedRepository.likeVideo` to directly manage `video_reactions` insert/delete in Supabase, update `creator_videos` / `videos` `like_count`, and invoke backend edge functions.
  - Fixed `commentOnVideo` to persist rows directly into `public.video_comments` with active user/guest credentials.

---

### 3. Create / Camera / Recording Screen Overhaul (Matching Reference Spec)
- **Problem**: The create screen was cluttered with a stuck interactive slider across the viewfinder, and zoom buttons overlapped and obscured the mode selector tabs.
- **Fix**:
  - Completely removed the stuck `Slider` and overlapping zoom buttons from the viewfinder layout.
  - **Top Bar**: Implemented circular `X` dismiss button, pill button for `"🎵 Add sound"` with sound selector modal, and circular sparkle effects button.
  - **Right Vertical Floating Toolbar**: Modeled directly after the reference screenshot into a sleek semi-transparent capsule containing:
    - 🔄 Flip camera (`Icons.sync`)
    - ⏱️ Countdown timer (Off, 3s, 10s) with animated center countdown digits before recording
    - ⏳ Duration toggle (`15s` / `60s`)
    - ✨ Visual filters & sparkle effects
    - 🔍 Zoom toggle button (`1x` / `2x` / `0.5x`) that smoothly updates focal length without covering the screen
    - 👤 Portrait retouch
    - ⌄ Expandable options (Flash & Torch modes)
  - **Bottom Controls**:
    - Gallery thumbnail button with "Add" text on the left.
    - Large dual-ring shutter button with animated red square and circular progress ring during recording.
    - Three circular filter preview avatars on the right.
    - Centered bottom mode switcher tabs (`Post`, `Photo`, `Short`, `Video`) with the active mode pill styled cleanly without collisions.

---

## 2026-11-13 — Messaging Architecture Overhaul: Direct In-App SMS, Quest Online Transmission, Group Chats & Channels, and Connect Hub Responsive Tabs

### Files Modified / Created
- `lib/core/sms/sms_service.dart`
- `lib/features/interaction/messaging/data/chat_repository.dart`
- `lib/features/interaction/messaging/data/chat_provider.dart`
- `lib/features/interaction/messaging/presentation/chat_screen.dart`
- `lib/features/interaction/messaging/presentation/widgets/new_chat_sheet.dart` *(new)*
- `lib/features/interaction/messaging/presentation/create_group_screen.dart` *(new)*
- `lib/features/interaction/messaging/presentation/create_channel_screen.dart` *(new)*
- `lib/features/interaction/connect/presentation/connect_screen.dart`
- `lib/core/router/app_router.dart`
- `docs/architecture/05_navigation_routing.md`
- `docs/architecture/06_state_management.md`

---

### 1. Direct In-App Background SMS
- **Problem**: When sending SMS messages, the app opened an external Android system SMS messaging application rather than dispatching texts in the background inside Quest.
- **Root Cause**: `SmsService.sendSingleSms` caught `PlatformException` (due to ungranted SMS permissions) and immediately invoked `launchUrl(Uri(scheme: 'sms', ...))` which forced an intent to external SMS apps.
- **Fix**:
  - `SmsService.sendSingleSms` now checks permissions via `requestPermissions()` (`telephony.requestSmsPermissions`) and sends the message directly using `_telephony.sendSms(...)`.
  - Removed unsolicited external app fallback by default so the user is never bounced out of Quest.

---

### 2. Quest Online Transmission & Mode Switcher
- **Problem**: Online messages did not transmit or respond reliably when connected, and chats with users had their mode locked to SMS when opened from contacts. Additionally, opening a chat by user ID (`/connect/:id`) failed PostgreSQL foreign key constraints on `chat_messages.roomId` because `:id` was a user UUID, not a `chat_rooms.id`.
- **Fix**:
  - Implemented `getOrCreateRoomForUser(otherUserId)` in `ChatRepository` to find or create a valid 1:1 room in `chat_rooms` and `chat_participants`.
  - Added `ChatTransmissionMode { online, sms }` in `ChatScreen` with an interactive AppBar toggle pill (`[⚡ Online | 📱 SMS]`) for dual-capable contacts.
  - Automatically resolves canonical room UUID on entry and routes online messages to `sendMessage` while persisting locally in Hive for instant zero-latency UI updates.

---

### 3. Group Chats and Broadcast Channels Creation
- **Implementation**:
  - Created `NewChatSheet` modal bottom sheet offering "Direct Message", "New Group", and "New Channel".
  - Created `CreateGroupScreen` with group naming, dynamic member multi-selection from Supabase `profiles`, selected member chips carousel, and group creation via `ChatRepository.createGroupChat(...)`.
  - Created `CreateChannelScreen` with channel naming, handle verification (`@handle`), description, and channel creation via `ChatRepository.createChannel(...)`.
  - Registered `/connect/create_group` and `/connect/create_channel` in `app_router.dart` before the wildcard `:id` handler.

---

### 4. Connect Hub Tabs Responsive Overflow Fix
- **Problem**: The Connect hub (`/connect`) segmented TabBar contained long titles (`"Messages"`, `"Communities"`, `"Events"`, `"Radar"`) with icons and unread count badges that exceeded mobile screen widths, causing horizontal overflow.
- **Fix**:
  - Shortened labels to concise terms: `"Chats"`, `"Guilds"`, `"Events"`, `"Radar"`.
  - Reduced typography size to 11.5pt with `FontWeight.w700` and icon size to 14pt.
  - Wrapped each tab label in `FittedBox(fit: BoxFit.scaleDown)` with 4px horizontal padding, guaranteeing zero horizontal overflow across all device screens.
  - Wired the new message FAB to open `NewChatSheet.show(context)`.

---



### Files Modified
- `lib/core/router/app_router.dart`
- `lib/core/shell/main_shell.dart`
- `lib/core/contacts/device_contacts_service.dart`
- `lib/core/sms/sms_service.dart`
- `lib/features/interaction/connect/presentation/user_discovery_screen.dart`
- `lib/features/interaction/create/presentation/create_screen.dart`
- `lib/features/interaction/create/presentation/share_experience_screen.dart`
- `lib/features/interaction/messaging/data/chat_provider.dart`
- `lib/features/interaction/messaging/data/chat_repository.dart`
- `lib/features/interaction/messaging/presentation/chat_screen.dart`
- `supabase/functions/publish-experience/index.ts`
- `docs/architecture/05_navigation_routing.md`
- `docs/architecture/06_state_management.md`
- `lib/features/identity/auth/presentation/splash_screen.dart`

---

### 1. Connect (Find People) Crash Fixes
- **Problem**: Opening Connect or tapping "Find People" (`/connect/user_discovery`) or AI Coach caused the application to close abruptly or crash.
  - Tapping the AI Coach FAB in `ConnectScreen` navigated to `/connect/ai_coach`. In `app_router.dart`, the route was caught by the wildcard `:id` route, initializing `ChatScreen(threadId: 'ai_coach')` which attempted invalid thread operations.
  - `UserDiscoveryScreen.initState()` triggered concurrent blocking runtime permission requests for both Telephony (`SmsService().requestPermissions()`) and Contacts (`deviceContactsServiceProvider.requestPermission()`) before Flutter views were rendered, which crashes modern Android (Android 12/13/14+) due to telephony lifecycle restrictions.
  - `UserDiscoveryScreen._loadNetworkUsers()` queried `profiles` for `full_name`, a column that does not exist in the database schema (`name` is the actual schema column), throwing unhandled query errors.
- **Fix**:
  - Registered explicit `/connect/ai_coach` GoRoute before the `:id` wildcard route in `app_router.dart`, presenting a dedicated `_AiCoachComingSoonScreen`.
  - Removed aggressive permission prompts from `initState()` in `UserDiscoveryScreen`. Contacts permission is now requested lazily when navigating to the "Phone Contacts & SMS" tab or upon tapping "Grant Access".
  - Wrapped `DeviceContactsService.requestPermission()` and `SmsService.requestPermissions()` in defensive `try/catch` blocks to protect against platform channel crashes.
  - Corrected database query in `UserDiscoveryScreen` to select and sort by `name`, with resilient fallback support for `full_name`.

---

### 2. Android 3-Button Navigation Bar Inset Fix
- **Problem**: On Android devices utilizing 3-button navigation, the system navigation bar overlapped the bottom navigation bar items and labels because bottom system insets were ignored.
- **Fix**: Wrapped the mobile `BottomNavigationBar` in `main_shell.dart` with `Container(color: context.colors.background, child: SafeArea(top: false, child: ...))`. This ensures system insets are properly padded while extending the matching background color across the entire navigation bar area.

---

### 3. Camera Viewfinder Zoom Distortion & Tactical Zoom Controls
- **Problem**: The camera viewfinder in `create_screen.dart` used `Transform.scale(scale: _cameraController!.value.aspectRatio, ...)` wrapped in `ClipRect` + `AspectRatio`, multiplying viewport scale by 1.33–1.78× and creating an artificial default zoom. Additionally, no visual zoom presets or tactile controls existed on the viewfinder.
- **Fix**:
  - Replaced artificial scale transform with `Positioned.fill` + `FittedBox(fit: BoxFit.cover)` wrapping a correctly dimensioned `SizedBox` based on native sensor `previewSize`.
  - Added tactical zoom preset pills (0.5×, 1×, 2×) with dynamic hardware range checks (`_minZoom`, `_maxZoom`) and haptic feedback.
  - Added precision zoom slider (`Slider`) displayed when `_maxZoom >= 2.0` for fine continuous focal length control.

---

### 4. Experience Sharing Pipeline Reliability & Feedback
- **Problem**: The experience sharing pipeline in `share_experience_screen.dart` silently swallowed errors when the `publish-experience` edge function failed or when network requests failed, falling back to local optimistic state while displaying a false green `✅ Experience Shared Successfully!` snackbar. Moreover, the edge function allowed unauthenticated (`userId = null`) payloads which failed database RLS silently.
- **Fix**:
  - Guarded `publish-experience` edge function (`supabase/functions/publish-experience/index.ts`) with explicit 401 authentication rejection when `userId` is missing.
  - Surfaced edge function errors in `share_experience_screen.dart` during invocation and payload handling.
  - Updated completion feedback: Shows green success confirmation only when backend persistence succeeded; displays a prominent amber warning (`⚠️ Saved locally — will sync when connection is restored`) if remote publishing failed and local offline fallback was engaged.

---

### 5. App Startup Splash Screen Buffering Optimization
- **Problem**: On app launch, members were held on the splash screen displaying a `CircularProgressIndicator` while awaiting multiple serial/parallel network calls (`_repository.getUser(userId)` querying `profiles`, `daily_quests`, `community_members`, and `event_rsvps`). Because `appRouterProvider.redirect` checked `if (!profile.hasValue) return isSplash ? null : '/'`, the app blocked at `/` until the internet roundtrips resolved.
- **Fix**:
  - Implemented the **Stale-While-Revalidate** pattern in `UserNotifier` (`user_provider.dart`): `build()` now returns `FutureOr<UserState>` and synchronously serves the cached `UserState` from `LocalStorageService` on the initial frame.
  - GoRouter's `redirect` evaluates `profile.hasValue == true` immediately on frame 0 and routes directly to `/home` with zero network delay.
  - Synchronous cache loading triggers an unawaited background revalidation (`_refreshUserInBackground`) that silently syncs fresh server data without interrupting the UI.
  - Added `onboardingCompleted` persistence to `LocalStorageService`.
  - Snapped `SplashScreen` animation duration from 900ms to 400ms for fast rendering during first-install cold launches.

---

### 6. Unified SMS Delivery Pipeline & Native Chat Screen Integration
- **Problem**:
  1. SMS messages were not going through due to unnormalized recipient formatting, Android 12+ background SMS carrier restrictions, and lack of a system fallback when `telephony.sendSms()` threw platform exceptions.
  2. Starting an SMS conversation opened an isolated modal bottom sheet (`SmsComposeSheet`) rather than using the full-featured `ChatScreen` that online chats use.
- **Fix**:
  - **Resilient SMS Delivery**: Enhanced `SmsService.sendSingleSms` with `cleanPhoneNumber` normalization, pre-send capability checks, and automatic fallback to Android/iOS native SMS intent (`launchUrl(Uri(scheme: 'sms', path: target, queryParameters: {'body': message}))`).
  - **Unified ChatScreen Integration**:
    - `ChatScreen` now natively supports SMS conversations via `_isSms` getter, displaying the recipient's contact name, emerald SMS status badge (`📱 SMS • Cellular`), and `"Text message (SMS)..."` hint text.
    - Sending a message within an SMS thread dispatches the real SMS and immediately records the outgoing message and thread in local Hive storage (`LocalChatMessage` & `LocalChatRoom`).
    - Contact list items in `UserDiscoveryScreen` (`user_discovery_screen.dart`) now navigate directly to `ChatScreen` (`/connect/sms_$phone?phone=...&name=...`) instead of opening the bottom sheet.
    - Direct SMS Compose opens a quick number entry dialog that immediately launches `ChatScreen`.
    - `ChatRepository.getThreadsStream()` now yields local threads and SMS conversations even when unauthenticated or offline.

---

### Quality Assurance Verification
- `flutter analyze`: **0 Warnings, 0 Errors (100% Clean)**


---

### 7. Stories & Feed Pipelines, Liking, Commenting, In-App Sharing, Chat Header Profile Link & App-Wide Avatar Initials (2026-11-09)

#### A. Video Feed & Stories Pipeline Optimization & Instant Playback
- **Buffering & Loading Latency**:
  - Expanded `FeedVideoPool` preloading window from `centerIndex - 1 .. centerIndex + 1` to `centerIndex - 1 .. centerIndex + 2`, buffering upcoming video segments ahead of user scrolling.
  - Fixed swiping playback stall: In `FeedVideoPool._initializeEntry`, replaced the conditional `autoPlay` check with `if (index == _currentIndex && !_isGloballyPaused) controller.play()`, ensuring that any preloaded video immediately begins playback if the user navigated to it during initialization.
  - Configured `VideoPlayerOptions(mixWithOthers: true)` for fluid background pre-buffering.
- **Stories Instant 0 ms Render**:
  - Added `getCachedStories()` to `StoriesRepository` and implemented Stale-While-Revalidate in `StoriesNotifier.build()`: The home screen stories bar renders cached stories synchronously on frame 0 and refreshes silently in the background.

#### B. Feed Liking & Commenting Features
- **Feed Liking**:
  - Added `toggleLike(String videoId)` to `FeedController` for immediate optimistic state mutation.
  - Linked heart action icon to `video.isLiked`: Renders solid red heart when liked and outlines when unliked, with instant reactive count updates and `interact-video` / DB sync.
- **Feed Commenting**:
  - Created `CommentsSheet` (`lib/features/interaction/feed/presentation/widgets/comments_sheet.dart`) supporting live comment fetching from Supabase `video_comments`, quick-reaction emojis, optimistic comment posting, and real-time comment count increments.
  - Added `incrementCommentCount(String videoId)` to `FeedController`.

#### C. In-App Sharing Pipeline
- **Unified In-App Sharing Sheet**:
  - Created `InAppShareSheet` (`lib/shared/widgets/in_app_share_sheet.dart`) providing 1-tap in-app sharing of experiences and stories directly to any recent Quest chat thread, contact, or community guild.
  - Sends interactive link preview messages (`MessageType.linkPreview`) with thumbnail and metadata into the selected chat room, increments the video/story share count, and displays confirmation toasts.
  - Integrated into both `FeedScreen` and `StoryViewerModalV2`.

#### D. ChatScreen AppBar Header & Public Profile Deep-Link
- **Header Profile & Username Display**:
  - Updated `_buildTelegramAppBar` in `chat_screen.dart` to display the other participant's full name and `@username` on the header subtitle row.
  - Added `_loadUserProfile()` in `ChatScreen` to fetch the member's profile and username from cache / Supabase.
- **Tappable Public Profile Deep-Link**:
  - Wrapped the entire user header area (Avatar, Name, and Username) in an `InkWell` with haptic feedback.
  - Tapping navigates directly to the member's public profile (`/profile/:id`, `MemberProfileScreen`).
  - Added friendly guidance for SMS contacts (`"📱 SMS Contact (No public Quest profile)"`) and AI Coach.

#### E. App-Wide Avatar Initials Fallback
- **Reusable `AppAvatar` Widget**:
  - Created `AppAvatar` (`lib/core/widgets/app_avatar.dart`) enforcing an app-wide fallback to the user's first-name initial whenever `avatarUrl == null || avatarUrl.isEmpty`.
  - Implemented deterministic 9-color aesthetic palette (`getAccentColor`) derived from the user's display name string hash.
  - Rolled out `AppAvatar` across:
    - `ChatScreen` (`_buildTelegramAppBar`)
    - `MessagesScreen` (`_chatTile`)
    - `StoriesBar` ("My Story" and peer story items)
    - `StoryViewerModalV2` (header overlay)
    - `FeedScreen` (creator overlay & comments sheet)
    - `CommunityPostCard` (author header)
    - `UserSearchScreen` (search results)
    - `InAppShareSheet` (chat recipient avatars)
