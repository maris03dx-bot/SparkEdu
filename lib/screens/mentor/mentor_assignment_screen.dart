import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../shared/assignment_pdf.dart';

class MentorAssignmentScreen extends StatelessWidget {
  final Map<String, dynamic> studentData;
  const MentorAssignmentScreen({super.key, required this.studentData});
  @override
  Widget build(BuildContext context) {
    final uid = (studentData['uid'] ?? '').toString().trim();
    final className = (studentData['className'] ?? '').toString().trim();
    return Scaffold(
      appBar: AppBar(
        title: Text('${studentData['name'] ?? 'Student'} — Assignments'),
      ),
      body: uid.isEmpty || className.isEmpty
          ? const Center(
              child: Text('Verified student UID and class are required.'),
            )
          : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('assignment_submissions')
                  .where('studentUid', isEqualTo: uid)
                  .where('className', isEqualTo: className)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Text(
                      'Student submissions unavailable or outside your class.',
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final docs = snapshot.data!.docs;
                if (docs.isEmpty) {
                  return const Center(child: Text('No submitted assignments.'));
                }
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final doc in docs) ...[
                      Text(
                        (doc.data()['assignmentTitle'] ?? 'Assignment')
                            .toString(),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 17,
                        ),
                      ),
                      if (doc.data()['submittedAt'] is Timestamp)
                        Text(
                          DateFormat('dd MMM yyyy').format(
                            (doc.data()['submittedAt'] as Timestamp).toDate(),
                          ),
                        ),
                      Text('Marks: ${doc.data()['marks'] ?? 'Not evaluated'}'),
                      if ((doc.data()['remarks'] ?? '').toString().isNotEmpty)
                        Text(doc.data()['remarks'].toString()),
                      if (doc.data()['pdfSize'] is int &&
                          (doc.data()['pdfSize'] as int) > 0)
                        AssignmentPdfButton(
                          reference: doc.reference,
                          name: (doc.data()['pdfName'] ?? 'assignment.pdf')
                              .toString(),
                          size: doc.data()['pdfSize'] as int,
                        ),
                      const Divider(),
                    ],
                  ],
                );
              },
            ),
    );
  }
}
