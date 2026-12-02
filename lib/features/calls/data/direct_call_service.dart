import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../../../core/constants/app_constants.dart';
import '../domain/entities/call_session.dart';

/// Signaling + media for one 1-1 call, using Firestore as the signaling
/// channel (the well-trodden flutter_webrtc + Firestore pattern):
///
/// * the caller creates a `calls/{id}` doc holding the SDP offer;
/// * the callee writes the SDP answer and sets the status to ongoing;
/// * ICE candidates are exchanged through the `callerCandidates` /
///   `calleeCandidates` subcollections;
/// * media itself flows peer-to-peer (Google STUN only, no TURN).
///
/// The owning screen provides the callbacks and calls [hangUp]/[dispose]
/// when done.
class DirectCallService {
  final FirebaseFirestore _firestore;

  DirectCallService(this._firestore);

  void Function(MediaStream stream)? onLocalStream;
  void Function(MediaStream stream)? onRemoteStream;

  /// Called when the call doc reaches a terminal state (ended/declined)
  /// from either side.
  void Function(CallStatus status)? onCallFinished;

  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _callSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _remoteCandidatesSub;
  bool _remoteDescriptionSet = false;
  final List<RTCIceCandidate> _pendingCandidates = [];
  bool _finished = false;
  bool _disposed = false;

  CollectionReference<Map<String, dynamic>> get _calls =>
      _firestore.collection('calls');

  MediaStream? get localStream => _localStream;

  /// Caller side: open media, create the peer connection and the call
  /// document with the offer. Returns the ringing session.
  Future<CallSession> startCall({
    required String callerId,
    required String callerName,
    required String calleeId,
    required String calleeName,
    required String conversationId,
    required CallKind kind,
  }) async {
    final ref = _calls.doc();
    final session = CallSession(
      id: ref.id,
      callerId: callerId,
      callerName: callerName,
      calleeId: calleeId,
      calleeName: calleeName,
      conversationId: conversationId,
      kind: kind,
      status: CallStatus.ringing,
      createdAt: DateTime.now(),
    );

    await _openMedia(kind);
    if (_disposed) {
      await dispose();
      throw StateError('Call disposed before starting.');
    }
    await _createPeerConnection(
      candidatesCollection: ref.collection('callerCandidates'),
    );
    if (_disposed) {
      await dispose();
      throw StateError('Call disposed before starting.');
    }

    final offer = await _peerConnection!.createOffer();
    await _peerConnection!.setLocalDescription(offer);
    if (_disposed) {
      await dispose();
      throw StateError('Call disposed before starting.');
    }

    final map = session.toMap()
      ..['offer'] = <String, dynamic>{'type': offer.type, 'sdp': offer.sdp}
      ..['createdAt'] = FieldValue.serverTimestamp();
    await ref.set(map);

    if (_disposed) {
      await hangUp(ref.id);
      throw StateError('Call disposed before starting.');
    }
    _listenForAnswer(ref, isCaller: true);
    _listenForRemoteCandidates(ref.collection('calleeCandidates'));
    return session.copyWith(
      offer: <String, dynamic>{'type': offer.type, 'sdp': offer.sdp},
    );
  }

  /// Callee side: open media, apply the caller's offer, write the answer.
  Future<void> acceptCall(CallSession session) async {
    final ref = _calls.doc(session.id);
    await _openMedia(session.kind);
    if (_disposed) {
      await dispose();
      throw StateError('Call disposed before accepting.');
    }
    await _createPeerConnection(
      candidatesCollection: ref.collection('calleeCandidates'),
    );
    if (_disposed) {
      await dispose();
      throw StateError('Call disposed before accepting.');
    }

    final offer = session.offer;
    if (offer != null) {
      await _setRemoteDescription(offer);
    }
    final answer = await _peerConnection!.createAnswer();
    await _peerConnection!.setLocalDescription(answer);
    if (_disposed) {
      await dispose();
      throw StateError('Call disposed before accepting.');
    }

    await ref.update(<String, dynamic>{
      'answer': <String, dynamic>{'type': answer.type, 'sdp': answer.sdp},
      'status': CallStatus.ongoing.name,
    });

    _listenForAnswer(ref, isCaller: false);
    _listenForRemoteCandidates(ref.collection('callerCandidates'));
  }

  Future<void> _openMedia(CallKind kind) async {
    _localStream = await navigator.mediaDevices.getUserMedia(
      <String, dynamic>{
        'audio': true,
        'video': kind == CallKind.video
            ? <String, dynamic>{
                'facingMode': 'user',
                'width': {'ideal': 640},
                'height': {'ideal': 480},
              }
            : false,
      },
    );
    onLocalStream?.call(_localStream!);
  }

  Future<void> _createPeerConnection({
    required CollectionReference<Map<String, dynamic>> candidatesCollection,
  }) async {
    _peerConnection = await createPeerConnection(AppConstants.iceServers);

    _peerConnection!.onIceCandidate = (RTCIceCandidate candidate) {
      candidatesCollection.add(candidate.toMap());
    };

    _peerConnection!.onTrack = (RTCTrackEvent event) {
      if (event.streams.isNotEmpty) {
        onRemoteStream?.call(event.streams[0]);
      }
    };

    for (final track in _localStream!.getTracks()) {
      await _peerConnection!.addTrack(track, _localStream!);
    }
  }

  void _listenForAnswer(
    DocumentReference<Map<String, dynamic>> ref, {
    required bool isCaller,
  }) {
    _callSub = ref.snapshots().listen((snapshot) async {
      final data = snapshot.data();
      if (data == null) return;
      final session = CallSession.fromMap(snapshot.id, data);

      if (isCaller &&
          session.answer != null &&
          !_remoteDescriptionSet) {
        await _setRemoteDescription(session.answer!);
      }

      if ((session.status == CallStatus.ended ||
              session.status == CallStatus.declined) &&
          !_finished) {
        _finished = true;
        onCallFinished?.call(session.status);
      }
    });
  }

  void _listenForRemoteCandidates(
    CollectionReference<Map<String, dynamic>> collection,
  ) {
    _remoteCandidatesSub = collection.snapshots().listen((snapshot) {
      for (final change in snapshot.docChanges) {
        if (change.type != DocumentChangeType.added) continue;
        final data = change.doc.data();
        if (data == null) continue;
        final candidate = RTCIceCandidate(
          data['candidate'] as String?,
          data['sdpMid'] as String?,
          (data['sdpMLineIndex'] as num?)?.toInt(),
        );
        if (_remoteDescriptionSet) {
          _peerConnection?.addCandidate(candidate);
        } else {
          _pendingCandidates.add(candidate);
        }
      }
    });
  }

  Future<void> _setRemoteDescription(Map<String, dynamic> description) async {
    await _peerConnection!.setRemoteDescription(
      RTCSessionDescription(
        description['sdp'] as String?,
        description['type'] as String?,
      ),
    );
    _remoteDescriptionSet = true;
    for (final candidate in _pendingCandidates) {
      await _peerConnection!.addCandidate(candidate);
    }
    _pendingCandidates.clear();
  }

  void setMicrophoneMuted(bool muted) {
    final tracks = _localStream?.getAudioTracks() ?? const [];
    for (final track in tracks) {
      track.enabled = !muted;
    }
  }

  Future<void> setSpeakerphone(bool on) => Helper.setSpeakerphoneOn(on);

  Future<void> switchCamera() async {
    final tracks = _localStream?.getVideoTracks() ?? const [];
    if (tracks.isNotEmpty) {
      await Helper.switchCamera(tracks.first);
    }
  }

  /// Hang up from this side: mark the call ended, then clean up.
  Future<void> hangUp(String callId) async {
    try {
      await _calls.doc(callId).update(<String, dynamic>{
        'status': CallStatus.ended.name,
        'endedAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // The doc may already be in a terminal state; cleanup still applies.
    }
    await dispose();
  }

  Future<void> dispose() async {
    _disposed = true;
    await _callSub?.cancel();
    await _remoteCandidatesSub?.cancel();
    _callSub = null;
    _remoteCandidatesSub = null;
    try {
      await _peerConnection?.close();
    } catch (_) {}
    _peerConnection = null;
    final stream = _localStream;
    if (stream != null) {
      for (final track in stream.getTracks()) {
        await track.stop();
      }
      await stream.dispose();
      _localStream = null;
    }
  }
}
