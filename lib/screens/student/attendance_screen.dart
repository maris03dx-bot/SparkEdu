import 'package:material_ui/material_ui.dart';

import 'attendance_dashboard_screen.dart';

// Preserve the existing navigation entry point; both routes use the same UI.
class AttendanceScreen extends StatelessWidget {
  const AttendanceScreen({super.key});

  @override
  Widget build(BuildContext context) => const AttendanceDashboardScreen();
}
