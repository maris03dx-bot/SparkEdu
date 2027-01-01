import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ODAttendanceService {
  final _db = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  String get uid {
    final user = _auth.currentUser;

    if (user == null) {
      throw StateError('Please sign in again.');
    }

    return user.uid;
  }

  Future<Map<String, int>> correctAttendance(String requestId) async {
    final mentorUid = uid;

    final roleRef = _db.collection('security_profiles').doc(mentorUid);

    final roleDoc = await roleRef.get(const GetOptions(source: Source.server));

    if (roleDoc.data()?['uid'] != mentorUid ||
        roleDoc.data()?['role'] != 'Mentor') {
      throw StateError('Only the Mentor can correct OD attendance.');
    }

    final requestRef = _db.collection('od_requests').doc(requestId);

    final requestDoc = await requestRef.get(
      const GetOptions(source: Source.server),
    );

    final request = requestDoc.data();

    if (request == null ||
        request['mentorUid'] != mentorUid ||
        request['mentorStatus'] != 'Approved' ||
        request['deanStatus'] != 'Approved') {
      throw StateError('Fully approved OD request required.');
    }

    final studentUid = request['studentUid'] as String;
    final className = request['className'] as String;
    final date = request['date'] as String;

    final periods = List<int>.from(request['periods'] as List).toSet();

    final classRef = _db.collection('classes').doc(className);

    final classDoc = await classRef.get(
      const GetOptions(source: Source.server),
    );

    if (classDoc.data()?['mentorUid'] != mentorUid) {
      throw StateError('This class is not assigned to you.');
    }

    final records = await _db
        .collection('attendance')
        .where('studentUid', isEqualTo: studentUid)
        .get(const GetOptions(source: Source.server));

    final matching = records.docs.where((doc) {
      final data = doc.data();

      return data['studentUid'] == studentUid &&
          data['className'] == className &&
          data['date'] == date &&
          data['timetableVerified'] == true &&
          periods.contains(data['periodNumber']);
    }).toList();

    // Refuse ambiguous duplicate academic-hour records.
    final counts = <int, int>{};

    for (final doc in matching) {
      final period = doc.data()['periodNumber'] as int;
      counts[period] = (counts[period] ?? 0) + 1;
    }

    int corrected = 0;
    int skipped = 0;
    int failed = 0;

    for (final doc in matching) {
      if (uid != mentorUid) {
        throw StateError('Account changed.');
      }

      final period = doc.data()['periodNumber'] as int;

      if (counts[period] != 1) {
        skipped++;
        continue;
      }

      try {
        final changed = await _db.runTransaction<bool>((transaction) async {
          final currentRole = await transaction.get(roleRef);
          final currentClass = await transaction.get(classRef);
          final currentRequest = await transaction.get(requestRef);

          final attendance = await transaction.get(doc.reference);

          final od = currentRequest.data();
          final data = attendance.data();

          if (uid != mentorUid ||
              currentRole.data()?['uid'] != mentorUid ||
              currentRole.data()?['role'] != 'Mentor' ||
              currentClass.data()?['mentorUid'] != mentorUid ||
              od == null ||
              od['mentorUid'] != mentorUid ||
              od['mentorStatus'] != 'Approved' ||
              od['deanStatus'] != 'Approved' ||
              od['studentUid'] != studentUid ||
              od['className'] != className ||
              od['date'] != date ||
              data == null) {
            throw StateError('Correction authorization denied.');
          }

          final approvedPeriods = List<int>.from(od['periods'] as List);

          if (data['studentUid'] != studentUid ||
              data['className'] != className ||
              data['date'] != date ||
              data['timetableVerified'] != true ||
              data['periodNumber'] != period ||
              !approvedPeriods.contains(period) ||
              data['status'] != 'Absent' ||
              data['odCorrected'] == true) {
            return false;
          }

          final sessionId = data['sessionId']?.toString().trim() ?? '';

          if (sessionId.isEmpty) return false;

          final session = await transaction.get(
            _db.collection('attendance_sessions').doc(sessionId),
          );

          final sessionData = session.data();

          if (sessionData == null ||
              sessionData['active'] != false ||
              sessionData['className'] != className ||
              sessionData['date'] != date ||
              sessionData['timetableVerified'] != true ||
              sessionData['periodNumber'] != period ||
              sessionData['subjectId'] != data['subjectId']) {
            return false;
          }

          transaction.update(doc.reference, {
            'status': 'Present',
            'originalStatus': 'Absent',
            'odCorrected': true,
            'odRequestId': requestId,
            'odCorrectedBy': mentorUid,
            'odCorrectedAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });

          return true;
        });

        if (changed) {
          corrected++;
        } else {
          skipped++;
        }
      } catch (_) {
        failed++;
      }
    }

    return {
      'corrected': corrected,
      'skipped': skipped,
      'failed': failed,
      'missingHours': periods
          .where((period) => !counts.containsKey(period))
          .length,
    };
  }
}
