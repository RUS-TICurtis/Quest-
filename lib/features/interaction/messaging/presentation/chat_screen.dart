import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:quest/core/media/media_service_gateway.dart';
import 'package:quest/core/media/media_purpose.dart';
import 'package:quest/features/interaction/messaging/data/models/chat_bubble_models.dart';
import 'package:quest/features/interaction/messaging/data/models/message_grouping.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/custom_chat_bubbles.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/bubbles/bubble_types.dart';
import 'package:quest/features/interaction/messaging/data/chat_provider.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chat_app_bar.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chat_attachment_sheet.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chat_banner_overlays.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chat_message_context_menu.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/chat_video_player_dialog.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/create_poll_dialog.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/telegram_wallpaper.dart';
import 'package:quest/features/interaction/messaging/presentation/widgets/voice_note_bubble.dart';
import 'package:quest/features/interaction/messaging/presentation/whatsapp_text_field.dart';
import 'package:quest/features/interaction/messaging/presentation/app_emoji_picker.dart';

class CustomPayload extends CustomBubbleData {
  final dynamic payload;
  const CustomPayload(this.payload);

  @override
  String get contentType => 'custom';
}

class ChatScreen extends ConsumerStatefulWidget {
  final String threadId;
  final String? targetUserId;
  final String? contextId;
  final String? contextType;
  final String? recipientName;

  const ChatScreen({
    super.key,
    required this.threadId,
    this.targetUserId,
    this.contextId,
    this.contextType,
    this.recipientName,
  });

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();

  late String _activeThreadId;
  bool _isResolvingThread = false;
  bool _isSearching = false;
  String _searchQuery = '';
  ChatMessage? _replyingMessage;
  ChatMessage? _editingMessage;
  bool _isSelectionMode = false;
  final Set<String> _selectedMessageIds = {};

  bool _showEmojiPicker = false;
  final FocusNode _focusNode = FocusNode();
  bool _isUploadingMedia = false;

  @override
  void initState() {
    super.initState();
    _activeThreadId = widget.threadId;
    _isResolvingThread = (widget.targetUserId != null &&
            widget.targetUserId!.isNotEmpty) ||
        (widget.contextId != null && widget.contextId!.isNotEmpty);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _resolveAndMarkRead();
    });
  }

  Future<void> _resolveAndMarkRead() async {
    final notifier = ref.read(chatProvider.notifier);
    try {
      if (widget.targetUserId != null && widget.targetUserId!.isNotEmpty) {
        final roomId =
            await notifier.getOrCreateRoomForUser(widget.targetUserId!);
        if (!mounted) return;
        setState(() {
          _activeThreadId = roomId;
          _isResolvingThread = false;
        });
      } else if (widget.contextId != null && widget.contextId!.isNotEmpty) {
        final roomId = await notifier.getOrCreateContextRoom(
          contextId: widget.contextId!,
          title: widget.recipientName ?? 'Discussion',
          roomType: widget.contextType ?? 'community',
        );
        if (!mounted) return;
        setState(() {
          _activeThreadId = roomId;
          _isResolvingThread = false;
        });
      }
      if (_activeThreadId.isNotEmpty) {
        await notifier.markThreadRead(_activeThreadId);
      }
    } catch (_) {
      if (mounted) setState(() => _isResolvingThread = false);
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;

    HapticFeedback.lightImpact();

    if (_editingMessage != null) {
      await ref.read(chatProvider.notifier).editMessage(
        threadId: _activeThreadId,
        messageId: _editingMessage!.id,
        newText: text,
      );
      _textController.clear();
      setState(() {
        _editingMessage = null;
      });
      return;
    }

    ReplyData? replyData;
    if (_replyingMessage != null) {
      replyData = ReplyData(
        originalMessageId: _replyingMessage!.id,
        senderId: _replyingMessage!.isMe
            ? 'me'
            : (_replyingMessage!.senderName ?? 'user'),
        senderName: _replyingMessage!.isMe
            ? 'You'
            : (_replyingMessage!.senderName ?? 'User'),
        previewText: _replyingMessage!.text,
      );
    }

    ref
        .read(chatProvider.notifier)
        .sendMessage(threadId: _activeThreadId, text: text, replyTo: replyData);

    _textController.clear();
    setState(() {
      _replyingMessage = null;
    });
    _scrollToBottom();
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 150), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent + 120,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _openAttachmentSheet() {
    ChatAttachmentSheet.show(
      context: context,
      onPickGallery: _showMediaPickerOptions,
      onSendFile: _sendSampleFile,
      onCreatePoll: _showCreatePollDialog,
      onSendLocation: _sendLocationMessage,
      onSendContact: _sendContactCard,
    );
  }

  void _showMediaPickerOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF17212B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(LucideIcons.image, color: Color(0xFF2AABEE)),
              title: const Text('Send Photo', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                _pickAndSendMedia(isVideo: false);
              },
            ),
            ListTile(
              leading: const Icon(LucideIcons.video, color: Color(0xFF2AABEE)),
              title: const Text('Send Video', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                _pickAndSendMedia(isVideo: true);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndSendMedia({required bool isVideo}) async {
    final picker = ImagePicker();
    try {
      final XFile? file = isVideo
          ? await picker.pickVideo(source: ImageSource.gallery)
          : await picker.pickImage(source: ImageSource.gallery);

      if (file == null) return;

      setState(() => _isUploadingMedia = true);

      String? uploadedUrl;
      if (!isVideo) {
        uploadedUrl = await MediaServiceGateway.uploadImage(
          File(file.path),
          MediaPurpose.chat,
        );
      } else {
        final res = await MediaServiceGateway.uploadVideo(
          File(file.path),
          MediaPurpose.chat,
        );
        uploadedUrl = res?.url;
      }

      if (uploadedUrl == null || uploadedUrl.isEmpty) {
        if (mounted) {
          setState(() => _isUploadingMedia = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Media upload failed. Please try again.')),
          );
        }
        return;
      }
      await ref.read(chatProvider.notifier).sendMessage(
            threadId: _activeThreadId,
            text: isVideo ? '📹 Video' : '📷 Photo',
            type: isVideo ? MessageType.video : MessageType.image,
            mediaUrl: uploadedUrl,
          );

      if (mounted) {
        setState(() => _isUploadingMedia = false);
        _scrollToBottom();
      }
    } catch (e) {
      debugPrint('[ChatScreen] Media upload error: $e');
      if (mounted) {
        setState(() => _isUploadingMedia = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to send media: $e')),
        );
      }
    }
  }

  void _sendLocationMessage() {
    ref.read(chatProvider.notifier).sendMessage(
          threadId: _activeThreadId,
          text: '📍 Shared Current Location (Quest Hub)',
          type: MessageType.linkPreview,
          linkTitle: 'Current Location',
          linkSubtitle: 'Quest Hub • Real-time Geo Coordinates',
          linkTargetRoute: '/connect?tab=radar',
        );
    _scrollToBottom();
  }

  void _sendContactCard() {
    ref.read(chatProvider.notifier).sendMessage(
          threadId: _activeThreadId,
          text: '👤 Contact Card: Explorer',
          type: MessageType.text,
        );
    _scrollToBottom();
  }

  void _sendSampleFile() {
    ref.read(chatProvider.notifier).sendMessage(
          threadId: _activeThreadId,
          text: 'Quest_Specification.pdf',
          type: MessageType.file,
          fileName: 'Quest_Specification.pdf',
          fileSize: 2048500,
        );
    _scrollToBottom();
  }

  void _showCreatePollDialog() {
    CreatePollDialog.show(
      context: context,
      onCreate: (q, o1, o2) {
        ref.read(chatProvider.notifier).sendMessage(
              threadId: _activeThreadId,
              text: q,
              type: MessageType.poll,
              pollData: PollData(
                question: q,
                options: [
                  PollOption(id: 'opt_1', title: o1),
                  PollOption(id: 'opt_2', title: o2),
                ],
              ),
            );
        _scrollToBottom();
      },
    );
  }

  void _confirmClearHistory(BuildContext context, String targetId) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: const Color(0xFF17212B),
        title: const Text('Clear Chat History?', style: TextStyle(color: Colors.white)),
        content: const Text(
          'Are you sure you want to clear all messages in this conversation?',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () {
              HapticFeedback.heavyImpact();
              Navigator.pop(dialogCtx);
              ref.read(chatProvider.notifier).clearHistory(targetId);
            },
            child: const Text('Clear', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteChat(BuildContext context, String targetId) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: const Color(0xFF17212B),
        title: const Text('Delete Chat?', style: TextStyle(color: Colors.white)),
        content: const Text(
          'This will delete the conversation and all messages.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () {
              HapticFeedback.heavyImpact();
              Navigator.pop(dialogCtx);
              ref.read(chatProvider.notifier).deleteThread(targetId);
              if (mounted) {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/connect');
                }
              }
            },
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _onBubbleTap(ChatMessage msg) {
    if (_isSelectionMode) {
      setState(() {
        if (_selectedMessageIds.contains(msg.id)) {
          _selectedMessageIds.remove(msg.id);
          if (_selectedMessageIds.isEmpty) _isSelectionMode = false;
        } else {
          _selectedMessageIds.add(msg.id);
        }
      });
    }
  }

  void _showMessageContextMenu(ChatMessage msg) {
    ChatMessageContextMenu.show(
      context: context,
      msg: msg,
      onReaction: (emoji) {
        ref.read(chatProvider.notifier).toggleReaction(
              threadId: _activeThreadId,
              messageId: msg.id,
              emoji: emoji,
            );
      },
      onReply: () {
        setState(() {
          _replyingMessage = msg;
        });
      },
      onEdit: (msg.isMe && msg.type == MessageType.text)
          ? () {
              setState(() {
                _editingMessage = msg;
                _textController.text = msg.text;
              });
              _focusNode.requestFocus();
            }
          : null,
      onCopy: () {
        Clipboard.setData(ClipboardData(text: msg.text));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Copied to clipboard')),
        );
      },
      onPin: () {
        ref.read(chatProvider.notifier).pinMessage(
              threadId: _activeThreadId,
              messageId: msg.id,
            );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg.isPinned ? 'Message unpinned' : 'Message pinned to header'),
          ),
        );
      },
      onSelect: () {
        setState(() {
          _isSelectionMode = true;
          _selectedMessageIds.add(msg.id);
        });
      },
      onDelete: () {
        ref.read(chatProvider.notifier).deleteMessage(
              threadId: _activeThreadId,
              messageId: msg.id,
            );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final chatStateAsync = ref.watch(chatProvider);
    final chatState = chatStateAsync.value;

    if (chatState == null || _isResolvingThread) {
      return Scaffold(
        backgroundColor: const Color(0xFF0E1621),
        appBar: AppBar(
          backgroundColor: const Color(0xFF17212B),
          elevation: 0,
          title: Text(
            widget.recipientName ?? 'Chat',
            style: const TextStyle(color: Colors.white, fontSize: 17),
          ),
          leading: IconButton(
            icon: const Icon(LucideIcons.arrowLeft, color: Colors.white),
            onPressed: () => context.pop(),
          ),
        ),
        body: const Center(
          child: CircularProgressIndicator(color: Color(0xFF2AABEE)),
        ),
      );
    }

    final thread =
        chatState.getThreadById(_activeThreadId) ??
        ChatThread(
          id: _activeThreadId,
          title: widget.recipientName ?? 'Discussion',
          subtitle: '',
          time: 'Now',
          unread: 0,
          isAiCoach: false,
          messages: [],
        );

    final isAi = thread.isAiGuide;
    final telegramBlue = const Color(0xFF2AABEE);

    return Scaffold(
      backgroundColor: const Color(0xFF0E1621),
      appBar: _buildTelegramAppBar(thread, isAi, telegramBlue),
      body: TelegramWallpaper(
        isDark: true,
        child: Column(
          children: [
            // Pinned Message Banner (Telegram header pin bar)
            if (thread.pinnedMessageText != null &&
                thread.pinnedMessageText!.isNotEmpty)
              _buildPinnedHeaderBanner(thread.pinnedMessageText!),

            // Messages list with Telegram bubble styling & grouping
            Expanded(
              child: _buildMessagesListView(thread),
            ),

            // AI Suggestion Chips (if available)
            if (isAi && thread.aiSuggestions.isNotEmpty)
              AiSuggestionsBar(
                suggestions: thread.aiSuggestions,
                onSuggestionSelected: (prompt) {
                  ref
                      .read(chatProvider.notifier)
                      .sendMessage(threadId: _activeThreadId, text: prompt);
                  _scrollToBottom();
                },
              ),

            // Active Reply Preview Banner
            if (_replyingMessage != null)
              ReplyPreviewBanner(
                message: _replyingMessage!,
                onCancel: () {
                  setState(() {
                    _replyingMessage = null;
                  });
                },
              ),
            // Active Edit Preview Banner
            if (_editingMessage != null)
              EditPreviewBanner(
                message: _editingMessage!,
                onCancel: () {
                  setState(() {
                    _editingMessage = null;
                    _textController.clear();
                  });
                },
              ),

            _buildMessageInput(true), // We assume dark mode for Telegram style currently
            if (_showEmojiPicker)
              AppEmojiPicker(
                height: 250,
                textEditingController: _textController,
                onEmojiSelected: (emoji) {},
              ),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _buildTelegramAppBar(
    ChatThread thread,
    bool isAi,
    Color telegramBlue,
  ) {
    return ChatAppBar(
      thread: thread,
      isAi: isAi,
      isSearching: _isSearching,
      searchController: _searchController,
      searchQuery: _searchQuery,
      onSearchChanged: (val) {
        setState(() {
          _searchQuery = val.trim();
        });
      },
      onCloseSearch: () {
        setState(() {
          _isSearching = false;
          _searchQuery = '';
          _searchController.clear();
        });
      },
      isSelectionMode: _isSelectionMode,
      selectedMessageIds: _selectedMessageIds,
      onCloseSelection: () {
        setState(() {
          _isSelectionMode = false;
          _selectedMessageIds.clear();
        });
      },
      onForwardSelected: () {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Forward ${_selectedMessageIds.length} messages'),
          ),
        );
      },
      onDeleteSelected: () {
        for (var id in _selectedMessageIds) {
          ref.read(chatProvider.notifier).deleteMessage(
                threadId: _activeThreadId,
                messageId: id,
              );
        }
        setState(() {
          _isSelectionMode = false;
          _selectedMessageIds.clear();
        });
      },
      onSearchPressed: () {
        setState(() {
          _isSearching = true;
        });
      },
      onCallPressed: () {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Starting call with ${thread.name}...')),
        );
      },
      onMutePressed: () {
        ref.read(chatProvider.notifier).toggleMuteThread(_activeThreadId);
      },
      onClearHistoryPressed: () {
        _confirmClearHistory(context, _activeThreadId);
      },
      onDeleteChatPressed: () {
        _confirmDeleteChat(context, _activeThreadId);
      },
    );
  }

  Widget _buildPinnedHeaderBanner(String pinnedText) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: const BoxDecoration(
        color: Color(0xFF17212B),
        border: Border(bottom: BorderSide(color: Colors.black26, width: 1)),
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 28,
            decoration: BoxDecoration(
              color: const Color(0xFF2AABEE),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          const Icon(LucideIcons.pin, color: Color(0xFF2AABEE), size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Pinned Message',
                  style: TextStyle(
                    color: Color(0xFF2AABEE),
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  pinnedText,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessagesListView(ChatThread thread) {
    final messages = thread.messages;

    // Resolve continuous message grouping (Telegram radius & tail behavior)
    final groupingInfos = messages.map((m) {
      return MessageGroupingInfo(
        senderId: m.isMe ? 'me' : (m.senderName ?? 'peer'),
        sentAt: m.sentAt ?? DateTime.now(),
      );
    }).toList();

    final positions = MessageGrouping.resolve(
      groupingInfos,
      timeThreshold: const Duration(minutes: 2),
    );

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      itemCount: messages.length,
      itemBuilder: (context, i) {
        final msg = messages[i];
        final groupPos = positions[i];
        final isAi = thread.isAiGuide;

        final prevDate = i > 0 ? messages[i - 1].sentAt : null;
        final curDate = msg.sentAt;
        final showDateChip = i == 0 ||
            (prevDate != null &&
                curDate != null &&
                (prevDate.year != curDate.year ||
                    prevDate.month != curDate.month ||
                    prevDate.day != curDate.day));

        String dateLabel = 'Today';
        if (curDate != null) {
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          final msgDay = DateTime(curDate.year, curDate.month, curDate.day);
          final diff = today.difference(msgDay).inDays;
          if (diff == 0) {
            dateLabel = 'Today';
          } else if (diff == 1) {
            dateLabel = 'Yesterday';
          } else {
            dateLabel = '${curDate.month}/${curDate.day}/${curDate.year}';
          }
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showDateChip) DateSeparatorChip(text: dateLabel),
            _buildTelegramBubble(msg, groupPos, isAi),
          ],
        );
      },
    );
  }

  Widget _buildTelegramBubble(
    ChatMessage msg,
    MessageGroupPosition groupPos,
    bool isAi,
  ) {
    final isMe = msg.isMe;
    final senderName = isMe
        ? null
        : (msg.senderName ?? (isAi ? 'Quest AI' : null));
    final senderColor = isAi
        ? const Color(0xFF2AABEE)
        : const Color(0xFF6C5CE7);

    // 1. Image message
    if (msg.type == MessageType.image && msg.mediaUrl != null) {
      return ImageMessageBubble(
        messageId: msg.id,
        isMeSender: isMe,
        time: msg.time,
        status: msg.status ?? (isMe ? MessageStatus.read : MessageStatus.sent),
        groupPosition: groupPos,
        imageUrl: msg.mediaUrl!,
        caption: msg.text.isNotEmpty ? msg.text : null,
        reactions: msg.reactions,
        onTap: () => _onBubbleTap(msg),
        onLongPress: () => _showMessageContextMenu(msg),
        onReactionTap: (emoji) => ref.read(chatProvider.notifier).toggleReaction(
          threadId: _activeThreadId,
          messageId: msg.id,
          emoji: emoji,
        ),
      );
    }

    // 2. Voice Note message
    if (msg.type == MessageType.voiceNote) {
      return BubbleContainer(
        isMe: isMe,
        position: groupPos,
        reactions: msg.reactions,
        onLongPress: () => _showMessageContextMenu(msg),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: VoiceNoteBubble(
            durationSeconds: msg.voiceDurationSeconds > 0
                ? msg.voiceDurationSeconds
                : 10,
            isMe: msg.isMe,
          ),
        ),
      );
    }

    // 3. File attachment message
    if (msg.type == MessageType.file) {
      return FileMessageBubble(
        messageId: msg.id,
        isMeSender: isMe,
        time: msg.time,
        status: msg.status ?? (isMe ? MessageStatus.read : MessageStatus.sent),
        groupPosition: groupPos,
        fileName: msg.fileName ?? 'file.pdf',
        fileSize: msg.fileSize ?? 1024000,
        fileUrl: msg.mediaUrl ?? 'https://quest.app/files/file.pdf',
        reactions: msg.reactions,
        onLongPress: () => _showMessageContextMenu(msg),
      );
    }

    // 4. Poll message
    if (msg.type == MessageType.poll && msg.pollData != null) {
      return PollMessageBubble(
        messageId: msg.id,
        isMeSender: isMe,
        time: msg.time,
        groupPosition: groupPos,
        pollData: msg.pollData!,
        reactions: msg.reactions,
        onVote: (optId) => ref.read(chatProvider.notifier).votePoll(
          threadId: _activeThreadId,
          messageId: msg.id,
          optionId: optId,
        ),
      );
    }

    // 5. Video message
    if (msg.type == MessageType.video) {
      return BubbleContainer(
        isMe: isMe,
        position: groupPos,
        reactions: msg.reactions,
        onTap: () {
          if (msg.mediaUrl != null && msg.mediaUrl!.startsWith('http')) {
            ChatVideoPlayerDialog.show(context, msg.mediaUrl!);
          }
        },
        onLongPress: () => _showMessageContextMenu(msg),
        onReactionTap: (emoji) => ref.read(chatProvider.notifier).toggleReaction(
          threadId: _activeThreadId,
          messageId: msg.id,
          emoji: emoji,
        ),
        child: Container(
          width: 200,
          height: 150,
          decoration: BoxDecoration(
            color: Colors.black38,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              const Icon(LucideIcons.circlePlay, color: Colors.white, size: 48),
              if (msg.text.isNotEmpty)
                Positioned(
                  bottom: 8,
                  left: 8,
                  right: 8,
                  child: Text(
                    msg.text,
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
        ),
      );
    }

    // 6. Standard Text message
    return TextMessageBubble(
      messageId: msg.id,
      isMeSender: isMe,
      time: msg.time,
      text: msg.text,
      status: msg.status ?? (isMe ? MessageStatus.read : MessageStatus.sent),
      groupPosition: groupPos,
      senderName: senderName,
      senderColor: senderColor,
      replyTo: msg.replyTo,
      reactions: msg.reactions,
      searchQuery: _searchQuery,
      linkPreview: msg.linkTargetRoute != null
          ? ChatLinkPreviewData(
              url: msg.linkTargetRoute!,
              title: msg.linkTitle ?? 'Explore Quest',
              desc: msg.linkSubtitle ?? 'Discover community quests',
              layout: LinkPreviewLayout.sideMedia,
            )
          : null,
      onTap: () => _onBubbleTap(msg),
      onLongPress: () => _showMessageContextMenu(msg),
      onReactionTap: (emoji) => ref.read(chatProvider.notifier).toggleReaction(
        threadId: _activeThreadId,
        messageId: msg.id,
        emoji: emoji,
      ),
    );
  }

  void _toggleEmojiPicker() {
    setState(() {
      _showEmojiPicker = !_showEmojiPicker;
      if (_showEmojiPicker) {
        _focusNode.unfocus();
      } else {
        _focusNode.requestFocus();
      }
    });
  }

  Widget _buildMessageInput(bool isDark) {
    return WhatsAppTextField(
      controller: _textController,
      focusNode: _focusNode,
      hintText: 'Message',
      onSend: _sendMessage,
      onAttachmentPressed: _openAttachmentSheet,
      onToggleEmoji: _toggleEmojiPicker,
      emojiPickerVisible: _showEmojiPicker,
      isBusy: _isUploadingMedia,
      maxLines: 5,
      minLines: 1,
      onSubmitted: (_) => _sendMessage(),
    );
  }
}
