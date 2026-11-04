enum MessageGroupPosition {
  alone,
  first,
  middle,
  last,
}

class MessageGroupingInfo {
  final String senderId;
  final DateTime sentAt;

  const MessageGroupingInfo({
    required this.senderId,
    required this.sentAt,
  });
}

class MessageGrouping {
  static List<MessageGroupPosition> resolve(
    List<MessageGroupingInfo> items, {
    Duration timeThreshold = const Duration(minutes: 2),
  }) {
    if (items.isEmpty) return [];
    if (items.length == 1) return [MessageGroupPosition.alone];

    final result = <MessageGroupPosition>[];
    final thresholdSeconds = timeThreshold.inSeconds;

    for (var i = 0; i < items.length; i++) {
      final current = items[i];
      final prev = i > 0 ? items[i - 1] : null;
      final next = i < items.length - 1 ? items[i + 1] : null;

      final isPrevSame = prev != null &&
          prev.senderId == current.senderId &&
          current.sentAt.difference(prev.sentAt).inSeconds.abs() <= thresholdSeconds;

      final isNextSame = next != null &&
          next.senderId == current.senderId &&
          next.sentAt.difference(current.sentAt).inSeconds.abs() <= thresholdSeconds;

      if (!isPrevSame && !isNextSame) {
        result.add(MessageGroupPosition.alone);
      } else if (!isPrevSame && isNextSame) {
        result.add(MessageGroupPosition.first);
      } else if (isPrevSame && isNextSame) {
        result.add(MessageGroupPosition.middle);
      } else {
        result.add(MessageGroupPosition.last);
      }
    }

    return result;
  }
}
