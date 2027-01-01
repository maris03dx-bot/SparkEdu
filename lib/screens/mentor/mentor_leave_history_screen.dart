import 'mentor_class_scope.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

class MentorLeaveHistoryScreen extends StatelessWidget {
  final Map<String, dynamic> studentData;

  const MentorLeaveHistoryScreen({super.key, required this.studentData});

  Color getStatusColor(String status) {
    switch (status) {
      case "Approved":
        return Colors.green;
      case "Rejected":
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  @override
  Widget build(BuildContext context) {
    final String studentId = mentorText(studentData["uid"]);

    return Scaffold(
      appBar: AppBar(
        title: Text("${studentData["name"]}'s Leave History"),
        centerTitle: true,
      ),
      body: MentorClassScope(
        fixedClass: mentorText(studentData['className']),
        builder: (context, classId) => studentId.isEmpty
            ? const Center(child: Text('Student UID unavailable.'))
            : StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection("leave_requests")
                    .where("studentUid", isEqualTo: studentId)
                    .where("className", isEqualTo: classId)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(child: Text(snapshot.error.toString()));
                  }

                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final docs = (snapshot.data?.docs.toList() ?? [])
                    ..sort((a, b) {
                      final x = (a.data() as Map<String, dynamic>)["createdAt"];
                      final y = (b.data() as Map<String, dynamic>)["createdAt"];
                      return (y is Timestamp ? y.millisecondsSinceEpoch : 0)
                          .compareTo(
                            x is Timestamp ? x.millisecondsSinceEpoch : 0,
                          );
                    });

                  if (docs.isEmpty) {
                    return const Center(
                      child: Text(
                        "No leave requests found",
                        style: TextStyle(fontSize: 18),
                      ),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.all(15),
                    itemCount: docs.length,
                    itemBuilder: (context, index) {
                      final data = docs[index].data() as Map<String, dynamic>;

                      final from = data["fromDate"];
                      final to = data["toDate"];
                      final dates = from is Timestamp && to is Timestamp
                          ? "${DateFormat('dd MMM yyyy').format(from.toDate())} - ${DateFormat('dd MMM yyyy').format(to.toDate())}"
                          : "Dates unavailable";

                      final status = data["status"] ?? "Pending";

                      return Card(
                        margin: const EdgeInsets.only(bottom: 15),
                        elevation: 4,
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: getStatusColor(status),
                            child: const Icon(
                              Icons.event_available,
                              color: Colors.white,
                            ),
                          ),
                          title: Text(
                            data["reason"] ?? "",
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(dates),
                          trailing: Text(
                            status,
                            style: TextStyle(
                              color: getStatusColor(status),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
      ),
    );
  }
}
