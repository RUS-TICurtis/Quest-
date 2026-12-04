import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:quest/core/storage/models/local_chat_room.dart';
import 'package:quest/core/storage/models/local_chat_message.dart';
import 'package:quest/core/storage/models/cached_feed_video.dart';
import 'package:quest/core/storage/models/cached_member_profile.dart';
import 'package:quest/core/storage/models/cached_story.dart';

final localDatabaseProvider = Provider<LocalDatabaseService>((ref) {
  throw UnimplementedError(
    'localDatabaseProvider must be overridden in ProviderScope',
  );
});

/// Unified local database service — all structured offline data lives here.
///
/// Caching layer assignments:
///   Hive Box 'chat_rooms'       — ChatRoom metadata (existing)
///   Hive Box 'chat_messages'    — ChatMessage records (existing)
///   Hive Box 'feed_video_cache' — Feed video stale-while-revalidate + seen-ID dedup (typeId 10)
///   Hive Box 'profile_cache'    — Member profile 15-min stale-while-revalidate (typeId 11)
///   Hive Box 'story_cache'      — Story 24-hour TTL cache (typeId 12)
///
/// NOTE: Isar was evaluated and rejected \u2014 isar 3.1.0+1 only supports Dart <3.0
/// and isar_community has no stable pub.dev release. See pubspec.yaml comment.
class LocalDatabaseService {
  // ── Chat boxes (existing) ─────────────────────────────────────────────────
  late Box<LocalChatRoom> chatRoomsBox;
  late Box<LocalChatMessage> chatMessagesBox;

  // ── New cache boxes ───────────────────────────────────────────────────────
  late Box<CachedFeedVideo> feedVideoBox;
  late Box<CachedMemberProfile> profileBox;
  late Box<CachedStory> storyBox;

  Future<void> init() async {
    await Hive.initFlutter();

    // Register all type adapters — guard with isAdapterRegistered to survive hot restart
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(LocalChatRoomAdapter());
    }
    if (!Hive.isAdapterRegistered(2)) {
      Hive.registerAdapter(LocalChatMessageAdapter());
    }
    if (!Hive.isAdapterRegistered(10)) {
      Hive.registerAdapter(CachedFeedVideoAdapter());
    }
    if (!Hive.isAdapterRegistered(11)) {
      Hive.registerAdapter(CachedMemberProfileAdapter());
    }
    if (!Hive.isAdapterRegistered(12)) {
      Hive.registerAdapter(CachedStoryAdapter());
    }

    chatRoomsBox =
        await Hive.openBox<LocalChatRoom>('chat_rooms');
    chatMessagesBox =
        await Hive.openBox<LocalChatMessage>('chat_messages');
    feedVideoBox =
        await Hive.openBox<CachedFeedVideo>('feed_video_cache');
    profileBox =
        await Hive.openBox<CachedMemberProfile>('profile_cache');
    storyBox =
        await Hive.openBox<CachedStory>('story_cache');
  }

  // ── Feed helpers ──────────────────────────────────────────────────────────

  /// Cache a batch of feed videos. Keyed by videoId, capped at 100 entries.
  Future<void> cacheFeedVideos(List<CachedFeedVideo> videos) async {
    for (final v in videos) {
      await feedVideoBox.put(v.videoId, v);
    }
    if (feedVideoBox.length > 100) {
      final sorted = feedVideoBox.values.toList()
        ..sort((a, b) => a.cachedAt.compareTo(b.cachedAt));
      final excess = feedVideoBox.length - 100;
      for (int i = 0; i < excess; i++) {
        await feedVideoBox.delete(sorted[i].videoId);
      }
    }
  }

  /// Returns up to [limit] cached feed videos ordered by cachedAt descending.
  List<CachedFeedVideo> getCachedFeedVideos({int limit = 15}) {
    final all = feedVideoBox.values.toList()
      ..sort((a, b) => b.cachedAt.compareTo(a.cachedAt));
    return all.take(limit).toList();
  }

  /// Returns IDs of videos the user has already seen (capped at 200).
  List<String> getSeenVideoIds() {
    return feedVideoBox.values
        .where((v) => v.hasSeen)
        .map((v) => v.videoId)
        .take(200)
        .toList();
  }

  /// Marks a video as seen in the local cache.
  Future<void> markVideoSeen(String videoId) async {
    final cached = feedVideoBox.get(videoId);
    if (cached != null) {
      cached.hasSeen = true;
      await cached.save();
    }
  }

  /// Optimistically increments likeCount for a cached video.
  Future<void> incrementLikeCount(String videoId) async {
    final cached = feedVideoBox.get(videoId);
    if (cached != null) {
      cached.likeCount++;
      await cached.save();
    }
  }

  // ── Member profile helpers ────────────────────────────────────────────────

  /// Returns the cached profile for [userId], or null if not cached.
  CachedMemberProfile? getCachedProfile(String userId) {
    return profileBox.get(userId);
  }

  /// Writes or updates a member profile in the cache.
  Future<void> cacheProfile(CachedMemberProfile profile) async {
    await profileBox.put(profile.userId, profile);
  }

  // ── Story helpers ─────────────────────────────────────────────────────────

  /// Returns non-expired cached stories ordered by createdAt descending.
  List<CachedStory> getCachedStories() {
    final list = storyBox.values.where((s) => !s.isExpired).toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  /// Returns non-expired cached stories ordered by createdAt descending.
  List<CachedStory> getValidStories() {
    final list = storyBox.values.where((s) => !s.isExpired).toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  /// Writes a batch of stories to the cache.
  Future<void> cacheStories(List<CachedStory> stories) async {
    await pruneExpiredStories();
    for (final s in stories) {
      if (!s.isExpired) {
        await storyBox.put(s.storyId, s);
      }
    }
  }

  /// Marks a story as seen in the local cache.
  Future<void> markStorySeen(String storyId) async {
    final cached = storyBox.get(storyId);
    if (cached != null) {
      cached.isSeen = true;
      await cached.save();
    }
  }

  /// Copies the sender's uploaded story file to a managed `story_media` folder
  /// so they never have to re-download their own story within its 24h TTL.
  Future<String?> persistSenderStoryMedia(
    String storyId,
    String sourcePath,
  ) async {
    if (kIsWeb || sourcePath.isEmpty || sourcePath.startsWith('http')) {
      return null;
    }
    try {
      final src = File(sourcePath);
      if (!await src.exists()) return null;
      final supportDir = await getApplicationSupportDirectory();
      final mediaDir = Directory('${supportDir.path}/story_media');
      if (!await mediaDir.exists()) {
        await mediaDir.create(recursive: true);
      }
      final dotIdx = sourcePath.lastIndexOf('.');
      final ext = dotIdx != -1 ? sourcePath.substring(dotIdx) : '.mp4';
      final safeId = storyId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final destPath = '${mediaDir.path}/$safeId$ext';
      if (src.path != destPath) {
        await src.copy(destPath);
      }
      return destPath;
    } catch (_) {
      return null;
    }
  }

  Future<void> _deleteLocalFileIfExists(String? path) async {
    if (kIsWeb || path == null || path.isEmpty) return;
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  /// Removes a story from the cache by its ID and deletes any local sender media.
  Future<void> deleteStoryFromCache(String storyId) async {
    final existing = storyBox.get(storyId);
    await _deleteLocalFileIfExists(existing?.localMediaPath);
    await storyBox.delete(storyId);
  }

  /// Evicts all expired stories from the local cache and deletes their local sender files.
  Future<void> pruneExpiredStories() async {
    final expired = storyBox.values.where((s) => s.isExpired).toList();
    for (final s in expired) {
      await _deleteLocalFileIfExists(s.localMediaPath);
    }
    final expiredKeys = expired.map((s) => s.storyId).toList();
    if (expiredKeys.isNotEmpty) {
      await storyBox.deleteAll(expiredKeys);
    }
  }

  /// Wipes all user-session caches when signing out or switching accounts.
  Future<void> clearUserSessionData() async {
    for (final s in storyBox.values) {
      await _deleteLocalFileIfExists(s.localMediaPath);
    }
    await chatRoomsBox.clear();
    await chatMessagesBox.clear();
    await storyBox.clear();
    await profileBox.clear();
    await feedVideoBox.clear();
  }
}
