import 'package:cloud_firestore/cloud_firestore.dart';

/// A user's public profile, stored in `users/{uid}`.
///
/// Written at registration; [isOnline]/[lastSeen] are updated by the
/// presence observer while the app runs. [nameLower]/[emailLower] are
/// denormalized lowercase copies used for prefix search in the directory.
class UserProfile {
  final String uid;
  final String name;
  final String email;
  final String? photoUrl;
  final bool isOnline;
  final DateTime? lastSeen;
  final DateTime createdAt;

  const UserProfile({
    required this.uid,
    required this.name,
    required this.email,
    this.photoUrl,
    this.isOnline = false,
    this.lastSeen,
    required this.createdAt,
  });

  factory UserProfile.fromMap(String uid, Map<String, dynamic> map) {
    return UserProfile(
      uid: uid,
      name: (map['name'] as String?) ?? '',
      email: (map['email'] as String?) ?? '',
      photoUrl: map['photoUrl'] as String?,
      isOnline: (map['isOnline'] as bool?) ?? false,
      lastSeen: (map['lastSeen'] as Timestamp?)?.toDate(),
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'name': name,
        'nameLower': name.toLowerCase(),
        'email': email,
        'emailLower': email.toLowerCase(),
        'photoUrl': photoUrl,
        'isOnline': isOnline,
        'lastSeen': lastSeen == null ? null : Timestamp.fromDate(lastSeen!),
        'createdAt': Timestamp.fromDate(createdAt),
      };

  UserProfile copyWith({
    String? name,
    String? email,
    String? photoUrl,
    bool? isOnline,
    DateTime? lastSeen,
    DateTime? createdAt,
  }) {
    return UserProfile(
      uid: uid,
      name: name ?? this.name,
      email: email ?? this.email,
      photoUrl: photoUrl ?? this.photoUrl,
      isOnline: isOnline ?? this.isOnline,
      lastSeen: lastSeen ?? this.lastSeen,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is UserProfile &&
      other.uid == uid &&
      other.name == name &&
      other.email == email &&
      other.photoUrl == photoUrl &&
      other.isOnline == isOnline &&
      other.lastSeen == lastSeen &&
      other.createdAt == createdAt;

  @override
  int get hashCode =>
      Object.hash(uid, name, email, photoUrl, isOnline, lastSeen, createdAt);
}
