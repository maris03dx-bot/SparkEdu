import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/od_request_model.dart';
import 'timetable_service.dart';

class ODService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  String get _uid {
    final user = _auth.currentUser;

    if (user == null) {
      throw StateError('Please sign in again.');
    }

    return user.uid;
  }

  String dateKey(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');

    return '${date.year}-$month-$day';
  }

  Future<Map<String, dynamic>> getStudentProfile() async {
    final uid = _uid;

    final trusted = await _db
        .collection('security_profiles')
        .doc(uid)
        .get(const GetOptions(source: Source.server));

    final security = trusted.data();

    if (security == null ||
        security['uid'] != uid ||
        security['role'] != 'Student') {
      throw StateError('Student authorization required.');
    }

    final trustedClass = security['className']?.toString().trim() ?? '';

    if (trustedClass.isEmpty) {
      throw StateError('Verified class membership is missing.');
    }

    final profiles = await _db
        .collection('users')
        .where('uid', isEqualTo: uid)
        .limit(2)
        .get(const GetOptions(source: Source.server));

    if (profiles.docs.length != 1) {
      throw StateError('Student profile unavailable.');
    }

    final profile = profiles.docs.single.data();

    if (profile['className'] != trustedClass) {
      throw StateError('Student class information does not match.');
    }

    final classDoc = await _db
        .collection('classes')
        .doc(trustedClass)
        .get(const GetOptions(source: Source.server));

    final classData = classDoc.data();

    final mentorUid = classData?['mentorUid']?.toString().trim() ?? '';

    if (mentorUid.isEmpty) {
      throw StateError('No assigned Mentor found.');
    }

    if (_uid != uid) {
      throw StateError('Account changed.');
    }

    return {
      ...profile,
      'studentUid': uid,
      'className': trustedClass,
      'mentorUid': mentorUid,
    };
  }

  Future<void> submitRequest({
    required DateTime date,
    required List<int> periods,
    required String reason,
  }) async {
    final uid = _uid;
    final cleanReason = reason.trim();
    final selected = periods.toSet().toList()..sort();

    if (cleanReason.length < 5 || cleanReason.length > 1000) {
      throw StateError('Enter a valid OD reason.');
    }

    if (selected.isEmpty ||
        selected.length > 10 ||
        selected.any((p) => p < 1 || p > 10)) {
      throw StateError('Select valid academic hours.');
    }

    final profile = await getStudentProfile();
    final className = profile['className'] as String;

    final timetable = await TimetableService().getTimetable(className);

    if (timetable == null) {
      throw StateError('Class timetable is not published.');
    }

    final validPeriods = timetable.periods
        .where((p) => p.weekday == date.weekday)
        .map((p) => p.periodNumber)
        .toSet();

    if (selected.any((p) => !validPeriods.contains(p))) {
      throw StateError('Selected hours are not scheduled.');
    }

    final studentName = profile['name']?.toString().trim() ?? '';

    final registerNo = profile['registerNo']?.toString().trim() ?? '';

    if (studentName.isEmpty || registerNo.isEmpty) {
      throw StateError('Student profile is incomplete.');
    }

    final key = dateKey(date);

    // One OD application per student per date.
    final ref = _db.collection('od_requests').doc('${uid}_$key');

    await _db.runTransaction((transaction) async {
      final existing = await transaction.get(ref);

      if (existing.exists) {
        throw StateError('An OD request already exists for this date.');
      }

      if (_uid != uid) {
        throw StateError('Account changed.');
      }

      transaction.set(ref, {
        'studentUid': uid,
        'studentName': studentName,
        'registerNo': registerNo,
        'className': className,
        'mentorUid': profile['mentorUid'],
        'reason': cleanReason,
        'date': key,
        'periods': selected,
        'timetableRevision': timetable.revision,
        'mentorStatus': 'Pending',
        'deanStatus': 'Pending',
        'status': 'Pending Mentor Approval',
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Stream<List<ODRequest>> watchMyRequests() {
    final uid = _uid;

    return _db
        .collection('od_requests')
        .where('studentUid', isEqualTo: uid)
        .snapshots()
        .map((snapshot) {
          if (_uid != uid) {
            throw StateError('Account changed.');
          }

          final requests = snapshot.docs.map(ODRequest.fromDocument).toList();

          requests.sort((a, b) => b.date.compareTo(a.date));

          return requests;
        });
  }
}
