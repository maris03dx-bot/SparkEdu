import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../services/performance_analysis_service.dart';
import '../services/spark_ai_service.dart';

const _purple = Color(0xFF6B4FD3);
const _background = Color(0xFFF7F5FA);
const _green = Color(0xFF15966B);
String _pct(double? value) =>
    value == null ? 'Unavailable' : '${(value * 100).toStringAsFixed(1)}%';

Widget _panel(String title, Widget child) => Container(
  width: double.infinity,
  margin: const EdgeInsets.only(bottom: 14),
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: const Color(0xFFE9E4F2)),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.bold,
          color: _purple,
        ),
      ),
      const SizedBox(height: 12),
      child,
    ],
  ),
);
Widget _bar(String label, AttendanceTotals data) => Padding(
  padding: const EdgeInsets.only(bottom: 16),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      Text(
        '${_pct(data.rate)}  |  ${data.present + data.late}/${data.total} recorded',
      ),
      const SizedBox(height: 8),
      if (data.rate != null)
        LinearProgressIndicator(value: data.rate, color: _green),
    ],
  ),
);
Widget _note(String text) => Text(
  text,
  style: const TextStyle(color: Colors.grey, fontSize: 12, height: 1.5),
);

class PerformanceAnalysisScreen extends StatefulWidget {
  const PerformanceAnalysisScreen({super.key});
  @override
  State<PerformanceAnalysisScreen> createState() =>
      _PerformanceAnalysisScreenState();
}

class _PerformanceAnalysisScreenState extends State<PerformanceAnalysisScreen> {
  late Future<PerformanceSnapshot> _future;
  @override
  void initState() {
    super.initState();
    _future = PerformanceAnalysisService.load();
  }

  void _refresh() => setState(() {
    _future = PerformanceAnalysisService.load();
  });
  void _open(Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  Widget _tile(String title, String subtitle, IconData icon, Widget screen) =>
      Card(
        color: Colors.white,
        child: ListTile(
          leading: Icon(icon, color: _purple),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _open(screen),
        ),
      );
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _background,
    appBar: AppBar(
      title: const Text('Performance Analysis'),
      backgroundColor: _purple,
      foregroundColor: Colors.white,
      actions: [
        IconButton(
          onPressed: _refresh,
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh records',
        ),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder<PerformanceSnapshot>(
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
                    const Text(
                      'Unable to load the student profile or academic records.',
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
          final data = snapshot.data!;
          if (FirebaseAuth.instance.currentUser?.uid != data.uid) {
            return const Center(
              child: Text('Account changed. Reopen this screen.'),
            );
          }
          final attendance = data.attendance.data;
          final assignments = data.assignments.data;
          final doubts = data.doubts.data;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: _purple,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.analytics, color: Colors.white, size: 40),
                    SizedBox(height: 12),
                    Text(
                      'Understand your progress',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Your recorded academic activities, without invented scores.',
                      style: TextStyle(color: Colors.white),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _panel(
                'Academic overview',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _metric(
                      'Recorded attendance',
                      _pct(attendance?.overall.rate),
                    ),
                    if (data.attendance.error != null)
                      _note(data.attendance.error!),
                    _metric(
                      'Class-targeted assignments',
                      assignments == null
                          ? 'Unavailable'
                          : '${assignments.items.length}',
                    ),
                    _metric(
                      'Submitted assignments',
                      assignments == null || !assignments.submissionsAvailable
                          ? 'Unavailable'
                          : '${assignments.count('Submitted')}',
                    ),
                    _metric(
                      'Recorded AI doubts',
                      doubts == null
                          ? 'Unavailable'
                          : '${doubts.values.fold<int>(0, (a, b) => a + b)}',
                    ),
                    _metric('Official exam marks / CGPA', 'Unavailable'),
                    _note(
                      'Server read: ${DateFormat('dd MMM yyyy, HH:mm').format(data.loadedAt)}. Historical records may include previous terms.',
                    ),
                  ],
                ),
              ),
              _tile(
                'Subject Activity',
                'Recorded attendance and question counts',
                Icons.menu_book,
                _SubjectScreen(data: data),
              ),
              _tile(
                'Attendance Analysis',
                'Status breakdown and subject rates',
                Icons.calendar_today,
                _AttendanceScreen(data: data),
              ),
              _tile(
                'Assignment Analysis',
                'Class-targeted work and submission status',
                Icons.assignment,
                _AssignmentScreen(data: data),
              ),
              _tile(
                'Learning Focus',
                'Review subjects you asked questions about',
                Icons.lightbulb_outline,
                _FocusScreen(data: data),
              ),
              _tile(
                'Progress Tracker',
                'Monthly recorded attendance',
                Icons.show_chart,
                _ProgressScreen(data: data),
              ),
              _tile(
                'Improvement Plan',
                'Local priorities and optional generic AI guidance',
                Icons.auto_awesome,
                _ImprovementScreen(data: data),
              ),
              _tile(
                'Performance Report',
                'Copy a local academic activity summary',
                Icons.description_outlined,
                _ReportScreen(data: data),
              ),
              _note(
                'Records are read-only. No official marks source is verified. Activity counts are not grades or proof of mastery.',
              ),
            ],
          );
        },
      ),
    ),
  );
}

Widget _metric(String label, String value) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 9),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: Text(label)),
      const SizedBox(width: 12),
      Flexible(
        child: Text(
          value,
          textAlign: TextAlign.end,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    ],
  ),
);

class _DetailPage extends StatelessWidget {
  final String title;
  final PerformanceSnapshot data;
  final List<Widget> children;
  const _DetailPage({
    required this.title,
    required this.data,
    required this.children,
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _background,
    appBar: AppBar(
      title: Text(title),
      backgroundColor: _purple,
      foregroundColor: Colors.white,
    ),
    body: SafeArea(
      child: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, snapshot) {
          if (FirebaseAuth.instance.currentUser?.uid != data.uid) {
            return const Center(
              child: Text('Account changed. Reopen Performance Analysis.'),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: children,
          );
        },
      ),
    ),
  );
}

class _AttendanceScreen extends StatelessWidget {
  final PerformanceSnapshot data;
  const _AttendanceScreen({required this.data});
  @override
  Widget build(BuildContext context) {
    final a = data.attendance.data;
    return _DetailPage(
      title: 'Attendance Analysis',
      data: data,
      children: [
        if (a == null)
          _panel(
            'Unavailable',
            Text(data.attendance.error ?? 'No records loaded.'),
          )
        else ...[
          _panel(
            'Overall recorded attendance',
            Column(
              children: [
                _bar('Attendance', a.overall),
                _metric('Present', '${a.overall.present}'),
                _metric('Late', '${a.overall.late}'),
                _metric('Absent', '${a.overall.absent}'),
                _metric('Leave', '${a.overall.leave}'),
              ],
            ),
          ),
          _panel(
            'By subject',
            Column(
              children: [
                if (a.subjects.isEmpty) const Text('No valid records.'),
                ...a.subjects.entries.map((e) => _bar(e.key, e.value)),
              ],
            ),
          ),
          _note(
            'Formula: (present + late) / (present + late + absent + leave). This is a recorded-attendance indicator, not a verified institutional eligibility calculation. UID-linked records only. ${a.ignored} invalid or duplicate records excluded.',
          ),
        ],
      ],
    );
  }
}

class _AssignmentScreen extends StatelessWidget {
  final PerformanceSnapshot data;
  const _AssignmentScreen({required this.data});
  @override
  Widget build(BuildContext context) {
    final a = data.assignments.data;
    return _DetailPage(
      title: 'Assignment Analysis',
      data: data,
      children: [
        if (a == null)
          _panel(
            'Unavailable',
            Text(data.assignments.error ?? 'No records loaded.'),
          )
        else ...[
          _panel(
            'Class-targeted workload',
            Column(
              children: [
                _metric('Matched assignments', '${a.items.length}'),
                if (a.submissionsAvailable)
                  ...[
                    'Submitted',
                    'Pending',
                    'Overdue',
                    'No deadline',
                  ].map((s) => _metric(s, '${a.count(s)}'))
                else
                  const Text(
                    'Submission records unavailable. Completion and overdue status cannot be determined.',
                  ),
              ],
            ),
          ),
          if (a.items.isEmpty)
            _panel(
              'No matching records',
              const Text(
                'No explicitly class-targeted assignments found. Other assignments may exist.',
              ),
            ),
          ...a.items.map(
            (item) => _panel(
              item.title,
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.subject),
                  const SizedBox(height: 8),
                  Text('Status: ${item.status}'),
                  Text(
                    item.due == null
                        ? 'Deadline unavailable'
                        : 'Due: ${DateFormat('dd MMM yyyy, HH:mm').format(item.due!)}',
                  ),
                ],
              ),
            ),
          ),
          _note(
            'Only exact class or department/year/section matches are included. Department-only and unscoped legacy assignments are excluded. Submission status uses UID-linked records, not the assignment document status. Older submissions without UID may be missing.',
          ),
        ],
      ],
    );
  }
}

class _SubjectScreen extends StatelessWidget {
  final PerformanceSnapshot data;
  const _SubjectScreen({required this.data});
  @override
  Widget build(BuildContext context) {
    final a = data.attendance.data;
    final d = data.doubts.data;
    final names = <String>{
      if (a != null) ...a.subjects.keys,
      if (d != null) ...d.keys,
    }.toList()..sort();
    return _DetailPage(
      title: 'Subject Activity',
      data: data,
      children: [
        if (names.isEmpty)
          _panel(
            'No subject activity available',
            const Text('No usable subject-linked records were loaded.'),
          ),
        ...names.map(
          (name) => _panel(
            name,
            Column(
              children: [
                _metric('Recorded attendance', _pct(a?.subjects[name]?.rate)),
                _metric(
                  'AI questions',
                  d == null ? 'Unavailable' : '${d[name] ?? 0}',
                ),
                _metric('Official marks', 'Unavailable'),
              ],
            ),
          ),
        ),
        _note(
          'Subjects are grouped by labels stored in records, not a verified full enrollment list. Asking questions is a normal learning activity.',
        ),
      ],
    );
  }
}

class _FocusScreen extends StatelessWidget {
  final PerformanceSnapshot data;
  const _FocusScreen({required this.data});
  @override
  Widget build(BuildContext context) {
    final entries = data.doubts.data?.entries.toList();
    entries?.sort((a, b) => b.value.compareTo(a.value));
    return _DetailPage(
      title: 'Learning Focus',
      data: data,
      children: [
        _panel(
          'Review suggestions',
          const Text(
            'Question counts can help you decide what to revisit. They do not identify weak topics or measure ability.',
          ),
        ),
        if (entries == null)
          _panel(
            'Unavailable',
            Text(data.doubts.error ?? 'No doubt records loaded.'),
          )
        else if (entries.isEmpty)
          _panel(
            'No questions recorded',
            const Text(
              'Try a self-assessment or practice quiz to choose revision topics.',
            ),
          )
        else
          ...entries.map(
            (e) => _panel(
              e.key,
              Text(
                '${e.value} recorded questions. Revisit your notes and attempt practice questions to assess understanding.',
              ),
            ),
          ),
      ],
    );
  }
}

class _ProgressScreen extends StatelessWidget {
  final PerformanceSnapshot data;
  const _ProgressScreen({required this.data});
  @override
  Widget build(BuildContext context) {
    final a = data.attendance.data;
    final months = a?.months.keys.toList();
    months?.sort();
    return _DetailPage(
      title: 'Progress Tracker',
      data: data,
      children: [
        _panel(
          'Monthly attendance',
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (months == null || months.isEmpty)
                const Text('No dated attendance records available.')
              else
                ...months.map((month) => _bar(month, a!.months[month]!)),
              if (a != null)
                _note(
                  '${a.undated} records without dates excluded from monthly chart.',
                ),
            ],
          ),
        ),
        _panel(
          'Exam score trends',
          const Text(
            'Unavailable until an official marks source is connected.',
          ),
        ),
      ],
    );
  }
}

class _ImprovementScreen extends StatefulWidget {
  final PerformanceSnapshot data;
  const _ImprovementScreen({required this.data});
  @override
  State<_ImprovementScreen> createState() => _ImprovementScreenState();
}

class _ImprovementScreenState extends State<_ImprovementScreen> {
  String _goal = 'Build a consistent revision routine';
  bool _busy = false;
  String? _answer, _error;
  final _completed = <int>{};
  static const _goals = [
    'Build a consistent revision routine',
    'Improve study organization',
    'Prepare for exams',
    'Practice active recall',
  ];
  Future<void> _generate() async {
    if (_busy || FirebaseAuth.instance.currentUser?.uid != widget.data.uid) {
      return;
    }
    setState(() {
      _busy = true;
      _answer = null;
      _error = null;
    });
    try {
      final answer = await SparkAIService.generateAcademicContent(
        prompt:
            'Create a generic 7-day college study plan for this goal: $_goal. Use short, practical activities and daily checkpoints. Do not invent marks, attendance or personal details.',
      );
      if (mounted) {
        setState(() {
          _answer = answer;
        });
      }
    } on SparkAIException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Unable to generate plan.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.data.attendance.data;
    final w = widget.data.assignments.data;
    final tasks = <String>[
      if (a?.overall.rate != null && a!.overall.rate! < .75)
        'Review recorded attendance with your mentor and plan regular attendance.',
      if (w != null && w.submissionsAvailable && w.count('Overdue') > 0)
        'Review overdue class-targeted assignments and contact the teacher if needed.',
      if (w != null && w.submissionsAvailable && w.count('Pending') > 0)
        'Schedule time for pending assignments.',
      'Complete one revision session and test yourself using practice questions.',
      'Check official marks and attendance requirements with your institution.',
    ];
    return _DetailPage(
      title: 'Improvement Plan',
      data: widget.data,
      children: [
        _panel(
          'Local action checklist',
          Column(
            children: [
              LinearProgressIndicator(
                value: _completed.length / tasks.length,
                color: _green,
              ),
              ...List.generate(
                tasks.length,
                (i) => CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tasks[i]),
                  value: _completed.contains(i),
                  onChanged: (v) => setState(() {
                    if (v == true) {
                      _completed.add(i);
                    } else {
                      _completed.remove(i);
                    }
                  }),
                ),
              ),
              _note(
                'Session-only checklist. The 75% flag is a study-planning reference, not an official rule.',
              ),
            ],
          ),
        ),
        _panel(
          'Optional SparkAI study plan',
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _note(
                'Only the selected generic goal is sent to SparkAI. Your academic records, marks, identifiers and doubt history are not included.',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: _goals
                    .map(
                      (goal) => ChoiceChip(
                        label: Text(goal),
                        selected: _goal == goal,
                        onSelected: _busy
                            ? null
                            : (_) => setState(() {
                                _goal = goal;
                                _answer = null;
                                _error = null;
                              }),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _busy ? null : _generate,
                icon: const Icon(Icons.auto_awesome),
                label: const Text('Generate generic study plan'),
              ),
              if (_busy) const LinearProgressIndicator(),
              if (_error != null) Text(_error!),
              if (_answer != null) SelectableText(_answer!),
            ],
          ),
        ),
      ],
    );
  }
}

class _ReportScreen extends StatelessWidget {
  final PerformanceSnapshot data;
  const _ReportScreen({required this.data});
  @override
  Widget build(BuildContext context) {
    final a = data.attendance.data;
    final w = data.assignments.data;
    final d = data.doubts.data;
    final text = [
      'SparkEdu academic activity report',
      'Read: ${DateFormat('dd MMM yyyy, HH:mm').format(data.loadedAt)}',
      'Recorded attendance: ${_pct(a?.overall.rate)}',
      'Matched assignments: ${w?.items.length ?? 'Unavailable'}',
      'Submitted: ${w == null || !w.submissionsAvailable ? 'Unavailable' : w.count('Submitted')}',
      'Overdue: ${w == null || !w.submissionsAvailable ? 'Unavailable' : w.count('Overdue')}',
      'Recorded questions: ${d == null ? 'Unavailable' : d.values.fold<int>(0, (a, b) => a + b)}',
      'Official marks and CGPA: Unavailable',
      'Scope: UID-linked activity, explicitly class-targeted assignments. Not an official transcript. Missing or legacy records may be excluded.',
    ].join('\n');
    return _DetailPage(
      title: 'Performance Report',
      data: data,
      children: [
        _panel('Academic activity summary', SelectableText(text)),
        OutlinedButton.icon(
          onPressed: () async {
            if (FirebaseAuth.instance.currentUser?.uid != data.uid) return;
            try {
              await Clipboard.setData(ClipboardData(text: text));
              if (context.mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('Report copied.')));
              }
            } catch (_) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Unable to copy report.')),
                );
              }
            }
          },
          icon: const Icon(Icons.copy),
          label: const Text('Copy report'),
        ),
        _note('Share academic information only with people you trust.'),
      ],
    );
  }
}
