import 'package:material_ui/material_ui.dart';

import 'direct_chat_screen.dart';
import '../shared/mentor_private_chat.dart';
import 'group_chat_screen.dart';
import 'anonymous_subject_screen.dart';
import 'announcements_screen.dart';

class CommunicationHome extends StatelessWidget {
  const CommunicationHome({super.key});
  static const _ink = Color(0xFF183333);
  static const _teal = Color(0xFF126B66);
  static const _paper = Color(0xFFF3F8F7);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _paper,
      child: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 26, 20, 28),
          children: [
            const Text(
              'CAMPUS CONNECTIONS',
              style: TextStyle(
                color: _teal,
                letterSpacing: 1.8,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Conversations',
              style: TextStyle(
                color: _ink,
                fontSize: 30,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Talk to your teachers, join discussions and follow campus updates.',
              style: TextStyle(
                color: Color(0xFF526966),
                fontSize: 14,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 28),
            _section('MESSAGES'),
            _entry(
              context,
              Icons.person_outline,
              'My Mentor',
              'Private academic guidance',
              const MentorPrivateChat(mentor: false),
              _teal,
            ),
            _entry(
              context,
              Icons.chat_bubble_outline_rounded,
              'Direct messages',
              'Find teachers assigned to your class',
              const DirectChatScreen(),
              _teal,
            ),
            _entry(
              context,
              Icons.groups_outlined,
              'Subject discussions',
              'Open existing subject conversations',
              const GroupChatScreen(),
              const Color(0xFF3C6490),
            ),
            const SizedBox(height: 24),
            _section('ACADEMIC SUPPORT'),
            _entry(
              context,
              Icons.help_outline_rounded,
              'Anonymous doubts',
              'Open the subject doubt workspace',
              const AnonymousSubjectScreen(),
              const Color(0xFF78588A),
            ),
            const SizedBox(height: 24),
            _section('CAMPUS UPDATES'),
            _entry(
              context,
              Icons.campaign_outlined,
              'Announcements',
              'Read teacher and campus notices',
              const AnnouncementsScreen(),
              const Color(0xFF94601D),
            ),
            const SizedBox(height: 24),
            const Text(
              'Keep conversations respectful and academic. Avoid sharing passwords or sensitive personal information.',
              style: TextStyle(
                color: Color(0xFF526966),
                fontSize: 12,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(String label) => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Text(
      label,
      style: const TextStyle(
        color: Color(0xFF526966),
        fontSize: 11,
        letterSpacing: 1.4,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  Widget _entry(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle,
    Widget page,
    Color accent,
  ) {
    return Column(
      children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 0,
            vertical: 8,
          ),
          leading: CircleAvatar(
            radius: 25,
            backgroundColor: accent.withValues(alpha: .12),
            child: Icon(icon, color: accent),
          ),
          title: Text(
            title,
            style: const TextStyle(
              color: _ink,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: Text(
            subtitle,
            style: const TextStyle(color: Color(0xFF526966), fontSize: 13),
          ),
          trailing: const Icon(Icons.chevron_right, color: _teal),
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => page)),
        ),
        const Divider(height: 1, color: Color(0xFFD6E3DF)),
      ],
    );
  }
}
