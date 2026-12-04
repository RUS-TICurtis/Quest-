enum CallType { audio, video }

enum CallStatus { ringing, accepted, declined, ended, missed }

class CallSession {
  final String id;
  final String channelId;
  final String? roomId;
  final String callerId;
  final String calleeId;
  final CallType callType;
  final CallStatus status;
  final DateTime createdAt;
  final DateTime? answeredAt;
  final DateTime? endedAt;

  const CallSession({
    required this.id,
    required this.channelId,
    this.roomId,
    required this.callerId,
    required this.calleeId,
    required this.callType,
    required this.status,
    required this.createdAt,
    this.answeredAt,
    this.endedAt,
  });

  factory CallSession.fromJson(Map<String, dynamic> json) {
    return CallSession(
      id: json['id'] as String,
      channelId: json['channel_id'] as String,
      roomId: json['room_id'] as String?,
      callerId: json['caller_id'] as String,
      calleeId: json['callee_id'] as String,
      callType: (json['call_type'] as String?) == 'video'
          ? CallType.video
          : CallType.audio,
      status: _parseStatus(json['status'] as String?),
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
      answeredAt: json['answered_at'] != null
          ? DateTime.tryParse(json['answered_at'] as String)
          : null,
      endedAt: json['ended_at'] != null
          ? DateTime.tryParse(json['ended_at'] as String)
          : null,
    );
  }

  static CallStatus _parseStatus(String? raw) {
    switch (raw) {
      case 'accepted':
        return CallStatus.accepted;
      case 'declined':
        return CallStatus.declined;
      case 'ended':
        return CallStatus.ended;
      case 'missed':
        return CallStatus.missed;
      case 'ringing':
      default:
        return CallStatus.ringing;
    }
  }

  bool get isTerminal =>
      status == CallStatus.declined ||
      status == CallStatus.ended ||
      status == CallStatus.missed;
}

class RtcCallCredentials {
  final String token;
  final String channelId;
  final String appId;
  final int uid;

  const RtcCallCredentials({
    required this.token,
    required this.channelId,
    required this.appId,
    required this.uid,
  });
}

class CallPeerInfo {
  final String id;
  final String displayName;
  final String? avatarUrl;

  const CallPeerInfo({
    required this.id,
    required this.displayName,
    this.avatarUrl,
  });
}
