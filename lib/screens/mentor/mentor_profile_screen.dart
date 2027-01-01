import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

class MentorProfileScreen extends StatelessWidget {
  const MentorProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final User? currentUser = FirebaseAuth.instance.currentUser;

    if (currentUser == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('My Profile'),
          backgroundColor: const Color(0xFF32685B),
          foregroundColor: Colors.white,
        ),
        body: const Center(
          child: Text(
            'Unable to load mentor profile.',
            style: TextStyle(fontSize: 16),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF0F5F0),
      appBar: AppBar(
        title: const Text(
          'My Profile',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        backgroundColor: const Color(0xFF32685B),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('security_profiles')
            .doc(currentUser.uid)
            .snapshots(includeMetadataChanges: true),
        builder: (context, trusted) {
          if (trusted.hasError) {
            return const Center(child: Text('Authorization unavailable.'));
          }
          if (!trusted.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (trusted.data!.metadata.isFromCache ||
              trusted.data!.metadata.hasPendingWrites ||
              trusted.data!.data()?['role'] != 'Mentor' ||
              trusted.data!.data()?['uid'] != currentUser.uid ||
              FirebaseAuth.instance.currentUser?.uid != currentUser.uid) {
            return const Center(
              child: Text('Mentor authorization could not be verified.'),
            );
          }
          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('users')
                .where('uid', isEqualTo: currentUser.uid)
                .limit(1)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              if (snapshot.hasError) {
                return const Center(
                  child: Text(
                    'Unable to load profile information.',
                    style: TextStyle(fontSize: 16),
                  ),
                );
              }

              if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                return const Center(
                  child: Text(
                    'Mentor profile was not found.',
                    style: TextStyle(fontSize: 16),
                  ),
                );
              }

              final Map<String, dynamic> data = snapshot.data!.docs.first
                  .data();

              final String name = _value(data['name'], 'Mentor');

              final String email = _value(
                data['email'],
                currentUser.email ?? '-',
              );

              final String role = _value(data['role'], 'Mentor');

              final String employeeId = _value(data['employeeId'], '-');

              final String department = _value(data['department'], '-');

              final String account = _value(
                data['accountStatus'],
                'Not recorded',
              );

              return SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _ProfileHeader(
                      name: name,
                      department: department,
                      role: role,
                    ),

                    const SizedBox(height: 20),

                    _ProfileSection(
                      title: 'Personal Information',
                      icon: Icons.person_outline,
                      children: [
                        _ProfileInfoTile(
                          icon: Icons.person_outline,
                          title: 'Name',
                          value: name,
                        ),
                        _ProfileInfoTile(
                          icon: Icons.badge_outlined,
                          title: 'Employee ID',
                          value: employeeId,
                        ),
                        _ProfileInfoTile(
                          icon: Icons.email_outlined,
                          title: 'Email',
                          value: email,
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    _ProfileSection(
                      title: 'Academic Information',
                      icon: Icons.school_outlined,
                      children: [
                        _ProfileInfoTile(
                          icon: Icons.business_outlined,
                          title: 'Department',
                          value: department,
                        ),
                        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                          stream: FirebaseFirestore.instance
                              .collection('classes')
                              .where('mentorUid', isEqualTo: currentUser.uid)
                              .snapshots(),
                          builder: (context, classes) {
                            if (classes.hasError) {
                              return const Text(
                                'Assigned classes unavailable.',
                              );
                            }
                            if (!classes.hasData) {
                              return const LinearProgressIndicator();
                            }
                            final ids =
                                classes.data!.docs
                                    .where(
                                      (doc) =>
                                          doc.data()['className'] == doc.id,
                                    )
                                    .map((doc) => doc.id)
                                    .toList()
                                  ..sort();
                            return _ProfileInfoTile(
                              icon: Icons.groups_outlined,
                              title: 'Assigned classes',
                              value: ids.isEmpty
                                  ? 'None assigned'
                                  : ids.join(', '),
                            );
                          },
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    _ProfileSection(
                      title: 'Account Information',
                      icon: Icons.security_outlined,
                      children: [
                        _ProfileInfoTile(
                          icon: Icons.verified_user_outlined,
                          title: 'Role',
                          value: role,
                        ),
                        _ProfileInfoTile(
                          icon: Icons.lock_outline,
                          title: 'Account',
                          value: account,
                        ),
                      ],
                    ),

                    const SizedBox(height: 20),

                    Card(
                      color: const Color(0xFFE1EEE6),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.all(16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline, color: Color(0xFF32685B)),
                            SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Your mentor profile information is managed through your SparkEdu account.',
                                style: TextStyle(
                                  color: Color(0xFF55505F),
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  static String _value(dynamic value, String fallback) {
    if (value == null) {
      return fallback;
    }

    final String text = value.toString().trim();

    if (text.isEmpty) {
      return fallback;
    }

    return text;
  }
}

class _ProfileHeader extends StatelessWidget {
  final String name;
  final String department;
  final String role;

  const _ProfileHeader({
    required this.name,
    required this.department,
    required this.role,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const CircleAvatar(
              radius: 48,
              backgroundColor: Color(0xFFEDE9FE),
              child: Icon(Icons.person, size: 54, color: Color(0xFF32685B)),
            ),
            const SizedBox(height: 16),
            Text(
              name,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              role,
              style: const TextStyle(
                color: Color(0xFF32685B),
                fontWeight: FontWeight.w600,
              ),
            ),
            if (department != '-') ...[
              const SizedBox(height: 5),
              Text(department, style: TextStyle(color: Colors.grey.shade700)),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProfileSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;

  const _ProfileSection({
    required this.title,
    required this.icon,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Icon(icon, color: const Color(0xFF32685B)),
                  const SizedBox(width: 10),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _ProfileInfoTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;

  const _ProfileInfoTile({
    required this.icon,
    required this.title,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      leading: Icon(icon, color: Colors.grey.shade700),
      title: Text(
        title,
        style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
      ),
    );
  }
}
