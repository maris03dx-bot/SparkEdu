// SparkEdu Teacher Performance V2. Current course scope, server reads only.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/teaching_assignment_service.dart';

const _accent = Color(0xFF426F83);
const _paper = Color(0xFFF0F6F8);
const _ink = Color(0xFF203F50);
const _server = GetOptions(source: Source.server);
final _db = FirebaseFirestore.instance;
String _text(Object? v) => v is String ? v.trim() : '';
String _key(TeachingAssignment a) => '${a.className}\u0000${a.subjectId}';
String _percent(num n, num d) =>
    d == 0 ? 'â€”' : '${(100 * n / d).toStringAsFixed(1)}%';
String _date(DateTime d) => d.toIso8601String().substring(0, 10);
void _account(String uid) {
  if (FirebaseAuth.instance.currentUser?.uid != uid) {
    throw StateError('Account changed.');
  }
}

Future<void> _verify(String uid, TeachingAssignment course) async {
  _account(uid);
  final courses = await TeachingAssignmentService.load(uid);
  if (!courses.any(
    (a) => _key(a) == _key(course) && a.subjectName == course.subjectName,
  )) {
    throw StateError('Course assignment changed.');
  }
}

class _Student {
  final String uid, name, register;
  int present = 0, absent = 0, od = 0, submitted = 0, evaluated = 0;
  num marks = 0, maximum = 0;
  _Student(this.uid, this.name, this.register);
  int get recorded => present + absent;
}

class _Performance {
  final List<_Student> students;
  final int sessions, assignments, excluded, unfinished;
  final String from, to;
  const _Performance(
    this.students,
    this.sessions,
    this.assignments,
    this.excluded,
    this.unfinished,
    this.from,
    this.to,
  );
}

Future<QuerySnapshot<Map<String, dynamic>>> _bounded(
  Query<Map<String, dynamic>> query,
  int max,
) async {
  final result = await query.limit(max + 1).get(_server);
  if (result.docs.length > max) {
    throw StateError('Too many records for a complete report.');
  }
  return result;
}

Future<_Performance> _load(String uid, TeachingAssignment course) async {
  await _verify(uid, course);
  final now = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
  final today = DateTime.utc(now.year, now.month, now.day);
  final from = _date(today.subtract(const Duration(days: 29))),
      to = _date(today);
  // Equality-only queries use existing collection fields. Bound reads, never silently truncate.
  Query<Map<String, dynamic>> scope(String collection) => _db
      .collection(collection)
      .where('className', isEqualTo: course.className)
      .where('subjectId', isEqualTo: course.subjectId);
  final results = await Future.wait([
    _bounded(
      _db
          .collection('users')
          .where('role', isEqualTo: 'Student')
          .where('className', isEqualTo: course.className),
      300,
    ),
    _bounded(
      scope('attendance_sessions').where('teacherUid', isEqualTo: uid),
      1000,
    ),
    _bounded(scope('assignments').where('teacherUid', isEqualTo: uid), 500),
    _bounded(
      scope('assignment_submissions').where('teacherUid', isEqualTo: uid),
      5000,
    ),
  ]);
  _account(uid);
  var excluded = 0, unfinished = 0;
  final students = <String, _Student>{};
  final registers = <String>{};
  for (final doc in results[0].docs) {
    final d = doc.data(),
        id = _text(doc.data()['uid']),
        name = _text(doc.data()['name']),
        reg = _text(doc.data()['registerNo']);
    if (id.isEmpty ||
        name.isEmpty ||
        reg.isEmpty ||
        d['role'] != 'Student' ||
        d['className'] != course.className) {
      excluded++;
      continue;
    }
    if (students.containsKey(id) || !registers.add(reg)) {
      throw StateError('Duplicate student identity.');
    }
    students[id] = _Student(id, name, reg);
  }
  final sessions = <String, Map<String, dynamic>>{};
  for (final doc in results[1].docs) {
    final d = doc.data(), date = _text(doc.data()['date']);
    if (date.compareTo(from) < 0 || date.compareTo(to) > 0) {
      continue;
    }
    final hour = d['periodNumber'],
        start = d['periodStartMinute'],
        end = d['periodEndMinute'];
    if (d['teacherUid'] != uid ||
        d['className'] != course.className ||
        d['subjectId'] != course.subjectId ||
        d['timetableVerified'] != true ||
        hour is! int ||
        hour < 1 ||
        hour > 10 ||
        start is! int ||
        end is! int ||
        start < 0 ||
        end > 1440 ||
        end <= start ||
        d['sessionId'] != doc.id ||
        doc.id != '${course.className}~$date~$hour') {
      excluded++;
      continue;
    }
    if (d['finalized'] != true || d['active'] != false) {
      unfinished++;
      continue;
    }
    sessions[doc.id] = d;
  }
  // Load only attendance belonging to the finalized periods in this window.
  final records = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
  final ids = sessions.keys.toList();
  for (var i = 0; i < ids.length; i += 10) {
    final part = ids.skip(i).take(10).toList();
    final batch = await _bounded(
      _db.collection('attendance').where('sessionId', whereIn: part),
      3000,
    );
    records.addAll(batch.docs);
    if (records.length > 5000) {
      throw StateError('Too many attendance records for a complete report.');
    }
    _account(uid);
  }
  final seenAttendance = <String>{};
  for (final doc in records) {
    final d = doc.data(),
        id = _text(doc.data()['studentUid']),
        sessionId = _text(doc.data()['sessionId']);
    final session = sessions[sessionId], student = students[id];
    if (session == null || student == null) {
      continue;
    }
    final status = d['status'], od = d['odCorrected'] == true;
    if (d['attendanceId'] != doc.id ||
        doc.id != '${student.register}_$sessionId' ||
        d['studentId'] != student.register ||
        d['className'] != course.className ||
        d['subjectId'] != course.subjectId ||
        d['timetableVerified'] != true ||
        d['date'] != session['date'] ||
        d['periodNumber'] != session['periodNumber'] ||
        d['periodStartMinute'] != session['periodStartMinute'] ||
        d['periodEndMinute'] != session['periodEndMinute'] ||
        (status != 'Present' && status != 'Absent') ||
        (od && (status != 'Present' || d['originalStatus'] != 'Absent')) ||
        !seenAttendance.add('$id\u0000$sessionId')) {
      throw StateError('Inconsistent attendance record.');
    }
    if (status == 'Present') {
      student.present++;
    } else {
      student.absent++;
    }
    if (od) {
      student.od++;
    }
  }
  final assignments = <String, int>{};
  for (final doc in results[2].docs) {
    final d = doc.data(), max = d['maxMarks'];
    if (d['submissionVersion'] != 2 ||
        max is! int ||
        max <= 0 ||
        d['teacherUid'] != uid ||
        d['className'] != course.className ||
        d['subjectId'] != course.subjectId) {
      excluded++;
      continue;
    }
    assignments[doc.id] = max;
  }
  final seenSubmissions = <String>{};
  for (final doc in results[3].docs) {
    final d = doc.data(),
        id = _text(doc.data()['studentUid']),
        assignmentId = _text(doc.data()['assignmentId']);
    final student = students[id], max = assignments[assignmentId];
    if (student == null || max == null) {
      continue;
    }
    if (doc.id != '$assignmentId~$id' ||
        d['studentRegisterNo'] != student.register ||
        d['teacherUid'] != uid ||
        d['className'] != course.className ||
        d['subjectId'] != course.subjectId ||
        !seenSubmissions.add('$assignmentId\u0000$id')) {
      throw StateError('Inconsistent assignment submission.');
    }
    student.submitted++;
    if (d['status'] == 'Evaluated') {
      final marks = d['marks'];
      if (marks is! num || !marks.isFinite || marks < 0 || marks > max) {
        throw StateError('Invalid evaluated marks.');
      }
      student.evaluated++;
      student.marks += marks;
      student.maximum += max;
    } else if (d['status'] != 'Submitted' || d['marks'] != null) {
      throw StateError('Invalid submission status.');
    }
  }
  await _verify(uid, course);
  final rows = students.values.toList()
    ..sort((a, b) => a.register.compareTo(b.register));
  return _Performance(
    rows,
    sessions.length,
    assignments.length,
    excluded,
    unfinished,
    from,
    to,
  );
}

class TeacherPerformanceScreen extends StatelessWidget {
  final String uid;
  const TeacherPerformanceScreen({super.key, required this.uid});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Theme.of(context).brightness == Brightness.dark
        ? null
        : _paper,
    appBar: AppBar(title: const Text('Student performance')),
    body: StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, auth) {
        if (auth.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (auth.hasError || auth.data?.uid != uid) {
          return const Center(
            child: Text('Sign in with your teacher account.'),
          );
        }
        return _CoursePicker(key: ValueKey(uid), uid: uid);
      },
    ),
  );
}

class _CoursePicker extends StatefulWidget {
  final String uid;
  const _CoursePicker({super.key, required this.uid});
  @override
  State<_CoursePicker> createState() => _CoursePickerState();
}

class _CoursePickerState extends State<_CoursePicker> {
  late Future<List<TeachingAssignment>> _courses;
  String? _selected;
  @override
  void initState() {
    super.initState();
    _courses = TeachingAssignmentService.load(
      widget.uid,
    ).timeout(const Duration(seconds: 30));
  }

  void _reload() => setState(() {
    _courses = TeachingAssignmentService.load(
      widget.uid,
    ).timeout(const Duration(seconds: 30));
  });
  @override
  Widget build(BuildContext context) => FutureBuilder<List<TeachingAssignment>>(
    future: _courses,
    builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snap.hasError || !snap.hasData) {
        return Center(
          child: TextButton(
            onPressed: _reload,
            child: const Text('Could not verify courses. Retry'),
          ),
        );
      }
      final courses = snap.data!;
      if (courses.isEmpty) {
        return Center(
          child: TextButton(
            onPressed: _reload,
            child: const Text('No assigned courses. Refresh'),
          ),
        );
      }
      final matches = courses.where((a) => _key(a) == _selected);
      final course = matches.isEmpty ? courses.first : matches.first;
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButton<String>(
                    isExpanded: true,
                    value: _key(course),
                    items: [
                      for (final a in courses)
                        DropdownMenuItem(
                          value: _key(a),
                          child: Text(
                            '${a.className} Â· ${a.subjectName}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) => setState(() => _selected = value),
                  ),
                ),
                IconButton(
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh),
                  tooltip: 'Refresh assignments',
                ),
              ],
            ),
          ),
          Expanded(
            child: _Report(
              key: ValueKey(_key(course)),
              uid: widget.uid,
              course: course,
            ),
          ),
        ],
      );
    },
  );
}

class _Report extends StatefulWidget {
  final String uid;
  final TeachingAssignment course;
  const _Report({super.key, required this.uid, required this.course});
  @override
  State<_Report> createState() => _ReportState();
}

class _ReportState extends State<_Report> {
  late Future<_Performance> _future;
  String _search = '', _filter = 'All';
  @override
  void initState() {
    super.initState();
    _future = _load(
      widget.uid,
      widget.course,
    ).timeout(const Duration(seconds: 60));
  }

  Future<void> _refresh() async {
    final next = _load(
      widget.uid,
      widget.course,
    ).timeout(const Duration(seconds: 60));
    setState(() {
      _future = next;
    });
    try {
      await next;
    } catch (_) {
      // FutureBuilder displays errors, not stale figures.
    }
  }

  Widget _panel(Widget child) => Card(
    elevation: 0,
    margin: EdgeInsets.zero,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    child: Padding(padding: const EdgeInsets.all(16), child: child),
  );
  Widget _metric(String value, String label) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        value,
        style: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
      Text(label, style: const TextStyle(color: Colors.white, fontSize: 12)),
    ],
  );
  @override
  Widget build(BuildContext context) => FutureBuilder<_Performance>(
    future: _future,
    builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snap.hasError || !snap.hasData) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Report unavailable. Check the current assignment, connection, record consistency or report size.',
                ),
                TextButton(onPressed: _refresh, child: const Text('Retry')),
              ],
            ),
          ),
        );
      }
      final report = snap.data!, rows = report.students;
      final present = rows.fold<int>(0, (total, s) => total + s.present);
      final recorded = rows.fold<int>(0, (total, s) => total + s.recorded);
      final evaluated = rows.fold<int>(0, (total, s) => total + s.evaluated);
      final matches = rows
          .where(
            (s) =>
                '${s.name} ${s.register}'.toLowerCase().contains(_search) &&
                (_filter == 'All' ||
                    (_filter == 'Attendance gaps' &&
                        s.recorded < report.sessions) ||
                    (_filter == 'Awaiting review' &&
                        s.submitted > s.evaluated)),
          )
          .toList();
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _ink,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'COURSE INSIGHTS',
                    style: TextStyle(
                      color: Color(0xFFD0E4EE),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    widget.course.subjectName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(child: _metric('${rows.length}', 'Students')),
                      Expanded(
                        child: _metric(
                          _percent(present, recorded),
                          'Recorded attendance',
                        ),
                      ),
                      Expanded(child: _metric('$evaluated', 'Evaluations')),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _panel(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Attendance: ${report.from} to ${report.to} (IST)',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    '${report.sessions} finalized periods Â· ${report.unfinished} unfinished excluded',
                  ),
                  Text(
                    '${report.assignments} modern assignments authored by you, all dates',
                  ),
                  if (report.excluded > 0)
                    Text(
                      '${report.excluded} incomplete or legacy source records excluded.',
                    ),
                  const SizedBox(height: 6),
                  const Text(
                    'Current roster only. Missing marks and attendance records are not counted as zero or absent. Gaps can include students who joined later. Assignment scores use evaluated work only.',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              onChanged: (value) =>
                  setState(() => _search = value.trim().toLowerCase()),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search student or register number',
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final f in ['All', 'Attendance gaps', 'Awaiting review'])
                  ChoiceChip(
                    label: Text(f),
                    selected: f == _filter,
                    onSelected: (_) => setState(() => _filter = f),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${matches.length} students',
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            if (matches.isEmpty)
              _panel(const Text('No matching student profiles.')),
            for (final s in matches)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _panel(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.name,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(s.register),
                      const Divider(),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _percent(s.present, s.recorded),
                                  style: const TextStyle(
                                    color: _accent,
                                    fontSize: 23,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const Text('Recorded attendance'),
                                Text(
                                  '${s.present} present Â· ${s.absent} absent',
                                ),
                                Text(
                                  '${s.od} OD corrected Â· ${report.sessions - s.recorded} gaps',
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _percent(s.marks, s.maximum),
                                  style: const TextStyle(
                                    color: _accent,
                                    fontSize: 23,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const Text('Evaluated marks'),
                                Text('${s.marks} / ${s.maximum} points'),
                                Text(
                                  '${s.evaluated}/${s.submitted} submissions reviewed',
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            const Text(
              'Read-only report. Pull to refresh after grading or an approved OD correction. No semester results are accessed.',
            ),
          ],
        ),
      );
    },
  );
}
