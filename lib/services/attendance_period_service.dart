import 'package:cloud_firestore/cloud_firestore.dart';

class AttendancePeriodService {
  static Future<Map<String, dynamic>> loadPeriod(String sessionId) async {
    if (sessionId.trim().isEmpty) {
      throw StateError('Attendance session is missing.');
    }

    final snapshot = await FirebaseFirestore.instance
        .collection('attendance_sessions')
        .doc(sessionId)
        .get(const GetOptions(source: Source.server));

    final data = snapshot.data();

    if (data == null) {
      throw StateError('Attendance session not found.');
    }

    // Historical sessions must not receive guessed hours.
    if (data['timetableVerified'] != true) {
      return <String, dynamic>{};
    }

    final period = data['periodNumber'];
    final subjectId = data['subjectId'];
    final start = data['periodStartMinute'];
    final end = data['periodEndMinute'];

    if (period is! int ||
        period < 1 ||
        period > 10 ||
        subjectId is! String ||
        subjectId.trim().isEmpty ||
        start is! int ||
        end is! int ||
        start < 0 ||
        end > 1440 ||
        start >= end) {
      throw StateError('Invalid academic period information.');
    }

    return <String, dynamic>{
      'periodNumber': period,
      'subjectId': subjectId,
      'periodStartMinute': start,
      'periodEndMinute': end,
      'timetableVerified': true,
    };
  }
}
