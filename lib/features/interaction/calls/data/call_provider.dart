import 'dart:async';
import 'dart:io' show Platform;

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:quest/features/identity/auth/data/auth_provider.dart';
import 'package:quest/features/interaction/calls/data/call_models.dart';
import 'package:quest/features/interaction/calls/data/call_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ActiveCallState {
  final CallSession? session;
  final CallPeerInfo? peer;
  final RtcEngine? engine;
  final int? remoteUid;
  final bool isConnecting;
  final bool isConnected;
  final bool isMuted;
  final bool isSpeakerOn;
  final bool isLocalVideoEnabled;
  final bool isRemoteVideoEnabled;
  final String? errorMessage;

  const ActiveCallState({
    this.session,
    this.peer,
    this.engine,
    this.remoteUid,
    this.isConnecting = false,
    this.isConnected = false,
    this.isMuted = false,
    this.isSpeakerOn = true,
    this.isLocalVideoEnabled = false,
    this.isRemoteVideoEnabled = false,
    this.errorMessage,
  });

  ActiveCallState copyWith({
    CallSession? session,
    CallPeerInfo? peer,
    RtcEngine? engine,
    int? remoteUid,
    bool clearRemoteUid = false,
    bool? isConnecting,
    bool? isConnected,
    bool? isMuted,
    bool? isSpeakerOn,
    bool? isLocalVideoEnabled,
    bool? isRemoteVideoEnabled,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ActiveCallState(
      session: session ?? this.session,
      peer: peer ?? this.peer,
      engine: engine ?? this.engine,
      remoteUid: clearRemoteUid ? null : (remoteUid ?? this.remoteUid),
      isConnecting: isConnecting ?? this.isConnecting,
      isConnected: isConnected ?? this.isConnected,
      isMuted: isMuted ?? this.isMuted,
      isSpeakerOn: isSpeakerOn ?? this.isSpeakerOn,
      isLocalVideoEnabled: isLocalVideoEnabled ?? this.isLocalVideoEnabled,
      isRemoteVideoEnabled: isRemoteVideoEnabled ?? this.isRemoteVideoEnabled,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class CallController extends Notifier<ActiveCallState> {
  StreamSubscription<CallSession?>? _sessionSub;
  RtcEngineEventHandler? _eventHandler;

  @override
  ActiveCallState build() {
    ref.onDispose(() {
      _sessionSub?.cancel();
      unawaited(_releaseEngine());
    });
    return const ActiveCallState();
  }

  Future<CallSession> startCall({
    required String calleeId,
    required CallType callType,
    String? roomId,
  }) async {
    final repo = ref.read(callRepositoryProvider);
    final session = await repo.initiateCall(
      calleeId: calleeId,
      callType: callType,
      roomId: roomId,
    );
    await joinCallSession(session.id);
    return session;
  }

  Future<void> acceptIncomingCall(CallSession session) async {
    final repo = ref.read(callRepositoryProvider);
    await repo.updateCallStatus(session.id, CallStatus.accepted);
    await joinCallSession(session.id);
  }

  Future<void> declineIncomingCall(String callId) async {
    await ref.read(callRepositoryProvider).updateCallStatus(callId, CallStatus.declined);
  }

  Future<void> joinCallSession(String callId) async {
    final repo = ref.read(callRepositoryProvider);
    final currentUserId = Supabase.instance.client.auth.currentUser?.id;

    state = state.copyWith(isConnecting: true, clearError: true);

    try {
      final session = await repo.getCallSession(callId);
      if (session == null) {
        state = state.copyWith(isConnecting: false, errorMessage: 'Call not found');
        return;
      }

      final peerId =
          session.callerId == currentUserId ? session.calleeId : session.callerId;
      final peer = await repo.fetchPeerInfo(peerId);
      final isVideo = session.callType == CallType.video;

      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        final perms = await [
          Permission.microphone,
          if (isVideo) Permission.camera,
        ].request();
        if (perms[Permission.microphone]?.isGranted != true) {
          throw Exception('Microphone permission is required for calls');
        }
      }

      final creds = await repo.fetchRtcCredentials(callId);
      await _releaseEngine();

      final engine = createAgoraRtcEngine();
      await engine.initialize(
        RtcEngineContext(
          appId: creds.appId,
          channelProfile: ChannelProfileType.channelProfileCommunication,
        ),
      );

      _eventHandler = RtcEngineEventHandler(
        onJoinChannelSuccess: (connection, elapsed) {
          state = state.copyWith(isConnecting: false, isConnected: true);
        },
        onUserJoined: (connection, remoteUid, elapsed) {
          state = state.copyWith(
            remoteUid: remoteUid,
            isRemoteVideoEnabled: isVideo,
          );
        },
        onUserOffline: (connection, remoteUid, reason) {
          state = state.copyWith(clearRemoteUid: true, isRemoteVideoEnabled: false);
          if (reason == UserOfflineReasonType.userOfflineQuit) {
            unawaited(endCall());
          }
        },
        onConnectionLost: (connection) {
          state = state.copyWith(
            isConnected: false,
            errorMessage: 'Connection lost. Reconnecting...',
          );
        },
        onRejoinChannelSuccess: (connection, elapsed) {
          state = state.copyWith(
            isConnected: true,
            clearError: true,
          );
        },
        onRemoteVideoStateChanged: (connection, remoteUid, remoteState, reason, elapsed) {
          final active = remoteState == RemoteVideoState.remoteVideoStateStarting ||
              remoteState == RemoteVideoState.remoteVideoStateDecoding;
          state = state.copyWith(isRemoteVideoEnabled: active);
        },
        onError: (err, msg) {
          debugPrint('[CallController] Agora error $err: $msg');
        },
      );
      engine.registerEventHandler(_eventHandler!);

      await engine.enableAudio();
      await engine.setEnableSpeakerphone(isVideo);

      if (isVideo) {
        await engine.enableVideo();
        await engine.startPreview();
      }

      await engine.joinChannel(
        token: creds.token,
        channelId: creds.channelId,
        uid: creds.uid,
        options: ChannelMediaOptions(
          channelProfile: ChannelProfileType.channelProfileCommunication,
          clientRoleType: ClientRoleType.clientRoleBroadcaster,
          publishMicrophoneTrack: true,
          publishCameraTrack: isVideo,
          autoSubscribeAudio: true,
          autoSubscribeVideo: isVideo,
        ),
      );

      state = state.copyWith(
        session: session,
        peer: peer,
        engine: engine,
        isConnecting: false,
        isConnected: true,
        isMuted: false,
        isSpeakerOn: isVideo,
        isLocalVideoEnabled: isVideo,
      );

      _sessionSub?.cancel();
      _sessionSub = repo.watchCallSession(callId).listen((updated) {
        if (updated == null) return;
        state = state.copyWith(session: updated);
        if (updated.isTerminal) {
          unawaited(_cleanupAfterRemoteEnd());
        }
      });
    } catch (e) {
      debugPrint('[CallController] joinCallSession failed: $e');
      state = state.copyWith(
        isConnecting: false,
        errorMessage: e.toString(),
      );
    }
  }

  Future<void> toggleMute() async {
    final next = !state.isMuted;
    await state.engine?.muteLocalAudioStream(next);
    state = state.copyWith(isMuted: next);
  }

  Future<void> toggleSpeaker() async {
    final next = !state.isSpeakerOn;
    await state.engine?.setEnableSpeakerphone(next);
    state = state.copyWith(isSpeakerOn: next);
  }

  Future<void> toggleCamera() async {
    final next = !state.isLocalVideoEnabled;
    await state.engine?.enableLocalVideo(next);
    state = state.copyWith(isLocalVideoEnabled: next);
  }

  Future<void> switchCamera() async {
    await state.engine?.switchCamera();
  }

  Future<void> endCall() async {
    final callId = state.session?.id;
    _sessionSub?.cancel();
    _sessionSub = null;
    await _releaseEngine();
    if (callId != null) {
      await ref.read(callRepositoryProvider).updateCallStatus(callId, CallStatus.ended);
    }
    state = const ActiveCallState();
  }

  Future<void> _cleanupAfterRemoteEnd() async {
    _sessionSub?.cancel();
    _sessionSub = null;
    await _releaseEngine();
  }

  Future<void> _releaseEngine() async {
    final engine = state.engine;
    if (engine != null) {
      try {
        if (_eventHandler != null) {
          engine.unregisterEventHandler(_eventHandler!);
          _eventHandler = null;
        }
        await engine.leaveChannel();
        await engine.release();
      } catch (e) {
        debugPrint('[CallController] Engine release notice: $e');
      }
    }
  }
}

final callControllerProvider =
    NotifierProvider<CallController, ActiveCallState>(CallController.new);

final incomingCallProvider = StreamProvider<CallSession?>((ref) {
  final auth = ref.watch(authProvider);
  final userId = auth.user?.id;
  if (userId == null || auth.accessLevel != AccessLevel.member) {
    return Stream.value(null);
  }
  return ref.watch(callRepositoryProvider).watchIncomingCalls(userId);
});
