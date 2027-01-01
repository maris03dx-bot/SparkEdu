import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'dean_access.dart';

class AssociateDeanEventRequestsScreen extends StatelessWidget {
  const AssociateDeanEventRequestsScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Event approval desk'),
      backgroundColor: const Color(0xFF164D4B),
      foregroundColor: Colors.white,
    ),
    body: const DeanAccess(child: _EventDesk()),
  );
}

class _EventDesk extends StatefulWidget {
  const _EventDesk();
  @override
  State<_EventDesk> createState() => _EventDeskState();
}

class _EventDeskState extends State<_EventDesk> {
  final db = FirebaseFirestore.instance;
  late final stream = db
      .collection('event_requests')
      .where('mentorStatus', isEqualTo: 'Approved')
      .snapshots(includeMetadataChanges: true);
  String filter = 'Pending';
  final busy = <String>{};
  Future<void> decide(String id, String decision) async {
    if (busy.contains(id)) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('$decision event?'),
        content: const Text('This is the final Dean decision.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(decision),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || busy.contains(id)) {
      return;
    }
    setState(() => busy.add(id));
    try {
      final uid = await requireDean();
      final ref = db.collection('event_requests').doc(id);
      await db.runTransaction((tx) async {
        final p = (await tx.get(
          db.collection('security_profiles').doc(uid),
        )).data();
        final r = (await tx.get(ref)).data();
        if (p?['uid'] != uid ||
            p?['role'] != 'Associate Dean' ||
            FirebaseAuth.instance.currentUser?.uid != uid ||
            r == null ||
            r['mentorStatus'] != 'Approved' ||
            r['deanStatus'] != 'Pending' ||
            r['status'] != 'Pending Dean Approval') {
          throw StateError('Request is no longer eligible for review.');
        }
        final studentUid = deanText(r['studentUid']);
        final classId = deanText(r['className']);
        if (studentUid.isEmpty || classId.isEmpty) {
          throw StateError('Legacy request requires administrative review.');
        }
        final student = (await tx.get(
          db.collection('users').doc(studentUid),
        )).data();
        final c = (await tx.get(db.collection('classes').doc(classId))).data();
        if (student?['uid'] != studentUid ||
            student?['role'] != 'Student' ||
            student?['className'] != classId ||
            c?['className'] != classId ||
            FirebaseAuth.instance.currentUser?.uid != uid) {
          throw StateError('Student or class changed.');
        }
        tx.update(ref, {
          'deanStatus': decision,
          'status': decision,
          if (decision == 'Approved')
            'approvedAt': FieldValue.serverTimestamp()
          else
            'rejectedAt': FieldValue.serverTimestamp(),
        });
      });
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Event $decision.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Decision not confirmed: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => busy.remove(id));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: Wrap(
          spacing: 8,
          children: [
            for (final v in ['Pending', 'Approved', 'Rejected', 'All'])
              ChoiceChip(
                label: Text(v),
                selected: filter == v,
                onSelected: (_) => setState(() => filter = v),
              ),
          ],
        ),
      ),
      Expanded(
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: stream,
          builder: (context, s) {
            if (s.hasError) {
              return const Center(child: Text('Event requests unavailable.'));
            }
            if (!s.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            if (s.data!.metadata.isFromCache ||
                s.data!.metadata.hasPendingWrites) {
              return const Center(
                child: Text('Connect to verify current requests.'),
              );
            }
            final docs = s.data!.docs
                .where(
                  (d) => filter == 'All' || d.data()['deanStatus'] == filter,
                )
                .toList();
            int time(Object? v) =>
                v is Timestamp ? v.millisecondsSinceEpoch : 0;
            docs.sort(
              (a, b) => time(
                b.data()['createdAt'],
              ).compareTo(time(a.data()['createdAt'])),
            );
            if (docs.isEmpty) {
              return const Center(
                child: Text('No matching mentor-approved events.'),
              );
            }
            return ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: docs.length,
              itemBuilder: (context, i) {
                final doc = docs[i];
                final d = doc.data();
                final eligible =
                    d['deanStatus'] == 'Pending' &&
                    d['status'] == 'Pending Dean Approval' &&
                    !busy.contains(doc.id);
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          deanText(d['title']),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 19,
                          ),
                        ),
                        Text(
                          '${deanText(d['studentName'])} | ${deanText(d['registerNo'] ?? d['studentId'])} | ${deanText(d['className'])}',
                        ),
                        Text(
                          '${deanDate(d['eventDate'])} IST | ${deanText(d['venue'])}',
                        ),
                        Text(
                          'Participants: ${deanText(d['expectedParticipants'] ?? d['participants'])}',
                        ),
                        Text(deanText(d['description'])),
                        const SizedBox(height: 8),
                        Text(
                          'Mentor: Approved | Dean: ${deanText(d['deanStatus'])}',
                        ),
                        if (busy.contains(doc.id))
                          const LinearProgressIndicator(),
                        if (eligible)
                          Wrap(
                            spacing: 12,
                            children: [
                              OutlinedButton(
                                onPressed: () => decide(doc.id, 'Rejected'),
                                child: const Text('Reject'),
                              ),
                              FilledButton(
                                onPressed: () => decide(doc.id, 'Approved'),
                                child: const Text('Approve'),
                              ),
                            ],
                          ),
                        if (d['deanStatus'] == 'Pending' &&
                            d['status'] != 'Pending Dean Approval')
                          const Text(
                            'Inconsistent legacy state: administrative review required.',
                          ),
                      ],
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
