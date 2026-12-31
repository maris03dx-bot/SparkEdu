// SparkEdu My Classes V2 â€” class and subject IDs remain authoritative.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/teaching_assignment_service.dart';
import '../communication/group_chat_screen.dart';
import '../shared/study_materials_screen.dart';
import 'assignment_list_screen.dart';
import 'generate_qr_screen.dart';

const _paper = Color(0xFFF7F4EB);
const _ink = Color(0xFF203A32);
const _green = Color(0xFF285C46);
const _muted = Color(0xFF59675E);
const _line = Color(0xFFDEDCD1);

String _str(Object? value) => value is String ? value.trim() : '';
String _clock(int minute) =>
    '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';

Widget _panel(Widget child) => Container(
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: _line),
  ),
  child: child,
);

Widget _heading(String text) => Text(
  text,
  style: const TextStyle(
    fontSize: 19,
    fontWeight: FontWeight.w800,
    color: _ink,
  ),
);

Widget _message(String text) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 14),
  child: Text(text, style: const TextStyle(color: _muted, height: 1.4)),
);

class TeacherClassesScreen extends StatelessWidget {
  final String uid;
  const TeacherClassesScreen({super.key, required this.uid});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _paper,
    appBar: AppBar(
      backgroundColor: _paper,
      foregroundColor: _ink,
      title: const Text('My classes'),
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
        return _ClassWorkspace(key: ValueKey(uid), uid: uid);
      },
    ),
  );
}

class _ClassWorkspace extends StatefulWidget {
  final String uid;
  const _ClassWorkspace({super.key, required this.uid});
  @override
  State<_ClassWorkspace> createState() => _ClassWorkspaceState();
}

class _ClassWorkspaceState extends State<_ClassWorkspace> {
  late Stream<List<TeachingAssignment>> _courses;
  String? _selected;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  void _connect() {
    // Live assignment changes trigger server-verified role and class checks.
    _courses = FirebaseFirestore.instance
        .collection('subjects')
        .where('teacherUid', isEqualTo: widget.uid)
        .snapshots()
        .asyncMap(
          (_) => TeachingAssignmentService.load(
            widget.uid,
          ).timeout(const Duration(seconds: 25)),
        );
  }

  Future<void> _refresh() async {
    setState(_connect);
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<TeachingAssignment>>(
    stream: _courses,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Center(
          child: TextButton(
            onPressed: _refresh,
            child: const Text('Could not verify assignments. Retry'),
          ),
        );
      }
      if (snapshot.connectionState == ConnectionState.waiting ||
          !snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final grouped = <String, List<TeachingAssignment>>{};
      for (final course in snapshot.data!) {
        grouped.putIfAbsent(course.className, () => []).add(course);
      }
      final classes = grouped.keys.toList()..sort();
      final selected = classes.contains(_selected)
          ? _selected
          : (classes.isEmpty ? null : classes.first);
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _green,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'TEACHING PORTFOLIO',
                    style: TextStyle(
                      color: Color(0xFFDAE7C9),
                      fontSize: 11,
                      letterSpacing: 1.6,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(child: _metric('${classes.length}', 'Classes')),
                      Container(
                        width: 1,
                        height: 50,
                        color: const Color(0xFF81A48D),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: _metric(
                          '${snapshot.data!.length}',
                          'Course assignments',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            _heading('Your classes'),
            const SizedBox(height: 10),
            if (selected == null)
              _panel(
                _message(
                  'No verified class-subject assignments. Ask your Mentor to assign your courses.',
                ),
              )
            else ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final id in classes)
                    ChoiceChip(
                      label: Text('$id Â· ${grouped[id]!.length}'),
                      selected: selected == id,
                      selectedColor: const Color(0xFFD9E9D5),
                      onSelected: (_) => setState(() => _selected = id),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              _ClassDetail(
                key: ValueKey(selected),
                uid: widget.uid,
                classId: selected,
                courses: grouped[selected]!,
              ),
            ],
          ],
        ),
      );
    },
  );

  Widget _metric(String value, String label) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        value,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 36,
          fontWeight: FontWeight.w800,
        ),
      ),
      Text(
        label,
        style: const TextStyle(color: Color(0xFFDAE7C9), fontSize: 13),
      ),
    ],
  );
}

class _ClassDetail extends StatefulWidget {
  final String uid, classId;
  final List<TeachingAssignment> courses;
  const _ClassDetail({
    super.key,
    required this.uid,
    required this.classId,
    required this.courses,
  });

  @override
  State<_ClassDetail> createState() => _ClassDetailState();
}

class _ClassDetailState extends State<_ClassDetail> {
  final _db = FirebaseFirestore.instance;
  late Stream<DocumentSnapshot<Map<String, dynamic>>> _classDoc, _timetable;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _roster;
  String _search = '';
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _classDoc = _db
        .collection('classes')
        .doc(widget.classId)
        .snapshots(includeMetadataChanges: true);
    _timetable = _db
        .collection('timetables')
        .doc(widget.classId)
        .snapshots(includeMetadataChanges: true);
    _roster = _db
        .collection('users')
        .where('role', isEqualTo: 'Student')
        .where('className', isEqualTo: widget.classId)
        .snapshots(includeMetadataChanges: true);
  }

  Future<void> _open(Widget page, {String? subjectId}) async {
    if (_opening) {
      return;
    }
    setState(() => _opening = true);
    try {
      final assignments = await TeachingAssignmentService.load(
        widget.uid,
      ).timeout(const Duration(seconds: 25));
      if (!assignments.any(
        (a) =>
            a.className == widget.classId &&
            (subjectId == null || a.subjectId == subjectId),
      )) {
        throw StateError('Assignment changed.');
      }
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != widget.uid) {
        return;
      }
      await Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => page));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not verify the current assignment. Refresh and try again.',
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
  Widget build(
    BuildContext context,
  ) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
    stream: _classDoc,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return _panel(_message('Class information unavailable.'));
      }
      if (!snapshot.hasData) {
        return const LinearProgressIndicator();
      }
      final data = snapshot.data!.data();
      final valid =
          data != null &&
          data['className'] == widget.classId &&
          widget.courses.every(
            (a) =>
                a.department == data['department'] &&
                a.year == data['year'] &&
                a.section == data['section'],
          );
      if (!valid) {
        return _panel(
          _message(
            'Class details have changed. Pull down to refresh your assignments.',
          ),
        );
      }
      if (snapshot.data!.metadata.isFromCache) {
        return _panel(
          _message(
            'Waiting for current class information. Check your connection.',
          ),
        );
      }
      final first = widget.courses.first;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _panel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _heading(widget.classId),
                const SizedBox(height: 6),
                Text(
                  '${first.department} Â· Year ${first.year} Â· Section ${first.section}',
                  style: const TextStyle(color: _muted),
                ),
                if (_opening) const LinearProgressIndicator(),
                const SizedBox(height: 12),
                for (final course in widget.courses) ...[
                  const Divider(color: _line),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.menu_book_outlined,
                      color: _green,
                    ),
                    title: Text(
                      course.subjectName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    subtitle: const Text('Subject study materials'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _opening
                        ? null
                        : () => _open(
                            StudyMaterialsScreen(
                              teacher: true,
                              subjectId: course.subjectId,
                            ),
                            subjectId: course.subjectId,
                          ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          _heading('Upcoming periods'),
          const SizedBox(height: 8),
          _schedule(),
          const SizedBox(height: 20),
          _heading('Teaching tools'),
          const SizedBox(height: 8),
          _panel(
            Column(
              children: [
                _tool(
                  Icons.qr_code,
                  'QR attendance',
                  'Choose the scheduled class and subject',
                  const GenerateQRScreen(),
                ),
                const Divider(color: _line),
                _tool(
                  Icons.assignment_outlined,
                  'Assignments',
                  'Choose or search your class and subject',
                  const AssignmentListScreen(),
                ),
                const Divider(color: _line),
                _tool(
                  Icons.groups_outlined,
                  'Subject discussions',
                  'Choose an assigned subject channel',
                  const GroupChatScreen(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _heading('Class directory'),
          const SizedBox(height: 8),
          _students(),
        ],
      );
    },
  );

  Widget _tool(IconData icon, String title, String subtitle, Widget page) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: _green),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w700, color: _ink),
        ),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: _opening ? null : () => _open(page),
      );

  Widget _schedule() => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
    stream: _timetable,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return _panel(_message('Timetable unavailable.'));
      }
      if (!snapshot.hasData) {
        return const LinearProgressIndicator();
      }
      if (snapshot.data!.metadata.isFromCache) {
        return _panel(_message('Waiting for the current timetable.'));
      }
      final data = snapshot.data!.data();
      final periods = data?['periods'];
      if (data == null ||
          data['className'] != widget.classId ||
          periods is! List) {
        return _panel(
          _message(
            'No published timetable. Your assigned subjects remain available.',
          ),
        );
      }
      final byId = {
        for (final course in widget.courses)
          course.subjectId: course.subjectName,
      };
      final now = DateTime.now().toUtc().add(
        const Duration(hours: 5, minutes: 30),
      );
      final minute = now.hour * 60 + now.minute;
      final upcoming = <_Upcoming>[];
      for (final p in periods) {
        if (p is! Map ||
            p['teacherUid'] != widget.uid ||
            !byId.containsKey(p['subjectId']) ||
            byId[p['subjectId']] != p['subjectName']) {
          continue;
        }
        final day = p['weekday'],
            start = p['startMinute'],
            end = p['endMinute'],
            hour = p['periodNumber'];
        if (day is! int ||
            start is! int ||
            end is! int ||
            hour is! int ||
            day < 1 ||
            day > 6 ||
            start < 0 ||
            end > 1440 ||
            end <= start ||
            hour < 1 ||
            hour > 10) {
          continue;
        }
        var offset = (day - now.weekday + 7) % 7;
        if (offset == 0 && end <= minute) {
          offset = 7;
        }
        upcoming.add(
          _Upcoming(byId[p['subjectId']]!, day, hour, start, end, offset),
        );
      }
      upcoming.sort(
        (a, b) =>
            (a.offset * 1440 + a.start).compareTo(b.offset * 1440 + b.start),
      );
      if (upcoming.isEmpty) {
        return _panel(
          _message(
            'No scheduled periods for your current assignments in this class.',
          ),
        );
      }
      const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
      return _panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'NEXT SCHEDULED Â· IST',
              style: TextStyle(
                color: _green,
                fontSize: 11,
                letterSpacing: 1,
                fontWeight: FontWeight.w700,
              ),
            ),
            for (final item in upcoming.take(3)) ...[
              const Divider(color: _line),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule, color: _green),
                title: Text(
                  item.subject,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                subtitle: Text(
                  '${item.offset == 0
                      ? 'Today'
                      : item.offset == 7
                      ? 'Next ${days[item.day - 1]}'
                      : days[item.day - 1]} Â· Hour ${item.hour}\n${_clock(item.start)} â€“ ${_clock(item.end)}',
                ),
              ),
            ],
            const Text(
              'Schedule based on the published weekly timetable.',
              style: TextStyle(fontSize: 12, color: _muted),
            ),
          ],
        ),
      );
    },
  );

  Widget _students() => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _roster,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return _panel(_message('Student directory unavailable.'));
      }
      if (!snapshot.hasData) {
        return const LinearProgressIndicator();
      }
      if (snapshot.data!.metadata.isFromCache) {
        return _panel(_message('Waiting for current student records.'));
      }
      final byUid = <String, List<Map<String, dynamic>>>{};
      for (final doc in snapshot.data!.docs) {
        final data = doc.data(), uid = _str(doc.data()['uid']);
        if (uid.isNotEmpty &&
            uid != widget.uid &&
            data['role'] == 'Student' &&
            data['className'] == widget.classId) {
          byUid.putIfAbsent(uid, () => []).add(data);
        }
      }
      final students =
          byUid.values
              .where((v) => v.length == 1 && _str(v.single['name']).isNotEmpty)
              .map((v) => v.single)
              .toList()
            ..sort((a, b) => _str(a['name']).compareTo(_str(b['name'])));
      final matches = students
          .where(
            (d) => '${_str(d['name'])} ${_str(d['registerNo'])}'
                .toLowerCase()
                .contains(_search),
          )
          .toList();
      final excluded = snapshot.data!.docs.length - students.length;
      return _panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${students.length} student profiles',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: _ink,
                fontSize: 18,
              ),
            ),
            if (excluded > 0)
              _message('$excluded incomplete or duplicate records excluded.'),
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Find student or register number',
              ),
              onChanged: (v) =>
                  setState(() => _search = v.trim().toLowerCase()),
            ),
            if (matches.isEmpty) _message('No matching students.'),
            for (final student in matches) ...[
              const Divider(color: _line),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFE5EDDE),
                  foregroundColor: _green,
                  child: Icon(Icons.person_outline),
                ),
                title: Text(
                  _str(student['name']),
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(_str(student['registerNo'])),
              ),
            ],
          ],
        ),
      );
    },
  );
}

class _Upcoming {
  final String subject;
  final int day, hour, start, end, offset;
  const _Upcoming(
    this.subject,
    this.day,
    this.hour,
    this.start,
    this.end,
    this.offset,
  );
}
