import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../services/performance_analysis_service.dart';
import '../screens/student/events_screen.dart';
import '../screens/student/leave_status_screen.dart';

import 'performance_analysis_screen.dart';
import 'study_planner_screen.dart';

const _purple = Color(0xFF6B4FD3);
const _background = Color(0xFFF7F5FA);
const _green = Color(0xFF15966B);
const _blue = Color(0xFF2476D2);
const _orange = Color(0xFFB86B18);
const _red = Color(0xFFB94040);

String _percent(double? rate) {
  return rate == null ? 'Unavailable' : '${(rate * 100).toStringAsFixed(1)}%';
}

// ==========================================
// LEAVE SUMMARY MODEL
// ==========================================

class _LeaveSummary {
  final int pending;
  final int approved;
  final int rejected;
  final int other;

  const _LeaveSummary(this.pending, this.approved, this.rejected, this.other);

  int get total => pending + approved + rejected + other;
}

// ==========================================
// COMBINED ACADEMIC DATA
// ==========================================

class _AcademicData {
  final PerformanceSnapshot activity;

  final PerformanceSource<_LeaveSummary> leaves;

  const _AcademicData(this.activity, this.leaves);
}

// ==========================================
// LOAD AUTHORIZED STUDENT RECORDS
// ==========================================

Future<_AcademicData> _loadDashboard(String uid) async {
  final activity = await PerformanceAnalysisService.load();

  if (activity.uid != uid || FirebaseAuth.instance.currentUser?.uid != uid) {
    throw StateError('Account changed.');
  }

  PerformanceSource<_LeaveSummary> leaves;

  try {
    final records = await FirebaseFirestore.instance
        .collection('leave_requests')
        .where('studentUid', isEqualTo: uid)
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 25));

    int pending = 0;
    int approved = 0;
    int rejected = 0;
    int other = 0;

    for (final doc in records.docs) {
      final record = doc.data();

      if (record['studentUid'] != uid) {
        continue;
      }

      final status = record['status']?.toString().trim().toLowerCase();

      switch (status) {
        case 'pending':
          pending++;
          break;

        case 'approved':
          approved++;
          break;

        case 'rejected':
          rejected++;
          break;

        default:
          other++;
      }
    }

    leaves = PerformanceSource<_LeaveSummary>(
      _LeaveSummary(pending, approved, rejected, other),
    );
  } on FirebaseException catch (e) {
    leaves = PerformanceSource<_LeaveSummary>(
      null,
      e.code == 'permission-denied'
          ? 'Leave records are not permitted by '
                'the current database rules.'
          : 'Leave records could not be loaded.',
    );
  } catch (_) {
    leaves = const PerformanceSource<_LeaveSummary>(
      null,
      'Leave records unavailable.',
    );
  }

  if (FirebaseAuth.instance.currentUser?.uid != uid) {
    throw StateError('Account changed.');
  }

  return _AcademicData(activity, leaves);
}

// ==========================================
// ACADEMIC DASHBOARD ENTRY POINT
// ==========================================

class AcademicDashboardScreen extends StatelessWidget {
  const AcademicDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      initialData: FirebaseAuth.instance.currentUser,
      builder: (context, snapshot) {
        final user = snapshot.data;

        if (user == null ||
            FirebaseAuth.instance.currentUser?.uid != user.uid) {
          return const Scaffold(
            body: Center(child: Text('Sign in to view academic activity.')),
          );
        }

        return _StudentAcademicDashboard(
          key: ValueKey(user.uid),
          uid: user.uid,
        );
      },
    );
  }
}

// ==========================================
// STUDENT DASHBOARD
// ==========================================

class _StudentAcademicDashboard extends StatefulWidget {
  final String uid;

  const _StudentAcademicDashboard({super.key, required this.uid});

  @override
  State<_StudentAcademicDashboard> createState() =>
      _StudentAcademicDashboardState();
}

class _StudentAcademicDashboardState extends State<_StudentAcademicDashboard> {
  late Future<_AcademicData> _future;

  bool _refreshing = false;

  @override
  void initState() {
    super.initState();

    _future = _loadDashboard(widget.uid);
  }

  Future<void> _refresh() async {
    if (_refreshing) {
      return;
    }

    final future = _loadDashboard(widget.uid);

    setState(() {
      _refreshing = true;
      _future = future;
    });

    try {
      await future;
    } catch (_) {
      // FutureBuilder handles the error state.
    } finally {
      if (mounted) {
        setState(() {
          _refreshing = false;
        });
      }
    }
  }

  void _open(Widget page) {
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
      return;
    }

    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  // ========================================
  // SHARED UI COMPONENTS
  // ========================================

  Widget _panel(
    String title,
    IconData icon,
    Widget child, {
    Color color = _purple,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.14)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  Widget _note(String value) {
    return Text(
      value,
      style: const TextStyle(fontSize: 12, height: 1.5, color: Colors.grey),
    );
  }

  Widget _metric(String label, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(color: color, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(
    String title,
    String value,
    String subtitle,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: color.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 26),
          const SizedBox(height: 10),
          Text(
            value,
            style: TextStyle(
              fontSize: 23,
              color: color,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 5),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 5),
          _note(subtitle),
        ],
      ),
    );
  }

  // ========================================
  // DASHBOARD HEADER
  // ========================================

  Widget _header(_AcademicData data) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(23),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF5535B0), Color(0xFF9276E8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(23),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.school_outlined, size: 43, color: Colors.white),
          const SizedBox(height: 12),
          const Text(
            'Your academic journey',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Track your recorded activity, stay '
            'organized and choose your next '
            'learning step.',
            style: TextStyle(color: Colors.white, height: 1.5),
          ),
          const SizedBox(height: 12),
          Text(
            'Activity refreshed: '
            '${DateFormat('dd MMM yyyy, HH:mm').format(data.activity.loadedAt)}',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }

  // ========================================
  // ACADEMIC OVERVIEW
  // ========================================

  Widget _overview(_AcademicData data) {
    final attendance = data.activity.attendance.data?.overall;

    final assignments = data.activity.assignments.data;

    final leaves = data.leaves.data;

    final doubts = data.activity.doubts.data;

    final submissionText =
        assignments == null || !assignments.submissionsAvailable
        ? 'Unavailable'
        : '${assignments.count('Submitted')}'
              '/${assignments.items.length}';

    final doubtCount = doubts == null
        ? 'Unavailable'
        : '${doubts.values.fold<int>(0, (total, questionCount) => total + questionCount)}';

    final tiles = <Widget>[
      _tile(
        'Recorded attendance',
        _percent(attendance?.rate),
        attendance == null
            ? 'Records unavailable'
            : '${attendance.total} valid records',
        Icons.calendar_today,
        _green,
      ),
      _tile(
        'Submitted assignments',
        submissionText,
        'Class-targeted work only',
        Icons.assignment_turned_in_outlined,
        _blue,
      ),
      _tile(
        'AI questions',
        doubtCount,
        'Recorded learning activity',
        Icons.question_answer_outlined,
        _purple,
      ),
      _tile(
        'Pending leave requests',
        leaves == null ? 'Unavailable' : '${leaves.pending}',
        'Student-linked requests',
        Icons.description_outlined,
        _orange,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 760
            ? 4
            : constraints.maxWidth >= 350
            ? 2
            : 1;

        final width = (constraints.maxWidth - (columns - 1) * 12) / columns;

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: tiles.map((tile) {
            return SizedBox(width: width, child: tile);
          }).toList(),
        );
      },
    );
  }

  // ========================================
  // ATTENDANCE BREAKDOWN
  // ========================================

  Widget _attendance(_AcademicData data) {
    final records = data.activity.attendance.data;

    final attendance = records?.overall;

    if (attendance == null) {
      return _panel(
        'Attendance breakdown',
        Icons.calendar_today,
        Text(
          data.activity.attendance.error ?? 'Attendance records unavailable.',
        ),
        color: _green,
      );
    }

    final rate = attendance.rate;

    return _panel(
      'Attendance breakdown',
      Icons.calendar_today,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _percent(rate),
            style: const TextStyle(
              color: _green,
              fontSize: 30,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),

          if (rate != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LinearProgressIndicator(
                value: rate,
                color: _green,
                minHeight: 10,
                backgroundColor: const Color(0xFFE4F3EA),
              ),
            ),

          if (rate == null) const Text('No valid attendance records yet.'),

          const SizedBox(height: 16),

          _metric('Total recorded classes', '${attendance.total}', _purple),
          _metric('Present', '${attendance.present}', _green),
          _metric('Late', '${attendance.late}', _orange),
          _metric('Absent', '${attendance.absent}', _red),
          _metric('Leave', '${attendance.leave}', _blue),

          const Divider(height: 24),

          _note(
            'Recorded attendance = (present + late) '
            'divided by all valid recorded statuses. '
            'This is not an official examination '
            'eligibility calculation.',
          ),

          if (records != null && records.ignored > 0) ...[
            const SizedBox(height: 8),
            _note(
              '${records.ignored} invalid or '
              'duplicate records excluded.',
            ),
          ],
        ],
      ),
      color: _green,
    );
  }

  // ========================================
  // ASSIGNMENT WORKLOAD
  // ========================================

  Widget _assignments(_AcademicData data) {
    final assignments = data.activity.assignments.data;

    if (assignments == null) {
      return _panel(
        'Assignment workload',
        Icons.assignment_outlined,
        Text(
          data.activity.assignments.error ?? 'Assignment records unavailable.',
        ),
        color: _blue,
      );
    }

    final outstanding = assignments.items
        .where(
          (item) =>
              item.status == 'Overdue' ||
              item.status == 'Pending' ||
              item.status == 'No deadline',
        )
        .take(5);

    return _panel(
      'Assignment workload',
      Icons.assignment_outlined,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _metric(
            'Class-targeted assignments',
            '${assignments.items.length}',
            _blue,
          ),

          if (assignments.submissionsAvailable) ...[
            _metric('Submitted', '${assignments.count('Submitted')}', _green),
            _metric('Pending', '${assignments.count('Pending')}', _purple),
            _metric('Overdue', '${assignments.count('Overdue')}', _red),
            _metric(
              'No deadline',
              '${assignments.count('No deadline')}',
              _orange,
            ),

            if (assignments.items.isNotEmpty) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value:
                    assignments.count('Submitted') / assignments.items.length,
                color: _blue,
                minHeight: 8,
              ),
              const SizedBox(height: 10),
              _note('Individual assignment submission progress.'),
            ],

            if (outstanding.isNotEmpty) ...[
              const Divider(height: 30),
              const Text(
                'Outstanding academic work',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),

              ...outstanding.map((item) {
                final overdue = item.status == 'Overdue';

                final deadline = item.due == null
                    ? 'Deadline unavailable'
                    : DateFormat('dd MMM yyyy, HH:mm').format(item.due!);

                return Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: overdue ? const Color(0xFFFFEEEE) : _background,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 5),
                      Text(item.subject),
                      const SizedBox(height: 5),
                      _note(deadline),
                      const SizedBox(height: 8),
                      Text(
                        item.status,
                        style: TextStyle(
                          color: overdue ? _red : _blue,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ] else
            const Text(
              'Submission records unavailable. '
              'Completion and overdue counts '
              'cannot be determined.',
            ),

          if (assignments.items.isEmpty)
            const Text(
              'No explicitly class-targeted '
              'assignments found.',
            ),

          const SizedBox(height: 12),

          _note(
            'Based on individual UID-linked submissions, '
            'not assignment document status. Legacy or '
            'unscoped records may be excluded.',
          ),
        ],
      ),
      color: _blue,
    );
  }

  // ========================================
  // SUBJECT-WISE LEARNING ACTIVITY
  // ========================================

  Widget _subjectActivity(_AcademicData data) {
    final attendance = data.activity.attendance.data;

    final doubts = data.activity.doubts.data;

    final subjects = <String>{
      if (attendance != null) ...attendance.subjects.keys,
      if (doubts != null) ...doubts.keys,
    }.toList()..sort();

    return _panel(
      'Subject activity',
      Icons.menu_book_outlined,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (subjects.isEmpty)
            const Text('No subject-linked activity available.'),

          ...subjects.take(6).map((subject) {
            final rate = attendance?.subjects[subject]?.rate;

            final questions = doubts == null
                ? 'Unavailable'
                : '${doubts[subject] ?? 0}';

            return Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    subject,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('Attendance: ${_percent(rate)}'),
                  const SizedBox(height: 4),
                  Text(
                    'AI questions: $questions',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),

                  if (rate != null) ...[
                    const SizedBox(height: 10),
                    LinearProgressIndicator(
                      value: rate,
                      color: _purple,
                      minHeight: 7,
                    ),
                  ],
                ],
              ),
            );
          }),

          if (subjects.length > 6)
            Text(
              '${subjects.length - 6} more subject '
              'labels in Performance Analysis.',
            ),

          _note(
            'Grouped by recorded subject labels. '
            'Question counts are not marks or '
            'evidence of weak academic ability.',
          ),

          const SizedBox(height: 8),

          TextButton.icon(
            onPressed: () {
              _open(const PerformanceAnalysisScreen());
            },
            icon: const Icon(Icons.analytics_outlined),
            label: const Text('View all performance details'),
          ),
        ],
      ),
    );
  }

  // ========================================
  // LOCAL SMART LEARNING PRIORITIES
  // ========================================

  Widget _priorities(_AcademicData data) {
    final attendance = data.activity.attendance.data?.overall;

    final assignments = data.activity.assignments.data;

    final leaves = data.leaves.data;

    final tasks = <String>[];

    if (attendance?.rate == null) {
      tasks.add(
        'Check whether your attendance records '
        'are available and complete.',
      );
    } else if (attendance!.rate! < 0.75) {
      tasks.add(
        'Review your recorded attendance with '
        'your mentor and confirm the actual '
        'institutional attendance requirement.',
      );
    }

    if (assignments == null || !assignments.submissionsAvailable) {
      tasks.add(
        'Check your assignment list and '
        'submission records directly.',
      );
    } else {
      final overdue = assignments.count('Overdue');
      final pending = assignments.count('Pending');
      final undated = assignments.count('No deadline');

      if (overdue > 0) {
        tasks.add(
          'Review $overdue recorded overdue '
          'assignments and contact the teacher '
          'if needed.',
        );
      }

      if (pending > 0) {
        tasks.add(
          'Schedule time for $pending pending '
          'assignments.',
        );
      }

      if (undated > 0) {
        tasks.add(
          'Confirm deadlines for $undated '
          'unsubmitted assignments.',
        );
      }
    }

    if (leaves != null && leaves.pending > 0) {
      tasks.add(
        'Check the status of your '
        '${leaves.pending} pending leave requests.',
      );
    }

    tasks.add(
      'Choose one topic, revise it and attempt '
      'practice questions to assess your understanding.',
    );

    return _panel(
      'Today\'s learning priorities',
      Icons.lightbulb_outline,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ...tasks.map((task) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.arrow_right_rounded, color: _orange),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(task, style: const TextStyle(height: 1.5)),
                  ),
                ],
              ),
            );
          }),

          const Divider(),

          _note(
            'Recommendations are calculated locally. '
            'The 75% attendance reference is a '
            'planning flag, not an official rule.',
          ),
        ],
      ),
      color: _orange,
    );
  }

  // ========================================
  // LEAVE REQUEST SUMMARY
  // ========================================

  Widget _leaves(_AcademicData data) {
    final leaves = data.leaves.data;

    return _panel(
      'Leave requests',
      Icons.description_outlined,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (leaves == null)
            Text(data.leaves.error ?? 'Leave records unavailable.')
          else ...[
            _metric('Total requests', '${leaves.total}', _purple),
            _metric('Pending', '${leaves.pending}', _orange),
            _metric('Approved', '${leaves.approved}', _green),
            _metric('Rejected', '${leaves.rejected}', _red),

            if (leaves.other > 0)
              _metric('Other status', '${leaves.other}', _blue),
          ],

          const SizedBox(height: 8),

          TextButton.icon(
            onPressed: () {
              _open(const LeaveStatusScreen());
            },
            icon: const Icon(Icons.open_in_new),
            label: const Text('Open leave status'),
          ),
        ],
      ),
    );
  }

  // ========================================
  // ACADEMIC WORKSPACE SHORTCUTS
  // ========================================

  Widget _link(
    String title,
    String subtitle,
    IconData icon,
    Widget destination,
  ) {
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: _purple.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: _purple),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: () {
          _open(destination);
        },
      ),
    );
  }

  // ========================================
  // COMPLETE DASHBOARD CONTENT
  // ========================================

  Widget _content(_AcademicData data) {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.all(16),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _header(data),

                  const SizedBox(height: 22),

                  const Text(
                    'Academic overview',
                    style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 12),

                  _overview(data),

                  const SizedBox(height: 18),

                  _priorities(data),

                  _attendance(data),

                  _assignments(data),

                  _subjectActivity(data),

                  _leaves(data),

                  _panel(
                    'Official marks and results',
                    Icons.school_outlined,
                    const Text(
                      'Official examination marks and '
                      'CGPA are currently unavailable. '
                      'A verified results data source '
                      'has not been connected.',
                    ),
                  ),

                  const SizedBox(height: 10),

                  const Text(
                    'Academic workspaces',
                    style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 12),

                  _link(
                    'Performance Analysis',
                    'Detailed academic activity '
                        'reports and improvement plans.',
                    Icons.analytics_outlined,
                    const PerformanceAnalysisScreen(),
                  ),

                  _link(
                    'Study Planner',
                    'Organize your daily study schedule.',
                    Icons.event_note,
                    const StudyPlannerScreen(),
                  ),

                  _link(
                    'Academic Events',
                    'View the existing academic '
                        'events workspace.',
                    Icons.event_available,
                    const _EventsPage(),
                  ),

                  const SizedBox(height: 10),

                  _note(
                    'No automatic AI requests. '
                    'Records are read-only and may '
                    'include earlier academic terms. '
                    'Only available UID-linked '
                    'activity is summarized.',
                  ),

                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ========================================
  // LOADING AND ERROR HANDLING
  // ========================================

  Widget _errorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 48, color: _orange),
            const SizedBox(height: 14),
            const Text(
              'Unable to load academic activity',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            const Text(
              'Check your internet connection '
              'or student profile and try again.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: _refreshing ? null : _refresh,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _purple,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,

      appBar: AppBar(
        title: const Text('Academic Dashboard'),
        backgroundColor: _purple,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            onPressed: _refreshing ? null : _refresh,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh academic records',
          ),
        ],
      ),

      body: SafeArea(
        child: FutureBuilder<_AcademicData>(
          future: _future,
          builder: (context, snapshot) {
            if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
              return const Center(
                child: Text('Account changed. Reopen this screen.'),
              );
            }

            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: _purple),
                    SizedBox(height: 18),
                    Text('Loading academic records...'),
                  ],
                ),
              );
            }

            if (snapshot.hasError || !snapshot.hasData) {
              return _errorView();
            }

            return _content(snapshot.data!);
          },
        ),
      ),
    );
  }
}

// ==========================================
// EXISTING EVENTS WORKSPACE WRAPPER
// ==========================================

class _EventsPage extends StatelessWidget {
  const _EventsPage();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Academic Events'),
        backgroundColor: _purple,
        foregroundColor: Colors.white,
      ),
      body: const SafeArea(child: EventsScreen()),
    );
  }
}
