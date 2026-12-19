import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Address and token for one voice room.
class RoomAccess {
  RoomAccess(this.url, this.token);

  final String url;
  final String token;
}

/// All the talking to Firebase lives here, so the screens stay simple.
class Backend {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;

  static String get uid => _auth.currentUser!.uid;

  static final RegExp usernameRule = RegExp(r'^[a-z0-9_]{3,20}$');

  /// One connection document per pair of people.
  static String pairId(String a, String b) {
    final list = <String>[a, b]..sort();
    return list.join('_');
  }

  static DocumentReference<Map<String, dynamic>> profileRef(String id) =>
      _db.collection('users').doc(id);

  static Stream<DocumentSnapshot<Map<String, dynamic>>> myProfile() =>
      profileRef(uid).snapshots();

  static Stream<QuerySnapshot<Map<String, dynamic>>> myConnections() => _db
      .collection('connections')
      .where('members', arrayContains: uid)
      .snapshots();

  /// Saves the display name and reserves the username. Returns a message
  /// when something is wrong, or null on success.
  static Future<String?> createProfile(String name, String rawUsername) async {
    final username = rawUsername.trim().toLowerCase();
    final display = name.trim();
    if (display.isEmpty) return 'Please enter your name.';
    if (!usernameRule.hasMatch(username)) {
      return 'Username: 3 to 20 letters, numbers or underscore.';
    }
    final nameRef = _db.collection('usernames').doc(username);
    try {
      await _db.runTransaction((tx) async {
        final existing = await tx.get(nameRef);
        if (existing.exists) throw StateError('taken');
        tx.set(nameRef, <String, dynamic>{'uid': uid, 'displayName': display});
        tx.set(profileRef(uid), <String, dynamic>{
          'username': username,
          'displayName': display,
          'createdAt': FieldValue.serverTimestamp(),
        });
      });
      return null;
    } on StateError {
      return 'That username is taken. Try another one.';
    } catch (e) {
      return 'Could not save: $e';
    }
  }

  /// Sends a connection request to a username. Returns a message or null.
  static Future<String?> sendRequest(String rawUsername) async {
    final username = rawUsername.trim().toLowerCase().replaceAll('@', '');
    if (username.isEmpty) return 'Enter their username.';
    try {
      final found = await _db.collection('usernames').doc(username).get();
      if (!found.exists) return 'No one has the username "$username".';
      final otherUid = found.data()!['uid'] as String;
      if (otherUid == uid) return 'That is your own username.';

      final me = await profileRef(uid).get();
      final myName = (me.data()?['displayName'] as String?) ?? 'Me';
      final myUser = (me.data()?['username'] as String?) ?? '';
      final otherName = (found.data()!['displayName'] as String?) ?? username;

      final ref = _db.collection('connections').doc(pairId(uid, otherUid));
      final existing = await ref.get();
      if (existing.exists) {
        return existing.data()!['status'] == 'accepted'
            ? 'You are already connected.'
            : 'A request is already waiting.';
      }
      await ref.set(<String, dynamic>{
        'members': <String>[uid, otherUid],
        'status': 'pending',
        'requestedBy': uid,
        'names': <String, String>{uid: myName, otherUid: otherName},
        'usernames': <String, String>{uid: myUser, otherUid: username},
        'createdAt': FieldValue.serverTimestamp(),
      });
      return null;
    } on FirebaseException catch (e) {
      return 'Could not send the request (${e.code}).';
    } catch (e) {
      return 'Could not send the request: $e';
    }
  }

  static Future<void> accept(String connectionId) => _db
      .collection('connections')
      .doc(connectionId)
      .update(<String, dynamic>{'status': 'accepted'});

  /// Declines, cancels or removes a connection.
  static Future<void> remove(String connectionId) =>
      _db.collection('connections').doc(connectionId).delete();

  /// Asks the server for a voice-room token for an accepted connection.
  static Future<RoomAccess> roomAccess(String connectionId) async {
    final callable = FirebaseFunctions.instanceFor(region: 'asia-south1')
        .httpsCallable(
      'getRoomToken',
      options: HttpsCallableOptions(timeout: const Duration(seconds: 30)),
    );
    FirebaseFunctionsException? last;
    // The server may need a moment to wake up, so try a few times.
    for (var attempt = 1; attempt <= 3; attempt++) {
      try {
        final result = await callable
            .call<Map<Object?, Object?>>(<String, dynamic>{
          'connectionId': connectionId,
        });
        final data = result.data;
        return RoomAccess(data['url'] as String, data['token'] as String);
      } on FirebaseFunctionsException catch (e) {
        last = e;
        if (e.code != 'unavailable' && e.code != 'deadline-exceeded') break;
        await Future<void>.delayed(Duration(seconds: attempt * 2));
      }
    }
    throw Exception(
      'Server said ${last?.code}: ${last?.message} ${last?.details ?? ''}',
    );
  }

  /// Saves this phone's notification address so friends can ring it.
  static Future<void> saveToken(String token) => _db
      .collection('devices')
      .doc(uid)
      .set(<String, dynamic>{
        'tokens': FieldValue.arrayUnion(<String>[token]),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

  /// Rings or nudges the other person. kind: call, nudge, cancel or decline.
  /// Returns {'sent': n, 'reason': text}.
  static Future<Map<String, dynamic>> ring(
    String connectionId,
    String kind,
  ) async {
    try {
      final result = await FirebaseFunctions.instanceFor(region: 'asia-south1')
          .httpsCallable('ring')
          .call<Map<Object?, Object?>>(<String, dynamic>{
        'connectionId': connectionId,
        'kind': kind,
      });
      return <String, dynamic>{
        'sent': result.data['sent'] ?? 0,
        'reason': result.data['reason'] ?? '',
      };
    } catch (e) {
      return <String, dynamic>{'sent': 0, 'reason': 'error: $e'};
    }
  }

  // ---------------------------------------------------------------- circles

  /// Room id for a circle. Two-person rooms use the connection id instead.
  static String circleRoomId(String circleDocId) => 'c_$circleDocId';
  static bool isCircleRoom(String roomId) => roomId.startsWith('c_');

  static Stream<QuerySnapshot<Map<String, dynamic>>> myCircles() => _db
      .collection('circles')
      .where('members', arrayContains: uid)
      .snapshots();

  /// Creates a circle from people you are connected with. Returns an error
  /// message, or null on success.
  static Future<String?> createCircle(String name, List<String> memberUids) async {
    try {
      await FirebaseFunctions.instanceFor(region: 'asia-south1')
          .httpsCallable('createCircle')
          .call<Map<Object?, Object?>>(<String, dynamic>{
        'name': name,
        'members': memberUids,
      });
      return null;
    } on FirebaseFunctionsException catch (e) {
      return e.message ?? 'Could not create the circle (${e.code}).';
    } catch (e) {
      return 'Could not create the circle: $e';
    }
  }

  /// Leaves a circle. The last person to leave deletes it.
  static Future<void> leaveCircle(String circleDocId, List<String> members) async {
    final ref = _db.collection('circles').doc(circleDocId);
    if (members.length <= 1) {
      await ref.delete();
    } else {
      await ref.update(<String, dynamic>{
        'members': FieldValue.arrayRemove(<String>[uid]),
      });
    }
  }

  static Future<void> signOut() => _auth.signOut();
}
