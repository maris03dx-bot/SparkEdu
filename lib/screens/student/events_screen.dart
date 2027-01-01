import 'package:material_ui/material_ui.dart';
import 'approved_events_screen.dart';
import 'event_request_screen.dart';
import 'pending_events_screen.dart';
import 'od_request_screen.dart';
import 'od_status_screen.dart';

class EventsScreen extends StatelessWidget {
  const EventsScreen({super.key});
  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  Widget _poster(
    BuildContext context, {
    required String label,
    required String title,
    required String description,
    required IconData icon,
    required Color color,
    required Color ink,
    required Widget destination,
  }) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(context, destination),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: ink,
                        fontSize: 11,
                        letterSpacing: 1.8,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Icon(icon, color: ink, size: 30),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                title,
                style: TextStyle(
                  color: ink,
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      description,
                      style: TextStyle(color: ink, fontSize: 14),
                    ),
                  ),
                  Icon(Icons.arrow_forward, color: ink),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFFF8F5EF),
    child: ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: [
        const Text(
          'BEYOND THE CLASSROOM',
          style: TextStyle(
            color: Color(0xFF755326),
            letterSpacing: 2,
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          'Campus life',
          style: TextStyle(
            color: Color(0xFF252B32),
            fontSize: 38,
            fontWeight: FontWeight.w800,
          ),
        ),
        const Text(
          'Discover approved events and bring your ideas to campus.',
          style: TextStyle(color: Color(0xFF50565C)),
        ),
        const SizedBox(height: 22),
        _poster(
          context,
          label: 'DISCOVER',
          title: 'Campus events',
          description: 'Explore approved events and their schedules.',
          icon: Icons.event_available,
          color: const Color(0xFFFFD46B),
          ink: const Color(0xFF422D12),
          destination: const ApprovedEventsScreen(),
        ),
        const SizedBox(height: 12),
        _poster(
          context,
          label: 'CREATE',
          title: 'Make it happen',
          description: 'Send an event proposal to your Mentor.',
          icon: Icons.lightbulb_outline,
          color: const Color(0xFFDAE9D0),
          ink: const Color(0xFF29482D),
          destination: const EventRequestScreen(),
        ),
        const SizedBox(height: 12),
        _poster(
          context,
          label: 'TRACK',
          title: 'My proposals',
          description: 'Follow Mentor and Associate Dean decisions.',
          icon: Icons.pending_actions,
          color: const Color(0xFFF4DDD8),
          ink: const Color(0xFF6F3731),
          destination: const PendingEventsScreen(),
        ),
        const SizedBox(height: 25),
        const Text(
          'On duty (OD)',
          style: TextStyle(
            color: Color(0xFF252B32),
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        const Text(
          'Separate from event approval.',
          style: TextStyle(color: Color(0xFF50565C)),
        ),
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.assignment_add, color: Color(0xFF29482D)),
          title: const Text(
            'Apply for OD',
            style: TextStyle(color: Color(0xFF252B32)),
          ),
          trailing: const Icon(Icons.chevron_right, color: Color(0xFF252B32)),
          onTap: () => _open(context, const ODRequestScreen()),
        ),
        const Divider(),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.fact_check, color: Color(0xFF29482D)),
          title: const Text(
            'My OD requests',
            style: TextStyle(color: Color(0xFF252B32)),
          ),
          trailing: const Icon(Icons.chevron_right, color: Color(0xFF252B32)),
          onTap: () => _open(context, const ODStatusScreen()),
        ),
      ],
    ),
  );
}
