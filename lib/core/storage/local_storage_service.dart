import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final localStorageServiceProvider = Provider<LocalStorageService>((ref) {
  throw UnimplementedError(
    'localStorageServiceProvider must be overridden in ProviderScope',
  );
});

/// SharedPreferences-backed storage for scalar user data and UI settings.
///
/// Caching layer assignment: this service handles small scalar values only.
/// Structured data (chat, feed, profiles, stories) lives in Hive / Isar.
class LocalStorageService {
  final SharedPreferences _prefs;

  LocalStorageService(this._prefs);

  // ── Profile keys ─────────────────────────────────────────────────────────
  static const String keyProfileUserId = 'profile_user_id';
  static const String keyProfileName = 'profile_name';
  static const String keyProfileAvatarUrl = 'profile_avatar_url';
  static const String keyProfileXp = 'profile_xp';
  static const String keyProfileLevel = 'profile_level';
  static const String keyProfileUsername = 'profile_username';
  static const String keyProfileBio = 'profile_bio';
  static const String keyProfileOnboardingCompleted = 'profile_onboarding_completed';
  static const String keyPendingAvatarPath = 'pending_avatar_path';

  // ── Notification keys ────────────────────────────────────────────────────
  static const String keyNotifyDMs = 'notify_dms';
  static const String keyNotifyGroups = 'notify_groups';
  static const String keyNotifyEvents = 'notify_events';
  static const String keyNotifyQuests = 'notify_quests';
  static const String keySoundEnabled = 'sound_enabled';
  static const String keyHapticEnabled = 'haptic_enabled';

  // ── Privacy keys ─────────────────────────────────────────────────────────
  static const String keyStoryPrivacy = 'story_privacy';
  static const String keyReadReceipts = 'read_receipts';

  // ── Data & Storage keys ──────────────────────────────────────────────────
  static const String keyWifiOnly = 'wifi_only_download';

  // ── Appearance keys ──────────────────────────────────────────────────────
  static const String keySelectedTheme = 'selected_theme';
  static const String keySelectedAccent = 'selected_accent';

  // ── Chat Interaction keys ────────────────────────────────────────────────
  static const String keyPinnedThreadIds = 'pinned_chat_thread_ids';
  static const String keyMutedThreadIds = 'muted_chat_thread_ids';
  static const String keyMarkedUnreadThreadIds = 'marked_unread_chat_thread_ids';

  Set<String> getPinnedThreadIds() {
    final list = _prefs.getStringList(keyPinnedThreadIds) ?? [];
    return list.toSet();
  }

  Future<void> setThreadPinned(String threadId, bool isPinned) async {
    final set = getPinnedThreadIds();
    if (isPinned) {
      set.add(threadId);
    } else {
      set.remove(threadId);
    }
    await _prefs.setStringList(keyPinnedThreadIds, set.toList());
  }

  Set<String> getMutedThreadIds() {
    final list = _prefs.getStringList(keyMutedThreadIds) ?? [];
    return list.toSet();
  }

  Future<void> setThreadMuted(String threadId, bool isMuted) async {
    final set = getMutedThreadIds();
    if (isMuted) {
      set.add(threadId);
    } else {
      set.remove(threadId);
    }
    await _prefs.setStringList(keyMutedThreadIds, set.toList());
  }

  Set<String> getMarkedUnreadThreadIds() {
    final list = _prefs.getStringList(keyMarkedUnreadThreadIds) ?? [];
    return list.toSet();
  }

  Future<void> setThreadUnread(String threadId, bool isUnread) async {
    final set = getMarkedUnreadThreadIds();
    if (isUnread) {
      set.add(threadId);
    } else {
      set.remove(threadId);
    }
    await _prefs.setStringList(keyMarkedUnreadThreadIds, set.toList());
  }

  // ── Feed Interaction keys ────────────────────────────────────────────────
  static const String keyLikedVideoIds = 'liked_feed_video_ids';

  Set<String> getLikedVideoIds() {
    final list = _prefs.getStringList(keyLikedVideoIds) ?? [];
    return list.toSet();
  }

  Future<void> setLikedVideoIds(Set<String> ids) async {
    await _prefs.setStringList(keyLikedVideoIds, ids.toList());
  }

  Future<void> setVideoLiked(String videoId, bool isLiked) async {
    final set = getLikedVideoIds();
    if (isLiked) {
      set.add(videoId);
    } else {
      set.remove(videoId);
    }
    await _prefs.setStringList(keyLikedVideoIds, set.toList());
  }

  // ── Profile methods ───────────────────────────────────────────────────────

  Future<void> saveProfile({
    String? userId,
    required String name,
    required String avatarUrl,
    required int xp,
    required int level,
    String? username,
    String? bio,
    bool onboardingCompleted = true,
  }) async {
    if (userId != null) await _prefs.setString(keyProfileUserId, userId);
    await _prefs.setString(keyProfileName, name);
    await _prefs.setString(keyProfileAvatarUrl, avatarUrl);
    await _prefs.setInt(keyProfileXp, xp);
    await _prefs.setInt(keyProfileLevel, level);
    if (username != null) await _prefs.setString(keyProfileUsername, username);
    if (bio != null) await _prefs.setString(keyProfileBio, bio);
    await _prefs.setBool(keyProfileOnboardingCompleted, onboardingCompleted);
  }

  Map<String, dynamic>? getProfile() {
    final name = _prefs.getString(keyProfileName);
    if (name == null) return null;

    return {
      'userId': _prefs.getString(keyProfileUserId),
      'name': name,
      'avatarUrl': _prefs.getString(keyProfileAvatarUrl) ?? '',
      'xp': _prefs.getInt(keyProfileXp) ?? 0,
      'level': _prefs.getInt(keyProfileLevel) ?? 1,
      'username': _prefs.getString(keyProfileUsername),
      'bio': _prefs.getString(keyProfileBio),
      'onboardingCompleted':
          _prefs.getBool(keyProfileOnboardingCompleted) ?? true,
    };
  }

  Future<void> setPendingAvatarPath(String? path) async {
    if (path == null || path.isEmpty) {
      await _prefs.remove(keyPendingAvatarPath);
    } else {
      await _prefs.setString(keyPendingAvatarPath, path);
    }
  }

  String? getPendingAvatarPath() => _prefs.getString(keyPendingAvatarPath);

  Future<void> clearProfile() async {
    for (final k in [
      keyProfileUserId,
      keyProfileName,
      keyProfileAvatarUrl,
      keyProfileXp,
      keyProfileLevel,
      keyProfileUsername,
      keyProfileBio,
      keyProfileOnboardingCompleted,
      keyPendingAvatarPath,
      keyLikedVideoIds,
    ]) {
      await _prefs.remove(k);
    }
  }

  // ── Typed generic accessors ───────────────────────────────────────────────

  bool getBool(String key, {bool defaultValue = true}) =>
      _prefs.getBool(key) ?? defaultValue;

  Future<void> setBool(String key, bool value) async =>
      _prefs.setBool(key, value);

  int getInt(String key, {int defaultValue = 0}) =>
      _prefs.getInt(key) ?? defaultValue;

  Future<void> setInt(String key, int value) async =>
      _prefs.setInt(key, value);

  String? getString(String key) => _prefs.getString(key);

  Future<void> setString(String key, String value) async =>
      _prefs.setString(key, value);

  // ── Convenience settings accessors ────────────────────────────────────────

  // Notifications
  bool get notifyDMs => getBool(keyNotifyDMs, defaultValue: true);
  bool get notifyGroups => getBool(keyNotifyGroups, defaultValue: true);
  bool get notifyEvents => getBool(keyNotifyEvents, defaultValue: true);
  bool get notifyQuests => getBool(keyNotifyQuests, defaultValue: true);
  bool get soundEnabled => getBool(keySoundEnabled, defaultValue: true);
  bool get hapticEnabled => getBool(keyHapticEnabled, defaultValue: true);

  // Privacy
  String get storyPrivacy =>
      _prefs.getString(keyStoryPrivacy) ?? 'Everyone';
  bool get readReceipts => getBool(keyReadReceipts, defaultValue: true);

  // Data
  bool get wifiOnly => getBool(keyWifiOnly, defaultValue: true);

  // Appearance
  String get selectedTheme =>
      _prefs.getString(keySelectedTheme) ?? 'Midnight OLED';
  String get selectedAccent =>
      _prefs.getString(keySelectedAccent) ?? 'Quest Blue';
}
