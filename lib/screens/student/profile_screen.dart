import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../utils/logout_helper.dart';
import '../shared/semester_results_screen.dart';
import 'leave_status_screen.dart';
import 'od_status_screen.dart';
import 'student_notifications_screen.dart';

const _paper = Color(0xFFF5F1EC);
const _ink = Color(0xFF302B29);
const _accent = Color(0xFF9B4E37);
const _muted = Color(0xFF6D605A);
const _line = Color(0xFFDCD3CA);
const _dark = Color(0xFF47362F);
String _str(Object? value) => value?.toString().trim() ?? '';
String _display(String value) => value.isEmpty ? 'Not available' : value;

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final uid = snapshot.data?.uid;
        if (snapshot.hasError || uid == null) {
          return const Center(child: Text('Sign in to view your profile.'));
        }
        return _ProfileV2(
          key: ValueKey(uid),
          uid: uid,
          logout: () => LogoutHelper.showLogoutDialog(context),
        );
      },
    );
  }
}

class _Identity {
  final String name;
  final String registerNo;
  final String className;
  final String department;
  final String year;
  final String section;
  final String email;
  final String phone;
  final bool contactAvailable;

  const _Identity({
    required this.name,
    required this.registerNo,
    required this.className,
    required this.department,
    required this.year,
    required this.section,
    required this.email,
    required this.phone,
    required this.contactAvailable,
  });
}

class _ProfileV2 extends StatefulWidget {
  final String uid;
  final Future<void> Function() logout;
  const _ProfileV2({super.key, required this.uid, required this.logout});

  @override
  State<_ProfileV2> createState() => _ProfileV2State();
}

class _ProfileV2State extends State<_ProfileV2> {
  final _db = FirebaseFirestore.instance;
  late Future<_Identity> _profile;

  @override
  void initState() {
    super.initState();
    _profile = _load();
  }

  Future<_Identity> _load() async {
    final uid = widget.uid;
    const server = GetOptions(source: Source.server);
    final trusted =
        (await _db
                .collection('security_profiles')
                .doc(uid)
                .get(server)
                .timeout(const Duration(seconds: 25)))
            .data();
    if (trusted == null ||
        trusted['uid'] != uid ||
        trusted['role'] != 'Student') {
      throw StateError(
        'Verified student account required. Contact your Mentor.',
      );
    }
    final name = _str(trusted['studentName']);
    final reg = _str(trusted['registerNo']);
    final className = _str(trusted['className']);
    if (name.isEmpty ||
        reg.isEmpty ||
        className.isEmpty ||
        className.contains('/')) {
      throw StateError(
        'Your verified academic identity is incomplete. Contact your Mentor.',
      );
    }
    final record =
        (await _db
                .collection('classes')
                .doc(className)
                .get(server)
                .timeout(const Duration(seconds: 25)))
            .data();
    if (record == null || record['className'] != className) {
      throw StateError(
        'Your verified class is unavailable. Contact your Mentor.',
      );
    }
    String phone = '';
    bool contactAvailable = false;
    try {
      final profiles = await _db
          .collection('users')
          .where('uid', isEqualTo: uid)
          .limit(2)
          .get(server)
          .timeout(const Duration(seconds: 25));
      if (profiles.docs.length == 1) {
        final data = profiles.docs.single.data();
        if (data['uid'] == uid && data['role'] == 'Student') {
          phone = _str(data['phone']);
          contactAvailable = true;
        }
      }
    } catch (_) {
      // Optional contact details must not hide the verified academic identity.
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != uid) {
      throw StateError('Account changed.');
    }
    return _Identity(
      name: name,
      registerNo: reg,
      className: className,
      department: _str(record['department']),
      year: _str(record['year']),
      section: _str(record['section']),
      email: _str(user.email),
      phone: phone,
      contactAvailable: contactAvailable,
    );
  }

  Future<void> _refresh() async {
    if (!mounted) {
      return;
    }
    final next = _load();
    setState(() {
      _profile = next;
    });
    try {
      await next;
    } catch (_) {
      // The FutureBuilder displays the error and retry action.
    }
  }

  Future<void> _copyRegister(String registerNo) async {
    try {
      await Clipboard.setData(ClipboardData(text: registerNo));
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != widget.uid) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Register number copied.')));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not copy register number.')),
        );
      }
    }
  }

  void _open(Widget page) {
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _paper,
      child: FutureBuilder<_Identity>(
        future: _profile,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: _accent),
            );
          }
          if (snapshot.hasError || !snapshot.hasData) {
            final error = snapshot.error;
            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const SizedBox(height: 48),
                const Icon(Icons.badge_outlined, color: _accent, size: 48),
                const SizedBox(height: 16),
                Text(
                  error is StateError
                      ? error.message.toString()
                      : 'Unable to load your profile. Check your connection and retry.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _ink),
                ),
                const SizedBox(height: 16),
                OutlinedButton(onPressed: _refresh, child: const Text('Retry')),
                TextButton(
                  onPressed: widget.logout,
                  child: const Text('Sign out'),
                ),
              ],
            );
          }
          if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
            return const SizedBox.shrink();
          }
          final p = snapshot.data!;
          return RefreshIndicator(
            color: _accent,
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'STUDENT RECORD',
                        style: TextStyle(
                          color: _accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 2,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh profile',
                      onPressed: _refresh,
                      icon: const Icon(Icons.refresh, color: _accent),
                    ),
                  ],
                ),
                const Text(
                  'Academic identity',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 18),
                _IdentityCard(
                  profile: p,
                  copy: () => _copyRegister(p.registerNo),
                ),
                const SizedBox(height: 24),
                const _SectionTitle('Academic details'),
                _detail('Department', _display(p.department)),
                _detail('Academic year', _display(p.year)),
                _detail('Section', _display(p.section)),
                const SizedBox(height: 8),
                const Text(
                  'Academic identity is maintained by your academic administration.',
                  style: TextStyle(color: _muted, fontSize: 12),
                ),
                const SizedBox(height: 24),
                const _SectionTitle('Account information'),
                _detail('Sign-in email', _display(p.email)),
                _detail(
                  'Phone',
                  p.contactAvailable ? _display(p.phone) : 'Unavailable',
                ),
                _detail('Account role', 'Student'),
                if (!p.contactAvailable) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'Contact record could not be verified. Pull to refresh or contact your Mentor.',
                    style: TextStyle(color: _muted, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 24),
                const _SectionTitle('My academic records'),
                _route(
                  Icons.school_outlined,
                  'Semester results',
                  () => _open(const StudentResultsScreen()),
                ),
                _route(
                  Icons.calendar_today_outlined,
                  'Leave history',
                  () => _open(const LeaveStatusScreen()),
                ),
                _route(
                  Icons.assignment_turned_in_outlined,
                  'OD requests',
                  () => _open(const ODStatusScreen()),
                ),
                _route(
                  Icons.notifications_none,
                  'Notifications',
                  () => _open(const StudentNotificationsScreen()),
                ),
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _accent,
                    side: const BorderSide(color: _accent),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: widget.logout,
                  icon: const Icon(Icons.logout),
                  label: const Text('Sign out'),
                ),
                const SizedBox(height: 12),
                const Text(
                  'SparkEdu / Student workspace',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _muted, fontSize: 12),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _detail(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: _muted, fontSize: 12)),
            const SizedBox(height: 4),
            SelectableText(
              value,
              style: const TextStyle(
                color: _ink,
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
      const Divider(height: 1, color: _line),
    ],
  );

  Widget _route(IconData icon, String label, VoidCallback action) => Column(
    children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: _accent),
        title: Text(
          label,
          style: const TextStyle(color: _ink, fontWeight: FontWeight.w500),
        ),
        trailing: const Icon(Icons.chevron_right, color: _muted),
        onTap: action,
      ),
      const Divider(height: 1, color: _line),
    ],
  );
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(
      text,
      style: const TextStyle(
        color: _ink,
        fontSize: 19,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _IdentityCard extends StatelessWidget {
  final _Identity profile;
  final VoidCallback copy;
  const _IdentityCard({required this.profile, required this.copy});

  @override
  Widget build(BuildContext context) {
    final initials = profile.name
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => String.fromCharCode(part.runes.first))
        .join()
        .toUpperCase();
    return Container(
      decoration: BoxDecoration(
        color: _dark,
        borderRadius: BorderRadius.circular(18),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.school, color: Color(0xFFE9C5AD), size: 22),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'SPARKEDU / STUDENT',
                  style: TextStyle(
                    color: Color(0xFFE9C5AD),
                    fontSize: 11,
                    letterSpacing: 1.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: const Color(0xFFF0DBCA),
                child: Text(
                  initials,
                  style: const TextStyle(
                    color: _dark,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 23,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      profile.className,
                      style: const TextStyle(
                        color: Color(0xFFE9C5AD),
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Divider(color: Color(0xFF80695D)),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'REGISTER NUMBER',
                      style: TextStyle(
                        color: Color(0xFFE9C5AD),
                        fontSize: 10,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      profile.registerNo,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: copy,
                tooltip: 'Copy register number',
                icon: const Icon(Icons.copy, color: Colors.white),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Verified academic record',
            style: TextStyle(color: Color(0xFFE9C5AD), fontSize: 12),
          ),
        ],
      ),
    );
  }
}
