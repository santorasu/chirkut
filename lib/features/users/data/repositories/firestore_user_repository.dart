import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/entities/user_profile.dart';
import '../../domain/repositories/user_repository.dart';

class FirestoreUserRepository implements UserRepository {
  final FirebaseFirestore _firestore;

  FirestoreUserRepository(this._firestore);

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');

  @override
  Stream<UserProfile?> watchUser(String uid) {
    return _users.doc(uid).snapshots().map((doc) {
      final data = doc.data();
      return data == null ? null : UserProfile.fromMap(doc.id, data);
    });
  }

  @override
  Future<UserProfile?> getUser(String uid) async {
    final doc = await _users.doc(uid).get();
    final data = doc.data();
    return data == null ? null : UserProfile.fromMap(doc.id, data);
  }

  @override
  Stream<List<UserProfile>> watchAllUsers({required String excludeUid}) {
    return _users.orderBy('nameLower').snapshots().map(
          (snapshot) => snapshot.docs
              .map((doc) => UserProfile.fromMap(doc.id, doc.data()))
              .where((profile) => profile.uid != excludeUid)
              .toList(),
        );
  }

  @override
  Future<List<UserProfile>> searchUsers(
    String query, {
    required String excludeUid,
  }) async {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      final snapshot = await _users.orderBy('nameLower').get();
      return snapshot.docs
          .map((doc) => UserProfile.fromMap(doc.id, doc.data()))
          .where((profile) => profile.uid != excludeUid)
          .toList();
    }
    // Firestore has no full-text search; do a prefix range query on the
    // lowercase name and email fields and merge the two result sets.
    Future<List<UserProfile>> byField(String field) async {
      final snapshot = await _users
          .where(field, isGreaterThanOrEqualTo: q)
          .where(field, isLessThan: '$q\uf8ff')
          .get();
      return snapshot.docs
          .map((doc) => UserProfile.fromMap(doc.id, doc.data()))
          .toList();
    }

    final byName = await byField('nameLower');
    final byEmail = await byField('emailLower');
    final merged = <String, UserProfile>{
      for (final p in [...byName, ...byEmail]) p.uid: p,
    };
    final results = merged.values
        .where((profile) => profile.uid != excludeUid)
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return results;
  }

  @override
  Future<void> setPresence(String uid, {required bool online}) {
    return _users.doc(uid).update(<String, dynamic>{
      'isOnline': online,
      if (!online) 'lastSeen': FieldValue.serverTimestamp(),
    });
  }
}
