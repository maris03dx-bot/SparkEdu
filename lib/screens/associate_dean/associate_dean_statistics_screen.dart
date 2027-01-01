import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'dean_access.dart';

class AssociateDeanStatisticsScreen extends StatelessWidget {
  const AssociateDeanStatisticsScreen({super.key});
  @override
  Widget build(BuildContext context) => const DeanMetricsScreen();
}

class DeanMetricsScreen extends StatelessWidget {
  final bool reports;
  const DeanMetricsScreen({super.key, this.reports = false});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF3F6F5),
    appBar: AppBar(
      title: Text(reports ? 'Academic reports' : 'Academic statistics'),
      backgroundColor: const Color(0xFF164D4B),
      foregroundColor: Colors.white,
    ),
    body: DeanAccess(child: _Metrics(reports: reports)),
  );
}

class _Metrics extends StatefulWidget {
  final bool reports;
  const _Metrics({required this.reports});
  @override
  State<_Metrics> createState() => _MetricsState();
}

class _MetricsState extends State<_Metrics> {
  final db = FirebaseFirestore.instance;
  late Future<List<int?>> totals = load();
  late final metrics = <(String, IconData, Query<Map<String, dynamic>>)>[
    (
      'Student profiles',
      Icons.school,
      db.collection('users').where('role', isEqualTo: 'Student'),
    ),
    (
      'Subject teacher profiles',
      Icons.person,
      db.collection('users').where('role', isEqualTo: 'Subject Teacher'),
    ),
    (
      'Mentor profiles',
      Icons.groups,
      db.collection('users').where('role', isEqualTo: 'Mentor'),
    ),
    ('Classes', Icons.class_, db.collection('classes')),
    ('Subjects', Icons.menu_book, db.collection('subjects')),
    ('Published timetables', Icons.calendar_month, db.collection('timetables')),
    ('Assignments', Icons.assignment, db.collection('assignments')),
    ('Submissions', Icons.upload_file, db.collection('assignment_submissions')),
    (
      'Pending Dean OD',
      Icons.fact_check,
      db
          .collection('od_requests')
          .where('mentorStatus', isEqualTo: 'Approved')
          .where('deanStatus', isEqualTo: 'Pending'),
    ),
    (
      'Mentor-approved events awaiting Dean',
      Icons.event,
      db
          .collection('event_requests')
          .where('mentorStatus', isEqualTo: 'Approved')
          .where('deanStatus', isEqualTo: 'Pending'),
    ),
    (
      'Pending Mentor leave requests',
      Icons.event_available,
      db.collection('leave_requests').where('status', isEqualTo: 'Pending'),
    ),
    ('Announcements', Icons.campaign, db.collection('announcements')),
    if (widget.reports) ...[
      ('Attendance records', Icons.fact_check, db.collection('attendance')),
      (
        'Attendance sessions',
        Icons.qr_code,
        db.collection('attendance_sessions'),
      ),
      ('All leave requests', Icons.list_alt, db.collection('leave_requests')),
      (
        'Approved events',
        Icons.event_available,
        db.collection('event_requests').where('status', isEqualTo: 'Approved'),
      ),
    ],
  ];
  Future<List<int?>> load() async {
    await requireDean();
    return Future.wait(
      metrics.map((m) async {
        try {
          return (await m.$3.count().get()).count;
        } catch (_) {
          return null;
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<int?>>(
    future: totals,
    builder: (context, s) {
      if (s.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (s.hasError || !s.hasData) {
        return Center(
          child: TextButton(
            onPressed: () => setState(() {
              totals = load();
            }),
            child: const Text('Statistics unavailable - retry'),
          ),
        );
      }
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              title: const Text('College-wide records'),
              subtitle: const Text(
                'Server counts. Profiles are not verified active accounts. Unavailable is not zero.',
              ),
              trailing: IconButton(
                tooltip: 'Refresh',
                icon: const Icon(Icons.refresh),
                onPressed: () => setState(() {
                  totals = load();
                }),
              ),
            ),
          ),
          for (var i = 0; i < metrics.length; i++)
            Card(
              child: ListTile(
                leading: Icon(metrics[i].$2, color: const Color(0xFF164D4B)),
                title: Text(metrics[i].$1),
                trailing: Text(
                  s.data![i]?.toString() ?? 'Unavailable',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          if (widget.reports)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Study-material and semester-result totals are not queried: current rules do not grant Dean collection-wide access.',
              ),
            ),
        ],
      );
    },
  );
}
