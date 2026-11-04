import 'package:flutter/foundation.dart';

enum MessageStatus {
  pending,
  sent,
  delivered,
  read,
  error,
}

@immutable
class ReplyData {
  final String originalMessageId;
  final String senderId;
  final String senderName;
  final String previewText;
  final String? mediaUrl;

  const ReplyData({
    required this.originalMessageId,
    required this.senderId,
    required this.senderName,
    required this.previewText,
    this.mediaUrl,
  });

  String get messageId => originalMessageId;
  String get messageText => previewText;

  Map<String, dynamic> toJson() => {
    'originalMessageId': originalMessageId,
    'senderId': senderId,
    'senderName': senderName,
    'previewText': previewText,
    'mediaUrl': mediaUrl,
  };

  factory ReplyData.fromJson(Map<String, dynamic> json) => ReplyData(
    originalMessageId: (json['originalMessageId'] ?? json['messageId']) as String? ?? '',
    senderId: json['senderId'] as String? ?? '',
    senderName: json['senderName'] as String? ?? '',
    previewText: (json['previewText'] ?? json['messageText']) as String? ?? '',
    mediaUrl: json['mediaUrl'] as String?,
  );
}

@immutable
class BubbleReaction {
  final String emoji;
  final List<String> userIds;
  final int count;

  const BubbleReaction({
    required this.emoji,
    required this.userIds,
    this.count = 1,
  });

  Map<String, dynamic> toJson() => {
    'emoji': emoji,
    'userIds': userIds,
    'count': count,
  };

  factory BubbleReaction.fromJson(Map<String, dynamic> json) => BubbleReaction(
    emoji: json['emoji'] as String? ?? '',
    userIds: (json['userIds'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
    count: json['count'] as int? ?? 1,
  );
}

@immutable
class PollOption {
  final String id;
  final String title;
  final List<String> voterUserIds;

  const PollOption({
    required this.id,
    required this.title,
    this.voterUserIds = const [],
  });

  int get votesCount => voterUserIds.length;

  PollOption copyWith({
    String? id,
    String? title,
    List<String>? voterUserIds,
  }) {
    return PollOption(
      id: id ?? this.id,
      title: title ?? this.title,
      voterUserIds: voterUserIds ?? this.voterUserIds,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'voterUserIds': voterUserIds,
  };

  factory PollOption.fromJson(Map<String, dynamic> json) => PollOption(
    id: json['id'] as String? ?? '',
    title: json['title'] as String? ?? '',
    voterUserIds: (json['voterUserIds'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
  );
}

@immutable
class PollData {
  final String question;
  final List<PollOption> options;
  final bool isAnonymous;
  final bool isMultipleAnswers;
  final bool isClosed;

  const PollData({
    required this.question,
    required this.options,
    this.isAnonymous = false,
    this.isMultipleAnswers = false,
    this.isClosed = false,
  });

  int get totalVotes => options.fold(0, (sum, opt) => sum + opt.votesCount);

  PollData copyWith({
    String? question,
    List<PollOption>? options,
    bool? isAnonymous,
    bool? isMultipleAnswers,
    bool? isClosed,
  }) {
    return PollData(
      question: question ?? this.question,
      options: options ?? this.options,
      isAnonymous: isAnonymous ?? this.isAnonymous,
      isMultipleAnswers: isMultipleAnswers ?? this.isMultipleAnswers,
      isClosed: isClosed ?? this.isClosed,
    );
  }

  Map<String, dynamic> toJson() => {
    'question': question,
    'options': options.map((e) => e.toJson()).toList(),
    'isAnonymous': isAnonymous,
    'isMultipleAnswers': isMultipleAnswers,
    'isClosed': isClosed,
  };

  factory PollData.fromJson(Map<String, dynamic> json) => PollData(
    question: json['question'] as String? ?? '',
    options: (json['options'] as List<dynamic>?)
            ?.map((e) => PollOption.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [],
    isAnonymous: json['isAnonymous'] as bool? ?? false,
    isMultipleAnswers: json['isMultipleAnswers'] as bool? ?? false,
    isClosed: json['isClosed'] as bool? ?? false,
  );
}

abstract class CustomBubbleData {
  const CustomBubbleData();
  String get contentType;
}

@immutable
class ChatPlatformFile {
  final String url;
  final String name;
  final int? sizeBytes;

  const ChatPlatformFile({
    required this.url,
    required this.name,
    this.sizeBytes,
  });

  factory ChatPlatformFile.fromUrl({
    required String url,
    required String name,
    int? sizeBytes,
  }) {
    return ChatPlatformFile(url: url, name: name, sizeBytes: sizeBytes);
  }
}

enum LinkPreviewLayout {
  sideMedia,
  topMedia,
}

@immutable
class ChatLinkPreviewData {
  final String url;
  final String? title;
  final String? desc;
  final String? imageUrl;
  final LinkPreviewLayout layout;

  const ChatLinkPreviewData({
    required this.url,
    this.title,
    this.desc,
    this.imageUrl,
    this.layout = LinkPreviewLayout.sideMedia,
  });
}
