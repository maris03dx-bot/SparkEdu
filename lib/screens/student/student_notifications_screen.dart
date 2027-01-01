import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/performance_analysis_service.dart';
import '../communication/announcements_screen.dart';
import '../shared/study_materials_screen.dart';
import 'assignment_screen.dart';
import '../shared/semester_results_screen.dart';
import 'leave_status_screen.dart';
import 'od_status_screen.dart';
import 'pending_events_screen.dart';

const _paper = Color(0xFFF1F3F6);
const _ink = Color(0xFF252A36);
const _accent = Color(0xFF495E9F);
const _muted = Color(0xFF626A7C);
String _str(Object? value) => value is String ? value.trim() : '';
String _fallback(Object? value, String fallback) {
  final s = _str(value);
  return s.isEmpty ? fallback : s;
}

DateTime? _date(Object? value) => value is Timestamp ? value.toDate() : null;
String _format(DateTime? date) => date == null
    ? 'Date not recorded'
    : '${DateFormat('d MMM yyyy, h:mm a').format(date.toUtc().add(const Duration(hours: 5, minutes: 30)))} IST';

class StudentNotificationsScreen extends StatelessWidget {
  const StudentNotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _paper,
    appBar: AppBar(
      backgroundColor: _paper,
      foregroundColor: _ink,
      title: const Text('Notifications'),
    ),
    body: StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final uid = snapshot.data?.uid;
        if (snapshot.hasError || uid == null) {
          return const Center(
            child: Text('Sign in to view academic activity.'),
          );
        }
        return _ActivityFeed(key: ValueKey(uid), uid: uid);
      },
    ),
  );
}

class _Activity {
  final String category, title, detail;
  final DateTime? date, expiry;
  final bool deadline;
  const _Activity(
    this.category,
    this.title,
    this.detail,
    this.date, {
    this.expiry,
    this.deadline = false,
  });
}

class _ActivityFeed extends StatefulWidget {
  final String uid;
  const _ActivityFeed({super.key, required this.uid});
  @override
  State<_ActivityFeed> createState() => _ActivityFeedState();
}

class _ActivityFeedState extends State<_ActivityFeed> {
  final _db = FirebaseFirestore.instance;
  final _subscriptions =
      <StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>[];
  final _items = <String, List<_Activity>>{};
  final _errors = <String, String>{};
  final _pending = <String>{};
  final _cached = <String>{};
  static const _categories = [
    'Announcements',
    'Materials',
    'Assignments',
    'Leave',
    'OD',
    'Events',
    'Results',
  ];
  String _filter = 'All';
  String? _profileError;
  bool _loading = true;
  int _generation = 0;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    unawaited(_reload());
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  bool _valid(int generation) =>
      mounted &&
      generation == _generation &&
      FirebaseAuth.instance.currentUser?.uid == widget.uid;

  @override
  void dispose() {
    _generation++;
    _clock?.cancel();
    for (final sub in _subscriptions) {
      unawaited(sub.cancel());
    }
    super.dispose();
  }

  Future<void> _reload() async {
    final generation = ++_generation;
    final old = List.of(_subscriptions);
    _subscriptions.clear();
    setState(() {
      _loading = true;
      _profileError = null;
      _items.clear();
      _errors.clear();
      _cached.clear();
      _pending.clear();
    });
    for (final sub in old) {
      await sub.cancel();
    }
    if (!_valid(generation)) {
      return;
    }
    try {
      const server = GetOptions(source: Source.server);
      final profile =
          (await _db
                  .collection('security_profiles')
                  .doc(widget.uid)
                  .get(server)
                  .timeout(const Duration(seconds: 20)))
              .data();
      if (profile == null ||
          profile['uid'] != widget.uid ||
          profile['role'] != 'Student') {
        throw StateError('Verified student account required.');
      }
      final className = _str(profile['className']);
      if (className.isEmpty) {
        throw StateError('Class assignment required.');
      }
      final cls =
          (await _db
                  .collection('classes')
                  .doc(className)
                  .get(server)
                  .timeout(const Duration(seconds: 20)))
              .data();
      if (cls == null ||
          cls['className'] != className ||
          ['department', 'year', 'section'].any((k) => _str(cls[k]).isEmpty)) {
        throw StateError('Class details unavailable.');
      }
      if (!_valid(generation)) {
        return;
      }
      setState(() {
        _loading = false;
        _pending.addAll(_categories);
      });
      _watch(
        generation,
        'Announcements',
        _db
            .collection('announcements')
            .where('expiryAt', isGreaterThan: Timestamp.now()),
        (d) {
          if ([
            'className',
            'classId',
            'studentUid',
            'department',
            'year',
            'section',
          ].any((k) => _str(d[k]).isNotEmpty)) {
            return null;
          }
          final expiry = _date(d['expiryAt']);
          if (expiry == null) {
            return null;
          }
          return _Activity(
            'Announcements',
            _fallback(d['title'], 'Campus announcement'),
            _str(d['message']),
            _date(d['createdAt']),
            expiry: expiry,
          );
        },
      );
      _watch(
        generation,
        'Materials',
        _db
            .collection('study_materials')
            .where('className', isEqualTo: className),
        (d) {
          if (d['className'] != className) {
            return null;
          }
          return _Activity(
            'Materials',
            _fallback(d['title'], 'Study material'),
            _fallback(d['subjectName'], 'Class resource'),
            _date(d['createdAt']),
          );
        },
      );
      for (final pair in const {
        'Leave': 'leave_requests',
        'OD': 'od_requests',
        'Events': 'event_requests',
      }.entries) {
        _watch(
          generation,
          pair.key,
          _db.collection(pair.value).where('studentUid', isEqualTo: widget.uid),
          (d) {
            if (d['studentUid'] != widget.uid) {
              return null;
            }
            final category = pair.key;
            final title = category == 'Events'
                ? _fallback(d['title'], 'Event proposal')
                : category == 'OD'
                ? 'On-duty request'
                : 'Leave application';
            final status = _fallback(d['status'], 'Status not recorded');
            final day = category == 'OD'
                ? _str(d['date'])
                : category == 'Leave'
                ? '${_format(_date(d['fromDate']))} to ${_format(_date(d['toDate']))}'
                : _format(_date(d['eventDate']));
            final date =
                _date(d['deanDecisionAt']) ??
                _date(d['mentorDecisionAt']) ??
                _date(d['updatedAt']) ??
                _date(d['createdAt']);
            return _Activity(
              category,
              title,
              '$status${day.isEmpty ? '' : '\n$day'}',
              date,
            );
          },
        );
      }
      _watch(
        generation,
        'Results',
        _db
            .collection('semester_results')
            .doc(widget.uid)
            .collection('records'),
        (d) {
          if (d['studentUid'] != widget.uid) {
            return null;
          }
          return _Activity(
            'Results',
            'Semester ${d['semester']} result published',
            _str(d['examSession']),
            _date(d['publishedAt']),
          );
        },
      );
      unawaited(
        _assignments(generation, {
          'className': className,
          'department': cls['department'],
          'year': cls['year'],
          'section': cls['section'],
        }),
      );
    } catch (_) {
      if (_valid(generation)) {
        setState(() {
          _loading = false;
          _profileError =
              'Unable to verify your student account and class. Check your connection or contact your Mentor.';
        });
      }
    }
  }

  void _watch(
    int generation,
    String category,
    Query<Map<String, dynamic>> query,
    _Activity? Function(Map<String, dynamic>) convert,
  ) {
    final sub = query
        .snapshots(includeMetadataChanges: true)
        .listen(
          (snapshot) {
            if (!_valid(generation)) {
              return;
            }
            final rows = snapshot.docs
                .map((doc) => convert(doc.data()))
                .whereType<_Activity>()
                .toList();
            setState(() {
              _items[category] = rows;
              _pending.remove(category);
              _errors.remove(category);
              if (snapshot.metadata.isFromCache) {
                _cached.add(category);
              } else {
                _cached.remove(category);
              }
            });
          },
          onError: (Object error) {
            if (_valid(generation)) {
              setState(() {
                _items.remove(category);
                _cached.remove(category);
                _pending.remove(category);
                _errors[category] = 'Could not load $category.';
              });
            }
          },
        );
    _subscriptions.add(sub);
  }

  Future<void> _assignments(int generation, Map<String, dynamic> scope) async {
    try {
      final result = await PerformanceAnalysisService.loadHomeAssignments(
        widget.uid,
        scope,
      );
      if (!_valid(generation)) {
        return;
      }
      final data = result.data;
      setState(() {
        _pending.remove('Assignments');
        if (data == null) {
          _errors['Assignments'] = 'Assignment deadlines unavailable.';
        } else {
          _items['Assignments'] = data.items
              .where((item) => item.submitted != true && item.due != null)
              .map(
                (item) => _Activity(
                  'Assignments',
                  item.title,
                  '${item.subject}\n${item.submitted == null ? 'Submission status unavailable' : 'Not submitted'}',
                  item.due,
                  deadline: true,
                ),
              )
              .toList();
          if (!data.submissionsAvailable) {
            _errors['Assignments'] =
                'Submission status unavailable; deadlines only.';
          }
        }
      });
    } catch (_) {
      if (_valid(generation)) {
        setState(() {
          _pending.remove('Assignments');
          _errors['Assignments'] = 'Assignment deadlines unavailable.';
        });
      }
    }
  }

  IconData _icon(String category) {
    switch (category) {
      case 'Announcements':
        return Icons.campaign_outlined;
      case 'Materials':
        return Icons.description_outlined;
      case 'Assignments':
        return Icons.assignment_outlined;
      case 'Leave':
        return Icons.date_range;
      case 'OD':
        return Icons.fact_check;
      default:
        return Icons.event_note;
    }
  }

  void _open(String category) {
    final Widget page;
    switch (category) {
      case 'Results':
        page = const StudentResultsScreen();
        break;
      case 'Announcements':
        page = const AnnouncementsScreen();
        break;
      case 'Materials':
        page = const StudyMaterialsScreen();
        break;
      case 'Assignments':
        page = const AssignmentScreen();
        break;
      case 'Leave':
        page = const LeaveStatusScreen();
        break;
      case 'OD':
        page = const ODStatusScreen();
        break;
      default:
        page = const PendingEventsScreen();
    }
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  Widget _tile(_Activity item) => ListTile(
    contentPadding: const EdgeInsets.symmetric(vertical: 8),
    leading: CircleAvatar(
      backgroundColor: const Color(0xFFE0E5F2),
      child: Icon(_icon(item.category), color: _accent),
    ),
    title: Text(
      item.title,
      style: const TextStyle(color: _ink, fontWeight: FontWeight.w700),
    ),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.category,
          style: const TextStyle(
            color: _accent,
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
        if (item.detail.isNotEmpty)
          Text(
            item.detail,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _muted),
          ),
        const SizedBox(height: 5),
        Text(
          '${item.deadline ? 'Due: ' : 'Record: '}${_format(item.date)}',
          style: const TextStyle(color: _muted, fontSize: 11),
        ),
      ],
    ),
    trailing: const Icon(Icons.chevron_right, color: _muted),
    onTap: () => _open(item.category),
  );

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final since = now.subtract(const Duration(days: 30));
    final rows = _items.values
        .expand((x) => x)
        .where(
          (item) =>
              (_filter == 'All' || item.category == _filter) &&
              (item.expiry == null || item.expiry!.isAfter(now)) &&
              (item.deadline ||
                  item.expiry != null ||
                  item.date == null ||
                  !item.date!.isBefore(since)),
        )
        .toList();
    final deadlines = rows.where((x) => x.deadline).toList()
      ..sort((a, b) => a.date!.compareTo(b.date!));
    final activity = rows.where((x) => !x.deadline).toList()
      ..sort(
        (a, b) => (b.date?.millisecondsSinceEpoch ?? 0).compareTo(
          a.date?.millisecondsSinceEpoch ?? 0,
        ),
      );
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        children: [
          const Text(
            'ACADEMIC ACTIVITY',
            style: TextStyle(
              color: _accent,
              fontSize: 11,
              letterSpacing: 2,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'What is new',
            style: TextStyle(
              color: _ink,
              fontSize: 32,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Recent records, active notices and assignment deadlines. Pull down to refresh.',
            style: TextStyle(color: _muted),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 7,
            runSpacing: 4,
            children: [
              for (final category in ['All', ..._categories])
                ChoiceChip(
                  label: Text(category),
                  selected: _filter == category,
                  onSelected: (_) => setState(() => _filter = category),
                ),
            ],
          ),
          const Divider(height: 32),
          if (_loading || _pending.isNotEmpty) const LinearProgressIndicator(),
          if (_profileError != null) ...[
            Text(_profileError!, style: const TextStyle(color: _ink)),
            TextButton(onPressed: _reload, child: const Text('Retry')),
          ],
          if (_cached.isNotEmpty)
            Text(
              'Cached records: ${_cached.join(', ')}',
              style: const TextStyle(color: _muted),
            ),
          for (final entry in _errors.entries.where(
            (x) => _filter == 'All' || x.key == _filter,
          ))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(entry.value, style: const TextStyle(color: _muted)),
            ),
          if (deadlines.isNotEmpty) ...[
            const Text(
              'Assignment deadlines',
              style: TextStyle(
                color: _ink,
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),
            for (final item in deadlines.take(50)) ...[
              _tile(item),
              const Divider(height: 1),
            ],
            if (deadlines.length > 50)
              TextButton(
                onPressed: () => _open('Assignments'),
                child: const Text('View all assignments'),
              ),
            const SizedBox(height: 24),
          ],
          if (activity.isNotEmpty) ...[
            const Text(
              'Recent activity',
              style: TextStyle(
                color: _ink,
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Text(
              'Last 30 days, active notices and undated records',
              style: TextStyle(color: _muted, fontSize: 12),
            ),
            for (final item in activity.take(60)) ...[
              _tile(item),
              const Divider(height: 1),
            ],
            if (activity.length > 60)
              const Text(
                'Showing 60 recent records. Open individual modules for full history.',
                style: TextStyle(color: _muted),
              ),
          ],
          if (!_loading &&
              _pending.isEmpty &&
              _profileError == null &&
              rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Text(
                _errors.isEmpty
                    ? 'No matching activity to display.'
                    : 'No available activity to display. Some sources could not be loaded.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: _muted),
              ),
            ),
        ],
      ),
    );
  }
}
