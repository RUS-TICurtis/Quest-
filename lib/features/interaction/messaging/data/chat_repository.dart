import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/core/network/network_info.dart';
import 'package:quest/core/services/app_notification_service.dart';
import 'package:quest/core/storage/local_database_service.dart';
import 'package:quest/core/storage/models/local_chat_room.dart';
import 'package:quest/core/storage/models/local_chat_message.dart';
import 'package:quest/core/storage/local_storage_service.dart';
import 'cortex_ai_service.dart';
import 'chat_provider.dart';
import 'chat_repository_interface.dart';
export 'chat_repository_interface.dart';

class SupabaseChatRepository implements ChatRepository {
  final SupabaseClient _supabase;
  final NetworkInfo _networkInfo;
  final LocalDatabaseService _localDb;
  final LocalStorageService _localStorage;
  final CortexAiService _cortexService = CortexAiService();
  final List<String> _cortexSuggestions = [
    'How do I set goals?',
    'What is Quest?',
    'Help with daily habits',
  ];

  RealtimeChannel? _realtimeChannel;
  RealtimeChannel? _roomChannel;
  String? _activeRoomId;
  StreamController<List<ChatThread>>? _activeController;
  final StreamController<Map<String, bool>> _typingController =
      StreamController<Map<String, bool>>.broadcast();
  final Map<String, DateTime> _peerLastReadByRoom = {};
  final Map<String, bool> _peerPresentByRoom = {};
  final Map<String, Set<String>> _typingUsersByRoom = {};
  StreamSubscription<bool>? _connectivitySub;
  Timer? _syncDebounce;
  bool _isSyncingOutbox = false;

  SupabaseChatRepository(
    this._supabase,
    this._networkInfo,
    this._localDb,
    this._localStorage,
  );

  void dispose() {
    _syncDebounce?.cancel();
    _connectivitySub?.cancel();
    _realtimeChannel?.unsubscribe();
    _roomChannel?.unsubscribe();
    _typingController.close();
    _activeController?.close();
  }

  void _notifyLocalChange(String userId) {
    if (_activeController != null && !_activeController!.isClosed) {
      _activeController!.add(_buildThreadsFromLocal(userId));
    }
  }

  @override
  Stream<List<ChatThread>> getThreadsStream() async* {
    final userId = _supabase.auth.currentUser?.id ?? 'me';

    if (userId != 'me') {
      _syncThreads(userId);

      // Flush pending outbox messages automatically on network reconnection
      _connectivitySub?.cancel();
      _connectivitySub = _networkInfo.onConnectivityChanged.listen((connected) {
        if (connected) {
          _syncOutbox(userId);
        }
      });

      // Realtime subscription — debounced background sync for non-active rooms
      _realtimeChannel?.unsubscribe();
      _realtimeChannel = _supabase
          .channel('chat_messages_for_$userId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'chat_messages',
            callback: (payload) {
              if (payload.eventType == PostgresChangeEvent.insert) {
                _notifyIncomingChatIfNeeded(
                  payload.newRecord,
                  currentUserId: userId,
                );
              }
              _syncDebounce?.cancel();
              _syncDebounce = Timer(
                const Duration(milliseconds: 350),
                () => _syncThreads(userId),
              );
            },
          )
          .subscribe();
    }

    // Yield initial local snapshot
    yield _buildThreadsFromLocal(userId);

    // Watch BOTH chatRoomsBox AND chatMessagesBox for instantaneous reactive updates
    final controller = StreamController<List<ChatThread>>.broadcast();
    _activeController = controller;

    final sub1 = _localDb.chatRoomsBox.watch().listen((_) {
      if (!controller.isClosed) controller.add(_buildThreadsFromLocal(userId));
    });
    final sub2 = _localDb.chatMessagesBox.watch().listen((_) {
      if (!controller.isClosed) controller.add(_buildThreadsFromLocal(userId));
    });

    try {
      await for (final threads in controller.stream) {
        yield threads;
      }
    } finally {
      await _connectivitySub?.cancel();
      _connectivitySub = null;
      await sub1.cancel();
      await sub2.cancel();
      await controller.close();
      if (_activeController == controller) {
        _activeController = null;
      }
    }
  }

  static String _formatMessageTime(String raw) {
    final dt = DateTime.tryParse(raw)?.toLocal();
    if (dt == null) return raw;
    final hour = dt.hour;
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = hour >= 12 ? 'PM' : 'AM';
    final h12 = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour);
    return '$h12:$minute $period';
  }

  static String _formatThreadListTime(String raw) {
    if (raw.isEmpty) return '';
    final dt = DateTime.tryParse(raw)?.toLocal();
    if (dt == null) return raw; // already formatted like "11:35 AM"
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final msgDay = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(msgDay).inDays;
    if (diff == 0) return _formatMessageTime(raw);
    if (diff == 1) return 'Yesterday';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day}';
  }

  LocalChatRoom _copyRoomWith(
    LocalChatRoom room, {
    String? name,
    String? avatarUrl,
    String? userHandle,
    String? lastMessageText,
    String? lastMessageTime,
    int? unreadCount,
  }) {
    return LocalChatRoom(
      roomId: room.roomId,
      name: name ?? room.name,
      lastMessageText: lastMessageText ?? room.lastMessageText,
      lastMessageTime: lastMessageTime ?? room.lastMessageTime,
      unreadCount: unreadCount ?? room.unreadCount,
      isAiCoach: room.isAiCoach,
      roomType: room.roomType,
      avatarUrl: avatarUrl ?? room.avatarUrl,
      userHandle: userHandle ?? room.userHandle,
      otherUserId: room.otherUserId,
    );
  }

  List<ChatThread> _buildThreadsFromLocal(String userId) {
    // Ensure AI Coach is seeded if missing
    if (!_localDb.chatRoomsBox.containsKey('ai_coach')) {
      final now = DateTime.now();
      final welcomeTime = _formatMessageTime(now.toIso8601String());
      _localDb.chatRoomsBox.put(
        'ai_coach',
        LocalChatRoom(
          roomId: 'ai_coach',
          name: 'Cortex AI Guide',
          lastMessageText: 'I am Cortex, your personal guide and coach.',
          lastMessageTime: welcomeTime,
          unreadCount: 0,
          isAiCoach: true,
        ),
      );
      _localDb.chatMessagesBox.put(
        'cortex_welcome',
        LocalChatMessage(
          messageId: 'cortex_welcome',
          roomId: 'ai_coach',
          text: 'Greetings, Explorer. I am Cortex—your personal guide and high-performance coach within Quest. Whether you need strategy for conquering habits, designing your daily routine, analyzing challenges, or unlocking momentum, I am with you.',
          senderId: 'cortex',
          createdAt: now.toIso8601String(),
          type: 'text',
          isPending: false,
        ),
      );
    }

    final threads = <ChatThread>[];
    final pinnedSet = _localStorage.getPinnedThreadIds();
    final mutedSet = _localStorage.getMutedThreadIds();
    final unreadSet = _localStorage.getMarkedUnreadThreadIds();

    for (var localRoom in _localDb.chatRoomsBox.values) {
      final localMessages =
          _localDb.chatMessagesBox.values
              .where((m) => m.roomId == localRoom.roomId)
              .toList()
            ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

      final messages = localMessages.map<ChatMessage>((m) {
        Map<String, dynamic> meta = const {};
        if (m.metadataJson != null && m.metadataJson!.isNotEmpty) {
          try {
            meta = jsonDecode(m.metadataJson!) as Map<String, dynamic>;
          } catch (e) {
            debugPrint('[ChatRepository] _syncThreads DM profile lookup error: $e');
          }
        }

        ReplyData? replyTo;
        if (meta['replyTo'] is Map<String, dynamic>) {
          final r = meta['replyTo'] as Map<String, dynamic>;
          replyTo = ReplyData(
            originalMessageId: r['originalMessageId'] as String? ?? '',
            senderId: r['senderId'] as String? ?? '',
            senderName: r['senderName'] as String? ?? '',
            previewText: r['previewText'] as String? ?? '',
          );
        }

        PollData? pollData;
        if (meta['pollData'] is Map<String, dynamic>) {
          final p = meta['pollData'] as Map<String, dynamic>;
          final opts = (p['options'] as List<dynamic>? ?? [])
              .map(
                (o) => PollOption(
                  id: o['id'] as String? ?? '',
                  title: o['title'] as String? ?? '',
                  voterUserIds: (o['voterUserIds'] as List<dynamic>?)
                          ?.map((e) => e.toString())
                          .toList() ??
                      const [],
                ),
              )
              .toList();
          pollData = PollData(
            question: p['question'] as String? ?? m.text,
            options: opts,
            isMultipleAnswers: p['isMultipleAnswers'] as bool? ??
                p['isMultipleChoice'] as bool? ??
                false,
          );
        }

        final reactions = (meta['reactions'] as List<dynamic>? ?? [])
            .map(
              (r) => BubbleReaction(
                emoji: r['emoji'] as String? ?? '',
                userIds: (r['userIds'] as List<dynamic>?)
                        ?.map((e) => e.toString())
                        .toList() ??
                    const [],
                count: (r['count'] as num?)?.toInt() ?? 1,
              ),
            )
            .where((r) => r.emoji.isNotEmpty)
            .toList();

        final sentAt = DateTime.tryParse(m.createdAt);
        final peerLastRead = _peerLastReadByRoom[localRoom.roomId];
        final isPeerPresent = _peerPresentByRoom[localRoom.roomId] == true;
        final MessageStatus computedStatus;
        if (m.isPending) {
          computedStatus = MessageStatus.pending;
        } else if ((meta['isRead'] == true) ||
            (peerLastRead != null &&
                sentAt != null &&
                !sentAt.toUtc().isAfter(peerLastRead.toUtc()))) {
          computedStatus = MessageStatus.read;
        } else if (isPeerPresent) {
          computedStatus = MessageStatus.delivered;
        } else {
          computedStatus = MessageStatus.sent;
        }

        return ChatMessage(
          id: m.messageId,
          text: m.text,
          isMe: m.senderId == userId || m.senderId == 'me',
          time: _formatMessageTime(m.createdAt),
          sentAt: sentAt,
          type: MessageType.values.firstWhere(
            (e) => e.toString().split('.').last == m.type,
            orElse: () => MessageType.text,
          ),
          status: computedStatus,
          mediaUrl: m.mediaUrl,
          fileName: m.fileName,
          fileSize: m.fileSize,
          linkTitle: m.linkTitle,
          linkSubtitle: m.linkSubtitle,
          linkTargetRoute: m.linkTargetRoute,
          replyTo: replyTo,
          pollData: pollData,
          reactions: reactions,
          isPinned: meta['isPinned'] as bool? ?? false,
        );
      }).toList();

      final isPinned = pinnedSet.contains(localRoom.roomId);
      final isMuted = mutedSet.contains(localRoom.roomId);
      final isMarkedUnread = unreadSet.contains(localRoom.roomId);

      String displayName = localRoom.name;
      String? avatarUrl = localRoom.avatarUrl;
      String? userHandle = localRoom.userHandle;
      final profileLookupKey = localRoom.otherUserId ?? localRoom.roomId;
      final cachedProfile = _localDb.getCachedProfile(profileLookupKey);
      if (cachedProfile != null) {
        if (cachedProfile.name.isNotEmpty) {
          displayName = cachedProfile.name;
        } else if (cachedProfile.username != null && cachedProfile.username!.isNotEmpty) {
          displayName = cachedProfile.username!;
        }
        avatarUrl ??= cachedProfile.avatarUrl;
        userHandle ??= cachedProfile.username;
      }

      final isGroup = localRoom.roomType == 'group' ||
          localRoom.roomType == 'community' ||
          localRoom.roomType == 'event' ||
          localRoom.roomId.startsWith('grp_') ||
          localRoom.roomId.startsWith('group_');
      final isChannel = localRoom.roomType == 'channel' ||
          localRoom.roomId.startsWith('chn_') ||
          localRoom.roomId.startsWith('channel_');
      final pinnedMsg = messages.where((m) => m.isPinned).lastOrNull;
      final latestMsg = messages.isNotEmpty ? messages.last : null;
      final effectiveSubtitle = (latestMsg != null && latestMsg.text.isNotEmpty)
          ? latestMsg.text
          : localRoom.lastMessageText;
      final effectiveTime = (latestMsg != null && latestMsg.sentAt != null)
          ? _formatThreadListTime(latestMsg.sentAt!.toIso8601String())
          : (latestMsg != null && latestMsg.time.isNotEmpty)
              ? latestMsg.time
              : _formatThreadListTime(localRoom.lastMessageTime);

      threads.add(
        ChatThread(
          id: localRoom.roomId,
          title: displayName,
          subtitle: effectiveSubtitle,
          time: effectiveTime,
          unread: isMarkedUnread ? (localRoom.unreadCount > 0 ? localRoom.unreadCount : 1) : localRoom.unreadCount,
          isAiCoach: localRoom.isAiCoach,
          otherUserId: localRoom.otherUserId,
          aiSuggestions: localRoom.isAiCoach ? List.unmodifiable(_cortexSuggestions) : const [],
          isPinned: isPinned,
          isMuted: isMuted,
          isGroup: isGroup,
          isChannel: isChannel,
          userHandle: userHandle,
          avatarUrl: avatarUrl,
          pinnedMessageText: pinnedMsg?.text,
          messages: messages,
        ),
      );
    }

    // Default Telegram-inspired sorting: pinned first, then by last message timestamp descending
    threads.sort((a, b) {
      if (a.isPinned && !b.isPinned) return -1;
      if (!a.isPinned && b.isPinned) return 1;
      final aTime = a.messages.isNotEmpty ? a.messages.last.sentAt : null;
      final bTime = b.messages.isNotEmpty ? b.messages.last.sentAt : null;
      if (aTime != null && bTime != null) {
        return bTime.compareTo(aTime);
      }
      return 0;
    });

    return threads;
  }

  Future<void> _syncThreads(String userId, {bool flushOutbox = true}) async {
    final isOnline = await _networkInfo.isConnected;
    if (!isOnline) {
      return;
    }

    try {
      final participantsData = await _supabase
          .from('chat_participants')
          .select()
          .eq('userId', userId);

      for (var pData in participantsData) {
        final roomId = pData['roomId'];

        final roomData = await _supabase
            .from('chat_rooms')
            .select()
            .eq('id', roomId)
            .single();

        String resolvedRoomName = roomData['name'] ?? 'Chat';
        String? resolvedAvatarUrl =
            (roomData['avatarUrl'] ?? roomData['avatar_url']) as String?;
        String? resolvedUserHandle = roomData['handle'] as String?;
        String? otherUserId;
        final isGroup = roomData['isGroup'] == true;
        if (!isGroup) {
          try {
            final otherPart = await _supabase
                .from('chat_participants')
                .select('userId, lastReadAt')
                .eq('roomId', roomId)
                .neq('userId', userId)
                .maybeSingle();

            if (otherPart != null && otherPart['userId'] != null) {
              otherUserId = otherPart['userId'] as String;
              final rawLastRead = otherPart['lastReadAt'] as String?;
              if (rawLastRead != null) {
                final parsed = DateTime.tryParse(rawLastRead);
                if (parsed != null) _peerLastReadByRoom[roomId] = parsed;
              }
              final otherProfile = await _supabase
                  .from('profiles')
                  .select('name, username, avatar_url')
                  .eq('id', otherUserId)
                  .maybeSingle();

              if (otherProfile != null) {
                final String? pName = otherProfile['name'] as String?;
                final String? pUsername = otherProfile['username'] as String?;
                final String? pAvatar = otherProfile['avatar_url'] as String?;
                if (pName != null && pName.trim().isNotEmpty) {
                  resolvedRoomName = pName.trim();
                } else if (pUsername != null && pUsername.trim().isNotEmpty) {
                  resolvedRoomName = pUsername.trim();
                }
                if (pUsername != null && pUsername.trim().isNotEmpty) {
                  resolvedUserHandle = pUsername.trim();
                }
                if (pAvatar != null && pAvatar.trim().isNotEmpty) {
                  resolvedAvatarUrl = pAvatar.trim();
                }
              }
            }
          } catch (e) {
            debugPrint('[ChatRepository] _syncThreads DM profile lookup error: $e');
          }
        }

        final String resolvedRoomType = (roomData['room_type'] as String?) ??
            (isGroup ? 'group' : 'dm');
        final rawUnread = (pData['unread_count'] as num?)?.toInt() ?? 0;
        final effectiveUnread = roomId == _activeRoomId ? 0 : rawUnread;
        final localRoom = LocalChatRoom(
          roomId: roomId,
          name: resolvedRoomName,
          lastMessageText: roomData['lastMessageText'] ?? '',
          lastMessageTime: roomData['lastMessageTime'] ?? '',
          unreadCount: effectiveUnread,
          isAiCoach: false,
          roomType: resolvedRoomType,
          avatarUrl: resolvedAvatarUrl,
          userHandle: resolvedUserHandle,
          otherUserId: otherUserId,
        );
        await _localDb.chatRoomsBox.put(roomId, localRoom);

        final messagesData = await _supabase
            .from('chat_messages')
            .select()
            .eq('roomId', roomId)
            .order('createdAt', ascending: false)
            .limit(50);

        for (var m in messagesData) {
          final meta = m['metadata'];
          final serverId = m['id'] as String;
          final clientId = m['client_id'] as String?;
          final senderId = (m['senderId'] ?? '') as String;
          final msgText = (m['text'] ?? '') as String;
          final msgTime = (m['createdAt'] ?? m['time'] ?? '') as String;

          if (clientId != null && clientId.isNotEmpty) {
            await _localDb.chatMessagesBox.delete(clientId);
          }

          // Remove any matching optimistic temp entry so server row doesn't duplicate it
          final staleTempIds = _localDb.chatMessagesBox.values
              .where((local) =>
                  local.messageId.startsWith('msg_') &&
                  local.roomId == roomId &&
                  local.senderId == senderId &&
                  local.text == msgText &&
                  local.createdAt == msgTime)
              .map((local) => local.messageId)
              .toList();
          for (final staleId in staleTempIds) {
            await _localDb.chatMessagesBox.delete(staleId);
          }

          final localMsg = LocalChatMessage(
            messageId: serverId,
            roomId: roomId,
            text: msgText,
            senderId: senderId,
            createdAt: msgTime,
            type: m['type'] ?? 'text',
            isPending: false,
            mediaUrl: m['media_url'] as String?,
            fileName: m['file_name'] as String?,
            fileSize: (m['file_size'] as num?)?.toInt(),
            linkTitle: m['linkTitle'] as String?,
            linkSubtitle: m['linkSubtitle'] as String?,
            linkTargetRoute: m['linkTargetRoute'] as String?,
            metadataJson: meta is Map
                ? jsonEncode(meta)
                : (meta is String ? meta : null),
          );
          await _localDb.chatMessagesBox.put(localMsg.messageId, localMsg);
        }
      }

      if (flushOutbox) {
        await _syncOutbox(userId);
      }
    } catch (_) {
      // Silent sync fallback
    }
  }

  Future<String?> _sendPayloadToRemote({
    required String roomId,
    required String senderId,
    required String text,
    required String timeIso,
    required String typeStr,
    String? clientId,
    String? mediaUrl,
    String? fileName,
    int? fileSize,
    String? linkTitle,
    String? linkSubtitle,
    String? linkTargetRoute,
    Map<String, dynamic> metadata = const {},
  }) async {
    String targetRoomId = roomId;
    final isUuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(roomId);
    if (!isUuid) {
      targetRoomId = await getOrCreateRoomForUser(roomId);
    }

    try {
      final res = await _supabase.functions.invoke(
        'send-message',
        body: {
          'roomId': targetRoomId,
          'text': text,
          'time': timeIso,
          'type': typeStr,
          'client_id': ?clientId,
          'media_url': ?mediaUrl,
          'file_name': ?fileName,
          'file_size': ?fileSize,
          'linkTitle': ?linkTitle,
          'linkSubtitle': ?linkSubtitle,
          'linkTargetRoute': ?linkTargetRoute,
          if (metadata.isNotEmpty) 'metadata': metadata,
        },
      );
      final data = res.data;
      if (data is Map && data['id'] is String) {
        return data['id'] as String;
      }
      if (data is Map && data['message'] is Map && data['message']['id'] is String) {
        return data['message']['id'] as String;
      }
      return null;
    } catch (_) {
      final inserted = await _supabase
          .from('chat_messages')
          .insert({
            'roomId': targetRoomId,
            'senderId': senderId,
            'text': text,
            'time': timeIso,
            'type': typeStr,
            'client_id': ?clientId,
            'media_url': ?mediaUrl,
            'file_name': ?fileName,
            'file_size': ?fileSize,
            'linkTitle': ?linkTitle,
            'linkSubtitle': ?linkSubtitle,
            'linkTargetRoute': ?linkTargetRoute,
            if (metadata.isNotEmpty) 'metadata': metadata,
          })
          .select('id')
          .maybeSingle();
      return inserted?['id'] as String?;
    }
  }

  Future<void> _syncOutbox(String userId) async {
    if (_isSyncingOutbox) return;
    // Clear any legacy local-only ai_coach messages mistakenly marked pending
    final staleAiCoach = _localDb.chatMessagesBox.values
        .where((m) => m.isPending && m.roomId == 'ai_coach')
        .toList();
    for (final m in staleAiCoach) {
      await _localDb.chatMessagesBox.put(
        m.messageId,
        LocalChatMessage(
          messageId: m.messageId,
          roomId: m.roomId,
          text: m.text,
          senderId: m.senderId,
          createdAt: m.createdAt,
          type: m.type,
          isPending: false,
          mediaUrl: m.mediaUrl,
          fileName: m.fileName,
          fileSize: m.fileSize,
          linkTitle: m.linkTitle,
          linkSubtitle: m.linkSubtitle,
          linkTargetRoute: m.linkTargetRoute,
          metadataJson: m.metadataJson,
        ),
      );
    }

    final pendingMessages = _localDb.chatMessagesBox.values
        .where((m) => m.isPending && m.senderId == userId && m.roomId != 'ai_coach')
        .toList();
    if (pendingMessages.isEmpty) return;

    final isOnline = await _networkInfo.isConnected;
    if (!isOnline) return;

    _isSyncingOutbox = true;
    var anySynced = false;
    try {
      for (final pendingMsg in pendingMessages) {
        try {
          Map<String, dynamic> decodedMeta = const {};
          if (pendingMsg.metadataJson != null && pendingMsg.metadataJson!.isNotEmpty) {
            try {
              final raw = jsonDecode(pendingMsg.metadataJson!);
              if (raw is Map<String, dynamic>) decodedMeta = raw;
            } catch (_) {}
          }

          await _sendPayloadToRemote(
            roomId: pendingMsg.roomId,
            senderId: pendingMsg.senderId,
            text: pendingMsg.text,
            timeIso: pendingMsg.createdAt,
            typeStr: pendingMsg.type,
            clientId: pendingMsg.messageId,
            mediaUrl: pendingMsg.mediaUrl,
            fileName: pendingMsg.fileName,
            fileSize: pendingMsg.fileSize,
            linkTitle: pendingMsg.linkTitle,
            linkSubtitle: pendingMsg.linkSubtitle,
            linkTargetRoute: pendingMsg.linkTargetRoute,
            metadata: decodedMeta,
          );
          await _localDb.chatMessagesBox.delete(pendingMsg.messageId);
          anySynced = true;
        } catch (e) {
          debugPrint('[ChatRepository] outbox retry deferred: $e');
        }
      }
      if (anySynced) {
        await _syncThreads(userId, flushOutbox: false);
      }
    } finally {
      _isSyncingOutbox = false;
    }
  }

  @override
  Future<void> sendMessage({
    required String threadId,
    required String text,
    MessageType type = MessageType.text,
    int voiceDurationSeconds = 0,
    String? audioDuration,
    List<double>? waveform,
    String? linkTitle,
    String? linkSubtitle,
    String? linkTargetRoute,
    ReplyData? replyTo,
    String? mediaUrl,
    String? fileName,
    int? fileSize,
    PollData? pollData,
  }) async {
    final now = DateTime.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final userId = _supabase.auth.currentUser?.id ?? 'me';

    final tempId = 'msg_${now.millisecondsSinceEpoch}';
    final Map<String, dynamic> metadata = {};
    if (replyTo != null) {
      metadata['replyTo'] = {
        'originalMessageId': replyTo.originalMessageId,
        'senderId': replyTo.senderId,
        'senderName': replyTo.senderName,
        'previewText': replyTo.previewText,
      };
    }
    if (pollData != null) {
      metadata['pollData'] = {
        'question': pollData.question,
        'isMultipleAnswers': pollData.isMultipleAnswers,
        'options': pollData.options
            .map(
              (o) => {
                'id': o.id,
                'title': o.title,
                'voterUserIds': o.voterUserIds,
              },
            )
            .toList(),
      };
    }
    final metadataStr = metadata.isNotEmpty ? jsonEncode(metadata) : null;

    final localMsg = LocalChatMessage(
      messageId: tempId,
      roomId: threadId,
      text: text,
      senderId: userId,
      createdAt: now.toIso8601String(),
      type: type.toString().split('.').last,
      isPending: userId != 'me' && threadId != 'ai_coach',
      mediaUrl: mediaUrl,
      fileName: fileName,
      fileSize: fileSize,
      linkTitle: linkTitle,
      linkSubtitle: linkSubtitle,
      linkTargetRoute: linkTargetRoute,
      metadataJson: metadataStr,
    );

    // 1. Instantly record locally in Hive for zero-latency UI rendering
    await _localDb.chatMessagesBox.put(tempId, localMsg);

    // 2. Update local room last message metadata
    final existingRoom = _localDb.chatRoomsBox.get(threadId);
    if (existingRoom != null) {
      String resolvedName = existingRoom.name;
      String? resolvedHandle = existingRoom.userHandle;
      String? resolvedAvatar = existingRoom.avatarUrl;
      if ((resolvedName == 'Chat' || resolvedName == 'Direct Chat') &&
          existingRoom.otherUserId != null) {
        final cached = _localDb.getCachedProfile(existingRoom.otherUserId!);
        if (cached != null) {
          if (cached.name.trim().isNotEmpty) {
            resolvedName = cached.name.trim();
          } else if (cached.username != null && cached.username!.trim().isNotEmpty) {
            resolvedName = cached.username!.trim();
          }
          if (cached.username != null && cached.username!.trim().isNotEmpty) {
            resolvedHandle = cached.username!.trim();
          }
          if (cached.avatarUrl != null && cached.avatarUrl!.trim().isNotEmpty) {
            resolvedAvatar = cached.avatarUrl!.trim();
          }
        }
      }
      await _localDb.chatRoomsBox.put(
        threadId,
        _copyRoomWith(
          existingRoom,
          name: resolvedName,
          avatarUrl: resolvedAvatar,
          userHandle: resolvedHandle,
          lastMessageText: text.isNotEmpty
              ? text
              : (type == MessageType.image ? '📷 Photo' : 'Voice note'),
          lastMessageTime: timeStr,
          unreadCount: 0,
        ),
      );
    } else {
      String fallbackName = 'Chat';
      final cachedProfile = _localDb.getCachedProfile(threadId);
      if (cachedProfile != null) {
        final pName = cachedProfile.name;
        final pUser = cachedProfile.username;
        fallbackName = pName.isNotEmpty
            ? pName
            : (pUser != null && pUser.isNotEmpty ? '@$pUser' : 'Chat');
      }
      await _localDb.chatRoomsBox.put(
        threadId,
        LocalChatRoom(
          roomId: threadId,
          name: fallbackName,
          lastMessageText: text,
          lastMessageTime: timeStr,
          unreadCount: 0,
          isAiCoach: false,
        ),
      );
    }

    // 2.5 Handle Cortex AI Coach response
    if (threadId == 'ai_coach') {
      _notifyLocalChange(userId);
      _handleCortexInteraction(text, userId);
      return;
    }

    // 3. Online transmission if authenticated and connected
    if (userId != 'me') {
      final isOnline = await _networkInfo.isConnected;
      if (isOnline) {
        try {
          final serverId = await _sendPayloadToRemote(
            roomId: threadId,
            senderId: userId,
            text: text,
            timeIso: now.toIso8601String(),
            typeStr: type.toString().split('.').last,
            clientId: tempId,
            mediaUrl: mediaUrl,
            fileName: fileName,
            fileSize: fileSize,
            linkTitle: linkTitle,
            linkSubtitle: linkSubtitle,
            linkTargetRoute: linkTargetRoute,
            metadata: metadata,
          );

          final resolvedId = serverId ?? tempId;
          if (serverId != null && serverId != tempId) {
            await _localDb.chatMessagesBox.delete(tempId);
          }

          // Mark message confirmed locally under server ID when available
          final confirmedMsg = LocalChatMessage(
            messageId: resolvedId,
            roomId: threadId,
            text: text,
            senderId: userId,
            createdAt: now.toIso8601String(),
            type: type.toString().split('.').last,
            isPending: false,
            mediaUrl: mediaUrl,
            fileName: fileName,
            fileSize: fileSize,
            linkTitle: linkTitle,
            linkSubtitle: linkSubtitle,
            linkTargetRoute: linkTargetRoute,
            metadataJson: metadataStr,
          );
          await _localDb.chatMessagesBox.put(resolvedId, confirmedMsg);
        } catch (e) {
          debugPrint('[ChatRepository] online send notice: $e');
        }
      }
    }
  }

  Future<void> _handleCortexInteraction(String userPrompt, String userId) async {
    _typingController.add({'ai_coach': true});
    try {
      final history = _localDb.chatMessagesBox.values
          .where((m) => m.roomId == 'ai_coach')
          .toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

      final now = DateTime.now();
      final replyId = 'cortex_${now.millisecondsSinceEpoch}';
      final createdAtIso = now.toIso8601String();

      final res = await _cortexService.generateResponse(
        history: history,
        userPrompt: userPrompt,
        onStreamChunk: (partial) {
          if (partial.isEmpty) return;
          _localDb.chatMessagesBox.put(
            replyId,
            LocalChatMessage(
              messageId: replyId,
              roomId: 'ai_coach',
              text: partial,
              senderId: 'cortex',
              createdAt: createdAtIso,
              type: 'text',
              isPending: true,
            ),
          );
          _notifyLocalChange(userId);
        },
      );

      final cortexMsg = LocalChatMessage(
        messageId: replyId,
        roomId: 'ai_coach',
        text: res.reply,
        senderId: 'cortex',
        createdAt: createdAtIso,
        type: 'text',
        isPending: false,
      );

      await _localDb.chatMessagesBox.put(replyId, cortexMsg);

      final timeStr = _formatMessageTime(now.toIso8601String());
      await _localDb.chatRoomsBox.put(
        'ai_coach',
        LocalChatRoom(
          roomId: 'ai_coach',
          name: 'Cortex AI Guide',
          lastMessageText: res.reply,
          lastMessageTime: timeStr,
          unreadCount: 0,
          isAiCoach: true,
        ),
      );

      if (res.suggestions.isNotEmpty) {
        _cortexSuggestions.clear();
        _cortexSuggestions.addAll(res.suggestions);
      }

      _notifyLocalChange(userId);
    } catch (e) {
      debugPrint('[ChatRepository] Cortex interaction error: $e');
    } finally {
      _typingController.add({'ai_coach': false});
    }
  }

  @override
  Future<String> getOrCreateRoomForUser(String otherUserId) async {
    final currentUserId = _supabase.auth.currentUser?.id;
    if (currentUserId == null || otherUserId.isEmpty || otherUserId == 'ai_coach') {
      return otherUserId;
    }

    try {
      final rpcRoomId = await _supabase.rpc(
        'create_chat_with_participants',
        params: {'p_other_user_id': otherUserId},
      );
      if (rpcRoomId is String && rpcRoomId.isNotEmpty) {
        return rpcRoomId;
      }
    } catch (e) {
      debugPrint('[ChatRepository] create_chat_with_participants RPC fallback: $e');
    }

    try {
      // 1. Query target user details for the room name/handle/avatar
      String otherName = 'Direct Chat';
      String? otherUsername;
      String? otherAvatar;
      final cachedProfile = _localDb.getCachedProfile(otherUserId);
      if (cachedProfile != null) {
        if (cachedProfile.name.trim().isNotEmpty) {
          otherName = cachedProfile.name.trim();
        } else if (cachedProfile.username != null &&
            cachedProfile.username!.trim().isNotEmpty) {
          otherName = cachedProfile.username!.trim();
        }
        otherUsername = cachedProfile.username?.trim();
        otherAvatar = cachedProfile.avatarUrl?.trim();
      }
      try {
        final profile = await _supabase
            .from('profiles')
            .select('name, username, avatar_url')
            .eq('id', otherUserId)
            .maybeSingle();
        if (profile != null) {
          final pName = (profile['name'] as String?)?.trim();
          final pUser = (profile['username'] as String?)?.trim();
          final pAvatar = (profile['avatar_url'] as String?)?.trim();
          if (pName != null && pName.isNotEmpty) {
            otherName = pName;
          } else if (pUser != null && pUser.isNotEmpty) {
            otherName = pUser;
          }
          if (pUser != null && pUser.isNotEmpty) {
            otherUsername = pUser;
          }
          if (pAvatar != null && pAvatar.isNotEmpty) {
            otherAvatar = pAvatar;
          }
        }
      } catch (e) {
        debugPrint('[ChatRepository] getOrCreateRoomForUser profile error: $e');
      }

      // 2. Check if 1:1 room already exists between both users
      final myRooms = await _supabase
          .from('chat_participants')
          .select('roomId')
          .eq('userId', currentUserId);

      final myRoomIds = (myRooms as List<dynamic>)
          .map((e) => e['roomId']?.toString())
          .whereType<String>()
          .toSet();

      final otherRooms = await _supabase
          .from('chat_participants')
          .select('roomId')
          .eq('userId', otherUserId);

      final otherRoomIds = (otherRooms as List<dynamic>)
          .map((e) => e['roomId']?.toString())
          .whereType<String>()
          .toSet();

      final sharedCandidates = myRoomIds.intersection(otherRoomIds).toList();
      if (sharedCandidates.isNotEmpty) {
        final dmRoom = await _supabase
            .from('chat_rooms')
            .select('id, lastMessageText, lastMessageTime')
            .inFilter('id', sharedCandidates)
            .eq('isGroup', false)
            .limit(1)
            .maybeSingle();
        if (dmRoom != null && dmRoom['id'] != null) {
          final existingId = dmRoom['id'] as String;
          final existingLocal = _localDb.chatRoomsBox.get(existingId);
          await _localDb.chatRoomsBox.put(
            existingId,
            LocalChatRoom(
              roomId: existingId,
              name: otherName,
              lastMessageText: existingLocal?.lastMessageText ??
                  (dmRoom['lastMessageText'] as String?) ??
                  '',
              lastMessageTime: existingLocal?.lastMessageTime ??
                  (dmRoom['lastMessageTime'] as String?) ??
                  'Now',
              unreadCount: existingLocal?.unreadCount ?? 0,
              isAiCoach: false,
              roomType: 'dm',
              avatarUrl: otherAvatar,
              userHandle: otherUsername,
              otherUserId: otherUserId,
            ),
          );
          _notifyLocalChange(currentUserId);
          return existingId;
        }
      }

      // 3. Create new 1:1 room
      final roomInsert = await _supabase
          .from('chat_rooms')
          .insert({
            'name': otherName,
            'avatarUrl': otherAvatar,
            'isGroup': false,
            'room_type': 'dm',
          })
          .select()
          .single();

      final newRoomId = roomInsert['id'] as String;

      // 4. Add both participants
      await _supabase.from('chat_participants').insert([
        {'roomId': newRoomId, 'userId': currentUserId},
        {'roomId': newRoomId, 'userId': otherUserId},
      ]);

      // 5. Cache locally in Hive with full DM metadata
      await _localDb.chatRoomsBox.put(
        newRoomId,
        LocalChatRoom(
          roomId: newRoomId,
          name: otherName,
          lastMessageText: '',
          lastMessageTime: 'Now',
          unreadCount: 0,
          isAiCoach: false,
          roomType: 'dm',
          avatarUrl: otherAvatar,
          userHandle: otherUsername,
          otherUserId: otherUserId,
        ),
      );
      _notifyLocalChange(currentUserId);

      return newRoomId;
    } catch (e) {
      debugPrint('[ChatRepository] getOrCreateRoomForUser error: $e');
      return otherUserId;
    }
  }

  @override
  Future<String> getOrCreateContextRoom({
    required String contextId,
    required String title,
    required String roomType,
  }) async {
    final currentUserId = _supabase.auth.currentUser?.id;
    final localRoomId = '${roomType}_$contextId';

    if (!_localDb.chatRoomsBox.containsKey(localRoomId)) {
      await _localDb.chatRoomsBox.put(
        localRoomId,
        LocalChatRoom(
          roomId: localRoomId,
          name: title,
          lastMessageText: '',
          lastMessageTime: 'Now',
          unreadCount: 0,
          isAiCoach: false,
          roomType: roomType,
        ),
      );
    }

    if (currentUserId == null) return localRoomId;

    try {
      final existing = await _supabase
          .from('chat_rooms')
          .select('id')
          .eq('handle', localRoomId)
          .maybeSingle();

      final String roomId;
      if (existing != null && existing['id'] != null) {
        roomId = existing['id'] as String;
      } else {
        final created = await _supabase
            .from('chat_rooms')
            .insert({
              'name': title,
              'isGroup': true,
              'room_type': roomType,
              'handle': localRoomId,
              'lastMessageText': '',
              'lastMessageTime': DateTime.now().toIso8601String(),
            })
            .select('id')
            .single();
        roomId = created['id'] as String;
      }

      await _supabase.from('chat_participants').upsert(
        {'roomId': roomId, 'userId': currentUserId},
        onConflict: 'roomId,userId',
      );

      await _localDb.chatRoomsBox.delete(localRoomId);
      await _localDb.chatRoomsBox.put(
        roomId,
        LocalChatRoom(
          roomId: roomId,
          name: title,
          lastMessageText: '',
          lastMessageTime: 'Now',
          unreadCount: 0,
          isAiCoach: false,
          roomType: roomType,
        ),
      );

      return roomId;
    } catch (e) {
      debugPrint('[ChatRepository] getOrCreateContextRoom notice: $e');
      return localRoomId;
    }
  }

  @override
  Future<String> createGroupChat({
    required String name,
    required List<String> memberUserIds,
    String? avatarUrl,
  }) async {
    final currentUserId = _supabase.auth.currentUser?.id;
    final now = DateTime.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final tempRoomId = 'grp_${now.millisecondsSinceEpoch}';

    // 1. Immediately cache in Hive so group appears on screen
    await _localDb.chatRoomsBox.put(
      tempRoomId,
      LocalChatRoom(
        roomId: tempRoomId,
        name: name,
        lastMessageText: 'Group created',
        lastMessageTime: timeStr,
        unreadCount: 0,
        isAiCoach: false,
      ),
    );

    final welcomeMsgId = 'msg_${now.millisecondsSinceEpoch}';
    await _localDb.chatMessagesBox.put(
      welcomeMsgId,
      LocalChatMessage(
        messageId: welcomeMsgId,
        roomId: tempRoomId,
        text: 'Group "$name" was created.',
        senderId: 'system',
        createdAt: now.toIso8601String(),
        type: 'system',
        isPending: false,
      ),
    );

    if (currentUserId == null) return tempRoomId;

    try {
      // 2. Insert into chat_rooms
      final roomData = await _supabase
          .from('chat_rooms')
          .insert({
            'name': name,
            'avatarUrl': avatarUrl,
            'isGroup': true,
            'lastMessageText': 'Group created',
            'lastMessageTime': now.toIso8601String(),
          })
          .select()
          .single();

      final newRoomId = roomData['id'] as String;

      // 3. Add all participants
      final allMembers = {currentUserId, ...memberUserIds};
      final participantRows = allMembers.map((uid) => {
        'roomId': newRoomId,
        'userId': uid,
      }).toList();

      await _supabase.from('chat_participants').insert(participantRows);

      // 4. Update local Hive with real UUID
      await _localDb.chatRoomsBox.delete(tempRoomId);
      await _localDb.chatRoomsBox.put(
        newRoomId,
        LocalChatRoom(
          roomId: newRoomId,
          name: name,
          lastMessageText: 'Group created',
          lastMessageTime: timeStr,
          unreadCount: 0,
          isAiCoach: false,
        ),
      );

      await _localDb.chatMessagesBox.put(
        welcomeMsgId,
        LocalChatMessage(
          messageId: welcomeMsgId,
          roomId: newRoomId,
          text: 'Group "$name" was created.',
          senderId: 'system',
          createdAt: now.toIso8601String(),
          type: 'system',
          isPending: false,
        ),
      );

      return newRoomId;
    } catch (e) {
      debugPrint('[ChatRepository] createGroupChat remote notice: $e');
      return tempRoomId;
    }
  }

  @override
  Future<String> createChannel({
    required String name,
    required String handle,
    String? description,
    String? avatarUrl,
  }) async {
    final currentUserId = _supabase.auth.currentUser?.id;
    final now = DateTime.now();
    final timeStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final tempRoomId = 'chn_${now.millisecondsSinceEpoch}';

    // 1. Immediately cache in Hive
    await _localDb.chatRoomsBox.put(
      tempRoomId,
      LocalChatRoom(
        roomId: tempRoomId,
        name: name,
        lastMessageText: 'Channel created',
        lastMessageTime: timeStr,
        unreadCount: 0,
        isAiCoach: false,
        roomType: 'channel',
      ),
    );

    if (currentUserId == null) return tempRoomId;

    try {
      final roomData = await _supabase
          .from('chat_rooms')
          .insert({
            'name': name,
            'avatarUrl': avatarUrl,
            'isGroup': false,
            'room_type': 'channel',
            'handle': handle,
            'description': description,
            'lastMessageText': 'Channel created',
            'lastMessageTime': now.toIso8601String(),
          })
          .select()
          .single();

      final newRoomId = roomData['id'] as String;

      await _supabase.from('chat_participants').insert({
        'roomId': newRoomId,
        'userId': currentUserId,
      });

      await _localDb.chatRoomsBox.delete(tempRoomId);
      await _localDb.chatRoomsBox.put(
        newRoomId,
        LocalChatRoom(
          roomId: newRoomId,
          name: name,
          lastMessageText: 'Channel created',
          lastMessageTime: timeStr,
          unreadCount: 0,
          isAiCoach: false,
          roomType: 'channel',
        ),
      );

      return newRoomId;
    } catch (e) {
      debugPrint('[ChatRepository] createChannel remote notice: $e');
      return tempRoomId;
    }
  }

  @override
  @override
  Future<void> sendVoiceNote(
    String threadId, {
    int durationSeconds = 5,
    String? filePath,
  }) async {
    final safeSeconds = durationSeconds < 1 ? 1 : durationSeconds;
    final mins = safeSeconds ~/ 60;
    final secs = (safeSeconds % 60).toString().padLeft(2, '0');
    final formatted = '$mins:$secs';

    String? resolvedMediaUrl = filePath;
    if (filePath != null && filePath.isNotEmpty && !kIsWeb) {
      try {
        final file = File(filePath);
        if (await file.exists()) {
          final userId = _supabase.auth.currentUser?.id ?? 'anon';
          final storagePath =
              'voice_notes/${userId}_${DateTime.now().millisecondsSinceEpoch}.m4a';
          await _supabase.storage.from('chat-media').upload(storagePath, file);
          resolvedMediaUrl =
              _supabase.storage.from('chat-media').getPublicUrl(storagePath);
        }
      } catch (e) {
        debugPrint('[ChatRepository] Voice note upload notice: $e');
      }
    }

    await sendMessage(
      threadId: threadId,
      text: 'Voice note ($formatted)',
      type: MessageType.voiceNote,
      mediaUrl: resolvedMediaUrl,
      voiceDurationSeconds: safeSeconds,
      audioDuration: formatted,
    );
  }

  @override
  Future<void> markThreadRead(String threadId) async {
    await _localStorage.setThreadUnread(threadId, false);
    final existingRoom = _localDb.chatRoomsBox.get(threadId);
    if (existingRoom != null && existingRoom.unreadCount > 0) {
      await _localDb.chatRoomsBox.put(
        threadId,
        _copyRoomWith(existingRoom, unreadCount: 0),
      );
    }
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);
    if (userId != 'me') {
      try {
        await _supabase.rpc('mark_chat_read', params: {'p_room_id': threadId});
      } catch (_) {
        try {
          await _supabase
              .from('chat_participants')
              .update({'lastReadAt': DateTime.now().toIso8601String()})
              .eq('roomId', threadId)
              .eq('userId', userId);
        } catch (_) {}
      }
    }
  }

  @override
  Future<void> markThreadUnread(String threadId) async {
    await _localStorage.setThreadUnread(threadId, true);
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);
  }

  @override
  Future<void> togglePinThread(String threadId) async {
    final isPinned = _localStorage.getPinnedThreadIds().contains(threadId);
    await _localStorage.setThreadPinned(threadId, !isPinned);
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);
  }

  @override
  Future<void> toggleMuteThread(String threadId) async {
    final isMuted = _localStorage.getMutedThreadIds().contains(threadId);
    await _localStorage.setThreadMuted(threadId, !isMuted);
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);
  }

  @override
  Future<void> deleteThread(String threadId) async {
    await _localDb.chatRoomsBox.delete(threadId);
    final toDelete = _localDb.chatMessagesBox.values
        .where((m) => m.roomId == threadId)
        .map((m) => m.messageId)
        .toList();
    for (final id in toDelete) {
      await _localDb.chatMessagesBox.delete(id);
    }
    await _localStorage.setThreadPinned(threadId, false);
    await _localStorage.setThreadMuted(threadId, false);
    await _localStorage.setThreadUnread(threadId, false);

    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);

    if (userId != 'me') {
      try {
        await _supabase
            .from('chat_participants')
            .delete()
            .eq('roomId', threadId)
            .eq('userId', userId);
      } catch (_) {}
    }
  }

  @override
  Future<void> clearHistory(String threadId) async {
    final toDelete = _localDb.chatMessagesBox.values
        .where((m) => m.roomId == threadId)
        .map((m) => m.messageId)
        .toList();
    for (final id in toDelete) {
      await _localDb.chatMessagesBox.delete(id);
    }
    final existingRoom = _localDb.chatRoomsBox.get(threadId);
    if (existingRoom != null) {
      await _localDb.chatRoomsBox.put(
        threadId,
        _copyRoomWith(
          existingRoom,
          lastMessageText: '',
          lastMessageTime: '',
          unreadCount: 0,
        ),
      );
    }
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);
  }

  @override
  Future<void> editMessage({
    required String threadId,
    required String messageId,
    required String newText,
  }) async {
    final existing = _localDb.chatMessagesBox.get(messageId);
    if (existing != null) {
      await _localDb.chatMessagesBox.put(
        messageId,
        LocalChatMessage(
          messageId: existing.messageId,
          roomId: existing.roomId,
          text: newText,
          senderId: existing.senderId,
          createdAt: existing.createdAt,
          type: existing.type,
          isPending: existing.isPending,
        ),
      );
    }
    final existingRoom = _localDb.chatRoomsBox.get(threadId);
    if (existingRoom != null) {
      await _localDb.chatRoomsBox.put(
        threadId,
        _copyRoomWith(existingRoom, lastMessageText: newText),
      );
    }
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);

    if (userId != 'me') {
      try {
        await _supabase
            .from('chat_messages')
            .update({'text': newText})
            .eq('id', messageId);
      } catch (_) {}
    }
  }

  @override
  Future<void> createChatRoom(String otherUserId) async {
    await getOrCreateRoomForUser(otherUserId);
  }

  Future<void> _updateMessageMetadata(
    String messageId,
    Map<String, dynamic> Function(Map<String, dynamic> current) updater,
  ) async {
    final existing = _localDb.chatMessagesBox.get(messageId);
    if (existing == null) return;
    Map<String, dynamic> currentMeta = {};
    if (existing.metadataJson != null && existing.metadataJson!.isNotEmpty) {
      try {
        currentMeta = Map<String, dynamic>.from(
          jsonDecode(existing.metadataJson!) as Map,
        );
      } catch (_) {}
    }
    final nextMeta = updater(currentMeta);
    final encoded = jsonEncode(nextMeta);
    await _localDb.chatMessagesBox.put(
      messageId,
      LocalChatMessage(
        messageId: existing.messageId,
        roomId: existing.roomId,
        text: existing.text,
        senderId: existing.senderId,
        createdAt: existing.createdAt,
        type: existing.type,
        isPending: existing.isPending,
        mediaUrl: existing.mediaUrl,
        fileName: existing.fileName,
        fileSize: existing.fileSize,
        linkTitle: existing.linkTitle,
        linkSubtitle: existing.linkSubtitle,
        linkTargetRoute: existing.linkTargetRoute,
        metadataJson: encoded,
      ),
    );
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);
    if (userId != 'me') {
      try {
        await _supabase
            .from('chat_messages')
            .update({'metadata': nextMeta})
            .eq('id', messageId);
      } catch (_) {}
    }
  }

  @override
  Future<void> toggleReaction({
    required String threadId,
    required String messageId,
    required String emoji,
  }) async {
    final currentUserId = _supabase.auth.currentUser?.id ?? 'me';
    await _updateMessageMetadata(messageId, (meta) {
      final list = List<Map<String, dynamic>>.from(
        (meta['reactions'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map)),
      );
      final idx = list.indexWhere((r) => r['emoji'] == emoji);
      if (idx == -1) {
        list.add({
          'emoji': emoji,
          'userIds': [currentUserId],
          'count': 1,
          'isReactedByMe': true,
        });
      } else {
        final userIds = List<String>.from(
          (list[idx]['userIds'] as List<dynamic>? ?? const [])
              .map((e) => e.toString()),
        );
        final reacted = userIds.contains(currentUserId) ||
            list[idx]['isReactedByMe'] == true;
        if (reacted) {
          userIds.remove(currentUserId);
          final nextCount =
              userIds.isNotEmpty ? userIds.length : ((list[idx]['count'] as num?)?.toInt() ?? 1) - 1;
          if (nextCount <= 0) {
            list.removeAt(idx);
          } else {
            list[idx] = {
              'emoji': emoji,
              'userIds': userIds,
              'count': nextCount,
              'isReactedByMe': false,
            };
          }
        } else {
          if (!userIds.contains(currentUserId)) userIds.add(currentUserId);
          final nextCount = userIds.length > ((list[idx]['count'] as num?)?.toInt() ?? 0)
              ? userIds.length
              : ((list[idx]['count'] as num?)?.toInt() ?? 0) + 1;
          list[idx] = {
            'emoji': emoji,
            'userIds': userIds,
            'count': nextCount,
            'isReactedByMe': true,
          };
        }
      }
      return {...meta, 'reactions': list};
    });
  }

  @override
  Future<void> votePoll({
    required String threadId,
    required String messageId,
    required String optionId,
  }) async {
    await _updateMessageMetadata(messageId, (meta) {
      final rawPoll = meta['pollData'];
      if (rawPoll is! Map) return meta;
      final poll = Map<String, dynamic>.from(rawPoll);
      final options = List<Map<String, dynamic>>.from(
        (poll['options'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map)),
      );
      for (var i = 0; i < options.length; i++) {
        final opt = options[i];
        final isTarget = opt['id'] == optionId;
        final wasVoted = opt['isVotedByMe'] == true;
        final votes = (opt['votes'] as num?)?.toInt() ?? 0;
        if (isTarget && !wasVoted) {
          options[i] = {...opt, 'votes': votes + 1, 'isVotedByMe': true};
        } else if (!isTarget && wasVoted && poll['isMultipleChoice'] != true) {
          options[i] = {
            ...opt,
            'votes': votes > 0 ? votes - 1 : 0,
            'isVotedByMe': false,
          };
        }
      }
      poll['options'] = options;
      return {...meta, 'pollData': poll};
    });
  }

  @override
  Future<void> pinMessage({
    required String threadId,
    required String messageId,
  }) async {
    await _updateMessageMetadata(messageId, (meta) {
      final currentlyPinned = meta['isPinned'] == true;
      return {...meta, 'isPinned': !currentlyPinned};
    });
  }

  @override
  Future<void> deleteMessage({
    required String threadId,
    required String messageId,
  }) async {
    await _localDb.chatMessagesBox.delete(messageId);
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);

    if (userId != 'me') {
      try {
        await _supabase
            .from('chat_messages')
            .delete()
            .eq('id', messageId);
      } catch (_) {}
    }
  }
  void _notifyIncomingChatIfNeeded(
    Map<String, dynamic> row, {
    required String currentUserId,
  }) {
    final roomId = (row['roomId'] ?? row['room_id'])?.toString();
    final senderId = (row['senderId'] ?? row['sender_id'])?.toString();
    if (roomId == null || senderId == null || senderId == currentUserId) {
      return;
    }
    if (roomId == _activeRoomId) return;

    final mutedIds = _localStorage.getMutedThreadIds();
    if (mutedIds.contains(roomId)) return;

    final room = _localDb.chatRoomsBox.get(roomId);
    final profile = _localDb.getCachedProfile(senderId);
    final senderName = (profile != null && profile.name.trim().isNotEmpty)
        ? profile.name.trim()
        : (room != null && room.name.trim().isNotEmpty
            ? room.name.trim()
            : 'New Message');

    final type = row['type']?.toString() ?? 'text';
    final rawText = (row['text']?.toString() ?? '').trim();
    final preview = rawText.isNotEmpty
        ? rawText
        : (type == 'image'
            ? 'Sent a photo'
            : type == 'video'
                ? 'Sent a video'
                : type == 'voiceNote' || type == 'voice'
                    ? 'Sent a voice note'
                    : type == 'poll'
                        ? 'Created a poll'
                        : 'Sent a message');

    unawaited(
      AppNotificationService().showChatMessage(
        roomId: roomId,
        senderName: senderName,
        preview: preview,
      ),
    );
  }

  @override
  Future<void> openRoom(String roomId) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null || roomId == 'ai_coach') return;

    _activeRoomId = roomId;
    await markThreadRead(roomId);
    unawaited(AppNotificationService().cancelChatNotification(roomId));

    _roomChannel?.unsubscribe();
    final isUuid = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    ).hasMatch(roomId);
    if (!isUuid) return;

    try {
      final peerPart = await _supabase
          .from('chat_participants')
          .select('userId, lastReadAt')
          .eq('roomId', roomId)
          .neq('userId', userId)
          .maybeSingle();
      final rawLastRead = peerPart?['lastReadAt'] as String?;
      if (rawLastRead != null) {
        final parsed = DateTime.tryParse(rawLastRead);
        if (parsed != null) {
          _peerLastReadByRoom[roomId] = parsed;
          _notifyLocalChange(userId);
        }
      }
    } catch (_) {}

    // Fetch latest messages for this room immediately on open so any messages
    // sent before Realtime subscribed appear without restarting the app.
    unawaited(_fetchLatestRoomMessages(roomId, userId));

    final channel = _supabase.channel('room_live_$roomId');
    _roomChannel = channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'chat_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'roomId',
            value: roomId,
          ),
          callback: (payload) async {
            if (payload.eventType == PostgresChangeEvent.delete) {
              final deletedId = payload.oldRecord['id']?.toString();
              if (deletedId != null) {
                await _localDb.chatMessagesBox.delete(deletedId);
                _notifyLocalChange(userId);
              }
              return;
            }

            final m = payload.newRecord;
            final serverId = m['id']?.toString();
            if (serverId == null) return;
            final clientId = m['client_id']?.toString();
            if (clientId != null && clientId.isNotEmpty) {
              await _localDb.chatMessagesBox.delete(clientId);
            }

            final meta = m['metadata'];
            final localMsg = LocalChatMessage(
              messageId: serverId,
              roomId: roomId,
              text: (m['text'] ?? '') as String,
              senderId: (m['senderId'] ?? '') as String,
              createdAt: (m['createdAt'] ?? m['time'] ?? '') as String,
              type: (m['type'] ?? 'text') as String,
              isPending: false,
              mediaUrl: m['media_url'] as String?,
              fileName: m['file_name'] as String?,
              fileSize: (m['file_size'] as num?)?.toInt(),
              linkTitle: m['linkTitle'] as String?,
              linkSubtitle: m['linkSubtitle'] as String?,
              linkTargetRoute: m['linkTargetRoute'] as String?,
              metadataJson: meta is Map
                  ? jsonEncode(meta)
                  : (meta is String ? meta : null),
            );
            await _localDb.chatMessagesBox.put(serverId, localMsg);
            final existingRoom = _localDb.chatRoomsBox.get(roomId);
            if (existingRoom != null) {
              await _localDb.chatRoomsBox.put(
                roomId,
                _copyRoomWith(
                  existingRoom,
                  lastMessageText: localMsg.text,
                  lastMessageTime: localMsg.createdAt,
                  unreadCount: _activeRoomId == roomId
                      ? 0
                      : existingRoom.unreadCount +
                          (localMsg.senderId != userId ? 1 : 0),
                ),
              );
            }
            if (localMsg.senderId != userId && _activeRoomId == roomId) {
              unawaited(markThreadRead(roomId));
            }
            _notifyLocalChange(userId);
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'chat_participants',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'roomId',
            value: roomId,
          ),
          callback: (payload) {
            final row = payload.newRecord;
            if (row['userId'] == userId) return;
            final rawLastRead = row['lastReadAt'] as String?;
            if (rawLastRead != null) {
              final parsed = DateTime.tryParse(rawLastRead);
              if (parsed != null) {
                _peerLastReadByRoom[roomId] = parsed;
                _notifyLocalChange(userId);
              }
            }
          },
        )
        .onPresenceSync((_) {
          final state = channel.presenceState();
          bool peerPresent = false;
          final typingIds = <String>{};
          for (final entry in state) {
            for (final presence in entry.presences) {
              final uid = presence.payload['user_id']?.toString();
              if (uid != null && uid != userId) {
                peerPresent = true;
                if (presence.payload['typing'] == true) {
                  typingIds.add(uid);
                }
              }
            }
          }
          _peerPresentByRoom[roomId] = peerPresent;
          _typingUsersByRoom[roomId] = typingIds;
          if (!_typingController.isClosed) {
            _typingController.add({roomId: typingIds.isNotEmpty});
          }
          _notifyLocalChange(userId);
        })
        .subscribe((status, [error]) {
          if (status == RealtimeSubscribeStatus.subscribed) {
            unawaited(
              channel.track({
                'user_id': userId,
                'status': 'viewing',
                'typing': false,
              }),
            );
          }
        });
  }

  Future<void> _fetchLatestRoomMessages(String roomId, String userId) async {
    try {
      final rows = await _supabase
          .from('chat_messages')
          .select()
          .eq('roomId', roomId)
          .order('createdAt', ascending: false)
          .limit(50);

      for (final m in rows) {
        final serverId = m['id'] as String;
        final clientId = m['client_id'] as String?;
        if (clientId != null && clientId.isNotEmpty) {
          await _localDb.chatMessagesBox.delete(clientId);
        }
        final meta = m['metadata'];
        await _localDb.chatMessagesBox.put(
          serverId,
          LocalChatMessage(
            messageId: serverId,
            roomId: roomId,
            text: (m['text'] ?? '') as String,
            senderId: (m['senderId'] ?? '') as String,
            createdAt: (m['createdAt'] ?? m['time'] ?? '') as String,
            type: (m['type'] ?? 'text') as String,
            isPending: false,
            mediaUrl: m['media_url'] as String?,
            fileName: m['file_name'] as String?,
            fileSize: (m['file_size'] as num?)?.toInt(),
            linkTitle: m['linkTitle'] as String?,
            linkSubtitle: m['linkSubtitle'] as String?,
            linkTargetRoute: m['linkTargetRoute'] as String?,
            metadataJson: meta is Map
                ? jsonEncode(meta)
                : (meta is String ? meta : null),
          ),
        );
      }
      if (rows.isNotEmpty) {
        _notifyLocalChange(userId);
      }
    } catch (e) {
      debugPrint('[ChatRepository] _fetchLatestRoomMessages error: $e');
    }
  }

  @override
  Future<void> closeRoom(String roomId) async {
    if (_activeRoomId == roomId) {
      _activeRoomId = null;
    }
    _typingUsersByRoom.remove(roomId);
    await _roomChannel?.unsubscribe();
    _roomChannel = null;
  }

  @override
  Future<bool> loadOlderMessages(String roomId) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null || roomId == 'ai_coach') return false;

    final existing = _localDb.chatMessagesBox.values
        .where((m) => m.roomId == roomId)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    if (existing.isEmpty) return false;

    final oldestIso = existing.first.createdAt;
    try {
      final rows = await _supabase
          .from('chat_messages')
          .select()
          .eq('roomId', roomId)
          .lt('createdAt', oldestIso)
          .order('createdAt', ascending: false)
          .limit(50);

      for (final m in rows) {
        final serverId = m['id'] as String;
        final meta = m['metadata'];
        await _localDb.chatMessagesBox.put(
          serverId,
          LocalChatMessage(
            messageId: serverId,
            roomId: roomId,
            text: (m['text'] ?? '') as String,
            senderId: (m['senderId'] ?? '') as String,
            createdAt: (m['createdAt'] ?? m['time'] ?? '') as String,
            type: (m['type'] ?? 'text') as String,
            isPending: false,
            mediaUrl: m['media_url'] as String?,
            fileName: m['file_name'] as String?,
            fileSize: (m['file_size'] as num?)?.toInt(),
            linkTitle: m['linkTitle'] as String?,
            linkSubtitle: m['linkSubtitle'] as String?,
            linkTargetRoute: m['linkTargetRoute'] as String?,
            metadataJson: meta is Map
                ? jsonEncode(meta)
                : (meta is String ? meta : null),
          ),
        );
      }
      if (rows.isNotEmpty) {
        _notifyLocalChange(userId);
      }
      return rows.length >= 50;
    } catch (e) {
      debugPrint('[ChatRepository] loadOlderMessages error: $e');
      return false;
    }
  }

  @override
  Future<void> setTyping(String roomId, bool isTyping) async {
    final userId = _supabase.auth.currentUser?.id;
    final channel = _roomChannel;
    if (userId == null || channel == null || _activeRoomId != roomId) return;
    try {
      await channel.track({
        'user_id': userId,
        'status': 'viewing',
        'typing': isTyping,
      });
    } catch (_) {}
  }

  @override
  Stream<bool> isPeerTypingStream(String roomId) async* {
    yield _typingUsersByRoom[roomId]?.isNotEmpty ?? false;
    await for (final map in _typingController.stream) {
      if (map.containsKey(roomId)) {
        yield map[roomId]!;
      }
    }
  }
}

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  final networkInfo = ref.watch(networkInfoProvider);
  final localDb = ref.watch(localDatabaseProvider);
  final localStorage = ref.watch(localStorageServiceProvider);
  return SupabaseChatRepository(
    Supabase.instance.client,
    networkInfo,
    localDb,
    localStorage,
  );
});
