import 'package:material_ui/material_ui.dart';
import '../shared/od_approval_screen.dart';
import '../shared/timetable_viewer_screen.dart';
import '../shared/semester_results_screen.dart';
import '../../utils/logout_helper.dart';
import 'associate_dean_students_screen.dart';
import 'associate_dean_teachers_screen.dart';
import 'associate_dean_mentors_screen.dart';
import 'associate_dean_announcements_screen.dart';
import 'associate_dean_reports_screen.dart';
import 'associate_dean_statistics_screen.dart';
import 'associate_dean_event_requests_screen.dart';
import 'associate_dean_classes_screen.dart';
import 'dean_access.dart';
import 'dean_teacher_requests_screen.dart';
import 'dean_attendance_screen.dart';
import 'dean_leave_overview_screen.dart';
import 'dean_profile_screen.dart';

class AssociateDeanDashboard extends StatelessWidget {
  const AssociateDeanDashboard({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF3F6F5),
    appBar: AppBar(
      title: const Text('Associate Dean'),
      backgroundColor: const Color(0xFF164D4B),
      foregroundColor: Colors.white,
      actions: [
        IconButton(
          tooltip: 'Logout',
          icon: const Icon(Icons.logout),
          onPressed: () => LogoutHelper.showLogoutDialog(context),
        ),
      ],
    ),
    body: DeanAccess(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: const Color(0xFF164D4B),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Academic command centre',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Academic oversight, verified workflows and records.',
                    style: TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
          ),
          section(context, 'Overview', [
            (
              'Statistics',
              Icons.dashboard,
              const AssociateDeanStatisticsScreen(),
            ),
            ('Reports', Icons.bar_chart, const AssociateDeanReportsScreen()),
            ('My profile', Icons.person, const DeanProfileScreen()),
            (
              'Class attendance',
              Icons.fact_check,
              const DeanAttendanceScreen(),
            ),
          ]),
          section(context, 'Academic management', [
            ('Students', Icons.school, const AssociateDeanStudentsScreen()),
            (
              'Subject teachers',
              Icons.person,
              const AssociateDeanTeachersScreen(),
            ),
            ('Mentors', Icons.groups, const AssociateDeanMentorsScreen()),
            (
              'Manage classes',
              Icons.class_,
              const AssociateDeanClassesScreen(),
            ),
            ('Timetable', Icons.calendar_month, const TimetableViewerScreen()),
            ('Semester results', Icons.school, const DeanResultsScreen()),
          ]),
          section(context, 'Requests and communication', [
            ('OD approvals', Icons.fact_check, const ODApprovalScreen()),
            if (teacherDeanApprovalEnabled)
              (
                'Teacher deactivation requests',
                Icons.person_off,
                const DeanTeacherRequestsScreen(),
              ),
            (
              'Event approvals',
              Icons.event,
              const AssociateDeanEventRequestsScreen(),
            ),
            (
              'Leave oversight',
              Icons.event_available,
              const DeanLeaveOverviewScreen(),
            ),
            (
              'Announcements',
              Icons.campaign,
              const AssociateDeanAnnouncementsScreen(),
            ),
          ]),
        ],
      ),
    ),
  );
  Widget section(
    BuildContext context,
    String label,
    List<(String, IconData, Widget)> entries,
  ) => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(label, style: Theme.of(context).textTheme.titleLarge),
        ),
        for (final entry in entries)
          Card(
            child: ListTile(
              leading: Icon(entry.$2, color: const Color(0xFF164D4B)),
              title: Text(entry.$1),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DeanAccess(child: entry.$3),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
