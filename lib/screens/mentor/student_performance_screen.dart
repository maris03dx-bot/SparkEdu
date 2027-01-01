import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'mentor_class_scope.dart';
import 'mentor_attendance_screen.dart';
import 'mentor_assignment_screen.dart';
import 'mentor_leave_history_screen.dart';

class StudentPerformanceScreen extends StatelessWidget {
  final Map<String, dynamic> studentData;
  const StudentPerformanceScreen({super.key, required this.studentData});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF5F0E7),
    appBar: AppBar(
      title: const Text('Student performance'),
      backgroundColor: const Color(0xFF63502C),
      foregroundColor: Colors.white,
    ),
    body: MentorClassScope(
      fixedClass: mentorText(studentData['className']),
      builder: (context, classId) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            mentorText(studentData['name']),
            style: const TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
          ),
          Text('${mentorText(studentData['registerNo'])} · $classId'),
          const SizedBox(height: 12),
          MentorAttendanceSummary(studentData: studentData),
          const SizedBox(height: 12),
          MentorStudentActivitySummary(studentData: studentData),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.assignment),
              title: const Text('Assignment submissions and marks'),
              subtitle: const Text('Read recorded work and teacher feedback'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      MentorAssignmentScreen(studentData: studentData),
                ),
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.event_available),
              title: const Text('Leave history'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      MentorLeaveHistoryScreen(studentData: studentData),
                ),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text(
              'Official semester results remain private to authorized roles. No predicted grades.',
            ),
          ),
        ],
      ),
    ),
  );
}

class MentorStudentActivitySummary extends StatefulWidget {
  final Map<String, dynamic> studentData;
  const MentorStudentActivitySummary({super.key, required this.studentData});
  @override
  State<MentorStudentActivitySummary> createState() =>
      _MentorStudentActivitySummaryState();
}

class _MentorStudentActivitySummaryState
    extends State<MentorStudentActivitySummary> {
  late Future<List<QuerySnapshot<Map<String, dynamic>>>> data = _load();
  Future<List<QuerySnapshot<Map<String, dynamic>>>> _load() {
    final uid = mentorText(widget.studentData['uid']);
    final classId = mentorText(widget.studentData['className']);
    if (uid.isEmpty || classId.isEmpty) {
      return Future.error(StateError('Student identity unavailable.'));
    }
    final db = FirebaseFirestore.instance;
    const options = GetOptions(source: Source.server);
    return Future.wait([
      db
          .collection('subjects')
          .where('className', isEqualTo: classId)
          .limit(501)
          .get(options),
      db
          .collection('assignments')
          .where('className', isEqualTo: classId)
          .limit(501)
          .get(options),
      db
          .collection('assignment_submissions')
          .where('className', isEqualTo: classId)
          .where('studentUid', isEqualTo: uid)
          .limit(501)
          .get(options),
      db
          .collection('leave_requests')
          .where('className', isEqualTo: classId)
          .where('studentUid', isEqualTo: uid)
          .limit(501)
          .get(options),
    ]);
  }

  @override
  Widget build(
    BuildContext context,
  ) => FutureBuilder<List<QuerySnapshot<Map<String, dynamic>>>>(
    future: data,
    builder: (context, s) {
      if (s.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator();
      }
      if (s.hasError || !s.hasData) {
        return TextButton(
          onPressed: () => setState(() {
            data = _load();
          }),
          child: const Text('Activity summary unavailable — retry'),
        );
      }
      final docs = s.data!;
      if (docs.any((x) => x.docs.length > 500)) {
        return const Text(
          'Activity summary exceeds read limit. Open individual records instead.',
        );
      }
      final submitted = docs[2].docs;
      final evaluated = submitted
          .where(
            (x) =>
                x.data()['status'] == 'Evaluated' && x.data()['marks'] is num,
          )
          .length;
      final approved = docs[3].docs
          .where((x) => x.data()['status'] == 'Approved')
          .length;
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Academic activity',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Class subjects'),
                trailing: Text('${docs[0].docs.length}'),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Class assignments'),
                trailing: Text('${docs[1].docs.length}'),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Submitted assignments'),
                trailing: Text('${submitted.length}'),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Evaluated submissions'),
                trailing: Text('$evaluated'),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Approved leave requests'),
                trailing: Text('$approved / ${docs[3].docs.length}'),
              ),
              TextButton(
                onPressed: () => setState(() {
                  data = _load();
                }),
                child: const Text('Refresh activity'),
              ),
            ],
          ),
        ),
      );
    },
  );
}
