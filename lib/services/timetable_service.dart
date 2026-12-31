import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/timetable_model.dart';

class TimetableService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  String get _uid {
    final user = _auth.currentUser;

    if (user == null) {
      throw StateError('Please sign in again.');
    }

    return user.uid;
  }

  Future<String> getTrustedRole() async {
    final uid = _uid;

    final doc = await _db
        .collection('security_profiles')
        .doc(uid)
        .get(const GetOptions(source: Source.server));

    final data = doc.data();

    if (_uid != uid || data == null || data['uid'] != uid) {
      throw StateError('Account authorization unavailable.');
    }

    return data['role']?.toString().trim() ?? '';
  }

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  getMentorClasses() async {
    final uid = _uid;

    if (await getTrustedRole() != 'Mentor') {
      throw StateError('Only Mentors can manage timetables.');
    }

    final snapshot = await _db
        .collection('classes')
        .where('mentorUid', isEqualTo: uid)
        .get(const GetOptions(source: Source.server));

    if (_uid != uid) {
      throw StateError('Account changed.');
    }

    final classes = snapshot.docs.toList();

    classes.sort((a, b) => a.id.compareTo(b.id));

    return classes;
  }

  Future<Map<String, dynamic>> getOwnedClass(String className) async {
    final uid = _uid;

    if (await getTrustedRole() != 'Mentor') {
      throw StateError('Mentor authorization required.');
    }

    final doc = await _db
        .collection('classes')
        .doc(className)
        .get(const GetOptions(source: Source.server));

    final data = doc.data();

    if (_uid != uid ||
        data == null ||
        data['mentorUid'] != uid ||
        data['className'] != className) {
      throw StateError('This class is not assigned to you.');
    }

    return data;
  }

  String _field(Map<String, dynamic> data, String key) {
    return data[key]?.toString().trim() ?? '';
  }

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> getClassSubjects(
    String className,
  ) async {
    final uid = _uid;
    final classData = await getOwnedClass(className);

    final department = _field(classData, 'department');
    final year = _field(classData, 'year');
    final section = _field(classData, 'section');

    if (department.isEmpty || year.isEmpty || section.isEmpty) {
      throw StateError('Class information is incomplete.');
    }

    final snapshot = await _db
        .collection('subjects')
        .where('className', isEqualTo: className)
        .get(const GetOptions(source: Source.server));

    if (_uid != uid) {
      throw StateError('Account changed.');
    }

    final subjects = snapshot.docs.where((doc) {
      final data = doc.data();

      return _field(data, 'className') == className &&
          _field(data, 'department') == department &&
          _field(data, 'year') == year &&
          _field(data, 'section') == section &&
          _field(data, 'name').isNotEmpty &&
          _field(data, 'teacherUid').isNotEmpty;
    }).toList();

    subjects.sort(
      (a, b) => _field(a.data(), 'name').compareTo(_field(b.data(), 'name')),
    );

    return subjects;
  }

  Future<ClassTimetable?> getTimetable(String className) async {
    final uid = _uid;

    final doc = await _db
        .collection('timetables')
        .doc(className)
        .get(const GetOptions(source: Source.server));

    if (_uid != uid) {
      throw StateError('Account changed.');
    }

    final data = doc.data();

    if (data == null) return null;

    final timetable = ClassTimetable.fromMap(data);

    if (timetable.className != className) {
      throw StateError('Timetable class mismatch.');
    }

    return timetable;
  }

  Stream<ClassTimetable?> watchTimetable(String className) {
    final uid = _uid;

    return _db.collection('timetables').doc(className).snapshots().map((doc) {
      if (_uid != uid) {
        throw StateError('Account changed.');
      }

      final data = doc.data();

      if (data == null) return null;

      final timetable = ClassTimetable.fromMap(data);

      if (timetable.className != className) {
        throw StateError('Timetable class mismatch.');
      }

      return timetable;
    });
  }

  DateTime collegeTime() {
    return DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
  }

  Future<TimetablePeriod?> getCurrentPeriod(String className) async {
    final timetable = await getTimetable(className);

    return timetable?.currentPeriod(collegeTime());
  }

  Future<TimetablePeriod> verifyTeacherPeriod({
    required String className,
    required String subjectName,
  }) async {
    final uid = _uid;

    if (await getTrustedRole() != 'Subject Teacher') {
      throw StateError('Subject Teacher authorization required.');
    }

    final period = await getCurrentPeriod(className);

    if (_uid != uid) {
      throw StateError('Account changed.');
    }

    if (period == null) {
      throw StateError('No scheduled academic period at the current time.');
    }

    if (period.teacherUid != uid) {
      throw StateError('This period is assigned to another teacher.');
    }

    if (period.subjectName.trim() != subjectName.trim()) {
      throw StateError('Selected subject does not match the timetable.');
    }

    final subject =
        (await _db
                .collection('subjects')
                .doc(period.subjectId)
                .get(const GetOptions(source: Source.server)))
            .data();
    if (_uid != uid ||
        subject == null ||
        subject['className'] != className ||
        subject['teacherUid'] != uid ||
        subject['name'] != period.subjectName) {
      throw StateError(
        'Subject assignment changed. Ask your Mentor to republish the timetable.',
      );
    }
    return period;
  }

  Future<ClassTimetable> publishTimetable({
    required String className,
    required int expectedRevision,
    required List<TimetablePeriod> periods,
  }) async {
    final uid = _uid;

    await getOwnedClass(className);

    final subjects = await getClassSubjects(className);

    final subjectMap = {for (final doc in subjects) doc.id: doc.data()};

    final verified = <TimetablePeriod>[];

    for (final period in periods) {
      final subject = subjectMap[period.subjectId];

      if (subject == null ||
          _field(subject, 'teacherUid') != period.teacherUid) {
        throw StateError(
          'Subject or teacher assignment changed. Reload the class.',
        );
      }

      verified.add(
        TimetablePeriod(
          weekday: period.weekday,
          periodNumber: period.periodNumber,
          startMinute: period.startMinute,
          endMinute: period.endMinute,
          subjectId: period.subjectId,
          subjectName: _field(subject, 'name'),
          subjectCode: _field(subject, 'code'),
          teacherUid: _field(subject, 'teacherUid'),
          teacherName: _field(subject, 'teacher'),
        ),
      );
    }

    final timetable = ClassTimetable(
      className: className,
      revision: expectedRevision + 1,
      periods: verified,
    );

    final ref = _db.collection('timetables').doc(className);

    // SparkEdu publication guard v1
    final guardRef = _db.collection('academic_guards').doc('timetable');
    final guard = await guardRef.get(const GetOptions(source: Source.server));
    final epoch = guard.exists ? guard.data()!['epoch'] as int : 0;
    final all = await _db
        .collection('timetables')
        .get(const GetOptions(source: Source.server));

    for (final doc in all.docs) {
      if (doc.id == className) continue;

      final other = ClassTimetable.fromMap(doc.data());

      for (final a in timetable.periods) {
        for (final b in other.periods) {
          if (a.teacherUid == b.teacherUid &&
              a.weekday == b.weekday &&
              a.startMinute < b.endMinute &&
              b.startMinute < a.endMinute) {
            throw StateError(
              'Teacher conflict: ${a.teacherName} '
              'is scheduled in ${other.className}.',
            );
          }
        }
      }
    }

    if (_uid != uid) {
      throw StateError('Account changed.');
    }

    await _db.runTransaction((transaction) async {
      final classDoc = await transaction.get(
        _db.collection('classes').doc(className),
      );

      final roleDoc = await transaction.get(
        _db.collection('security_profiles').doc(uid),
      );

      final current = await transaction.get(ref);
      final liveGuard = await transaction.get(guardRef);
      final liveEpoch = liveGuard.exists
          ? liveGuard.data()!['epoch'] as int
          : 0;
      if (liveEpoch != epoch) {
        throw StateError(
          'Another timetable was published. Retry publishing to check teacher conflicts again.',
        );
      }

      if (_uid != uid ||
          classDoc.data()?['mentorUid'] != uid ||
          roleDoc.data()?['uid'] != uid ||
          roleDoc.data()?['role'] != 'Mentor') {
        throw StateError('Publishing authorization denied.');
      }

      final revision = current.data()?['revision'] ?? 0;

      if (revision != expectedRevision) {
        throw StateError('Timetable changed. Reload before publishing.');
      }

      for (final subjectId
          in timetable.periods.map((p) => p.subjectId).toSet()) {
        final live = (await transaction.get(
          _db.collection('subjects').doc(subjectId),
        )).data();
        final expected = timetable.periods.firstWhere(
          (p) => p.subjectId == subjectId,
        );
        if (live == null ||
            live['className'] != className ||
            live['teacherUid'] != expected.teacherUid ||
            live['name'] != expected.subjectName ||
            live['code'] != expected.subjectCode ||
            live['department'] != classDoc.data()?['department'] ||
            live['year'] != classDoc.data()?['year'] ||
            live['section'] != classDoc.data()?['section']) {
          throw StateError(
            'Subject assignment changed. Reload before publishing.',
          );
        }
      }
      transaction.set(guardRef, {
        'epoch': epoch + 1,
        'className': className,
        'revision': timetable.revision,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(ref, {
        ...timetable.toMap(),
        'mentorUid': uid,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });

    return timetable;
  }

  Future<String> getStudentClass() async {
    final uid = _uid;

    if (await getTrustedRole() != 'Student') {
      throw StateError('Student authorization required.');
    }

    final data =
        (await _db
                .collection('security_profiles')
                .doc(uid)
                .get(const GetOptions(source: Source.server)))
            .data();
    if (_uid != uid ||
        data == null ||
        data['uid'] != uid ||
        data['role'] != 'Student') {
      throw StateError('Student profile unavailable.');
    }
    final className = _field(data, 'className');
    if (className.isEmpty) {
      throw StateError('Student class is not assigned.');
    }
    return className;
  }

  Stream<List<ClassTimetable>> watchAcademicTimetables() async* {
    final uid = _uid;
    if (_auth.currentUser?.uid != uid) {
      return;
    }
    try {
      final role = await getTrustedRole();
      if (_auth.currentUser?.uid != uid) {
        return;
      }

      if (role != 'Subject Teacher' && role != 'Associate Dean') {
        throw StateError('Academic authorization required.');
      }

      await for (final snapshot in _db.collection('timetables').snapshots()) {
        if (_auth.currentUser?.uid != uid) {
          return;
        }

        final result = <ClassTimetable>[];

        for (final doc in snapshot.docs) {
          final timetable = ClassTimetable.fromMap(doc.data());

          if (role == 'Associate Dean') {
            result.add(timetable);
            continue;
          }

          final assigned = timetable.periods
              .where((period) => period.teacherUid == uid)
              .toList();

          if (assigned.isNotEmpty) {
            result.add(
              ClassTimetable(
                className: timetable.className,
                revision: timetable.revision,
                periods: assigned,
              ),
            );
          }
        }

        yield result;
      }
    } catch (_) {
      if (_auth.currentUser?.uid != uid) {
        return;
      }
      rethrow;
    }
  }
}
