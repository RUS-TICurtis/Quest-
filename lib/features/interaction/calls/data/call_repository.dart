import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';

class CallRepository {
  final SupabaseClient _supabase;

  CallRepository(this._supabase);

  Future<CallSession> initiateCall({
    required String calleeId,
    required CallType callType,
    String? roomId,
  }) async {
    final callerId = _supabase.auth.currentUser?.id;
    if (callerId == null) {
      throw Exception('Authentication required to place a call');
    }

    final channelId = 'call_${DateTime.now().millisecondsSinceEpoch}_$callerId'
        .replaceAll('-', '')
        .substring(0, 32);

    final row = await _supabase
        .from('call_sessions')
        .insert({
          'channel_id': channelId,
          'room_id': ?roomId,
          'caller_id': callerId,
          'callee_id': calleeId,
          'call_type': callType == CallType.video ? 'video' : 'audio',
          'status': 'ringing',
        })
        .select()
        .single();

    return CallSession.fromJson(row);
  }

  Future<CallSession?> getCallSession(String callId) async {
    final row = await _supabase
        .from('call_sessions')
        .select()
        .eq('id', callId)
        .maybeSingle();
    if (row == null) return null;
    return CallSession.fromJson(row);
  }

  Future<void> updateCallStatus(String callId, CallStatus status) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final updates = <String, dynamic>{
      'status': status.name,
      if (status == CallStatus.accepted) 'answered_at': now,
      if (status == CallStatus.declined ||
          status == CallStatus.ended ||
          status == CallStatus.missed)
        'ended_at': now,
    };
    await _supabase.from('call_sessions').update(updates).eq('id', callId);
  }

  Future<RtcCallCredentials> fetchRtcCredentials(String callId) async {
    final response = await _supabase.functions.invoke(
      'stage-token',
      body: {'call_id': callId},
    );

    if (response.status != 200 || response.data is! Map<String, dynamic>) {
      throw Exception('Failed to fetch call RTC token (${response.status})');
    }

    final data = response.data as Map<String, dynamic>;
    final token = data['token'] as String? ?? '';
    final channelId = data['channel_id'] as String? ?? '';
    final appId = data['app_id'] as String? ?? '';
    final uid = (data['uid'] as num?)?.toInt() ?? 0;

    if (token.isEmpty || channelId.isEmpty || appId.isEmpty) {
      throw Exception('Incomplete Agora credentials returned from server');
    }

    return RtcCallCredentials(
      token: token,
      channelId: channelId,
      appId: appId,
      uid: uid,
    );
  }

  Future<CallPeerInfo> fetchPeerInfo(String userId) async {
    final row = await _supabase
        .from('profiles')
        .select('id, display_name, username, avatarUrl')
        .eq('id', userId)
        .maybeSingle();

    final displayName = (row?['display_name'] as String?)?.trim();
    final username = (row?['username'] as String?)?.trim();
    return CallPeerInfo(
      id: userId,
      displayName: (displayName != null && displayName.isNotEmpty)
          ? displayName
          : (username != null && username.isNotEmpty ? '@$username' : 'Explorer'),
      avatarUrl: row?['avatarUrl'] as String?,
    );
  }

  Stream<CallSession?> watchIncomingCalls(String userId) {
    return _supabase
        .from('call_sessions')
        .stream(primaryKey: ['id'])
        .eq('callee_id', userId)
        .map((rows) {
          final ringing = rows
              .map(CallSession.fromJson)
              .where((s) => s.status == CallStatus.ringing)
              .toList()
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return ringing.isNotEmpty ? ringing.first : null;
        });
  }

  Stream<CallSession?> watchCallSession(String callId) {
    return _supabase
        .from('call_sessions')
        .stream(primaryKey: ['id'])
        .eq('id', callId)
        .map((rows) => rows.isEmpty ? null : CallSession.fromJson(rows.first));
  }
}

final callRepositoryProvider = Provider<CallRepository>((ref) {
  return CallRepository(Supabase.instance.client);
});
