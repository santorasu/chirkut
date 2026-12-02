import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../../../core/constants/app_constants.dart';

/// Group **audio** call: a peer-to-peer mesh over Firestore signaling.
///
/// One `callRooms/{conversationId}` document tracks the participants.
/// Every participant keeps one [RTCPeerConnection] per other participant
/// (hence the ~6 person practical cap in [AppConstants]). Signaling
/// messages (offer / answer / candidate / bye) are documents in the
/// room's `signals` subcollection, each addressed from one uid to
/// another. Media flows directly between phones — no server cost.
///
/// Join rule that keeps the mesh simple: the newcomer sends offers to
/// everyone already in the room; existing members only answer.
class GroupCallService {
  final FirebaseFirestore _firestore;
  final String conversationId;
  final String myUid;

  GroupCallService(
    this._firestore, {
    required this.conversationId,
    required this.myUid,
  });

  void Function(Map<String, MediaStream> streams)? onRemoteStreamsChanged;
  void Function(List<String> participantIds)? onParticipantsChanged;

  MediaStream? _localStream;
  final Map<String, RTCPeerConnection> _peers = {};
  final Map<String, MediaStream> _remoteStreams = {};
  final Set<String> _remoteDescriptionSet = {};
  final Map<String, List<RTCIceCandidate>> _pendingCandidates = {};
  final Set<String> _processedSignalIds = {};
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _roomSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _signalSub;
  bool _left = false;

  DocumentReference<Map<String, dynamic>> get _roomRef =>
      _firestore.collection('callRooms').doc(conversationId);

  CollectionReference<Map<String, dynamic>> get _signals =>
      _roomRef.collection('signals');

  MediaStream? get localStream => _localStream;
  Map<String, MediaStream> get remoteStreams =>
      Map.unmodifiable(_remoteStreams);

  /// Join the room (creating it if I am the first in). Returns the
  /// participant list after joining.
  Future<List<String>> join() async {
    _localStream = await navigator.mediaDevices.getUserMedia(
      <String, dynamic>{'audio': true, 'video': false},
    );
    if (_left) {
      await _disposeLocalStream();
      return const [];
    }

    // Drop stale signals from a previous (possibly crashed) session.
    await _deleteSignalsWhere('from', myUid);
    await _deleteSignalsWhere('to', myUid);

    final snapshot = await _roomRef.get();
    List<String> existing = const [];
    if (!snapshot.exists) {
      await _roomRef.set(<String, dynamic>{
        'conversationId': conversationId,
        'hostId': myUid,
        'status': 'active',
        'participants': [myUid],
        'createdAt': FieldValue.serverTimestamp(),
      });
    } else {
      final data = snapshot.data()!;
      existing = ((data['participants'] as List<dynamic>?) ?? const [])
          .map((e) => e as String)
          .where((uid) => uid != myUid)
          .toList();
      await _roomRef.update(<String, dynamic>{
        'status': 'active',
        'participants': FieldValue.arrayUnion([myUid]),
      });
    }

    _listenToRoom();
    _listenToSignals();

    // Newcomer initiates: offer to everyone already present.
    for (final uid in existing) {
      await _createPeer(uid, initiator: true);
    }
    return [myUid, ...existing];
  }

  void _listenToRoom() {
    _roomSub = _roomRef.snapshots().listen((snapshot) {
      final data = snapshot.data();
      if (data == null || _left) return;
      final participants =
          ((data['participants'] as List<dynamic>?) ?? const [])
              .map((e) => e as String)
              .toList();
      onParticipantsChanged?.call(participants);
      // Anyone who left loses their peer connection.
      for (final uid in _peers.keys.toList()) {
        if (!participants.contains(uid)) {
          _closePeer(uid);
        }
      }
    });
  }

  void _listenToSignals() {
    _signalSub = _signals
        .where('to', isEqualTo: myUid)
        .snapshots()
        .listen((snapshot) {
      for (final change in snapshot.docChanges) {
        if (change.type != DocumentChangeType.added) continue;
        if (!_processedSignalIds.add(change.doc.id)) continue;
        final data = change.doc.data();
        if (data != null) _handleSignal(data);
      }
    });
  }

  Future<void> _handleSignal(Map<String, dynamic> data) async {
    final from = data['from'] as String?;
    if (from == null || from == myUid || _left) return;
    switch (data['kind'] as String?) {
      case 'offer':
        // Reset any stale peer connection if the remote participant rejoined.
        if (_peers.containsKey(from)) {
          _closePeer(from);
        }
        final pc = await _createPeer(from, initiator: false);
        final description = data['description'] as Map<dynamic, dynamic>?;
        if (description != null) {
          await _setRemoteDescription(pc, from, description);
          final answer = await pc.createAnswer();
          await pc.setLocalDescription(answer);
          await _sendSignal(from, 'answer', <String, dynamic>{
            'type': answer.type,
            'sdp': answer.sdp,
          });
        }
      case 'answer':
        final pc = _peers[from];
        final description = data['description'] as Map<dynamic, dynamic>?;
        if (pc != null &&
            description != null &&
            !_remoteDescriptionSet.contains(from)) {
          await _setRemoteDescription(pc, from, description);
        }
      case 'candidate':
        final raw = data['candidate'] as Map<dynamic, dynamic>?;
        if (raw == null) return;
        final candidate = RTCIceCandidate(
          raw['candidate'] as String?,
          raw['sdpMid'] as String?,
          (raw['sdpMLineIndex'] as num?)?.toInt(),
        );
        final pc = _peers[from];
        if (pc != null && _remoteDescriptionSet.contains(from)) {
          await pc.addCandidate(candidate);
        } else {
          (_pendingCandidates[from] ??= []).add(candidate);
        }
      case 'bye':
        _closePeer(from);
    }
  }

  Future<RTCPeerConnection> _createPeer(
    String uid, {
    required bool initiator,
  }) async {
    final existing = _peers[uid];
    if (existing != null) return existing;

    final pc = await createPeerConnection(AppConstants.iceServers);
    _peers[uid] = pc;

    pc.onIceCandidate = (RTCIceCandidate candidate) {
      _signals.add(<String, dynamic>{
        'from': myUid,
        'to': uid,
        'kind': 'candidate',
        'candidate': candidate.toMap(),
        'createdAt': FieldValue.serverTimestamp(),
      });
    };
    pc.onTrack = (RTCTrackEvent event) {
      if (event.streams.isNotEmpty) {
        _remoteStreams[uid] = event.streams[0];
        onRemoteStreamsChanged?.call(remoteStreams);
      }
    };

    final local = _localStream;
    if (local != null) {
      for (final track in local.getTracks()) {
        await pc.addTrack(track, local);
      }
    }

    if (initiator) {
      final offer = await pc.createOffer();
      await pc.setLocalDescription(offer);
      await _sendSignal(uid, 'offer', <String, dynamic>{
        'type': offer.type,
        'sdp': offer.sdp,
      });
    }
    return pc;
  }

  Future<void> _sendSignal(
    String to,
    String kind,
    Map<String, dynamic> description,
  ) {
    return _signals.add(<String, dynamic>{
      'from': myUid,
      'to': to,
      'kind': kind,
      'description': description,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _setRemoteDescription(
    RTCPeerConnection pc,
    String uid,
    Map<dynamic, dynamic> description,
  ) async {
    await pc.setRemoteDescription(
      RTCSessionDescription(
        description['sdp'] as String?,
        description['type'] as String?,
      ),
    );
    _remoteDescriptionSet.add(uid);
    final pending = _pendingCandidates.remove(uid) ?? const [];
    for (final candidate in pending) {
      await pc.addCandidate(candidate);
    }
  }

  void _closePeer(String uid) {
    _remoteStreams.remove(uid);
    _remoteDescriptionSet.remove(uid);
    _pendingCandidates.remove(uid);
    final pc = _peers.remove(uid);
    if (pc != null) {
      pc.close();
    }
    onRemoteStreamsChanged?.call(remoteStreams);
  }

  void setMicrophoneMuted(bool muted) {
    final tracks = _localStream?.getAudioTracks() ?? const [];
    for (final track in tracks) {
      track.enabled = !muted;
    }
  }

  Future<void> setSpeakerphone(bool on) => Helper.setSpeakerphoneOn(on);

  /// Leave the room: say bye to every peer, remove myself from the
  /// participant list, and end the room if it is now empty.
  Future<void> leave() async {
    if (_left) return;
    _left = true;

    for (final uid in _peers.keys.toList()) {
      try {
        await _signals.add(<String, dynamic>{
          'from': myUid,
          'to': uid,
          'kind': 'bye',
          'createdAt': FieldValue.serverTimestamp(),
        });
      } catch (_) {}
      _closePeer(uid);
    }

    await _roomSub?.cancel();
    await _signalSub?.cancel();
    _roomSub = null;
    _signalSub = null;

    try {
      await _roomRef.update(<String, dynamic>{
        'participants': FieldValue.arrayRemove([myUid]),
      });
      final snapshot = await _roomRef.get();
      final remaining =
          ((snapshot.data()?['participants'] as List<dynamic>?) ?? const [])
              .length;
      if (remaining == 0) {
        await _roomRef.update(<String, dynamic>{'status': 'ended'});
      }
    } catch (_) {
      // Room doc may not exist if join failed midway.
    }
    await _deleteSignalsWhere('from', myUid);
    await _disposeLocalStream();
  }

  Future<void> _disposeLocalStream() async {
    final stream = _localStream;
    if (stream != null) {
      for (final track in stream.getTracks()) {
        await track.stop();
      }
      await stream.dispose();
      _localStream = null;
    }
  }

  Future<void> _deleteSignalsWhere(String field, String uid) async {
    try {
      final snapshot = await _signals.where(field, isEqualTo: uid).get();
      if (snapshot.docs.isEmpty) return;
      final batch = _firestore.batch();
      for (final doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    } catch (_) {
      // Best effort cleanup only.
    }
  }
}
