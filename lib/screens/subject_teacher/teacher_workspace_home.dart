import 'teacher_communication_hub_screen.dart';
import 'teacher_performance_screen.dart';
import 'teacher_attendance_register_screen.dart';
import 'teacher_classes_screen.dart';
import '../../services/teaching_assignment_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import 'assignment_list_screen.dart';
import 'generate_qr_screen.dart';
import 'manage_announcements_screen.dart';
import 'teacher_chat_screen.dart';
import 'teacher_direct_chat_screen.dart';
import 'teacher_study_materials_screen.dart';
import '../shared/timetable_viewer_screen.dart';

const _ink = Color(0xFF20233D);
const _accent = Color(0xFF5141A5);
const _paper = Color(0xFFF3F3F9);
const _muted = Color(0xFF626579);
final _db = FirebaseFirestore.instance;
const _server = GetOptions(source: Source.server);
String _s(dynamic v) => v is String ? v.trim() : '';
String _clock(int m) =>
    '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
DateTime _ist() =>
    DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));

Future<void> _verifyTeacher(String uid) async {
  if (uid.isEmpty || FirebaseAuth.instance.currentUser?.uid != uid) {
    throw StateError('Please sign in as a subject teacher.');
  }
  final p =
      (await _db
              .collection('security_profiles')
              .doc(uid)
              .get(_server)
              .timeout(const Duration(seconds: 20)))
          .data();
  if (p == null || p['uid'] != uid || p['role'] != 'Subject Teacher') {
    throw StateError(
      'Teacher authorization is unavailable. Contact your administrator.',
    );
  }
}

class _Period {
  final String classId, subjectId, subject;
  final int day, number, start, end;
  const _Period(
    this.classId,
    this.subjectId,
    this.subject,
    this.day,
    this.number,
    this.start,
    this.end,
  );
}

List<_Period> _periods(
  Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  String uid,
) {
  final result = <_Period>[];
  for (final doc in docs) {
    final data = doc.data();
    final periods = data['periods'];
    if (data['className'] != doc.id || periods is! List) {
      continue;
    }
    for (final item in periods) {
      if (item is! Map || item['teacherUid'] != uid) {
        continue;
      }
      final day = item['weekday'],
          n = item['periodNumber'],
          start = item['startMinute'],
          end = item['endMinute'];
      final id = _s(item['subjectId']), subject = _s(item['subjectName']);
      if (day is! int ||
          n is! int ||
          start is! int ||
          end is! int ||
          day < 1 ||
          day > 6 ||
          n < 1 ||
          n > 10 ||
          start < 0 ||
          end > 1440 ||
          start >= end ||
          id.isEmpty ||
          subject.isEmpty) {
        continue;
      }
      result.add(_Period(doc.id, id, subject, day, n, start, end));
    }
  }
  result.sort(
    (a, b) =>
        a.day != b.day ? a.day.compareTo(b.day) : a.start.compareTo(b.start),
  );
  return result;
}

class TeacherWorkspaceHome extends StatefulWidget {
  final String uid, name, department;
  final Future<void> Function() onRefresh;
  final VoidCallback onChat, onAI;
  final Widget alerts;
  const TeacherWorkspaceHome({
    super.key,
    required this.uid,
    required this.name,
    required this.department,
    required this.onRefresh,
    required this.onChat,
    required this.onAI,
    required this.alerts,
  });
  @override
  State<TeacherWorkspaceHome> createState() => _TeacherWorkspaceHomeState();
}

class _TeacherWorkspaceHomeState extends State<TeacherWorkspaceHome> {
  late Future<void> _permission;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _schedule, _subjects;
  late List<Stream<QuerySnapshot<Map<String, dynamic>>>> _counts;
  @override
  void initState() {
    super.initState();
    _connect();
  }

  void _connect() {
    _permission = _verifyTeacher(widget.uid);
    _schedule = _db
        .collection('timetables')
        .snapshots(includeMetadataChanges: true);
    _subjects = _db
        .collection('subjects')
        .where('teacherUid', isEqualTo: widget.uid)
        .snapshots(includeMetadataChanges: true);
    _counts = [
      _db
          .collection('assignments')
          .where('teacherUid', isEqualTo: widget.uid)
          .snapshots(includeMetadataChanges: true),
      _db
          .collection('attendance_sessions')
          .where('teacherUid', isEqualTo: widget.uid)
          .snapshots(includeMetadataChanges: true),
      _db
          .collection('study_materials')
          .where('teacherUid', isEqualTo: widget.uid)
          .snapshots(includeMetadataChanges: true),
      _db
          .collection('direct_chats')
          .where('teacherId', isEqualTo: widget.uid)
          .snapshots(includeMetadataChanges: true),
    ];
  }

  Future<void> _refresh() async {
    setState(_connect);
    await widget.onRefresh();
  }

  void _open(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  Widget _heading(String label, {String? action, VoidCallback? onTap}) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              color: _ink,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
        ),
        if (action != null)
          TextButton(
            onPressed: onTap,
            child: Text(
              action,
              style: const TextStyle(
                color: _accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }

  Widget _notice(String message) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Text(message, style: const TextStyle(color: _muted, height: 1.4)),
  );

  String _dateLabel() {
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final now = _ist();
    return '${days[now.weekday - 1]}, ${now.day} ${months[now.month - 1]}';
  }

  Widget _hero() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF24214D), Color(0xFF5141A5)],
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -55,
            top: -65,
            child: Container(
              width: 170,
              height: 170,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF7668C5), width: 20),
              ),
            ),
          ),
          Positioned(
            right: -34,
            bottom: -85,
            child: Container(
              width: 160,
              height: 160,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFF6958B7),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _dateLabel().toUpperCase(),
                        style: const TextStyle(
                          color: Color(0xFFE0DAFF),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _refresh,
                      tooltip: 'Refresh workspace',
                      icon: const Icon(Icons.refresh, color: Colors.white),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  'Your teaching studio',
                  style: TextStyle(color: Color(0xFFD9D3F4), fontSize: 15),
                ),
                const SizedBox(height: 5),
                Text(
                  widget.name.trim().isEmpty ? 'Subject Teacher' : widget.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 29,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.7,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  widget.department.trim().isEmpty
                      ? 'Subject Teacher'
                      : widget.department,
                  style: const TextStyle(
                    color: Color(0xFFE7E3FF),
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 22),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDBF58C),
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.school_outlined,
                        size: 18,
                        color: Color(0xFF25391C),
                      ),
                      SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          'Faculty workspace',
                          style: TextStyle(
                            color: Color(0xFF25391C),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _metric(int index, String label, Color color) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _counts[index],
      builder: (context, snap) {
        final value = snap.hasError || !snap.hasData
            ? '—'
            : '${snap.data!.docs.length}';
        final state = snap.hasError
            ? 'Unavailable'
            : !snap.hasData
            ? 'Loading'
            : snap.data!.metadata.isFromCache
            ? 'Cached'
            : '';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$value $label',
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (state.isNotEmpty)
              Text(state, style: TextStyle(color: color, fontSize: 11)),
          ],
        );
      },
    );
  }

  Widget _attendanceAction() => Material(
    color: const Color(0xFFDBF58C),
    borderRadius: BorderRadius.circular(22),
    child: InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: () => _open(const GenerateQRScreen()),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: const Color(0xFF263B25),
                borderRadius: BorderRadius.circular(17),
              ),
              child: const Icon(
                Icons.qr_code_2,
                color: Color(0xFFDBF58C),
                size: 31,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Take attendance',
                    style: TextStyle(
                      color: Color(0xFF23341E),
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    'Generate scheduled QR',
                    style: TextStyle(color: Color(0xFF3B512D), fontSize: 13),
                  ),
                  const SizedBox(height: 7),
                  _metric(1, 'sessions recorded', const Color(0xFF23341E)),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward, color: Color(0xFF23341E)),
          ],
        ),
      ),
    ),
  );

  Widget _toolTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color background,
    required Color foreground,
    required VoidCallback onTap,
    int? metric,
    String metricLabel = '',
  }) {
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(17),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: foreground, size: 29),
                  const Spacer(),
                  Icon(Icons.arrow_outward, color: foreground, size: 19),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                title,
                style: TextStyle(
                  color: foreground,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: TextStyle(color: foreground, fontSize: 13, height: 1.3),
              ),
              if (metric != null) ...[
                const SizedBox(height: 12),
                _metric(metric, metricLabel, foreground),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _tools() => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final tileWidth = width >= 300 ? (width - 12) / 2 : width;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          SizedBox(
            width: tileWidth,
            child: _toolTile(
              icon: Icons.assignment_outlined,
              title: 'Assignments',
              subtitle: 'Create and manage work',
              background: const Color(0xFFE9E2FF),
              foreground: const Color(0xFF493279),
              metric: 0,
              metricLabel: 'created',
              onTap: () => _open(const AssignmentListScreen()),
            ),
          ),
          SizedBox(
            width: tileWidth,
            child: _toolTile(
              icon: Icons.folder_open,
              title: 'Materials',
              subtitle: 'PDFs, notes and links',
              background: const Color(0xFFFFE4D3),
              foreground: const Color(0xFF803C23),
              metric: 2,
              metricLabel: 'published',
              onTap: () => _open(const TeacherStudyMaterialsScreen()),
            ),
          ),
          SizedBox(
            width: tileWidth,
            child: _toolTile(
              icon: Icons.campaign_outlined,
              title: 'Notices',
              subtitle: 'Campus announcements',
              background: const Color(0xFFFFF0C7),
              foreground: const Color(0xFF6C4C14),
              onTap: () => _open(const ManageAnnouncementsScreen()),
            ),
          ),
          SizedBox(
            width: tileWidth,
            child: _toolTile(
              icon: Icons.forum_outlined,
              title: 'Messages',
              subtitle: 'Student conversations',
              background: const Color(0xFFD9F1E9),
              foreground: const Color(0xFF21584B),
              onTap: () => _open(const TeacherDirectChatScreen()),
            ),
          ),
        ],
      );
    },
  );

  Widget _surface(Widget child) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: const Color(0xFFE5E3EF)),
    ),
    child: child,
  );

  Widget _agenda() => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _subjects,
    builder: (context, assigned) {
      if (assigned.hasError) {
        return _surface(_notice('Subject assignments unavailable.'));
      }
      if (!assigned.hasData) {
        return const LinearProgressIndicator();
      }
      final byId = {for (final d in assigned.data!.docs) d.id: d.data()};
      return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _schedule,
        builder: (context, snap) {
          if (snap.hasError) {
            return _surface(
              _notice('Timetable unavailable. Pull down to retry.'),
            );
          }
          if (!snap.hasData) {
            return const LinearProgressIndicator();
          }
          final periods = _periods(snap.data!.docs, widget.uid).where((p) {
            final d = byId[p.subjectId];
            return d != null &&
                d['className'] == p.classId &&
                d['name'] == p.subject &&
                d['teacherUid'] == widget.uid;
          }).toList();
          final today = periods.where((p) => p.day == _ist().weekday).toList();
          final classes = periods.map((p) => p.classId).toSet().length;
          return _surface(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${today.length} today  •  $classes scheduled classes',
                  style: const TextStyle(
                    color: _accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${periods.length} weekly periods · IST${snap.data!.metadata.isFromCache ? ' · Cached' : ''}',
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
                const SizedBox(height: 12),
                if (today.isEmpty)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.calendar_today_outlined, color: _accent),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          periods.isEmpty
                              ? 'No published timetable assignments. Ask Class Mentor to publish your scheduled courses.'
                              : 'No teaching periods scheduled today.',
                          style: const TextStyle(color: _muted, height: 1.4),
                        ),
                      ),
                    ],
                  )
                else
                  for (final p in today) ...[
                    const Divider(height: 20),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 63,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _clock(p.start),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 19,
                                  color: _ink,
                                ),
                              ),
                              Text(
                                _clock(p.end),
                                style: const TextStyle(
                                  color: _muted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          width: 4,
                          height: 46,
                          decoration: BoxDecoration(
                            color: const Color(0xFFB6A4F8),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.subject,
                                style: const TextStyle(
                                  color: _ink,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${p.classId} · Hour ${p.number}',
                                style: const TextStyle(
                                  color: _muted,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
              ],
            ),
          );
        },
      );
    },
  );

  Widget _courses() => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _subjects,
    builder: (context, snap) {
      if (snap.hasError) {
        return _surface(_notice('Subject assignments unavailable.'));
      }
      if (!snap.hasData) {
        return const LinearProgressIndicator();
      }
      final docs = snap.data!.docs.toList()
        ..sort((a, b) => _s(a.data()['name']).compareTo(_s(b.data()['name'])));
      if (docs.isEmpty) {
        return _surface(
          _notice('Your Mentor has not assigned any subjects yet.'),
        );
      }
      return _surface(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${docs.length} assigned subjects${snap.data!.metadata.isFromCache ? ' · Cached' : ''}',
              style: const TextStyle(color: _muted, fontSize: 13),
            ),
            for (final doc in docs) ...[
              const Divider(height: 22),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE9E2FF),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.book_outlined, color: _accent),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _s(doc.data()['name']).isEmpty
                              ? 'Unnamed subject'
                              : _s(doc.data()['name']),
                          style: const TextStyle(
                            color: _ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            _s(doc.data()['className']).isEmpty
                                ? 'Class ID pending'
                                : _s(doc.data()['className']),
                            _s(doc.data()['code']),
                            _s(doc.data()['department']),
                            _s(doc.data()['year']),
                            _s(doc.data()['section']),
                          ].where((v) => v.isNotEmpty).join(' · '),
                          style: const TextStyle(color: _muted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      );
    },
  );

  Widget _link(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback action,
  ) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: const Color(0xFFF0ECFC),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Icon(icon, color: _accent),
    ),
    title: Text(
      title,
      style: const TextStyle(color: _ink, fontWeight: FontWeight.w700),
    ),
    subtitle: Text(
      subtitle,
      style: const TextStyle(color: _muted, fontSize: 13),
    ),
    trailing: const Icon(Icons.chevron_right, color: _accent),
    onTap: action,
  );

  Widget _aiAction() => Material(
    color: const Color(0xFF30275A),
    borderRadius: BorderRadius.circular(22),
    child: InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: widget.onAI,
      child: const Padding(
        padding: EdgeInsets.all(18),
        child: Row(
          children: [
            Icon(Icons.auto_awesome, color: Color(0xFFDBF58C), size: 32),
            SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'SparkAI for teaching',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                    ),
                  ),
                  SizedBox(height: 5),
                  Text(
                    'Open your existing AI teaching tools',
                    style: TextStyle(color: Color(0xFFDDD5F9), fontSize: 13),
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_forward, color: Colors.white),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _permission,
    builder: (context, permission) {
      if (permission.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (permission.hasError) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, size: 40),
                const Text(
                  'Teacher authorization could not be verified. Check your connection or ask your administrator to provision your trusted teacher profile.',
                  textAlign: TextAlign.center,
                ),
                TextButton(onPressed: _refresh, child: const Text('Retry')),
              ],
            ),
          ),
        );
      }
      return ColoredBox(
        color: _paper,
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              _hero(),
              const SizedBox(height: 16),
              _attendanceAction(),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () =>
                      _open(TeacherPerformanceScreen(uid: widget.uid)),
                  icon: const Icon(Icons.analytics_outlined),
                  label: const Text('Student performance'),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () =>
                      _open(TeacherAttendanceRegisterScreen(uid: widget.uid)),
                  icon: const Icon(Icons.fact_check_outlined),
                  label: const Text('Attendance register'),
                ),
              ),
              const SizedBox(height: 22),
              _heading(
                'Teaching day',
                action: 'Weekly',
                onTap: () => _open(const TimetableViewerScreen()),
              ),
              const SizedBox(height: 7),
              _agenda(),
              const SizedBox(height: 24),
              _heading('Classroom studio'),
              const SizedBox(height: 12),
              _tools(),
              const SizedBox(height: 24),
              _heading(
                'My courses',
                action: 'View classes',
                onTap: () => _open(TeacherClassesScreen(uid: widget.uid)),
              ),
              const SizedBox(height: 12),
              _courses(),
              const SizedBox(height: 24),
              _heading('Connect with students'),
              const SizedBox(height: 12),
              _surface(
                Column(
                  children: [
                    _link(
                      Icons.person_search,
                      'Start a conversation',
                      'Find a student in your scheduled classes',
                      () => _open(_StudentDirectory(uid: widget.uid)),
                    ),
                    const Divider(height: 16),
                    _link(
                      Icons.groups_outlined,
                      'Communication hub',
                      'Conversations, subject discussions and notices',
                      () => _open(
                        TeacherCommunicationHubScreen(
                          uid: widget.uid,
                          onLegacyTools: widget.onChat,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              _heading('Teaching support'),
              const SizedBox(height: 12),
              _aiAction(),
              const SizedBox(height: 12),
              widget.alerts,
            ],
          ),
        ),
      );
    },
  );
}

class _StudentDirectory extends StatefulWidget {
  final String uid;
  const _StudentDirectory({required this.uid});
  @override
  State<_StudentDirectory> createState() => _StudentDirectoryState();
}

class _StudentDirectoryState extends State<_StudentDirectory> {
  late Future<List<String>> _classes;
  String? _selected;
  Stream<QuerySnapshot<Map<String, dynamic>>>? _students;
  String _search = '';
  bool _opening = false;
  @override
  void initState() {
    super.initState();
    _classes = _load();
  }

  Future<List<String>> _load() async {
    final courses = await TeachingAssignmentService.load(widget.uid);
    return courses.map((a) => a.className).toSet().toList()..sort();
  }

  Future<void> _open(String uid, String name, String classId) async {
    if (_opening) {
      return;
    }
    setState(() => _opening = true);
    try {
      await _verifyTeacher(widget.uid);
      final courses = await TeachingAssignmentService.load(widget.uid);
      if (!courses.any((a) => a.className == classId)) {
        throw StateError('Assignment changed');
      }
      final q = await _db
          .collection('users')
          .where('uid', isEqualTo: uid)
          .limit(2)
          .get(_server)
          .timeout(const Duration(seconds: 20));
      if (q.docs.length != 1 ||
          q.docs.single.data()['role'] != 'Student' ||
          q.docs.single.data()['className'] != classId) {
        throw StateError('Student record changed');
      }
      final verifiedName = _s(q.docs.single.data()['name']);
      if (!mounted) {
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => TeacherChatScreen(
            otherUserId: uid,
            otherUserName: verifiedName.isEmpty ? name : verifiedName,
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not verify the current assignment or student. Refresh and try again.',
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Start a conversation'),
      actions: [
        IconButton(
          tooltip: 'Reload classes',
          onPressed: _opening
              ? null
              : () => setState(() {
                  _selected = null;
                  _students = null;
                  _classes = _load();
                }),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder<List<String>>(
      future: _classes,
      builder: (context, snap) {
        if (snap.hasError) {
          return const Center(
            child: Text('Assigned classes unavailable. Tap refresh.'),
          );
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final classes = snap.data!;
        if (classes.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'No scheduled classes. Ask Class Mentor to publish your timetable.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  DropdownButton<String>(
                    isExpanded: true,
                    value: _selected,
                    hint: const Text('Choose a scheduled class'),
                    items: classes
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: _opening
                        ? null
                        : (c) {
                            setState(() {
                              _selected = c;
                              _students = c == null
                                  ? null
                                  : _db
                                        .collection('users')
                                        .where('role', isEqualTo: 'Student')
                                        .where('className', isEqualTo: c)
                                        .snapshots(
                                          includeMetadataChanges: true,
                                        );
                            });
                          },
                  ),
                  TextField(
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Search student name',
                    ),
                    onChanged: (v) =>
                        setState(() => _search = v.trim().toLowerCase()),
                  ),
                ],
              ),
            ),
            if (_opening) const LinearProgressIndicator(),
            Expanded(
              child: _students == null
                  ? const Center(child: Text('Choose a class first.'))
                  : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: _students,
                      builder: (context, roster) {
                        if (roster.hasError) {
                          return const Center(
                            child: Text('Student directory unavailable.'),
                          );
                        }
                        if (!roster.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        final byUid = <String, List<Map<String, dynamic>>>{};
                        for (final doc in roster.data!.docs) {
                          final d = doc.data(), uid = _s(doc.data()['uid']);
                          if (uid.isNotEmpty &&
                              uid != widget.uid &&
                              d['role'] == 'Student' &&
                              d['className'] == _selected) {
                            byUid.putIfAbsent(uid, () => []).add(d);
                          }
                        }
                        final contacts =
                            byUid.entries
                                .where(
                                  (e) =>
                                      e.value.length == 1 &&
                                      _s(e.value.single['name']).isNotEmpty &&
                                      _s(
                                        e.value.single['name'],
                                      ).toLowerCase().contains(_search),
                                )
                                .toList()
                              ..sort(
                                (a, b) => _s(
                                  a.value.single['name'],
                                ).compareTo(_s(b.value.single['name'])),
                              );
                        if (contacts.isEmpty) {
                          return const Center(
                            child: Text('No matching student records.'),
                          );
                        }
                        return ListView.separated(
                          itemCount: contacts.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, i) {
                            final entry = contacts[i];
                            final name = _s(entry.value.single['name']);
                            return ListTile(
                              leading: const Icon(Icons.person_outline),
                              title: Text(name),
                              subtitle: Text(_selected ?? ''),
                              trailing: const Icon(Icons.chat_bubble_outline),
                              onTap: _opening
                                  ? null
                                  : () => _open(entry.key, name, _selected!),
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        );
      },
    ),
  );
}
