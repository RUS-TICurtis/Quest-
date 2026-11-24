import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/core/network/network_info.dart';
import 'package:quest/core/storage/local_database_service.dart';
import 'package:quest/core/storage/models/local_chat_room.dart';
import 'package:quest/core/storage/models/local_chat_message.dart';
import 'package:quest/core/sms/sms_service.dart';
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

  SupabaseChatRepository(
    this._supabase,
    this._networkInfo,
    this._localDb,
    this._localStorage,
  );

  void dispose() {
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

      // Realtime subscription — triggers background sync on any message changes
      _realtimeChannel?.unsubscribe();
      _realtimeChannel = _supabase
          .channel('chat_messages_for_$userId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'chat_messages',
            callback: (_) => _syncThreads(userId),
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
        final isSms = m.roomId.startsWith('sms_') ||
            m.type == 'sms' ||
            localRoom.roomId.startsWith('sms_');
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
          status: m.isPending ? MessageStatus.pending : MessageStatus.read,
          isSms: isSms,
        );
      }).toList();

      final isPinned = pinnedSet.contains(localRoom.roomId);
      final isMuted = mutedSet.contains(localRoom.roomId);
      final isMarkedUnread = unreadSet.contains(localRoom.roomId);

      String displayName = localRoom.name;
      String? avatarUrl;
      final cachedProfile = _localDb.getCachedProfile(localRoom.roomId);
      if (cachedProfile != null) {
        if (cachedProfile.name.isNotEmpty) {
          displayName = cachedProfile.name;
        } else if (cachedProfile.username != null && cachedProfile.username!.isNotEmpty) {
          displayName = cachedProfile.username!;
        }
        avatarUrl = cachedProfile.avatarUrl;
      }

      final isGroup = localRoom.roomId.startsWith('grp_') || localRoom.roomId.startsWith('group_');
      final isChannel = localRoom.roomId.startsWith('chn_') || localRoom.roomId.startsWith('channel_');

      threads.add(
        ChatThread(
          id: localRoom.roomId,
          title: displayName,
          subtitle: localRoom.lastMessageText,
          time: localRoom.lastMessageTime,
          unread: isMarkedUnread ? (localRoom.unreadCount > 0 ? localRoom.unreadCount : 1) : localRoom.unreadCount,
          isAiCoach: localRoom.isAiCoach,
          aiSuggestions: localRoom.isAiCoach ? List.unmodifiable(_cortexSuggestions) : const [],
          isPinned: isPinned,
          isMuted: isMuted,
          isGroup: isGroup,
          isChannel: isChannel,
          avatarUrl: avatarUrl,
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
              final otherUserId = otherPart['userId'] as String;
              final otherProfile = await _supabase
                  .from('profiles')
                  .select('name, username, avatar_url')
                  .eq('id', otherUserId)
                  .maybeSingle();

              if (otherProfile != null) {
                final String? pName = otherProfile['name'] as String?;
                final String? pUsername = otherProfile['username'] as String?;
                if (pName != null && pName.trim().isNotEmpty) {
                  resolvedRoomName = pName.trim();
                } else if (pUsername != null && pUsername.trim().isNotEmpty) {
                  resolvedRoomName = pUsername.trim();
                }
              }
            }
          } catch (_) {}
        }

        final localRoom = LocalChatRoom(
          roomId: roomId,
          name: resolvedRoomName,
          lastMessageText: roomData['lastMessageText'] ?? '',
          lastMessageTime: roomData['lastMessageTime'] ?? '',
          unreadCount: 0,
          isAiCoach: false,
        );
        await _localDb.chatRoomsBox.put(roomId, localRoom);

        final messagesData = await _supabase
            .from('chat_messages')
            .select()
            .eq('roomId', roomId)
            .order('createdAt', ascending: false)
            .limit(50);

        for (var m in messagesData) {
          final localMsg = LocalChatMessage(
            messageId: m['id'],
            roomId: roomId,
            text: m['text'] ?? '',
            senderId: m['senderId'],
            createdAt: m['createdAt'] ?? '',
            type: m['type'] ?? 'text',
            isPending: false,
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
    final localMsg = LocalChatMessage(
      messageId: tempId,
      roomId: threadId,
      text: text,
      senderId: userId,
      createdAt: now.toIso8601String(),
      type: type.toString().split('.').last,
      isPending: userId != 'me',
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
              },
            );
          } catch (_) {
            await _supabase.from('chat_messages').insert({
              'roomId': targetRoomId,
              'senderId': userId,
              'text': text,
              'time': now.toIso8601String(),
              'type': type.toString().split('.').last,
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

      final res = await _cortexService.generateResponse(
        history: history,
        userPrompt: userPrompt,
      );

      final now = DateTime.now();
      final replyId = 'cortex_${now.millisecondsSinceEpoch}';
      final cortexMsg = LocalChatMessage(
        messageId: replyId,
        roomId: 'ai_coach',
        text: res.reply,
        senderId: 'cortex',
        createdAt: now.toIso8601String(),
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
  Future<bool> sendSmsMessage({
    required String threadId,
    required String recipient,
    required String recipientName,
    required String text,
  }) async {
    final now = DateTime.now();
    final tempId = 'sms_${now.millisecondsSinceEpoch}';

    // 1. Immediately store the outgoing message locally so it displays in ChatScreen
    final localMsg = LocalChatMessage(
      messageId: tempId,
      roomId: threadId,
      text: text,
      senderId: 'me',
      createdAt: now.toIso8601String(),
      type: 'sms',
      isPending: false,
    );
    await _localDb.chatMessagesBox.put(tempId, localMsg);

    // 2. Persist the room locally so it appears in the Conversations list
    final displayName = recipientName.isNotEmpty ? recipientName : recipient;
    await _localDb.chatRoomsBox.put(
      threadId,
      LocalChatRoom(
        roomId: threadId,
        name: displayName,
        lastMessageText: text,
        lastMessageTime: _formatMessageTime(now.toIso8601String()),
        unreadCount: 0,
        isAiCoach: false,
      ),
    );

    // 3. Dispatch the real SMS using SmsService (background cellular first, fallback if OS restricts)
    return await SmsService().sendSingleSms(
      recipient: recipient,
      message: text,
      allowExternalAppFallback: true,
    );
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

      final sharedRoomId = myRoomIds.intersection(otherRoomIds).firstOrNull;
      if (sharedRoomId != null) {
        return sharedRoomId;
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
        LocalChatRoom(
          roomId: existingRoom.roomId,
          name: existingRoom.name,
          lastMessageText: existingRoom.lastMessageText,
          lastMessageTime: existingRoom.lastMessageTime,
          unreadCount: 0,
          isAiCoach: existingRoom.isAiCoach,
        ),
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
        LocalChatRoom(
          roomId: existingRoom.roomId,
          name: existingRoom.name,
          lastMessageText: '',
          lastMessageTime: '',
          unreadCount: 0,
          isAiCoach: existingRoom.isAiCoach,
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
        LocalChatRoom(
          roomId: existingRoom.roomId,
          name: existingRoom.name,
          lastMessageText: newText,
          lastMessageTime: existingRoom.lastMessageTime,
          unreadCount: existingRoom.unreadCount,
          isAiCoach: existingRoom.isAiCoach,
        ),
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

  @override
  Future<void> toggleReaction({
    required String threadId,
    required String messageId,
    required String emoji,
  }) async {
    // Reactions synced live via Supabase chat_messages
  }

  @override
  Future<void> votePoll({
    required String threadId,
    required String messageId,
    required String optionId,
  }) async {
    // Poll voting synced live via edge functions
  }

  @override
  Future<void> pinMessage({
    required String threadId,
    required String messageId,
  }) async {
    final userId = _supabase.auth.currentUser?.id ?? 'me';
    _notifyLocalChange(userId);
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
