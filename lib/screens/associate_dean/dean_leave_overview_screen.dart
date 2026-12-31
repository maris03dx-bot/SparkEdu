import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'dean_access.dart';

class DeanLeaveOverviewScreen extends StatelessWidget {
  const DeanLeaveOverviewScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Leave oversight'),
      backgroundColor: const Color(0xFF164D4B),
      foregroundColor: Colors.white,
    ),
    body: const DeanAccess(child: _LeaveList()),
  );
}

class _LeaveList extends StatefulWidget {
  const _LeaveList();
  @override
  State<_LeaveList> createState() => _LeaveListState();
}

class _LeaveListState extends State<_LeaveList> {
  late final stream = FirebaseFirestore.instance
      .collection('leave_requests')
      .orderBy('createdAt', descending: true)
      .limit(200)
      .snapshots(includeMetadataChanges: true);
  String search = '';
  String filter = 'All';
  @override
  Widget build(BuildContext context) => Column(
    children: [
      const Padding(
        padding: EdgeInsets.all(12),
        child: Text(
          'Read-only oversight. Mentor makes the existing final leave decision. Latest 200 dated requests.',
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: TextField(
          decoration: const InputDecoration(
            labelText: 'Search student, register or class',
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (v) => setState(() => search = v.trim().toLowerCase()),
        ),
      ),
      DropdownButton<String>(
        value: filter,
        items: [
          for (final v in ['All', 'Pending', 'Approved', 'Rejected'])
            DropdownMenuItem(value: v, child: Text(v)),
        ],
        onChanged: (v) => setState(() => filter = v ?? 'All'),
      ),
      Expanded(
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: stream,
          builder: (context, s) {
            if (s.hasError) {
              return const Center(child: Text('Leave records unavailable.'));
            }
            if (!s.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            if (s.data!.metadata.isFromCache) {
              return const Center(
                child: Text('Connect to load current requests.'),
              );
            }
            final docs = s.data!.docs.where((doc) {
              final d = doc.data();
              return (filter == 'All' || d['status'] == filter) &&
                  [
                    'studentName',
                    'registerNo',
                    'className',
                  ].any((k) => deanText(d[k]).toLowerCase().contains(search));
            }).toList();
            if (docs.isEmpty) {
              return const Center(child: Text('No matching leave requests.'));
            }
            return ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: docs.length,
              itemBuilder: (context, i) {
                final d = docs[i].data();
                return Card(
                  child: ListTile(
                    title: Text(
                      '${deanText(d['studentName'])} - ${deanText(d['className'])}',
                    ),
                    subtitle: Text(
                      '${deanText(d['registerNo'])}\n${deanDate(d['fromDate'])} - ${deanDate(d['toDate'])}',
                    ),
                    trailing: Text(deanText(d['status'])),
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('Leave request'),
                        content: SingleChildScrollView(
                          child: Text(
                            'Reason: ${deanText(d['reason'])}\nStatus: ${deanText(d['status'])}\nUpdated: ${deanDate(d['updatedAt'])}',
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(c),
                            child: const Text('Close'),
                          ),
                        ],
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
