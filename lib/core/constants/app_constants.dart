/// App-wide constants.
class AppConstants {
  AppConstants._();

  static const String appName = 'Chirkut';

  /// Maximum number of participants in a group audio call. The call uses a
  /// peer-to-peer mesh (one connection per pair), so beyond ~6 people the
  /// bandwidth and CPU cost per phone grows too fast to be practical.
  static const int maxGroupCallParticipants = 6;

  /// How many messages the chat screen loads per conversation.
  static const int messagePageSize = 200;

  /// Google's public STUN servers. There is deliberately no TURN server:
  /// calls are free (peer-to-peer media), but a small number of strict /
  /// symmetric NATs will not be able to connect without TURN.
  static const Map<String, dynamic> iceServers = <String, dynamic>{
    'iceServers': <Map<String, String>>[
      <String, String>{'urls': 'stun:stun.l.google.com:19302'},
      <String, String>{'urls': 'stun:stun1.l.google.com:19302'},
      <String, String>{'urls': 'stun:stun2.l.google.com:19302'},
    ],
    'sdpSemantics': 'unified-plan',
  };
}
