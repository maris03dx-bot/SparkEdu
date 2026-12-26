import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class PerformanceSource<T> {
  final T? data;
  final String? error;
  const PerformanceSource(this.data, [this.error]);
}

class AttendanceTotals {
  final int present, late, absent, leave;
  const AttendanceTotals({
    this.present = 0,
    this.late = 0,
    this.absent = 0,
    this.leave = 0,
  });
  int get total => present + late + absent + leave;
  double? get rate => total == 0 ? null : (present + late) / total;
  AttendanceTotals add(String status) => AttendanceTotals(
    present: present + (status == 'present' ? 1 : 0),
    late: late + (status == 'late' ? 1 : 0),
    absent: absent + (status == 'absent' ? 1 : 0),
    leave: leave + (status == 'leave' ? 1 : 0),
  );
}

class AttendanceAnalysis {
  AttendanceTotals overall = const AttendanceTotals();
  final subjects = <String, AttendanceTotals>{};
  final months = <String, AttendanceTotals>{};
  int ignored = 0;
  int undated = 0;
}

class AssignmentActivity {
  final String title, subject;
  final DateTime? due;
  final bool? submitted;
  final DateTime asOf;
  const AssignmentActivity(
    this.title,
    this.subject,
    this.due,
    this.submitted,
    this.asOf,
  );
  String get status {
    if (submitted == null) return 'Unknown';
    if (submitted!) return 'Submitted';
    if (due == null) return 'No deadline';
    return due!.isBefore(asOf) ? 'Overdue' : 'Pending';
  }
}

class AssignmentAnalysis {
  final List<AssignmentActivity> items;
  final bool submissionsAvailable;
  const AssignmentAnalysis(this.items, this.submissionsAvailable);
  int count(String status) =>
      items.where((item) => item.status == status).length;
}

class PerformanceSnapshot {
  final String uid;
  final DateTime loadedAt;
  final PerformanceSource<AttendanceAnalysis> attendance;
  final PerformanceSource<AssignmentAnalysis> assignments;
  final PerformanceSource<Map<String, int>> doubts;
  const PerformanceSnapshot(
    this.uid,
    this.loadedAt,
    this.attendance,
    this.assignments,
    this.doubts,
  );
}

class PerformanceAnalysisService {
  static final _db = FirebaseFirestore.instance;
  static String _text(dynamic value) => value?.toString().trim() ?? '';
  static String _subject(Map<String, dynamic> data) {
    for (final key in ['subjectName', 'subject', 'subjectCode']) {
      final text = _text(data[key]);
      if (text.isNotEmpty) return text;
    }
    return 'Unspecified subject';
  }

  static DateTime? _date(dynamic value) {
    if (value is Timestamp) return value.toDate().toLocal();
    if (value is DateTime) return value.toLocal();
    if (value is String) return DateTime.tryParse(value)?.toLocal();
    return null;
  }

  static Future<QuerySnapshot<Map<String, dynamic>>> _get(
    Query<Map<String, dynamic>> query,
  ) => query
      .get(const GetOptions(source: Source.server))
      .timeout(const Duration(seconds: 25));

  static Future<PerformanceSource<T>> _read<T>(
    Future<T> Function() work,
  ) async {
    try {
      return PerformanceSource<T>(await work());
    } on FirebaseException catch (e) {
      return PerformanceSource<T>(
        null,
        e.code == 'permission-denied'
            ? 'Access not permitted by current database rules.'
            : 'Records could not be loaded. Refresh to retry.',
      );
    } catch (_) {
      return PerformanceSource<T>(
        null,
        'Records unavailable. Refresh to retry.',
      );
    }
  }

  static Future<PerformanceSnapshot> load() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw StateError('Sign in first.');
    final profiles = await _get(
      _db.collection('users').where('uid', isEqualTo: uid).limit(2),
    );
    if (profiles.docs.length != 1) {
      throw StateError('Student profile unavailable or ambiguous.');
    }
    final profile = profiles.docs.single.data();
    if (_text(profile['role']).toLowerCase() != 'student') {
      throw StateError('Student account required.');
    }
    final attendance = _read(() => _attendance(uid));
    final assignments = _read(() => _assignments(uid, profile));
    final doubts = _read(() => _doubts(uid));
    final result = PerformanceSnapshot(
      uid,
      DateTime.now(),
      await attendance,
      await assignments,
      await doubts,
    );
    if (FirebaseAuth.instance.currentUser?.uid != uid) {
      throw StateError('Account changed.');
    }
    return result;
  }

  static Future<AttendanceAnalysis> _attendance(String uid) async {
    final records = await _get(
      _db.collection('attendance').where('studentUid', isEqualTo: uid),
    );
    final result = AttendanceAnalysis();
    final seen = <String>{};
    for (final doc in records.docs) {
      final data = doc.data();
      final session = _text(data['sessionId']);
      final status = _text(data['status']).toLowerCase();
      if (_text(data['studentUid']) != uid ||
          !['present', 'late', 'absent', 'leave'].contains(status) ||
          (session.isNotEmpty && !seen.add(session))) {
        result.ignored++;
        continue;
      }
      result.overall = result.overall.add(status);
      final subject = _subject(data);
      result.subjects[subject] =
          (result.subjects[subject] ?? const AttendanceTotals()).add(status);
      final date = _date(data['date']) ?? _date(data['markedAt']);
      if (date == null) {
        result.undated++;
      } else {
        final month = '${date.year}-${date.month.toString().padLeft(2, '0')}';
        result.months[month] =
            (result.months[month] ?? const AttendanceTotals()).add(status);
      }
    }
    return result;
  }

  static Future<AssignmentAnalysis> _assignments(
    String uid,
    Map<String, dynamic> profile,
  ) async {
    final className = _text(profile['className']);
    final department = _text(profile['department']);
    final year = _text(profile['year']);
    final section = _text(profile['section']);
    final docs = <String, Map<String, dynamic>>{};
    final collection = _db.collection('assignments');
    if (className.isEmpty &&
        (department.isEmpty || year.isEmpty || section.isEmpty)) {
      throw StateError('Class scope unavailable.');
    }
    if (className.isNotEmpty) {
      final result = await _get(
        collection.where('className', isEqualTo: profile['className']),
      );
      for (final doc in result.docs) {
        docs[doc.id] = doc.data();
      }
    }
    if (department.isNotEmpty && year.isNotEmpty && section.isNotEmpty) {
      final result = await _get(
        collection
            .where('department', isEqualTo: profile['department'])
            .where('year', isEqualTo: profile['year'])
            .where('section', isEqualTo: profile['section']),
      );
      for (final doc in result.docs) {
        final target = _text(doc.data()['className']);
        if (target.isEmpty || target == className) docs[doc.id] = doc.data();
      }
    }
    final submissions = await _read(
      () => _get(
        _db
            .collection('assignment_submissions')
            .where('studentUid', isEqualTo: uid),
      ),
    );
    final submitted = <String>{};
    for (final doc
        in submissions.data?.docs ??
            <QueryDocumentSnapshot<Map<String, dynamic>>>[]) {
      if (_text(doc.data()['studentUid']) == uid) {
        submitted.add(_text(doc.data()['assignmentId']));
      }
    }
    final asOf = DateTime.now();
    final items = docs.entries.map((entry) {
      final data = entry.value;
      final title = _text(data['title']);
      return AssignmentActivity(
        title.isEmpty ? 'Assignment' : title,
        _subject(data),
        _date(data['dueDate']) ??
            _date(data['deadline']) ??
            _date(data['dueAt']),
        submissions.data == null ? null : submitted.contains(entry.key),
        asOf,
      );
    }).toList();
    items.sort(
      (a, b) => (a.due ?? DateTime(9999)).compareTo(b.due ?? DateTime(9999)),
    );
    return AssignmentAnalysis(items, submissions.data != null);
  }

  static Future<Map<String, int>> _doubts(String uid) async {
    final records = await _get(
      _db.collection('spark_ai_doubts').where('studentUid', isEqualTo: uid),
    );
    final counts = <String, int>{};
    for (final doc in records.docs) {
      if (_text(doc.data()['studentUid']) != uid) continue;
      final subject = _subject(doc.data());
      counts[subject] = (counts[subject] ?? 0) + 1;
    }
    return counts;
  }
}
