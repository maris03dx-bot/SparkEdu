// SparkEdu Mentor Student Management V2.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import 'mentor_student_detail_screen.dart';

const _paper = Color(0xFFF4F1E7);
const _ink = Color(0xFF333A29);
const _olive = Color(0xFF56653D);
const _muted = Color(0xFF6C7160);
const _pale = Color(0xFFE5E9D5);

String _value(Object? value) => value?.toString().trim() ?? '';

class MentorStudentsScreen extends StatefulWidget {
  const MentorStudentsScreen({super.key});

  @override
  State<MentorStudentsScreen> createState() => _MentorStudentsScreenState();
}

class _MentorStudentsScreenState extends State<MentorStudentsScreen> {
  final _db = FirebaseFirestore.instance;
  late final Stream<User?> _auth = FirebaseAuth.instance.authStateChanges();

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _paper,
    appBar: AppBar(
      title: const Text('Student directory'),
      backgroundColor: _paper,
      foregroundColor: _ink,
      elevation: 0,
    ),
    body: StreamBuilder<User?>(
      stream: _auth,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const _Message('Account unavailable. Sign in again.');
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final user = snapshot.data;
        if (user == null) {
          return const _Message('Sign in to view your assigned classes.');
        }
        return _ClassDirectory(key: ValueKey(user.uid), uid: user.uid, db: _db);
      },
    ),
  );
}

class _ClassDirectory extends StatefulWidget {
  final String uid;
  final FirebaseFirestore db;
  const _ClassDirectory({super.key, required this.uid, required this.db});

  @override
  State<_ClassDirectory> createState() => _ClassDirectoryState();
}

class _ClassDirectoryState extends State<_ClassDirectory> {
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _classes =
      _watchClasses();
  String? _selected;

  Stream<QuerySnapshot<Map<String, dynamic>>> _watchClasses() async* {
    if (!mounted || FirebaseAuth.instance.currentUser?.uid != widget.uid) {
      return;
    }
    try {
      final profile = await widget.db
          .collection('security_profiles')
          .doc(widget.uid)
          .get(const GetOptions(source: Source.server));
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != widget.uid) {
        return;
      }
      if (profile.data()?['uid'] != widget.uid ||
          profile.data()?['role'] != 'Mentor') {
        throw StateError('Mentor authorization required.');
      }
      await for (final snapshot
          in widget.db
              .collection('classes')
              .where('mentorUid', isEqualTo: widget.uid)
              .snapshots(includeMetadataChanges: true)) {
        if (!mounted || FirebaseAuth.instance.currentUser?.uid != widget.uid) {
          return;
        }
        yield snapshot;
      }
    } catch (_) {
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != widget.uid) {
        return;
      }
      rethrow;
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _classes,
    builder: (context, snapshot) {
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
        return const _Message('Sign in again to view student records.');
      }
      if (snapshot.hasError) {
        return const _Message(
          'Could not verify your assigned classes. Reopen this screen.',
        );
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.data!.metadata.isFromCache) {
        return const _Message(
          'Waiting for current class assignments. Check your connection.',
        );
      }
      final classes =
          snapshot.data!.docs
              .where(
                (doc) =>
                    doc.data()['mentorUid'] == widget.uid &&
                    doc.data()['className'] == doc.id,
              )
              .toList()
            ..sort((a, b) => a.id.compareTo(b.id));
      if (classes.isEmpty) {
        return const _Message(
          'No verified classes assigned. Contact the Associate Dean.',
        );
      }
      var chosen = classes.first;
      for (final doc in classes) {
        if (doc.id == _selected) {
          chosen = doc;
          break;
        }
      }
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _olive,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'MENTOR / CLASS ROSTER',
                    style: TextStyle(
                      color: Color(0xFFE5E9D5),
                      letterSpacing: 1.2,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${classes.length} assigned ${classes.length == 1 ? 'class' : 'classes'}',
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Find a student and open their academic profile.',
                    style: TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: classes.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) => ChoiceChip(
                label: Text(classes[index].id),
                selected: chosen.id == classes[index].id,
                selectedColor: _pale,
                onSelected: (_) =>
                    setState(() => _selected = classes[index].id),
              ),
            ),
          ),
          Expanded(
            child: _Roster(
              key: ValueKey(chosen.id),
              uid: widget.uid,
              db: widget.db,
              classId: chosen.id,
              classData: chosen.data(),
            ),
          ),
        ],
      );
    },
  );
}

class _Roster extends StatefulWidget {
  final String uid, classId;
  final FirebaseFirestore db;
  final Map<String, dynamic> classData;
  const _Roster({
    super.key,
    required this.uid,
    required this.classId,
    required this.db,
    required this.classData,
  });

  @override
  State<_Roster> createState() => _RosterState();
}

class _RosterState extends State<_Roster> {
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _students = widget.db
      .collection('users')
      .where('className', isEqualTo: widget.classId)
      .snapshots(includeMetadataChanges: true);
  String _search = '';
  bool _byRegister = false;
  bool _opening = false;

  Future<void> _open(
    QueryDocumentSnapshot<Map<String, dynamic>> student,
  ) async {
    if (_opening) {
      return;
    }
    setState(() => _opening = true);
    try {
      final profile = await widget.db
          .collection('security_profiles')
          .doc(widget.uid)
          .get(const GetOptions(source: Source.server));
      final cls = await widget.db
          .collection('classes')
          .doc(widget.classId)
          .get(const GetOptions(source: Source.server));
      final current = await student.reference.get(
        const GetOptions(source: Source.server),
      );
      final data = current.data();
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid ||
          profile.data()?['uid'] != widget.uid ||
          profile.data()?['role'] != 'Mentor' ||
          cls.data()?['mentorUid'] != widget.uid ||
          cls.data()?['className'] != widget.classId ||
          data == null ||
          data['role'] != 'Student' ||
          data['className'] != widget.classId ||
          data['uid'] != student.id ||
          _value(data['registerNo']).isEmpty) {
        throw StateError('Assignment or student profile changed.');
      }
      if (!mounted) {
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MentorStudentDetailScreen(studentData: data),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not verify this student. Refresh and try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _opening = false);
      }
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _students,
    builder: (context, snapshot) {
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
        return const _Message('Sign in again to view student records.');
      }
      if (snapshot.hasError) {
        return const _Message(
          'Student records unavailable. Check your connection.',
        );
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.data!.metadata.isFromCache) {
        return const _Message('Waiting for current student records.');
      }
      final raw = snapshot.data!.docs
          .where(
            (doc) =>
                doc.data()['role'] == 'Student' &&
                doc.data()['className'] == widget.classId,
          )
          .toList();
      final uidCounts = <String, int>{};
      final registerCounts = <String, int>{};
      for (final doc in raw) {
        final uid = _value(doc.data()['uid']);
        final register = _value(doc.data()['registerNo']).toUpperCase();
        uidCounts[uid] = (uidCounts[uid] ?? 0) + 1;
        registerCounts[register] = (registerCounts[register] ?? 0) + 1;
      }
      final roster = raw.where((doc) {
        final d = doc.data();
        final uid = _value(d['uid']);
        final register = _value(d['registerNo']).toUpperCase();
        return uid == doc.id &&
            register.isNotEmpty &&
            uidCounts[uid] == 1 &&
            registerCounts[register] == 1 &&
            _value(d['name']).isNotEmpty;
      }).toList();
      final visible =
          roster.where((doc) {
            final d = doc.data();
            return '${_value(d['name'])} ${_value(d['registerNo'])}'
                .toLowerCase()
                .contains(_search);
          }).toList()..sort((a, b) {
            final field = _byRegister ? 'registerNo' : 'name';
            final order = _value(
              a.data()[field],
            ).toLowerCase().compareTo(_value(b.data()[field]).toLowerCase());
            return order == 0 ? a.id.compareTo(b.id) : order;
          });
      final excluded = raw.length - roster.length;
      final description = ['department', 'year', 'section']
          .map((field) => _value(widget.classData[field]))
          .where((v) => v.isNotEmpty)
          .join(' / ');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${roster.length} students',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
                if (description.isNotEmpty)
                  Text(description, style: const TextStyle(color: _muted)),
                if (excluded > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '$excluded incomplete or duplicate profiles excluded. Ask the Associate Dean to review them.',
                      style: const TextStyle(color: Color(0xFF805019)),
                    ),
                  ),
                const SizedBox(height: 12),
                TextField(
                  onChanged: (value) =>
                      setState(() => _search = value.trim().toLowerCase()),
                  decoration: InputDecoration(
                    hintText: 'Search name or register number',
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${visible.length} shown',
                        style: const TextStyle(color: _muted),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () =>
                          setState(() => _byRegister = !_byRegister),
                      icon: const Icon(Icons.sort),
                      label: Text(_byRegister ? 'Register no.' : 'Name A-Z'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: visible.isEmpty
                ? const _Message('No matching student profiles.')
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                    itemCount: visible.length,
                    itemBuilder: (context, index) {
                      final student = visible[index];
                      final d = student.data();
                      final name = _value(d['name']);
                      return Card(
                        color: Colors.white,
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          leading: CircleAvatar(
                            backgroundColor: _pale,
                            foregroundColor: _olive,
                            child: Text(name[0].toUpperCase()),
                          ),
                          title: Text(
                            name,
                            style: const TextStyle(
                              color: _ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Text(_value(d['registerNo'])),
                          trailing: const Icon(
                            Icons.chevron_right,
                            color: _olive,
                          ),
                          onTap: _opening ? null : () => _open(student),
                        ),
                      );
                    },
                  ),
          ),
        ],
      );
    },
  );
}

class _Message extends StatelessWidget {
  final String text;
  const _Message(this.text);
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(color: _muted),
      ),
    ),
  );
}
