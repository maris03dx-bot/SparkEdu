import 'package:material_ui/material_ui.dart';
import 'mentor_students_screen.dart';
import '../shared/mentor_private_chat.dart';
import 'mentor_teaching_portfolio.dart';
import 'mentor_spark_ai_alerts_screen.dart';
import 'mentor_event_requests_screen.dart';
import 'mentor_leave_screen.dart';

class MentorChatScreen extends StatelessWidget {
  const MentorChatScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFEFF3F5),
    appBar: AppBar(
      title: const Text('Communication & support'),
      backgroundColor: const Color(0xFF385C70),
      foregroundColor: Colors.white,
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Your academic contacts',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          'Use current class assignments and existing request workflows.',
        ),
        const SizedBox(height: 16),
        _link(
          context,
          Icons.chat_bubble_outline,
          'Private student messages',
          const MentorPrivateChat(mentor: true),
        ),
        _link(
          context,
          Icons.people,
          'Student directory',
          const MentorStudentsScreen(),
        ),
        _link(
          context,
          Icons.menu_book,
          'Teaching assignments',
          const MentorTeachingPortfolio(),
        ),
        _link(
          context,
          Icons.notifications_active,
          'SparkAI doubt alerts',
          const MentorSparkAIDoubtAlertsScreen(),
        ),
        _link(
          context,
          Icons.event,
          'Event requests',
          const MentorEventRequestsScreen(),
        ),
        _link(
          context,
          Icons.assignment,
          'Leave requests',
          const MentorLeaveScreen(),
        ),
      ],
    ),
  );
  Widget _link(
    BuildContext context,
    IconData icon,
    String label,
    Widget page,
  ) => Card(
    child: ListTile(
      leading: Icon(icon, color: const Color(0xFF385C70)),
      title: Text(label),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => page)),
    ),
  );
}
