import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/core/network/network_info.dart';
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
  StreamController<List<ChatThread>>? _activeController;
  Timer? _syncDebounce;

  SupabaseChatRepository(
    this._supabase,
    this._networkInfo,
    this._localDb,
    this._localStorage,
  );

  void dispose() {
    _syncDebounce?.cancel();
    _realtimeChannel?.unsubscribe();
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

      // Realtime subscription — debounced background sync on message changes
      _realtimeChannel?.unsubscribe();
      _realtimeChannel = _supabase
          .channel('chat_messages_for_$userId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'chat_messages',
            callback: (_) {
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
    String? lastMessageText,
    String? lastMessageTime,
    int? unreadCount,
  }) {
    return LocalChatRoom(
      roomId: room.roomId,
      name: room.name,
      lastMessageText: lastMessageText ?? room.lastMessageText,
      lastMessageTime: lastMessageTime ?? room.lastMessageTime,
      unreadCount: unreadCount ?? room.unreadCount,
      isAiCoach: room.isAiCoach,
      roomType: room.roomType,
      avatarUrl: room.avatarUrl,
      userHandle: room.userHandle,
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
          } catch (_) {}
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

        return ChatMessage(
          id: m.messageId,
          text: m.text,
          isMe: m.senderId == userId || m.senderId == 'me',
          time: _formatMessageTime(m.createdAt),
          sentAt: DateTime.tryParse(m.createdAt),
          type: MessageType.values.firstWhere(
            (e) => e.toString().split('.').last == m.type,
            orElse: () => MessageType.text,
          ),
          status: m.isPending
              ? MessageStatus.pending
              : ((meta['isRead'] == true)
                  ? MessageStatus.read
                  : MessageStatus.sent),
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

  Future<void> _syncThreads(String userId) async {
    final isOnline = await _networkInfo.isConnected;
    if (!isOnline) {
      _syncOutbox(userId);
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
        String? resolvedAvatarUrl = roomData['avatar_url'] as String?;
        String? resolvedUserHandle = roomData['handle'] as String?;
        String? otherUserId;
        final isGroup = roomData['isGroup'] == true;
        if (!isGroup) {
          try {
            final otherPart = await _supabase
                .from('chat_participants')
                .select('userId')
                .eq('roomId', roomId)
                .neq('userId', userId)
                .maybeSingle();

            if (otherPart != null && otherPart['userId'] != null) {
              otherUserId = otherPart['userId'] as String;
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
          } catch (_) {}
        }

        final String resolvedRoomType = (roomData['room_type'] as String?) ??
            (isGroup ? 'group' : 'dm');
        final localRoom = LocalChatRoom(
          roomId: roomId,
          name: resolvedRoomName,
          lastMessageText: roomData['lastMessageText'] ?? '',
          lastMessageTime: roomData['lastMessageTime'] ?? '',
          unreadCount: 0,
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
          final localMsg = LocalChatMessage(
            messageId: m['id'],
            roomId: roomId,
            text: m['text'] ?? '',
            senderId: m['senderId'] ?? '',
            createdAt: m['createdAt'] ?? m['time'] ?? '',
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

      _syncOutbox(userId);
    } catch (_) {
      // Silent sync fallback
    }
  }

  Future<void> _syncOutbox(String userId) async {
    final pendingMessages = _localDb.chatMessagesBox.values
        .where((m) => m.isPending && m.senderId == userId)
        .toList();
    if (pendingMessages.isEmpty) return;

    final isOnline = await _networkInfo.isConnected;
    if (!isOnline) return;

    for (var pendingMsg in pendingMessages) {
      try {
        try {
          await _supabase.functions.invoke(
            'send-message',
            body: {
              'roomId': pendingMsg.roomId,
              'text': pendingMsg.text,
              'time': pendingMsg.createdAt,
              'type': pendingMsg.type,
            },
          );
        } catch (_) {
          await _supabase.from('chat_messages').insert({
            'roomId': pendingMsg.roomId,
            'senderId': pendingMsg.senderId,
            'text': pendingMsg.text,
            'time': pendingMsg.createdAt,
            'type': pendingMsg.type,
          });
        }
        await _localDb.chatMessagesBox.delete(pendingMsg.messageId);
      } catch (_) {
        // Retry next sync
      }
    }
    _syncThreads(userId);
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
      isPending: userId != 'me',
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
      await _localDb.chatRoomsBox.put(
        threadId,
        LocalChatRoom(
          roomId: existingRoom.roomId,
          name: existingRoom.name,
          lastMessageText: text.isNotEmpty
              ? text
              : (type == MessageType.image ? '📷 Photo' : 'Voice note'),
          lastMessageTime: timeStr,
          unreadCount: 0,
          isAiCoach: existingRoom.isAiCoach,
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
          String targetRoomId = threadId;
          final isUuid = RegExp(
            r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
          ).hasMatch(threadId);
          if (!isUuid) {
            targetRoomId = await getOrCreateRoomForUser(threadId);
          }

          try {
            await _supabase.functions.invoke(
              'send-message',
              body: {
                'roomId': targetRoomId,
                'text': text,
                'time': now.toIso8601String(),
                'type': type.toString().split('.').last,
                'media_url': ?mediaUrl,
                'file_name': ?fileName,
                'file_size': ?fileSize,
                'linkTitle': ?linkTitle,
                'linkSubtitle': ?linkSubtitle,
                'linkTargetRoute': ?linkTargetRoute,
                if (metadata.isNotEmpty) 'metadata': metadata,
              },
            );
          } catch (_) {
            await _supabase.from('chat_messages').insert({
              'roomId': targetRoomId,
              'senderId': userId,
              'text': text,
              'time': now.toIso8601String(),
              'type': type.toString().split('.').last,
              'media_url': ?mediaUrl,
              'file_name': ?fileName,
              'file_size': ?fileSize,
              'linkTitle': ?linkTitle,
              'linkSubtitle': ?linkSubtitle,
              'linkTargetRoute': ?linkTargetRoute,
              if (metadata.isNotEmpty) 'metadata': metadata,
            });
          }

          // Mark message confirmed locally
          final confirmedMsg = LocalChatMessage(
            messageId: tempId,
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
          await _localDb.chatMessagesBox.put(tempId, confirmedMsg);
        } catch (e) {
          debugPrint('[ChatRepository] online send notice: $e');
        }
      }
    }
  }

  Future<void> _handleCortexInteraction(String userPrompt, String userId) async {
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
    }
  }

  @override
  Future<String> getOrCreateRoomForUser(String otherUserId) async {
    final currentUserId = _supabase.auth.currentUser?.id;
    if (currentUserId == null || otherUserId.isEmpty) {
      return otherUserId;
    }

    try {
      // 1. Check if 1:1 room already exists between both users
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
            .select('id')
            .inFilter('id', sharedCandidates)
            .eq('isGroup', false)
            .limit(1)
            .maybeSingle();
        if (dmRoom != null && dmRoom['id'] != null) {
          return dmRoom['id'] as String;
        }
      }

      // 2. Query target user details for the room name/avatar
      String otherName = 'Direct Chat';
      String? otherAvatar;
      try {
        final profile = await _supabase
            .from('profiles')
            .select('name, username, avatar_url')
            .eq('id', otherUserId)
            .maybeSingle();
        if (profile != null) {
          otherName = profile['name'] ?? profile['username'] ?? 'Direct Chat';
          otherAvatar = profile['avatar_url'];
        }
      } catch (_) {}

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

      // 5. Cache locally in Hive
      await _localDb.chatRoomsBox.put(
        newRoomId,
        LocalChatRoom(
          roomId: newRoomId,
          name: otherName,
          lastMessageText: '',
          lastMessageTime: 'Now',
          unreadCount: 0,
          isAiCoach: false,
        ),
      );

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
  Future<void> sendVoiceNote(String threadId) async {
    await sendMessage(
      threadId: threadId,
      text: 'Voice note (0:05)',
      type: MessageType.voiceNote,
      voiceDurationSeconds: 5,
      audioDuration: '0:05',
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
        await _supabase
            .from('chat_participants')
            .update({'lastReadAt': DateTime.now().toIso8601String()})
            .eq('roomId', threadId)
            .eq('userId', userId);
      } catch (_) {}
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
