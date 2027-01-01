import 'mentor_attendance_screen.dart';
import 'mentor_class_scope.dart';
import 'package:material_ui/material_ui.dart';

import 'student_performance_screen.dart';

class MentorStudentDetailScreen extends StatelessWidget {
  final Map<String, dynamic> studentData;

  const MentorStudentDetailScreen({super.key, required this.studentData});

  String getValue(String key, String fallback) {
    final value = studentData[key];

    if (value == null || value.toString().trim().isEmpty) {
      return fallback;
    }

    return value.toString();
  }

  @override
  Widget build(BuildContext context) {
    final name = getValue("name", "Student");
    final email = getValue("email", "N/A");
    final department = getValue("department", "N/A");
    final year = getValue("year", "N/A");
    final section = getValue("section", "N/A");
    final registerNo = getValue("registerNo", "N/A");
    final parentPhone = getValue("parentPhone", "N/A");

    return Scaffold(
      appBar: AppBar(
        title: const Text("Student Details"),
        centerTitle: true,
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: MentorClassScope(
        fixedClass: mentorText(studentData['className']),
        builder: (context, classId) => SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ====================================================
              // STUDENT HEADER
              // ====================================================

              Card(
                elevation: 5,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 45,
                        backgroundColor: Colors.blue.shade100,
                        child: Text(
                          name.isNotEmpty ? name[0].toUpperCase() : "S",
                          style: const TextStyle(
                            fontSize: 35,
                            fontWeight: FontWeight.bold,
                            color: Colors.blue,
                          ),
                        ),
                      ),
                      const SizedBox(height: 15),
                      Text(
                        name,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        "Student • $department • "
                        "$year Year • Section $section",
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          "Register No: $registerNo",
                          style: const TextStyle(
                            color: Colors.blue,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // ====================================================
              // STUDENT INFORMATION
              // ====================================================
              const Text(
                "Student Information",
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),

              const SizedBox(height: 12),

              Card(
                elevation: 3,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      _detailRow(Icons.badge, "Register Number", registerNo),
                      _divider(),
                      _detailRow(Icons.school, "Department", department),
                      _divider(),
                      _detailRow(Icons.calendar_month, "Year", year),
                      _divider(),
                      _detailRow(Icons.class_, "Section", section),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // ====================================================
              // CONTACT INFORMATION
              // ====================================================
              const Text(
                "Contact Information",
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),

              const SizedBox(height: 12),

              Card(
                elevation: 3,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      _detailRow(Icons.email, "Student Email", email),
                      _divider(),
                      _detailRow(Icons.phone, "Parent Phone", parentPhone),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 25),

              // ====================================================
              // STUDENT OVERVIEW
              // ====================================================
              const Text(
                "Academic Overview",
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),

              const SizedBox(height: 8),

              const Text(
                "Live information from the student's academic records.",
                style: TextStyle(color: Colors.grey, fontSize: 14),
              ),

              const SizedBox(height: 15),

              // ====================================================
              // LIVE ACADEMIC DATA
              // ====================================================
              MentorAttendanceSummary(studentData: studentData),
              MentorStudentActivitySummary(studentData: studentData),

              const SizedBox(height: 25),

              // ====================================================
              // PERFORMANCE
              // ====================================================
              SizedBox(
                width: double.infinity,
                height: 55,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.analytics),
                  label: const Text(
                    "View Performance Dashboard",
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.indigo,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            StudentPerformanceScreen(studentData: studentData),
                      ),
                    );
                  },
                ),
              ),

              const SizedBox(height: 25),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // DETAIL ROW
  // ============================================================

  static Widget _detailRow(IconData icon, String title, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: Colors.blue, size: 25),
        const SizedBox(width: 15),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(color: Colors.grey, fontSize: 13),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ============================================================
  // DIVIDER
  // ============================================================

  static Widget _divider() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 12),
      child: Divider(height: 1),
    );
  }
}
