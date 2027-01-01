// SparkEdu Teacher Profile V2. No academic identity writes.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/teaching_assignment_service.dart';

const _paper = Color(0xFFF1F6F4);
const _ink = Color(0xFF213D39);
const _accent = Color(0xFF31685E);
const _muted = Color(0xFF536C65);

String _value(Object? value) => value is String ? value.trim() : '';

class _ProfileData {
  final Map<String, dynamic> identity;
  final List<TeachingAssignment> courses;
  final String email;
  const _ProfileData(this.identity, this.courses, this.email);
}

class TeacherProfileV2 extends StatefulWidget {
  final String uid;
  final VoidCallback onClasses;
  final VoidCallback onLogout;
  const TeacherProfileV2({
    super.key,
    required this.uid,
    required this.onClasses,
    required this.onLogout,
  });

  @override
  State<TeacherProfileV2> createState() => _TeacherProfileV2State();
}

class _TeacherProfileV2State extends State<TeacherProfileV2> {
  late Future<_ProfileData> _profile;

  @override
  void initState() {
    super.initState();
    _profile = _load();
  }

  Future<_ProfileData> _load() async {
    final uid = widget.uid;
    final user = FirebaseAuth.instance.currentUser;
    if (uid.isEmpty || user == null || user.uid != uid) {
      throw StateError('Sign in again.');
    }
    // The assignment service verifies the trusted Subject Teacher role on the server.
    final courses = await TeachingAssignmentService.load(
      uid,
    ).timeout(const Duration(seconds: 30));
    final db = FirebaseFirestore.instance;
    const server = GetOptions(source: Source.server);
    final direct = await db
        .collection('users')
        .doc(uid)
        .get(server)
        .timeout(const Duration(seconds: 20));
    Map<String, dynamic>? data = direct.data();
    if (data == null) {
      final matches = await db
          .collection('users')
          .where('uid', isEqualTo: uid)
          .where('role', isEqualTo: 'Subject Teacher')
          .limit(2)
          .get(server)
          .timeout(const Duration(seconds: 20));
      if (matches.docs.length != 1) {
        throw StateError('Unique teacher profile required.');
      }
      data = matches.docs.single.data();
    }
    if (data['uid'] != uid ||
        data['role'] != 'Subject Teacher' ||
        FirebaseAuth.instance.currentUser?.uid != uid) {
      throw StateError('Teacher identity could not be verified.');
    }
    final email = user.email ?? _value(data['email']);
    return _ProfileData(data, courses, email);
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() {
      _profile = next;
    });
    try {
      await next;
    } catch (_) {
      // FutureBuilder presents the retry state.
    }
  }

  Widget _panel(Widget child) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: const Color(0xFFDCE7E2)),
    ),
    child: child,
  );

  Widget _heading(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 24, 2, 10),
    child: Text(
      label,
      style: const TextStyle(
        color: _ink,
        fontSize: 17,
        fontWeight: FontWeight.w800,
      ),
    ),
  );

  Widget _detail(IconData icon, String label, String value) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: _accent),
    title: Text(label, style: const TextStyle(color: _muted, fontSize: 12)),
    subtitle: Text(
      value.isEmpty ? 'Not available' : value,
      style: const TextStyle(color: _ink, fontWeight: FontWeight.w600),
    ),
  );

  Widget _stat(String number, String label) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          number,
          style: const TextStyle(
            color: _ink,
            fontSize: 26,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(label, style: const TextStyle(color: _muted, fontSize: 12)),
      ],
    ),
  );

  Widget _logout() => OutlinedButton.icon(
    onPressed: widget.onLogout,
    icon: const Icon(Icons.logout),
    label: const Text('Sign out'),
  );

  Widget _content(_ProfileData data) {
    final identity = data.identity;
    final rawName = _value(identity['name']);
    final name = rawName.isEmpty ? 'Subject Teacher' : rawName;
    final parts = name.split(RegExp(r'\s+'));
    final initials = '${parts.first[0]}${parts.length > 1 ? parts.last[0] : ''}'
        .toUpperCase();
    final classes = data.courses.map((course) => course.className).toSet();
    final designation = _value(identity['designation']);
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: _accent,
              borderRadius: BorderRadius.circular(26),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'FACULTY IDENTITY',
                  style: TextStyle(
                    color: Color(0xFFCFE8DE),
                    letterSpacing: 1.2,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 30,
                      backgroundColor: const Color(0xFFDBF0E6),
                      child: Text(
                        initials,
                        style: const TextStyle(
                          color: _ink,
                          fontWeight: FontWeight.w800,
                          fontSize: 24,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 23,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 5),
                          const Text(
                            'Subject Teacher',
                            style: TextStyle(
                              color: Color(0xFFCFE8DE),
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const Row(
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      size: 17,
                      color: Color(0xFFCFE8DE),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Trusted role verified',
                        style: TextStyle(color: Colors.white, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          _heading('Teaching portfolio'),
          _panel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _stat('${classes.length}', 'Assigned classes'),
                    _stat('${data.courses.length}', 'Course assignments'),
                  ],
                ),
                const SizedBox(height: 16),
                if (data.courses.isEmpty)
                  const Text(
                    'No verified subject assignments yet. Contact your Mentor.',
                    style: TextStyle(color: _muted),
                  ),
                for (final course in data.courses.take(5))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.book_outlined,
                          size: 18,
                          color: _accent,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${course.className} Â· ${course.subjectName}',
                            style: const TextStyle(color: _ink),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (data.courses.length > 5)
                  Text(
                    '${data.courses.length - 5} more assignments',
                    style: const TextStyle(color: _muted),
                  ),
                TextButton.icon(
                  onPressed: widget.onClasses,
                  icon: const Icon(Icons.arrow_forward),
                  label: const Text('View all classes and subjects'),
                ),
              ],
            ),
          ),
          _heading('Account details'),
          _panel(
            Column(
              children: [
                _detail(
                  Icons.badge_outlined,
                  'Employee ID',
                  _value(identity['employeeId']),
                ),
                const Divider(height: 1),
                _detail(
                  Icons.business_outlined,
                  'Department',
                  _value(identity['department']),
                ),
                if (designation.isNotEmpty) ...[
                  const Divider(height: 1),
                  _detail(Icons.school_outlined, 'Designation', designation),
                ],
                const Divider(height: 1),
                _detail(Icons.email_outlined, 'Account email', data.email),
                const Divider(height: 1),
                _detail(
                  Icons.phone_outlined,
                  'Phone',
                  _value(identity['phone']),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Academic identity and teaching assignments are maintained by authorized staff.',
            style: TextStyle(color: _muted, fontSize: 12),
          ),
          _heading('Session'),
          _logout(),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: _paper,
    child: StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, auth) {
        if (FirebaseAuth.instance.currentUser?.uid != widget.uid ||
            widget.uid.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Sign in again to access your profile.'),
                  _logout(),
                ],
              ),
            ),
          );
        }
        return FutureBuilder<_ProfileData>(
          future: _profile,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.lock_outline, color: _accent, size: 38),
                      const SizedBox(height: 12),
                      const Text(
                        'Could not verify your teacher profile. Check your connection or contact your administrator.',
                        textAlign: TextAlign.center,
                      ),
                      TextButton.icon(
                        onPressed: _refresh,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                      _logout(),
                    ],
                  ),
                ),
              );
            }
            return _content(snapshot.data!);
          },
        );
      },
    ),
  );
}
