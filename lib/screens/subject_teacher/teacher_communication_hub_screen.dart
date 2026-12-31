// SparkEdu Teacher Communication V2. Existing secured communication routes.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/teaching_assignment_service.dart';
import '../communication/group_chat_screen.dart';
import 'anonymous_doubts_teacher_screen.dart';
import 'manage_announcements_screen.dart';
import 'teacher_direct_chat_screen.dart';

const _paper = Color(0xFFF8F4EF);
const _ink = Color(0xFF312A2A);
const _accent = Color(0xFF69453D);
const _line = Color(0xFFE6DCD4);

class TeacherCommunicationHubScreen extends StatefulWidget {
  final String uid;
  final VoidCallback onLegacyTools;
  const TeacherCommunicationHubScreen({
    super.key,
    required this.uid,
    required this.onLegacyTools,
  });

  @override
  State<TeacherCommunicationHubScreen> createState() =>
      _TeacherCommunicationHubScreenState();
}

class _TeacherCommunicationHubScreenState
    extends State<TeacherCommunicationHubScreen> {
  late Future<List<TeachingAssignment>> _courses;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _courses = _load();
  }

  Future<List<TeachingAssignment>> _load() => TeachingAssignmentService.load(
    widget.uid,
  ).timeout(const Duration(seconds: 30));

  Future<void> _refresh() async {
    if (!mounted) {
      return;
    }
    final next = _load();
    setState(() {
      _courses = next;
    });
    try {
      await next;
    } catch (_) {
      // The FutureBuilder displays the failure and the retry action.
    }
  }

  Future<void> _open(Widget page) async {
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Account changed. Sign in again.')),
      );
      return;
    }
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => page));
    if (!mounted) {
      return;
    }
    await _refresh();
  }

  Widget _heading(String label) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text(
      label,
      style: const TextStyle(
        color: _ink,
        fontSize: 20,
        fontWeight: FontWeight.w800,
      ),
    ),
  );

  Widget _tool(
    IconData icon,
    String label,
    String description,
    Color fill,
    VoidCallback onTap,
  ) => Card(
    color: Colors.white,
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: _line),
    ),
    margin: const EdgeInsets.only(bottom: 9),
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      leading: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(icon, color: _accent),
      ),
      title: Text(
        label,
        style: const TextStyle(color: _ink, fontWeight: FontWeight.w700),
      ),
      subtitle: Text(description, style: const TextStyle(color: _accent)),
      trailing: const Icon(Icons.chevron_right, color: _accent),
      onTap: onTap,
    ),
  );

  Widget _panel(Widget child) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _line),
    ),
    child: child,
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _paper,
    appBar: AppBar(
      backgroundColor: _paper,
      foregroundColor: _ink,
      title: const Text('Communication'),
    ),
    body: FutureBuilder<List<TeachingAssignment>>(
      future: _courses,
      builder: (context, snapshot) {
        if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
          return const Center(
            child: Text('Sign in again to access communication.'),
          );
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return Center(
            child: TextButton.icon(
              onPressed: _refresh,
              icon: const Icon(Icons.refresh),
              label: const Text('Could not verify teaching assignments. Retry'),
            ),
          );
        }
        final courses = snapshot.data!;
        final classes = courses.map((course) => course.className).toSet();
        final matches = courses
            .where(
              (course) => '${course.className} ${course.subjectName}'
                  .toLowerCase()
                  .contains(_search),
            )
            .toList();
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: _accent,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'FACULTY CONNECTIONS',
                      style: TextStyle(
                        color: Color(0xFFF2D9C4),
                        fontSize: 11,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Stay connected.',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '${classes.length} assigned classes  Â·  ${courses.length} subjects',
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                    ),
                  ],
                ),
              ),
              _heading('Conversations'),
              _tool(
                Icons.forum_outlined,
                'Direct messages',
                'Open student conversations',
                const Color(0xFFF4DED6),
                () => _open(const TeacherDirectChatScreen()),
              ),
              _tool(
                Icons.groups_outlined,
                'Subject discussions',
                'Choose a class and assigned subject',
                const Color(0xFFDDE9DB),
                () => _open(const GroupChatScreen()),
              ),
              _tool(
                Icons.visibility_off,
                'Anonymous doubts',
                'Respond within subject channels',
                const Color(0xFFE7DEF0),
                () => _open(const AnonymousDoubtsTeacherScreen()),
              ),
              _heading('Other communication tools'),
              _tool(
                Icons.campaign_outlined,
                'Announcements',
                'Open existing notice management',
                const Color(0xFFF5E7C6),
                () => _open(const ManageAnnouncementsScreen()),
              ),
              _tool(
                Icons.call_outlined,
                'Existing communication tools',
                'Open the original chat and call workspace',
                const Color(0xFFE3E7EC),
                () {
                  Navigator.of(context).pop();
                  widget.onLegacyTools();
                },
              ),
              _heading('Current teaching channels'),
              TextField(
                onChanged: (value) =>
                    setState(() => _search = value.trim().toLowerCase()),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Find a class or subject',
                  filled: true,
                  fillColor: Colors.white,
                ),
              ),
              const SizedBox(height: 10),
              if (matches.isEmpty)
                _panel(
                  Text(
                    courses.isEmpty
                        ? 'No verified subject assignments. Contact your Mentor.'
                        : 'No matching subjects.',
                    style: const TextStyle(color: _ink),
                  ),
                ),
              for (final course in matches)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _panel(
                    Row(
                      children: [
                        const Icon(Icons.book_outlined, color: _accent),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                course.subjectName,
                                style: const TextStyle(
                                  color: _ink,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                course.className,
                                style: const TextStyle(color: _accent),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const Text(
                'Choose a subject in Discussions or Anonymous doubts to open its channel. Pull to refresh current assignments.',
                style: TextStyle(color: _accent, fontSize: 12),
              ),
            ],
          ),
        );
      },
    ),
  );
}
