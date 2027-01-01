import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../ai/academic_dashboard_screen.dart';
import '../../ai/spark_ai_screen.dart';
import '../../models/timetable_model.dart';
import '../../services/performance_analysis_service.dart';
import '../../services/timetable_service.dart';
import '../shared/study_materials_screen.dart';
import '../shared/timetable_viewer_screen.dart';
import 'assignment_screen.dart';
import 'attendance_dashboard_screen.dart';
import '../shared/semester_results_screen.dart';
import 'leave_request_screen.dart';
import 'leave_status_screen.dart';
import 'od_request_screen.dart';
import 'od_status_screen.dart';
import 'qr_scanner_screen.dart';
import 'subjects_screen.dart';

const _navy = Color(0xFF0B1F4D);
const _purple = Color(0xFF6B4FD3);
const _bg = Color(0xFFF4F6FC);
const _ink = Color(0xFF17213A);
const _muted = Color(0xFF56647B);
const _green = Color(0xFF147D61);
const _line = Color(0xFFE3E8F2);
String _text(dynamic v) => v?.toString().trim() ?? '';
DateTime _collegeNow() =>
    DateTime.now().toUtc().add(const Duration(minutes: 330));
String _clock(int min) =>
    '${(min ~/ 60).toString().padLeft(2, '0')}:${(min % 60).toString().padLeft(2, '0')}';
String _date(dynamic v) => v is Timestamp
    ? '${DateFormat('dd MMM, HH:mm').format(v.toDate().toUtc().add(const Duration(minutes: 330)))} IST'
    : 'Date unavailable';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: FirebaseAuth.instance.authStateChanges(),
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Center(child: Text('Account unavailable.'));
      }
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      final uid = snapshot.data?.uid;
      if (uid == null) return const Center(child: Text('Please sign in.'));
      return _StudentHomeV2(key: ValueKey(uid), uid: uid);
    },
  );
}

class _HomeProfile {
  final String uid, name, registerNo, className;
  final Map<String, dynamic> scope;
  const _HomeProfile(
    this.uid,
    this.name,
    this.registerNo,
    this.className,
    this.scope,
  );
}

class _StudentHomeV2 extends StatefulWidget {
  final String uid;
  const _StudentHomeV2({super.key, required this.uid});
  @override
  State<_StudentHomeV2> createState() => _StudentHomeV2State();
}

class _StudentHomeV2State extends State<_StudentHomeV2> {
  late Future<_HomeProfile> _profile;
  int _revision = 0;
  final _db = FirebaseFirestore.instance;

  @override
  void initState() {
    super.initState();
    _profile = _load();
  }

  Future<_HomeProfile> _load() async {
    final uid = widget.uid;
    const server = GetOptions(source: Source.server);
    final trusted =
        (await _db
                .collection('security_profiles')
                .doc(uid)
                .get(server)
                .timeout(const Duration(seconds: 25)))
            .data();
    if (trusted == null ||
        trusted['uid'] != uid ||
        trusted['role'] != 'Student') {
      throw StateError('Verified student account required.');
    }
    final className = _text(trusted['className']);
    final name = _text(trusted['studentName']);
    final registerNo = _text(trusted['registerNo']);
    if (className.isEmpty || name.isEmpty || registerNo.isEmpty) {
      throw StateError(
        'Trusted student profile is incomplete. Contact academic administration.',
      );
    }
    final record =
        (await _db
                .collection('classes')
                .doc(className)
                .get(server)
                .timeout(const Duration(seconds: 25)))
            .data();
    if (record == null ||
        record['className'] != className ||
        [
          'department',
          'year',
          'section',
        ].any((k) => _text(record[k]).isEmpty)) {
      throw StateError('Verified class details are unavailable.');
    }
    if (FirebaseAuth.instance.currentUser?.uid != uid) {
      throw StateError('Account changed.');
    }
    return _HomeProfile(uid, name, registerNo, className, {
      'className': className,
      'department': record['department'],
      'year': record['year'],
      'section': record['section'],
    });
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    final next = _load();
    setState(() {
      _profile = next;
      _revision++;
    });
    try {
      await next;
    } catch (_) {
      /* FutureBuilder displays failure. */
    }
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: _bg,
    child: FutureBuilder<_HomeProfile>(
      future: _profile,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError || !snapshot.hasData) {
          final error = snapshot.error;
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.info_outline, color: _navy, size: 40),
                  const SizedBox(height: 12),
                  Text(
                    error is StateError
                        ? error.message.toString()
                        : 'Unable to load verified student details.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: _refresh,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          );
        }
        final profile = snapshot.data!;
        if (FirebaseAuth.instance.currentUser?.uid != profile.uid) {
          return const SizedBox.shrink();
        }
        return _Dashboard(
          key: ValueKey('${profile.uid}:${profile.className}:$_revision'),
          profile: profile,
          refresh: _refresh,
        );
      },
    ),
  );
}

class _Dashboard extends StatefulWidget {
  final _HomeProfile profile;
  final Future<void> Function() refresh;
  const _Dashboard({super.key, required this.profile, required this.refresh});
  @override
  State<_Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<_Dashboard> {
  final _db = FirebaseFirestore.instance;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _attendance,
      _subjects,
      _leaves,
      _announcements;
  late final Stream<ClassTimetable?> _schedule;
  late final Future<PerformanceSource<AssignmentAnalysis>> _assignments;
  Timer? _timer;
  DateTime _now = _collegeNow();
  bool _allAnnouncements = false;
  _HomeProfile get p => widget.profile;

  @override
  void initState() {
    super.initState();
    _attendance = _db
        .collection('attendance')
        .where('studentUid', isEqualTo: p.uid)
        .snapshots(includeMetadataChanges: true);
    _subjects = _db
        .collection('subjects')
        .where('className', isEqualTo: p.className)
        .snapshots(includeMetadataChanges: true);
    _leaves = _db
        .collection('leave_requests')
        .where('studentUid', isEqualTo: p.uid)
        .snapshots(includeMetadataChanges: true);
    _announcements = _db
        .collection('announcements')
        .where('expiryAt', isGreaterThan: Timestamp.now())
        .snapshots(includeMetadataChanges: true);
    _schedule = TimetableService().watchTimetable(p.className);
    _assignments = PerformanceAnalysisService.loadHomeAssignments(
      p.uid,
      p.scope,
    );
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _now = _collegeNow());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _open(Widget page) {
    if (FirebaseAuth.instance.currentUser?.uid != p.uid) return;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  Widget _panel(Widget child) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: _line),
    ),
    child: child,
  );

  Widget _heading(String title, {String? action, VoidCallback? onTap}) =>
      Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (action != null)
              TextButton(onPressed: onTap, child: Text(action)),
          ],
        ),
      );

  Widget _note(String text) => Text(
    text,
    style: const TextStyle(color: _muted, fontSize: 12, height: 1.4),
  );
  Widget _metric(
    String label,
    String value,
    String detail,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          border: Border.all(color: _line),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 21),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12,
                      color: _muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Icon(Icons.chevron_right, color: _muted, size: 16),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 25,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            _note(detail),
          ],
        ),
      ),
    ),
  );

  Widget _hero() => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      gradient: const LinearGradient(
        colors: [_navy, Color(0xFF244A91)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                DateFormat('EEEE, dd MMM yyyy').format(_now),
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ),
            IconButton(
              onPressed: widget.refresh,
              tooltip: 'Refresh dashboard',
              icon: const Icon(Icons.refresh, color: Colors.white),
            ),
          ],
        ),
        const Text(
          'Welcome back,',
          style: TextStyle(color: Colors.white70, fontSize: 15),
        ),
        const SizedBox(height: 5),
        Text(
          p.name,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 25,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          '${p.scope['department']}  /  Year ${p.scope['year']}  /  Section ${p.scope['section']}',
          style: const TextStyle(color: Colors.white, fontSize: 13),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final item in [p.className, p.registerNo])
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF36548B),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  item,
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
          ],
        ),
      ],
    ),
  );

  Widget
  _attendanceMetric() => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _attendance,
    builder: (context, s) {
      void open() => _open(const AttendanceDashboardScreen());
      if (s.hasError) {
        return _metric(
          'Attendance',
          '—',
          'Unable to load',
          Icons.fact_check,
          _muted,
          open,
        );
      }
      if (!s.hasData) {
        return _metric(
          'Attendance',
          '…',
          'Loading records',
          Icons.fact_check,
          _muted,
          open,
        );
      }
      final data = s.data!;
      final result = PerformanceAnalysisService.summarizeAttendance(
        p.uid,
        data.docs,
      );
      final t = result.overall;
      final rate = t.rate;
      final color = rate == null
          ? _muted
          : rate < .75
          ? Colors.red.shade700
          : _green;
      final detail = rate == null
          ? (data.metadata.isFromCache
                ? 'Cached records unavailable'
                : 'No valid records')
          : '${t.present}/${t.total} present${data.metadata.isFromCache || data.metadata.hasPendingWrites ? ' · cached/pending' : ''}';
      return _metric(
        'Attendance',
        rate == null ? '—' : '${(rate * 100).toStringAsFixed(1)}%',
        detail,
        Icons.fact_check,
        color,
        open,
      );
    },
  );

  Widget _subjectMetric() => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _subjects,
    builder: (context, s) => _metric(
      'My subjects',
      s.hasError
          ? '—'
          : !s.hasData
          ? '…'
          : '${s.data!.docs.length}',
      s.hasError
          ? 'Unable to load'
          : !s.hasData
          ? 'Loading records'
          : s.data!.metadata.isFromCache
          ? 'Cached class subjects'
          : 'Assigned to your class',
      Icons.menu_book,
      _navy,
      () => _open(const SubjectsScreen()),
    ),
  );

  Widget _leaveMetric() => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _leaves,
    builder: (context, s) {
      final count = s.data?.docs
          .where((d) => _text(d.data()['status']).toLowerCase() == 'pending')
          .length;
      return _metric(
        'Pending leave',
        s.hasError
            ? '—'
            : count == null
            ? '…'
            : '$count',
        s.hasError
            ? 'Unable to load'
            : !s.hasData
            ? 'Loading requests'
            : s.data!.metadata.isFromCache
            ? 'Cached requests'
            : 'Awaiting approval',
        Icons.event_available,
        _purple,
        () => _open(const LeaveStatusScreen()),
      );
    },
  );

  Widget _assignmentMetric(
    AsyncSnapshot<PerformanceSource<AssignmentAnalysis>> s,
  ) {
    final data = s.data?.data;
    final available = data?.submissionsAvailable == true;
    final count = available
        ? data!.items.where((x) => x.submitted == false).length
        : null;
    return _metric(
      'Assignments',
      s.hasError || (s.hasData && count == null)
          ? '—'
          : count == null
          ? '…'
          : '$count',
      s.hasError || (s.hasData && data == null)
          ? 'Unable to load'
          : !s.hasData
          ? 'Loading tasks'
          : !available
          ? 'Submission status unavailable'
          : 'Not submitted · refresh to update',
      Icons.assignment,
      const Color(0xFFB05D15),
      () => _open(const AssignmentScreen()),
    );
  }

  Widget _today() => StreamBuilder<ClassTimetable?>(
    stream: _schedule,
    builder: (context, s) {
      Widget body;
      if (s.hasError) {
        body = _note('Unable to load your class timetable.');
      } else if (s.connectionState == ConnectionState.waiting) {
        body = _note('Loading published timetable…');
      } else if (s.data == null) {
        body = _note('No timetable published for your class yet.');
      } else {
        final periods =
            s.data!.periods.where((x) => x.weekday == _now.weekday).toList()
              ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
        final minute = _now.hour * 60 + _now.minute;
        final current = periods
            .where((x) => x.startMinute <= minute && minute < x.endMinute)
            .toList();
        final upcoming = periods.where((x) => x.startMinute > minute).toList();
        final next = current.isNotEmpty
            ? current.first
            : upcoming.isNotEmpty
            ? upcoming.first
            : null;
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _note('${periods.length} scheduled periods today · IST'),
            const SizedBox(height: 10),
            if (next != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF3FE),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      current.isNotEmpty ? 'CURRENT CLASS' : 'NEXT CLASS',
                      style: const TextStyle(
                        color: _navy,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      next.subjectName,
                      style: const TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                      ),
                    ),
                    _note(
                      'Hour ${next.periodNumber} · ${_clock(next.startMinute)}–${_clock(next.endMinute)}',
                    ),
                    if (next.teacherName.trim().isNotEmpty)
                      _note(next.teacherName),
                  ],
                ),
              )
            else
              _note(
                periods.isEmpty
                    ? 'No classes scheduled today.'
                    : 'All scheduled classes have ended.',
              ),
            for (final period in periods.take(4))
              Padding(
                padding: const EdgeInsets.only(top: 11),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 88,
                      child: Text(
                        '${_clock(period.startMinute)}–${_clock(period.endMinute)}',
                        style: const TextStyle(color: _muted, fontSize: 11),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        'H${period.periodNumber}  ${period.subjectName}',
                        style: const TextStyle(color: _ink, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            if (periods.length > 4)
              TextButton(
                onPressed: () => _open(const TimetableViewerScreen()),
                child: Text('View all ${periods.length} periods'),
              ),
          ],
        );
      }
      return _panel(body);
    },
  );

  Widget _action(String title, IconData icon, Color color, Widget page) =>
      Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _open(page),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _line),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F3FA),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: color, size: 21),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _wrap(List<Widget> children) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 680
          ? 4
          : constraints.maxWidth >= 310
          ? 2
          : 1;
      final width = (constraints.maxWidth - (columns - 1) * 10) / columns;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: children
            .map((w) => SizedBox(width: width, child: w))
            .toList(),
      );
    },
  );

  Widget _deadlines(AsyncSnapshot<PerformanceSource<AssignmentAnalysis>> s) {
    final data = s.data?.data;
    if (s.hasError || (s.hasData && data == null)) {
      return _panel(
        _note('Assignment records could not be loaded. Refresh to retry.'),
      );
    }
    if (data == null) return _panel(_note('Loading assignment deadlines…'));
    if (!data.submissionsAvailable) {
      return _panel(
        _note(
          'Submission status is unavailable. Open Assignments to verify your work.',
        ),
      );
    }
    final outstanding = data.items
        .where((x) => x.submitted == false && x.due != null)
        .take(3)
        .toList();
    if (outstanding.isEmpty) {
      return _panel(
        _note('No unsubmitted assignments with recorded deadlines.'),
      );
    }
    return _panel(
      Column(
        children: [
          for (final task in outstanding)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                Icons.assignment,
                color: task.due!.isBefore(DateTime.now())
                    ? Colors.red.shade700
                    : _navy,
              ),
              title: Text(
                task.title,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: _ink,
                ),
              ),
              subtitle: Text(
                '${task.subject}\n${DateFormat('dd MMM yyyy, HH:mm').format(task.due!.toUtc().add(const Duration(minutes: 330)))} IST · ${task.due!.isBefore(DateTime.now()) ? 'Overdue' : 'Pending'}',
              ),
              isThreeLine: true,
              onTap: () => _open(const AssignmentScreen()),
            ),
        ],
      ),
    );
  }

  Widget _news() => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _announcements,
    builder: (context, s) {
      if (s.hasError) {
        return _panel(_note('Campus announcements could not be loaded.'));
      }
      if (!s.hasData) return _panel(_note('Loading announcements…'));
      final docs = s.data!.docs.where((doc) {
        final expiry = doc.data()['expiryAt'];
        return expiry is Timestamp && expiry.toDate().isAfter(DateTime.now());
      }).toList();
      int stamp(Map<String, dynamic> data) {
        final v = data['createdAt'];
        return v is Timestamp ? v.millisecondsSinceEpoch : 0;
      }

      docs.sort((a, b) {
        final pin = (b.data()['isPinned'] == true ? 1 : 0).compareTo(
          a.data()['isPinned'] == true ? 1 : 0,
        );
        return pin != 0 ? pin : stamp(b.data()).compareTo(stamp(a.data()));
      });
      if (docs.isEmpty) {
        return _panel(
          _note(
            s.data!.metadata.isFromCache
                ? 'No cached announcements available.'
                : 'No active campus announcements.',
          ),
        );
      }
      return Column(
        children: [
          if (s.data!.metadata.isFromCache)
            _note('Showing cached announcements'),
          for (final doc in docs.take(_allAnnouncements ? docs.length : 3))
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: _panel(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          doc.data()['isPinned'] == true
                              ? Icons.push_pin
                              : Icons.campaign,
                          color: _navy,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _text(doc.data()['title']).isEmpty
                                ? 'Untitled announcement'
                                : _text(doc.data()['title']),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: _ink,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _text(doc.data()['message']),
                      style: const TextStyle(color: _ink, height: 1.45),
                    ),
                    const SizedBox(height: 8),
                    _note(_date(doc.data()['createdAt'])),
                  ],
                ),
              ),
            ),
          if (docs.length > 3)
            TextButton(
              onPressed: () =>
                  setState(() => _allAnnouncements = !_allAnnouncements),
              child: Text(
                _allAnnouncements ? 'Show fewer' : 'Show all announcements',
              ),
            ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    if (FirebaseAuth.instance.currentUser?.uid != p.uid) {
      return const SizedBox.shrink();
    }
    return FutureBuilder<PerformanceSource<AssignmentAnalysis>>(
      future: _assignments,
      builder: (context, assignmentSnapshot) => RefreshIndicator(
        onRefresh: widget.refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
          children: [
            _hero(),
            _heading(
              'Academic overview',
              action: 'Details',
              onTap: () => _open(const AcademicDashboardScreen()),
            ),
            _wrap([
              _attendanceMetric(),
              _subjectMetric(),
              _assignmentMetric(assignmentSnapshot),
              _leaveMetric(),
            ]),
            const SizedBox(height: 8),
            _note(
              'Attendance: all recorded history; only Present counts as attended.',
            ),
            _heading(
              "Today's timetable",
              action: 'Full timetable',
              onTap: () => _open(const TimetableViewerScreen()),
            ),
            _today(),
            _heading('Quick actions'),
            _wrap([
              _action(
                'Scan attendance QR',
                Icons.qr_code_scanner,
                _navy,
                const QRScannerScreen(),
              ),
              _action(
                'My subjects',
                Icons.menu_book,
                _navy,
                const SubjectsScreen(),
              ),
              _action(
                'Semester results',
                Icons.school,
                const Color(0xFF245D91),
                const StudentResultsScreen(),
              ),
              _action(
                'Study materials',
                Icons.folder_open,
                const Color(0xFFB45309),
                const StudyMaterialsScreen(),
              ),
              _action(
                'Assignments',
                Icons.assignment,
                _navy,
                const AssignmentScreen(),
              ),
              _action(
                'Apply for leave',
                Icons.event_available,
                _purple,
                const LeaveRequestScreen(),
              ),
              _action(
                'Leave status',
                Icons.assignment_turned_in,
                _purple,
                const LeaveStatusScreen(),
              ),
              _action(
                'Apply for OD',
                Icons.assignment_add,
                _green,
                const ODRequestScreen(),
              ),
              _action(
                'My OD requests',
                Icons.fact_check,
                _green,
                const ODStatusScreen(),
              ),
              _action(
                'Attendance details',
                Icons.bar_chart,
                _navy,
                const AttendanceDashboardScreen(),
              ),
            ]),
            const SizedBox(height: 22),
            Material(
              color: _purple,
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => _open(
                  Scaffold(
                    appBar: AppBar(
                      title: const Text('SparkAI'),
                      backgroundColor: _purple,
                      foregroundColor: Colors.white,
                    ),
                    body: const SparkAIScreen(),
                  ),
                ),
                child: const Padding(
                  padding: EdgeInsets.all(18),
                  child: Row(
                    children: [
                      Icon(Icons.auto_awesome, color: Colors.white, size: 32),
                      SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Learn with SparkAI',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Study, revise, practise and plan',
                              style: TextStyle(color: Colors.white70),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right, color: Colors.white),
                    ],
                  ),
                ),
              ),
            ),
            _heading(
              'Assignment deadlines',
              action: 'View all',
              onTap: () => _open(const AssignmentScreen()),
            ),
            _deadlines(assignmentSnapshot),
            _heading('Campus announcements'),
            _news(),
          ],
        ),
      ),
    );
  }
}
