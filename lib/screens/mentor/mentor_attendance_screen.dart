import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import '../../services/performance_analysis_service.dart';
import 'mentor_class_scope.dart';

class MentorAttendanceScreen extends StatelessWidget {
  final Map<String, dynamic> studentData;
  const MentorAttendanceScreen({super.key, required this.studentData});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Student attendance')),
    body: MentorClassScope(
      fixedClass: mentorText(studentData['className']),
      builder: (context, classId) => ListView(
        padding: const EdgeInsets.all(16),
        children: [MentorAttendanceSummary(studentData: studentData)],
      ),
    ),
  );
}

class MentorAttendanceSummary extends StatefulWidget {
  final Map<String, dynamic> studentData;
  const MentorAttendanceSummary({super.key, required this.studentData});
  @override
  State<MentorAttendanceSummary> createState() =>
      _MentorAttendanceSummaryState();
}

class _MentorAttendanceSummaryState extends State<MentorAttendanceSummary> {
  late final uid = mentorText(widget.studentData['uid']);
  late final classId = mentorText(widget.studentData['className']);
  late final records = FirebaseFirestore.instance
      .collection('attendance')
      .where('studentUid', isEqualTo: uid)
      .where('className', isEqualTo: classId)
      .snapshots();
  String percent(AttendanceTotals t) =>
      t.rate == null ? 'No records' : '${(t.rate! * 100).toStringAsFixed(1)}%';
  @override
  Widget build(BuildContext context) {
    if (uid.isEmpty || classId.isEmpty) {
      return const Text('Student UID or class unavailable.');
    }
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: records,
      builder: (context, s) {
        if (s.hasError) {
          return const Text('Attendance unavailable.');
        }
        if (!s.hasData) {
          return const LinearProgressIndicator();
        }
        final analysis = PerformanceAnalysisService.summarizeAttendance(
          uid,
          s.data!.docs,
        );
        final t = analysis.overall;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  percent(t),
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF9B4936),
                  ),
                ),
                Text('Recorded attendance in $classId'),
                const SizedBox(height: 8),
                Text(
                  '${t.present} present · ${t.absent} absent · ${t.late} late · ${t.leave} leave',
                ),
                if (analysis.ignored > 0)
                  Text(
                    '${analysis.ignored} duplicate or unsupported records excluded.',
                  ),
                if (s.data!.metadata.isFromCache)
                  const Text('Cached records — reconnect to refresh.'),
                const Divider(),
                for (final name in (analysis.subjects.keys.toList()..sort()))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(name),
                    subtitle: Text(
                      '${analysis.subjects[name]!.present} / ${analysis.subjects[name]!.total} recorded present',
                    ),
                    trailing: Text(percent(analysis.subjects[name]!)),
                  ),
                const Text(
                  'Includes recorded OD corrections. Missing records are not counted as absences.',
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
