// SparkEdu Teacher Attendance V2. Read-only register; QR remains in existing workflow.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/teaching_assignment_service.dart';
import 'generate_qr_screen.dart';

const _paper = Color(0xFFFAF3EF);
const _ink = Color(0xFF392723);
const _accent = Color(0xFF9B4936);
const _muted = Color(0xFF755D54);
const _line = Color(0xFFE8D9D2);
const _green = Color(0xFF28634B);
const _server = GetOptions(source: Source.server);
final _db = FirebaseFirestore.instance;

String _text(Object? value) => value is String ? value.trim() : '';
DateTime _today() {
  final now = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
  return DateTime.utc(now.year, now.month, now.day);
}

String _day(DateTime day) => day.toIso8601String().substring(0, 10);
String _time(int minute) =>
    '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';

void _checkAccount(String uid) {
  if (FirebaseAuth.instance.currentUser?.uid != uid) {
    throw StateError('Account changed.');
  }
}

Widget _panel(Widget child) => Container(
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: _line),
  ),
  child: child,
);
Widget _notice(String text) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 8),
  child: Text(text, style: const TextStyle(color: _muted, height: 1.4)),
);
Widget _title(String text) => Text(
  text,
  style: const TextStyle(
    color: _ink,
    fontSize: 19,
    fontWeight: FontWeight.w800,
  ),
);

class _Session {
  final String id;
  final Map<String, dynamic> data;
  const _Session(this.id, this.data);
  String get classId => _text(data['className']);
  String get subjectId => _text(data['subjectId']);
  String get subject => _text(data['subject']);
  String get date => _text(data['date']);
  int get hour => data['periodNumber'] as int;
  int get start => data['periodStartMinute'] as int;
  int get end => data['periodEndMinute'] as int;
  bool get finalized => data['finalized'] == true && data['active'] == false;
  String get status {
    if (finalized) {
      return 'Finalized';
    }
    if (data['active'] == true) {
      final expiry = data['expiresAt'];
      return expiry is Timestamp && expiry.toDate().isAfter(DateTime.now())
          ? 'Open'
          : 'Needs recovery';
    }
    return 'Not finalized';
  }

  Color get statusColor => finalized ? _green : _accent;
}

_Session? _session(
  String id,
  Map<String, dynamic> d,
  String uid,
  String date,
  List<TeachingAssignment> assignments,
) {
  final hour = d['periodNumber'],
      start = d['periodStartMinute'],
      end = d['periodEndMinute'];
  final cls = _text(d['className']), subject = _text(d['subjectId']);
  if (d['teacherUid'] != uid ||
      d['date'] != date ||
      d['timetableVerified'] != true ||
      cls.isEmpty ||
      subject.isEmpty ||
      _text(d['subject']).isEmpty ||
      d['active'] is! bool ||
      hour is! int ||
      hour < 1 ||
      hour > 10 ||
      start is! int ||
      end is! int ||
      start < 0 ||
      end > 1440 ||
      end <= start ||
      d['sessionId'] != id ||
      id != '$cls~$date~$hour' ||
      !assignments.any((a) => a.className == cls && a.subjectId == subject)) {
    return null;
  }
  return _Session(id, d);
}

class _DayRegister {
  final List<TeachingAssignment> courses;
  final List<_Session> sessions;
  final int excluded;
  const _DayRegister(this.courses, this.sessions, this.excluded);
}

Future<_DayRegister> _loadDay(String uid, DateTime day) async {
  _checkAccount(uid);
  final courses = await TeachingAssignmentService.load(uid);
  if (courses.isEmpty) {
    return _DayRegister(courses, [], 0);
  }
  final date = _day(day);
  final docs = await _db
      .collection('attendance_sessions')
      .where('teacherUid', isEqualTo: uid)
      .where('date', isEqualTo: date)
      .get(_server);
  _checkAccount(uid);
  final sessions = <_Session>[];
  for (final doc in docs.docs) {
    final session = _session(doc.id, doc.data(), uid, date, courses);
    if (session != null) {
      sessions.add(session);
    }
  }
  sessions.sort(
    (a, b) => a.start != b.start
        ? a.start.compareTo(b.start)
        : a.classId.compareTo(b.classId),
  );
  return _DayRegister(courses, sessions, docs.docs.length - sessions.length);
}

class TeacherAttendanceRegisterScreen extends StatelessWidget {
  final String uid;
  const TeacherAttendanceRegisterScreen({super.key, required this.uid});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _paper,
    appBar: AppBar(
      backgroundColor: _paper,
      foregroundColor: _ink,
      title: const Text('Attendance register'),
    ),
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
        return _RegisterBody(key: ValueKey(uid), uid: uid);
      },
    ),
  );
}

class _RegisterBody extends StatefulWidget {
  final String uid;
  const _RegisterBody({super.key, required this.uid});
  @override
  State<_RegisterBody> createState() => _RegisterBodyState();
}

class _RegisterBodyState extends State<_RegisterBody> {
  DateTime _date = _today();
  String? _classId, _subjectId;
  late Future<_DayRegister> _future;
  bool _opening = false;
  @override
  void initState() {
    super.initState();
    _future = _loadDay(widget.uid, _date).timeout(const Duration(seconds: 30));
  }

  Future<void> _refresh() async {
    final next = _loadDay(
      widget.uid,
      _date,
    ).timeout(const Duration(seconds: 30));
    setState(() {
      _future = next;
    });
    try {
      await next;
    } catch (_) {
      /* FutureBuilder displays the error. */
    }
  }

  void _setDate(DateTime value) {
    setState(() {
      _date = value;
      _future = _loadDay(
        widget.uid,
        _date,
      ).timeout(const Duration(seconds: 30));
    });
  }

  Future<void> _pickDate() async {
    final now = _today();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(_date.year, _date.month, _date.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year, now.month, now.day),
    );
    if (mounted && picked != null) {
      _setDate(DateTime.utc(picked.year, picked.month, picked.day));
    }
  }

  Future<void> _openQr() async {
    if (_opening) {
      return;
    }
    setState(() => _opening = true);
    try {
      final courses = await TeachingAssignmentService.load(
        widget.uid,
      ).timeout(const Duration(seconds: 30));
      _checkAccount(widget.uid);
      if (courses.isEmpty) {
        throw StateError('No assignment.');
      }
      if (!mounted) {
        return;
      }
      await Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const GenerateQRScreen()));
      if (mounted) {
        await _refresh();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not verify your current teaching assignments.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _opening = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: _refresh,
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: _accent,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'CLASSROOM REGISTER',
                style: TextStyle(
                  color: Color(0xFFFFE2D6),
                  letterSpacing: 1.4,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Every period, accounted for.',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: _accent,
                ),
                onPressed: _opening ? null : _openQr,
                icon: const Icon(Icons.qr_code),
                label: const Text('QR attendance / recovery'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _panel(
          Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Previous day',
                    onPressed: _date.isAfter(DateTime.utc(2000))
                        ? () =>
                              _setDate(_date.subtract(const Duration(days: 1)))
                        : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: TextButton(
                      onPressed: _pickDate,
                      child: Text(
                        _day(_date),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next day',
                    onPressed: _date.isBefore(_today())
                        ? () => _setDate(_date.add(const Duration(days: 1)))
                        : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'College date Â· IST',
                    style: TextStyle(color: _muted, fontSize: 12),
                  ),
                  TextButton(
                    onPressed: () => _setDate(_today()),
                    child: const Text('Today'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        FutureBuilder<_DayRegister>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator();
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return _panel(
                Column(
                  children: [
                    _notice(
                      'Could not verify assignments or load attendance from the server.',
                    ),
                    TextButton(onPressed: _refresh, child: const Text('Retry')),
                  ],
                ),
              );
            }
            final data = snapshot.data!;
            final classes =
                data.courses.map((c) => c.className).toSet().toList()..sort();
            final selectedClass = classes.contains(_classId) ? _classId : null;
            final subjects = data.courses
                .where(
                  (c) => selectedClass == null || c.className == selectedClass,
                )
                .toList();
            final selectedSubject =
                subjects.any((c) => c.subjectId == _subjectId)
                ? _subjectId
                : null;
            final sessions = data.sessions
                .where(
                  (s) =>
                      (selectedClass == null || s.classId == selectedClass) &&
                      (selectedSubject == null ||
                          s.subjectId == selectedSubject),
                )
                .toList();
            if (classes.isEmpty) {
              return _panel(
                _notice(
                  'No verified teaching assignments. Ask your Mentor to assign your class and subject.',
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _title('Filter by class'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('All classes'),
                      selected: selectedClass == null,
                      onSelected: (_) => setState(() {
                        _classId = null;
                        _subjectId = null;
                      }),
                    ),
                    for (final cls in classes)
                      ChoiceChip(
                        label: Text(cls),
                        selected: selectedClass == cls,
                        onSelected: (_) => setState(() {
                          _classId = cls;
                          _subjectId = null;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('All subjects'),
                      selected: selectedSubject == null,
                      onSelected: (_) => setState(() => _subjectId = null),
                    ),
                    for (final subject in subjects)
                      ChoiceChip(
                        label: Text(
                          selectedClass == null
                              ? '${subject.className} Â· ${subject.subjectName}'
                              : subject.subjectName,
                        ),
                        selected: selectedSubject == subject.subjectId,
                        onSelected: (_) =>
                            setState(() => _subjectId = subject.subjectId),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                _panel(
                  Row(
                    children: [
                      Expanded(
                        child: _metric('${sessions.length}', 'Sessions'),
                      ),
                      Expanded(
                        child: _metric(
                          '${sessions.where((s) => s.finalized).length}',
                          'Finalized',
                        ),
                      ),
                      Expanded(
                        child: _metric(
                          '${sessions.where((s) => !s.finalized).length}',
                          'Unfinished',
                        ),
                      ),
                    ],
                  ),
                ),
                if (data.excluded > 0)
                  _notice(
                    '${data.excluded} session(s) excluded because they are outside current verified assignments or use incomplete legacy metadata.',
                  ),
                const SizedBox(height: 18),
                _title('Recorded periods'),
                const SizedBox(height: 8),
                if (sessions.isEmpty)
                  _panel(
                    _notice(
                      'No matching recorded sessions for this date. This does not mean students were absent.',
                    ),
                  ),
                for (final session in sessions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _panel(
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: const Color(0xFFF3E0D9),
                          foregroundColor: _accent,
                          child: Text('${session.hour}'),
                        ),
                        title: Text(
                          session.subject,
                          style: const TextStyle(
                            color: _ink,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${session.classId} Â· ${_time(session.start)}â€“${_time(session.end)}',
                            ),
                            Text(
                              session.status,
                              style: TextStyle(
                                color: session.statusColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => _RecordScreen(
                                uid: widget.uid,
                                session: session,
                              ),
                            ),
                          );
                          if (mounted) {
                            await _refresh();
                          }
                        },
                      ),
                    ),
                  ),
                _notice(
                  'Records reflect the last server refresh. For recovery, use QR attendance; older unfinished sessions require administrator review.',
                ),
              ],
            );
          },
        ),
      ],
    ),
  );
  Widget _metric(String value, String label) => Column(
    children: [
      Text(
        value,
        style: const TextStyle(
          color: _accent,
          fontSize: 27,
          fontWeight: FontWeight.w800,
        ),
      ),
      Text(label, style: const TextStyle(color: _muted, fontSize: 12)),
    ],
  );
}

class _AttendanceRecord {
  final String name, register, status;
  final bool od;
  const _AttendanceRecord(this.name, this.register, this.status, this.od);
}

class _SessionRegister {
  final _Session session;
  final List<_AttendanceRecord> rows;
  const _SessionRegister(this.session, this.rows);
}

Future<_SessionRegister> _loadRecords(String uid, _Session requested) async {
  _checkAccount(uid);
  final assignments = await TeachingAssignmentService.load(uid);
  final snap = await _db
      .collection('attendance_sessions')
      .doc(requested.id)
      .get(_server);
  final data = snap.data();
  final session = data == null
      ? null
      : _session(snap.id, data, uid, requested.date, assignments);
  if (session == null) {
    throw StateError('Session is no longer accessible.');
  }
  final result = await _db
      .collection('attendance')
      .where('sessionId', isEqualTo: session.id)
      .get(_server);
  _checkAccount(uid);
  final rows = <_AttendanceRecord>[];
  final uids = <String>{}, registers = <String>{};
  for (final doc in result.docs) {
    final d = doc.data(),
        student = _text(doc.data()['studentUid']),
        register = _text(doc.data()['studentId']);
    final status = _text(d['status']), name = _text(d['studentName']);
    if (student.isEmpty ||
        register.isEmpty ||
        name.isEmpty ||
        d['attendanceId'] != doc.id ||
        doc.id != '${register}_${session.id}' ||
        d['sessionId'] != session.id ||
        d['className'] != session.classId ||
        d['subjectId'] != session.subjectId ||
        d['date'] != session.date ||
        d['periodNumber'] != session.hour ||
        d['timetableVerified'] != true ||
        d['periodStartMinute'] != session.start ||
        d['periodEndMinute'] != session.end ||
        (status != 'Present' && status != 'Absent') ||
        !uids.add(student) ||
        !registers.add(register)) {
      throw StateError('Incomplete or inconsistent attendance records.');
    }
    final corrected = d['odCorrected'] == true;
    if (corrected && (status != 'Present' || d['originalStatus'] != 'Absent')) {
      throw StateError('Inconsistent OD correction.');
    }
    rows.add(_AttendanceRecord(name, register, status, corrected));
  }
  rows.sort((a, b) => a.register.compareTo(b.register));
  return _SessionRegister(session, rows);
}

class _RecordScreen extends StatelessWidget {
  final String uid;
  final _Session session;
  const _RecordScreen({required this.uid, required this.session});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _paper,
    appBar: AppBar(
      backgroundColor: _paper,
      foregroundColor: _ink,
      title: const Text('Period register'),
    ),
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
        return _RecordBody(
          key: ValueKey(session.id),
          uid: uid,
          session: session,
        );
      },
    ),
  );
}

class _RecordBody extends StatefulWidget {
  final String uid;
  final _Session session;
  const _RecordBody({super.key, required this.uid, required this.session});
  @override
  State<_RecordBody> createState() => _RecordBodyState();
}

class _RecordBodyState extends State<_RecordBody> {
  late Future<_SessionRegister> _future;
  String _search = '', _filter = 'All';
  @override
  void initState() {
    super.initState();
    _future = _loadRecords(
      widget.uid,
      widget.session,
    ).timeout(const Duration(seconds: 30));
  }

  Future<void> _refresh() async {
    final next = _loadRecords(
      widget.uid,
      widget.session,
    ).timeout(const Duration(seconds: 30));
    setState(() {
      _future = next;
    });
    try {
      await next;
    } catch (_) {
      /* FutureBuilder displays the error. */
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_SessionRegister>(
    future: _future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError || !snapshot.hasData) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _notice(
                  'Attendance could not be verified. Check the connection, current assignment or ask the administrator to review incomplete records.',
                ),
                TextButton(onPressed: _refresh, child: const Text('Retry')),
              ],
            ),
          ),
        );
      }
      final data = snapshot.data!, session = data.session, rows = data.rows;
      final present = rows.where((r) => r.status == 'Present').length;
      final absent = rows.where((r) => r.status == 'Absent').length;
      final od = rows.where((r) => r.od).length;
      final matches = rows
          .where(
            (r) =>
                (_filter == 'All' ||
                    (_filter == 'OD' ? r.od : r.status == _filter)) &&
                '${r.name} ${r.register}'.toLowerCase().contains(_search),
          )
          .toList();
      final originalTotal =
          session.data['presentCount'] is int &&
              session.data['absentCount'] is int
          ? (session.data['presentCount'] as int) +
                (session.data['absentCount'] as int)
          : null;
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            _panel(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _title(session.subject),
                  _notice(
                    '${session.classId} Â· ${session.date} Â· Hour ${session.hour}',
                  ),
                  Text(
                    session.status,
                    style: TextStyle(
                      color: session.statusColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Divider(color: _line),
                  Row(
                    children: [
                      Expanded(child: _count('$present', 'Present', _green)),
                      Expanded(child: _count('$absent', 'Absent', _accent)),
                      Expanded(child: _count('$od', 'OD corrected', _muted)),
                    ],
                  ),
                  _notice(
                    '${rows.length} stored records. OD corrected records are included in Present, not counted twice.',
                  ),
                  if (!session.finalized)
                    _notice(
                      'Not finalized: these are recorded marks only. Students without a record are not counted as absent.',
                    ),
                  if (session.finalized && originalTotal != rows.length)
                    _notice(
                      'Recorded total differs from the finalization summary or that summary is missing. Ask the administrator to review.',
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              onChanged: (value) =>
                  setState(() => _search = value.trim().toLowerCase()),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search name or register number',
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final filter in ['All', 'Present', 'Absent', 'OD'])
                  ChoiceChip(
                    label: Text(filter),
                    selected: _filter == filter,
                    onSelected: (_) => setState(() => _filter = filter),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            _title('${matches.length} records'),
            const SizedBox(height: 8),
            if (matches.isEmpty) _panel(_notice('No matching records.')),
            for (final r in matches)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _panel(
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      r.status == 'Present'
                          ? Icons.check_circle_outline
                          : Icons.remove_circle_outline,
                      color: r.status == 'Present' ? _green : _accent,
                    ),
                    title: Text(
                      r.name,
                      style: const TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(r.register),
                    trailing: Text(
                      r.od ? 'Present Â· OD' : r.status,
                      style: TextStyle(
                        color: r.status == 'Present' ? _green : _accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            _notice(
              'Read-only register. Refresh after an approved OD correction. Attendance changes remain in the existing authorized workflows.',
            ),
          ],
        ),
      );
    },
  );
  Widget _count(String value, String label, Color color) => Column(
    children: [
      Text(
        value,
        style: TextStyle(
          color: color,
          fontSize: 29,
          fontWeight: FontWeight.w800,
        ),
      ),
      Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(color: _muted, fontSize: 12),
      ),
    ],
  );
}
