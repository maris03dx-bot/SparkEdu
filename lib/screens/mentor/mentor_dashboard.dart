import '../shared/od_approval_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import 'mentor_students_screen.dart';
import 'mentor_chat_screen.dart';
import 'mentor_leave_screen.dart';
import 'mentor_reports_screen.dart';
import 'mentor_profile_screen.dart';
import 'mentor_event_requests_screen.dart';
import 'mentor_subjects_screen.dart';
import 'mentor_timetable_screen.dart';
import 'mentor_spark_ai_alerts_screen.dart';
import 'mentor_teachers_screen.dart';

import '../../utils/logout_helper.dart';

class MentorDashboard extends StatefulWidget {
  const MentorDashboard({super.key});

  @override
  State<MentorDashboard> createState() => _MentorDashboardState();
}

class _MentorDashboardState extends State<MentorDashboard> {
  // SparkEdu Mentor Home V2.
  late final Stream<String> _mentorNameStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _mentorClassesStream;

  Stream<QuerySnapshot<Map<String, dynamic>>> _watchMentorClasses() async* {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      throw StateError('Sign in again.');
    }
    if (!mounted || FirebaseAuth.instance.currentUser?.uid != uid) {
      return;
    }
    try {
      final db = FirebaseFirestore.instance;
      final profile = await db
          .collection('security_profiles')
          .doc(uid)
          .get(const GetOptions(source: Source.server));
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != uid) {
        return;
      }
      final data = profile.data();
      if (data?['uid'] != uid || data?['role'] != 'Mentor') {
        throw StateError('Mentor authorization unavailable.');
      }
      await for (final snapshot
          in db
              .collection('classes')
              .where('mentorUid', isEqualTo: uid)
              .snapshots()) {
        if (!mounted || FirebaseAuth.instance.currentUser?.uid != uid) {
          return;
        }
        yield snapshot;
      }
    } catch (_) {
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != uid) {
        return;
      }
      rethrow;
    }
  }

  @override
  void initState() {
    super.initState();
    _mentorNameStream = _createMentorNameStream();
    _mentorClassesStream = _watchMentorClasses();
  }

  Stream<String> _createMentorNameStream() {
    final User? currentUser = FirebaseAuth.instance.currentUser;

    if (currentUser == null) {
      return Stream<String>.value('Mentor');
    }

    return FirebaseFirestore.instance
        .collection('users')
        .where('uid', isEqualTo: currentUser.uid)
        .limit(1)
        .snapshots()
        .map((snapshot) {
          if (snapshot.docs.isEmpty) {
            return 'Mentor';
          }

          final data = snapshot.docs.first.data();
          final dynamic nameValue = data['name'];

          if (nameValue == null) {
            return 'Mentor';
          }

          final String name = nameValue.toString().trim();

          if (name.isEmpty) {
            return 'Mentor';
          }

          return name;
        });
  }

  void _openPage(Widget Function() pageBuilder) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => pageBuilder()));
  }

  Widget _buildButton({
    required IconData icon,
    required String title,
    required Color color,
    required Widget Function() pageBuilder,
  }) {
    return Material(
      color: const Color(0xFFFFFFFF),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openPage(pageBuilder),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withAlpha(24),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Color(0xFF352C3B),
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right, color: Color(0xFF756A7A)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWelcomeCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        StreamBuilder<String>(
          stream: _mentorNameStream,
          builder: (context, snapshot) => Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: const Color(0xFF49334F),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'MENTOR WORKSPACE',
                  style: TextStyle(
                    color: Color(0xFFF4D88A),
                    fontSize: 11,
                    letterSpacing: 1.6,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  snapshot.data ?? 'Mentor',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 27,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Guide your classes. Support every learner.',
                  style: TextStyle(color: Color(0xFFEADFEB), fontSize: 14),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE6DFE8)),
          ),
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _mentorClassesStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text(
                  'Assigned classes unavailable. Check your account or connection.',
                  style: TextStyle(color: Color(0xFF49334F)),
                );
              }
              if (!snapshot.hasData) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              final docs = snapshot.data!.docs.toList()
                ..sort((a, b) => a.id.compareTo(b.id));
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Assigned classes',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF352C3B),
                          ),
                        ),
                      ),
                      Text(
                        '${docs.length}',
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF49334F),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (docs.isEmpty)
                    const Text(
                      'No classes assigned. Contact the Associate Dean.',
                      style: TextStyle(color: Color(0xFF756A7A)),
                    ),
                  for (final doc in docs)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF7F1E4),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              doc.id,
                              style: const TextStyle(
                                color: Color(0xFF352C3B),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              [
                                    doc.data()['department'],
                                    doc.data()['year'],
                                    doc.data()['section'],
                                  ]
                                  .where(
                                    (value) =>
                                        value != null &&
                                        value.toString().trim().isNotEmpty,
                                  )
                                  .map((value) => value.toString())
                                  .join(' / '),
                              style: const TextStyle(
                                color: Color(0xFF756A7A),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 22),
        const Text(
          'Academic tools',
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w700,
            color: Color(0xFF352C3B),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F1EB),
      appBar: AppBar(
        title: const Text('Mentor workspace'),
        centerTitle: true,
        backgroundColor: const Color(0xFF49334F),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: () {
              LogoutHelper.showLogoutDialog(context);
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            _buildWelcomeCard(),

            const SizedBox(height: 30),

            _buildButton(
              icon: Icons.people,
              title: 'My Students',
              color: Colors.blue,
              pageBuilder: () => const MentorStudentsScreen(),
            ),

            const SizedBox(height: 15),

            _buildButton(
              icon: Icons.fact_check,
              title: 'OD Approvals',
              color: Colors.teal,
              pageBuilder: () => const ODApprovalScreen(),
            ),
            const SizedBox(height: 15),
            _buildButton(
              icon: Icons.menu_book,
              title: 'Manage Subjects',
              color: Colors.indigo,
              pageBuilder: () => const MentorSubjectsScreen(),
            ),

            const SizedBox(height: 15),

            _buildButton(
              icon: Icons.calendar_month,
              title: 'Timetable Manager',
              color: const Color(0xFF0B1F4D),
              pageBuilder: () => const MentorTimetableScreen(),
            ),

            const SizedBox(height: 15),

            _buildButton(
              icon: Icons.person_add_alt_1,
              title: 'Subject Teacher Management',
              color: Colors.deepPurple,
              pageBuilder: () => const MentorTeachersScreen(),
            ),

            const SizedBox(height: 15),

            _buildButton(
              icon: Icons.chat,
              title: 'Communication & support',
              color: Colors.teal,
              pageBuilder: () => const MentorChatScreen(),
            ),

            const SizedBox(height: 15),

            _buildButton(
              icon: Icons.notifications_active,
              title: 'SparkAI Doubt Alerts',
              color: Colors.redAccent,
              pageBuilder: () => const MentorSparkAIDoubtAlertsScreen(),
            ),

            const SizedBox(height: 15),

            _buildButton(
              icon: Icons.event,
              title: 'Event Requests',
              color: Colors.orange,
              pageBuilder: () => const MentorEventRequestsScreen(),
            ),

            const SizedBox(height: 15),

            _buildButton(
              icon: Icons.assignment,
              title: 'Leave Requests',
              color: Colors.green,
              pageBuilder: () => const MentorLeaveScreen(),
            ),

            const SizedBox(height: 15),

            _buildButton(
              icon: Icons.bar_chart,
              title: 'Attendance & reports',
              color: Colors.purple,
              pageBuilder: () => const MentorReportsScreen(),
            ),

            const SizedBox(height: 15),

            _buildButton(
              icon: Icons.person,
              title: 'My Profile',
              color: Colors.teal,
              pageBuilder: () => const MentorProfileScreen(),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
