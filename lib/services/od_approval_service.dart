import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/od_request_model.dart';

class ODApprovalService {
  final _db = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  String get uid {
    final user = _auth.currentUser;

    if (user == null) {
      throw StateError('Please sign in again.');
    }

    return user.uid;
  }

  Future<String> trustedRole() async {
    final currentUid = uid;

    final doc = await _db
        .collection('security_profiles')
        .doc(currentUid)
        .get(const GetOptions(source: Source.server));

    final data = doc.data();

    if (uid != currentUid || data?['uid'] != currentUid) {
      throw StateError('Authorization denied.');
    }

    final role = data?['role'];

    if (role != 'Mentor' && role != 'Associate Dean') {
      throw StateError('Approval permission denied.');
    }

    return role as String;
  }

  Stream<List<ODRequest>> watchRequests() async* {
    final currentUid = uid;
    if (_auth.currentUser?.uid != currentUid) {
      return;
    }
    try {
      final role = await trustedRole();
      if (_auth.currentUser?.uid != currentUid) {
        return;
      }

      Query<Map<String, dynamic>> query = _db.collection('od_requests');

      if (role == 'Mentor') {
        query = query.where('mentorUid', isEqualTo: currentUid);
      } else {
        query = query.where('mentorStatus', isEqualTo: 'Approved');
      }

      await for (final snapshot in query.snapshots()) {
        if (_auth.currentUser?.uid != currentUid) {
          return;
        }

        final requests = snapshot.docs.map(ODRequest.fromDocument).toList();

        requests.sort((a, b) => b.date.compareTo(a.date));

        yield requests;
      }
    } catch (_) {
      if (_auth.currentUser?.uid != currentUid) {
        return;
      }
      rethrow;
    }
  }

  Future<void> decide({
    required String requestId,
    required bool approve,
    String? expectedClass,
    String? expectedDate,
  }) async {
    final currentUid = uid;
    final role = await trustedRole();

    final ref = _db.collection('od_requests').doc(requestId);

    await _db.runTransaction((transaction) async {
      final doc = await transaction.get(ref);
      final data = doc.data();

      if (data == null) {
        throw StateError('OD request no longer exists.');
      }

      final className = data['className'] as String;

      if ((expectedClass != null && className != expectedClass) ||
          (expectedDate != null && data['date'] != expectedDate)) {
        throw StateError('Request is outside the selected group.');
      }

      final classDoc = await transaction.get(
        _db.collection('classes').doc(className),
      );

      final roleDoc = await transaction.get(
        _db.collection('security_profiles').doc(currentUid),
      );

      if (uid != currentUid ||
          roleDoc.data()?['uid'] != currentUid ||
          roleDoc.data()?['role'] != role ||
          !classDoc.exists) {
        throw StateError('Approval authorization denied.');
      }

      if (role == 'Mentor') {
        if (classDoc.data()?['mentorUid'] != currentUid ||
            data['mentorUid'] != currentUid ||
            data['mentorStatus'] != 'Pending' ||
            data['deanStatus'] != 'Pending') {
          throw StateError('Request is not eligible for Mentor approval.');
        }

        transaction.update(ref, {
          'mentorStatus': approve ? 'Approved' : 'Rejected',
          'mentorDecisionBy': currentUid,
          'mentorDecisionAt': FieldValue.serverTimestamp(),
          'status': approve ? 'Pending Dean Approval' : 'Rejected by Mentor',
        });
      } else {
        if (data['mentorStatus'] != 'Approved' ||
            data['deanStatus'] != 'Pending') {
          throw StateError('Request is not eligible for Dean approval.');
        }

        transaction.update(ref, {
          'deanStatus': approve ? 'Approved' : 'Rejected',
          'deanDecisionBy': currentUid,
          'deanDecisionAt': FieldValue.serverTimestamp(),
          'status': approve ? 'Approved' : 'Rejected by Dean',
        });
      }
    });
  }

  Future<Map<String, int>> approveClass({
    required String className,
    required String date,
  }) async {
    if (await trustedRole() != 'Associate Dean') {
      throw StateError('Only the Associate Dean can approve a class.');
    }

    final currentUid = uid;

    final snapshot = await _db
        .collection('od_requests')
        .where('mentorStatus', isEqualTo: 'Approved')
        .get(const GetOptions(source: Source.server));

    final eligible = snapshot.docs.where((doc) {
      final data = doc.data();

      return data['className'] == className &&
          data['date'] == date &&
          data['deanStatus'] == 'Pending';
    });

    int approved = 0;
    int failed = 0;

    for (final doc in eligible) {
      if (uid != currentUid) {
        throw StateError('Account changed.');
      }

      try {
        await decide(
          requestId: doc.id,
          approve: true,
          expectedClass: className,
          expectedDate: date,
        );

        approved++;
      } catch (_) {
        failed++;
      }
    }

    return {'approved': approved, 'failed': failed};
  }
}
