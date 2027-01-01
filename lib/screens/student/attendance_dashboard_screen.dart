import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/performance_analysis_service.dart';

class AttendanceDashboardScreen extends StatelessWidget {
  const AttendanceDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FC),
      appBar: AppBar(
        title: const Text('My Attendance'),
        backgroundColor: const Color(0xFF0B1F4D),
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Unable to verify your account.'));
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final user = snapshot.data;
          if (user == null) {
            return const Center(child: Text('Please sign in again.'));
          }
          return _AttendanceV2(key: ValueKey(user.uid), uid: user.uid);
        },
      ),
    );
  }
}

class _AttendanceV2 extends StatefulWidget {
  final String uid;
  const _AttendanceV2({super.key, required this.uid});

  @override
  State<_AttendanceV2> createState() => _AttendanceV2State();
}

class _AttendanceV2State extends State<_AttendanceV2> {
  static const _navy = Color(0xFF0B1F4D);
  static const _green = Color(0xFF167D56);
  static const _red = Color(0xFFB42335);
  static const _amber = Color(0xFF9A5700);
  static const _purple = Color(0xFF6B4FD3);
  static const _muted = Color(0xFF52627A);
  static const _statuses = ['present', 'absent', 'late', 'leave'];
  static const _monthNames = [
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

  late Stream<QuerySnapshot<Map<String, dynamic>>> _records;
  late Future<void> _authorization;
  String _tab = 'Overview';
  String? _subjectFilter;
  String? _monthFilter;
  String _statusFilter = 'all';
  int _limit = 40;

  Query<Map<String, dynamic>> get _query => FirebaseFirestore.instance
      .collection('attendance')
      .where('studentUid', isEqualTo: widget.uid);

  @override
  void initState() {
    super.initState();
    _connect();
  }

  void _connect() {
    _authorization = _verifyStudent();
    _records = _query.snapshots(includeMetadataChanges: true);
  }

  Future<void> _verifyStudent() async {
    final profile = await FirebaseFirestore.instance
        .collection('security_profiles')
        .doc(widget.uid)
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 25));
    final data = profile.data();
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid ||
        data?['uid'] != widget.uid ||
        data?['role'] != 'Student') {
      throw StateError('Student access required.');
    }
  }

  void _retry() {
    setState(_connect);
  }

  Future<void> _refresh() async {
    try {
      await _verifyStudent();
      await _query
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 25));
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != widget.uid) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Attendance refreshed.')));
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to refresh from Firebase.')),
      );
    }
  }

  String _text(dynamic value) => value?.toString().trim() ?? '';

  String _subject(Map<String, dynamic> data) {
    for (final key in ['subjectName', 'subject', 'subjectCode']) {
      final value = _text(data[key]);
      if (value.isNotEmpty) {
        return value;
      }
    }
    return 'Unspecified subject';
  }

  DateTime? _date(dynamic value) {
    if (value is Timestamp) {
      return value.toDate().toLocal();
    }
    if (value is DateTime) {
      return value.toLocal();
    }
    if (value is String) {
      return DateTime.tryParse(value)?.toLocal();
    }
    return null;
  }

  DateTime? _recordDate(Map<String, dynamic> data) =>
      _date(data['date']) ?? _date(data['markedAt']);

  String _monthKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}';

  String _dateLabel(DateTime? date) {
    if (date == null) {
      return 'Date unavailable';
    }
    return '${date.day} ${_monthNames[date.month - 1]} ${date.year}';
  }

  String _monthLabel(String key) {
    final date = DateTime.tryParse('$key-01');
    return date == null ? key : '${_monthNames[date.month - 1]} ${date.year}';
  }

  String _percent(AttendanceTotals totals) => totals.rate == null
      ? 'No records'
      : '${(totals.rate! * 100).toStringAsFixed(1)}%';

  Color _rateColor(AttendanceTotals totals) {
    final rate = totals.rate;
    if (rate == null) {
      return _muted;
    }
    if (rate < .75) {
      return _red;
    }
    if (rate < .9) {
      return _amber;
    }
    return _green;
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'present':
        return _green;
      case 'absent':
        return _red;
      case 'late':
        return _amber;
      case 'leave':
        return _purple;
      default:
        return _muted;
    }
  }

  String _statusLabel(String status) => status.isEmpty
      ? 'Unknown'
      : '${status[0].toUpperCase()}${status.substring(1)}';

  Widget _panel(Widget child) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    color: Colors.white,
    elevation: 0,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    child: Padding(padding: const EdgeInsets.all(16), child: child),
  );

  Widget _heading(String label) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 12),
    child: Text(
      label,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.bold,
        color: _navy,
      ),
    ),
  );

  Widget _notice(String message, {IconData icon = Icons.info_outline}) =>
      _panel(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: _muted),
            const SizedBox(width: 10),
            Expanded(
              child: Text(message, style: const TextStyle(color: _muted)),
            ),
          ],
        ),
      );

  Widget _metric(String label, int value, Color color) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color.withAlpha(15),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$value',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(label, style: const TextStyle(color: _muted)),
      ],
    ),
  );

  Widget _breakdown(AttendanceTotals t) => Column(
    children: [
      Row(
        children: [
          Expanded(child: _metric('Present', t.present, _green)),
          const SizedBox(width: 8),
          Expanded(child: _metric('Absent', t.absent, _red)),
        ],
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(child: _metric('Late', t.late, _amber)),
          const SizedBox(width: 8),
          Expanded(child: _metric('Leave', t.leave, _purple)),
        ],
      ),
    ],
  );

  Widget _overview(AttendanceAnalysis analysis) {
    final t = analysis.overall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: _navy,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Overall attendance',
                style: TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  SizedBox(
                    width: 112,
                    height: 112,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox.expand(
                          child: CircularProgressIndicator(
                            value: t.rate ?? 0,
                            strokeWidth: 10,
                            backgroundColor: Colors.white24,
                            color: const Color(0xFF83E1B4),
                          ),
                        ),
                        Text(
                          t.rate == null ? 'â€”' : _percent(t),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 21,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${t.present} of ${t.total}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 23,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Text(
                          'Recorded sessions attended',
                          style: TextStyle(color: Colors.white70),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'All available history',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        _heading('Attendance breakdown'),
        _breakdown(t),
        const SizedBox(height: 12),
        _notice(
          'Only Present counts as attended. Late, Absent and Leave count as not attended. OD approval alone does not change attendance.',
        ),
        if (t.total == 0) _notice('No valid attendance records are available.'),
        if (analysis.ignored > 0)
          _notice(
            '${analysis.ignored} duplicate or invalid records were excluded by the shared calculation.',
          ),
        if (analysis.undated > 0)
          _notice(
            '${analysis.undated} valid records have no recognized date and are excluded from monthly totals.',
          ),
        _heading('Explore your attendance'),
        _panel(
          Column(
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.book, color: _navy),
                title: Text('${analysis.subjects.length} subjects'),
                subtitle: const Text('View subject-wise attendance'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => setState(() => _tab = 'Subjects'),
              ),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calendar_month, color: _navy),
                title: Text('${analysis.months.length} recorded months'),
                subtitle: const Text('View monthly progress'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => setState(() => _tab = 'Monthly'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _bar(
    String label,
    AttendanceTotals totals,
    VoidCallback onTap,
  ) => _panel(
    InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _percent(totals),
                style: TextStyle(
                  color: _rateColor(totals),
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Icon(Icons.chevron_right, color: _muted),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: totals.rate ?? 0,
              minHeight: 10,
              color: _rateColor(totals),
              backgroundColor: const Color(0xFFE5EAF3),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${totals.present} present / ${totals.total} recorded',
            style: const TextStyle(color: _muted),
          ),
          Text(
            '${totals.absent} absent Â· ${totals.late} late Â· ${totals.leave} leave',
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
        ],
      ),
    ),
  );

  void _openHistory({String? subject, String? month}) {
    setState(() {
      _subjectFilter = subject;
      _monthFilter = month;
      _statusFilter = 'all';
      _limit = 40;
      _tab = 'History';
    });
  }

  Widget _subjects(AttendanceAnalysis analysis) {
    final keys = analysis.subjects.keys.toList()..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading('Subject-wise attendance'),
        const Text(
          'Tap a subject to view its recorded sessions.',
          style: TextStyle(color: _muted),
        ),
        const SizedBox(height: 12),
        if (keys.isEmpty) _notice('No subject attendance recorded.'),
        for (final key in keys)
          _bar(key, analysis.subjects[key]!, () => _openHistory(subject: key)),
      ],
    );
  }

  Widget _monthly(AttendanceAnalysis analysis) {
    final keys = analysis.months.keys.toList()..sort((a, b) => b.compareTo(a));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading('Monthly progress'),
        const Text(
          'Tap a month to explore its academic sessions.',
          style: TextStyle(color: _muted),
        ),
        const SizedBox(height: 12),
        if (keys.isEmpty) _notice('No dated attendance records available.'),
        for (final key in keys)
          _bar(
            _monthLabel(key),
            analysis.months[key]!,
            () => _openHistory(month: key),
          ),
        if (analysis.undated > 0)
          _notice('${analysis.undated} records have no recognized date.'),
      ],
    );
  }

  // History deliberately displays source records, not a second aggregate.
  // Duplicate/invalid entries are labeled; summary totals always use the shared service.
  Widget _history(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs, {
    required bool odOnly,
  }) {
    final own = docs
        .where((doc) => _text(doc.data()['studentUid']) == widget.uid)
        .toList();
    final seen = <String>{};
    final excluded = <String>{};
    for (final doc in own) {
      final data = doc.data();
      final session = _text(data['sessionId']);
      final status = _text(data['status']).toLowerCase();
      if (!_statuses.contains(status) ||
          (session.isNotEmpty && !seen.add(session))) {
        excluded.add(doc.id);
      }
    }
    final filtered = own.where((doc) {
      final data = doc.data();
      if (odOnly) {
        return data['odCorrected'] == true;
      }
      final date = _recordDate(data);
      return (_subjectFilter == null || _subject(data) == _subjectFilter) &&
          (_monthFilter == null ||
              (date != null && _monthKey(date) == _monthFilter)) &&
          (_statusFilter == 'all' ||
              _text(data['status']).toLowerCase() == _statusFilter);
    }).toList();
    filtered.sort((a, b) {
      final date = (_recordDate(b.data()) ?? DateTime(1900)).compareTo(
        _recordDate(a.data()) ?? DateTime(1900),
      );
      if (date != 0) {
        return date;
      }
      final pa = a.data()['periodNumber'];
      final pb = b.data()['periodNumber'];
      if (pa is int && pb is int && pa != pb) {
        return pb.compareTo(pa);
      }
      return b.id.compareTo(a.id);
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(odOnly ? 'OD correction history' : 'Attendance records'),
        if (odOnly)
          _notice(
            'Only recorded OD attendance corrections appear here. Approved requests without a correction do not appear.',
          ),
        if (!odOnly) ...[
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (_subjectFilter != null)
                InputChip(
                  label: Text(_subjectFilter!),
                  onDeleted: () => setState(() {
                    _subjectFilter = null;
                    _limit = 40;
                  }),
                ),
              if (_monthFilter != null)
                InputChip(
                  label: Text(_monthLabel(_monthFilter!)),
                  onDeleted: () => setState(() {
                    _monthFilter = null;
                    _limit = 40;
                  }),
                ),
              for (final status in ['all', ..._statuses])
                ChoiceChip(
                  label: Text(_statusLabel(status)),
                  selected: _statusFilter == status,
                  onSelected: (_) => setState(() {
                    _statusFilter = status;
                    _limit = 40;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        Text(
          '${filtered.length} source records',
          style: const TextStyle(color: _muted),
        ),
        const SizedBox(height: 10),
        if (filtered.isEmpty)
          _notice(
            odOnly
                ? 'No OD corrections recorded.'
                : 'No attendance records match this view.',
          ),
        for (final doc in filtered.take(_limit))
          _record(doc.data(), excluded.contains(doc.id)),
        if (filtered.length > _limit)
          OutlinedButton(
            onPressed: () => setState(() => _limit += 40),
            child: const Text('Show more records'),
          ),
      ],
    );
  }

  Widget _record(Map<String, dynamic> data, bool excluded) {
    final status = _text(data['status']).toLowerCase();
    final period = data['periodNumber'];
    final verified =
        data['timetableVerified'] == true &&
        period is int &&
        period >= 1 &&
        period <= 10;
    final corrected = data['odCorrected'] == true;
    final correctedAt = _date(data['odCorrectedAt']);
    final time = _text(data['time']);
    final teacher = _text(data['teacher']);
    return _panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  _subject(data),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _statusLabel(status),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: _statusColor(status),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _dateLabel(_recordDate(data)),
            style: const TextStyle(color: _muted),
          ),
          if (verified)
            Text('Academic hour $period${time.isEmpty ? '' : ' Â· $time'}')
          else
            const Text(
              'Academic hour not verified',
              style: TextStyle(color: _muted, fontSize: 12),
            ),
          if (teacher.isNotEmpty)
            Text('Teacher: $teacher', style: const TextStyle(color: _muted)),
          if (excluded)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Excluded from summary: duplicate or invalid record',
                style: TextStyle(color: _amber),
              ),
            ),
          if (corrected) ...[
            const Divider(),
            const Text(
              'OD correction recorded',
              style: TextStyle(color: _purple, fontWeight: FontWeight.bold),
            ),
            if (_text(data['originalStatus']).isNotEmpty)
              Text(
                'Original: ${_text(data['originalStatus'])} â†’ Current: ${_statusLabel(status)}',
              ),
            if (correctedAt != null)
              Text('Corrected: ${_dateLabel(correctedAt)}'),
          ],
        ],
      ),
    );
  }

  Widget _failure(String message) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, color: _muted, size: 40),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: _retry, child: const Text('Retry')),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
      return const Center(
        child: Text('Account changed. Please sign in again.'),
      );
    }
    return FutureBuilder<void>(
      future: _authorization,
      builder: (context, auth) {
        if (auth.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (auth.hasError) {
          return _failure(
            'Unable to verify student access. Check your connection and retry.',
          );
        }
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _records,
          builder: (context, snapshot) {
            if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
              return const Center(child: Text('Account changed.'));
            }
            if (snapshot.hasError) {
              return _failure(
                'Unable to load your attendance. Check database access and connection.',
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final data = snapshot.data!;
            final analysis = PerformanceAnalysisService.summarizeAttendance(
              widget.uid,
              data.docs,
            );
            final Widget body;
            switch (_tab) {
              case 'Subjects':
                body = _subjects(analysis);
                break;
              case 'Monthly':
                body = _monthly(analysis);
                break;
              case 'History':
                body = _history(data.docs, odOnly: false);
                break;
              case 'OD':
                body = _history(data.docs, odOnly: true);
                break;
              default:
                body = _overview(analysis);
            }
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 8, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          data.metadata.isFromCache ||
                                  data.metadata.hasPendingWrites
                              ? 'Cached / pending data'
                              : 'Live Firebase records',
                          style: const TextStyle(color: _muted, fontSize: 12),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Refresh attendance',
                        onPressed: _refresh,
                        icon: const Icon(Icons.refresh, color: _navy),
                      ),
                    ],
                  ),
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      for (final tab in [
                        'Overview',
                        'Subjects',
                        'Monthly',
                        'History',
                        'OD',
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(tab),
                            selected: _tab == tab,
                            onSelected: (_) => setState(() {
                              _tab = tab;
                              _limit = 40;
                            }),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView(
                      key: ValueKey(_tab),
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (data.metadata.isFromCache ||
                            data.metadata.hasPendingWrites)
                          _notice(
                            'These records are not confirmed by the server yet. Pull down to refresh.',
                          ),
                        body,
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
