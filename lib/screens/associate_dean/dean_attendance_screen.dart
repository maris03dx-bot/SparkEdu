import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import '../../services/performance_analysis_service.dart';
import 'dean_access.dart';
import 'dean_student_detail_screen.dart';

class DeanAttendanceScreen extends StatelessWidget {
  const DeanAttendanceScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Class attendance'),
      backgroundColor: const Color(0xFF164D4B),
      foregroundColor: Colors.white,
    ),
    body: const DeanAccess(child: _ClassSelector()),
  );
}

class _ClassSelector extends StatefulWidget {
  const _ClassSelector();
  @override
  State<_ClassSelector> createState() => _ClassSelectorState();
}

class _ClassSelectorState extends State<_ClassSelector> {
  late final classes = FirebaseFirestore.instance
      .collection('classes')
      .snapshots(includeMetadataChanges: true);
  String? selected;
  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: classes,
    builder: (context, s) {
      if (s.hasError) {
        return const Center(child: Text('Classes unavailable.'));
      }
      if (!s.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      if (s.data!.metadata.isFromCache || s.data!.metadata.hasPendingWrites) {
        return const Center(child: Text('Connect to load current classes.'));
      }
      final ids =
          s.data!.docs
              .where((d) => d.data()['className'] == d.id)
              .map((d) => d.id)
              .toList()
            ..sort();
      if (ids.isEmpty) {
        return const Center(child: Text('No valid classes.'));
      }
      final active = ids.contains(selected) ? selected! : ids.first;
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: DropdownButton<String>(
              isExpanded: true,
              value: active,
              items: [
                for (final id in ids)
                  DropdownMenuItem(value: id, child: Text(id)),
              ],
              onChanged: (v) => setState(() => selected = v),
            ),
          ),
          Expanded(
            child: _ClassReport(key: ValueKey(active), classId: active),
          ),
        ],
      );
    },
  );
}

class _ClassReport extends StatefulWidget {
  final String classId;
  const _ClassReport({super.key, required this.classId});
  @override
  State<_ClassReport> createState() => _ClassReportState();
}

class _ClassReportState extends State<_ClassReport> {
  final db = FirebaseFirestore.instance;
  late DateTime day = DateTime.now().toUtc().add(const Duration(minutes: 330));
  late Future<List<QuerySnapshot<Map<String, dynamic>>>> report = load();
  String get date =>
      '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
  Future<List<QuerySnapshot<Map<String, dynamic>>>> load() {
    const opts = GetOptions(source: Source.server);
    return Future.wait([
      db
          .collection('users')
          .where('className', isEqualTo: widget.classId)
          .where('role', isEqualTo: 'Student')
          .limit(501)
          .get(opts),
      db
          .collection('attendance_sessions')
          .where('className', isEqualTo: widget.classId)
          .where('date', isEqualTo: date)
          .limit(101)
          .get(opts),
      db
          .collection('attendance')
          .where('className', isEqualTo: widget.classId)
          .where('date', isEqualTo: date)
          .limit(3001)
          .get(opts),
    ]);
  }

  void refresh() {
    setState(() {
      report = load();
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today),
                label: Text('$date · IST'),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: DateTime(day.year, day.month, day.day),
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null && mounted) {
                    setState(() {
                      day = picked;
                      report = load();
                    });
                  }
                },
              ),
            ),
            IconButton(
              tooltip: 'Refresh report',
              onPressed: refresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
      ),
      Expanded(
        child: FutureBuilder<List<QuerySnapshot<Map<String, dynamic>>>>(
          future: report,
          builder: (context, s) {
            if (s.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (s.hasError || !s.hasData) {
              return Center(
                child: TextButton(
                  onPressed: refresh,
                  child: const Text('Report unavailable — retry'),
                ),
              );
            }
            final data = s.data!;
            if (data[0].docs.length > 500 ||
                data[1].docs.length > 100 ||
                data[2].docs.length > 3000) {
              return const Center(
                child: Text(
                  'Report exceeds the safe read limit; no partial totals shown.',
                ),
              );
            }
            final roster = <String, Map<String, dynamic>>{};
            for (final d in data[0].docs) {
              final v = d.data();
              if (v['uid'] == d.id && deanText(v['registerNo']).isNotEmpty) {
                roster[d.id] = v;
              }
            }
            final finalized = <String>{};
            var unfinished = 0;
            for (final d in data[1].docs) {
              if (d.data()['timetableVerified'] != true) {
                continue;
              }
              if (d.data()['finalized'] == true &&
                  d.data()['active'] == false) {
                finalized.add(d.id);
              } else {
                unfinished++;
              }
            }
            final rows =
                <String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>{};
            for (final d in data[2].docs) {
              final v = d.data();
              final uid = deanText(v['studentUid']);
              if (roster.containsKey(uid) &&
                  finalized.contains(v['sessionId']) &&
                  v['timetableVerified'] == true) {
                rows.putIfAbsent(uid, () => []).add(d);
              }
            }
            final totals = {
              for (final uid in roster.keys)
                uid: PerformanceAnalysisService.summarizeAttendance(
                  uid,
                  rows[uid] ?? [],
                ).overall,
            };
            var present = 0;
            var recorded = 0;
            for (final t in totals.values) {
              present += t.present;
              recorded += t.total;
            }
            final ids = roster.keys.toList()
              ..sort(
                (a, b) => deanText(
                  roster[a]!['registerNo'],
                ).compareTo(deanText(roster[b]!['registerNo'])),
              );
            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: ids.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            recorded == 0
                                ? 'No finalized records'
                                : '${(present / recorded * 100).toStringAsFixed(1)}% recorded present',
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${roster.length} current students · ${finalized.length} finalized periods · $unfinished unfinished',
                          ),
                          Text('$present present / $recorded recorded entries'),
                          if (roster.length != data[0].docs.length)
                            const Text('Incomplete profiles excluded.'),
                          const Text(
                            'Current roster; finalized, verified records only. Missing records are not absences. OD corrections included.',
                          ),
                        ],
                      ),
                    ),
                  );
                }
                final uid = ids[index - 1];
                final d = roster[uid]!;
                final t = totals[uid]!;
                return Card(
                  child: ListTile(
                    title: Text(deanText(d['name'])),
                    subtitle: Text(
                      '${deanText(d['registerNo'])} · ${t.present}/${t.total} recorded present',
                    ),
                    trailing: Text(
                      t.rate == null
                          ? '—'
                          : '${(t.rate! * 100).toStringAsFixed(0)}%',
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => DeanStudentDetailScreen(studentData: d),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    ],
  );
}
