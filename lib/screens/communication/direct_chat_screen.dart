import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import 'chat_screen.dart';

const _paper = Color(0xFFF3F8F7);
const _ink = Color(0xFF183333);
const _teal = Color(0xFF126B66);
const _muted = Color(0xFF526966);
String _str(dynamic value) => value?.toString().trim() ?? '';

class DirectChatScreen extends StatelessWidget {
  const DirectChatScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _paper,
    appBar: AppBar(
      backgroundColor: _paper,
      foregroundColor: _ink,
      title: const Text('Direct messages'),
    ),
    body: StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('Account unavailable.'));
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final uid = snapshot.data?.uid;
        if (uid == null) {
          return const Center(child: Text('Please sign in.'));
        }
        return _AssignedTeacherDirectory(key: ValueKey(uid), uid: uid);
      },
    ),
  );
}

class _ClassScope {
  final String id;
  const _ClassScope(this.id);
}

class _AssignedTeacherDirectory extends StatefulWidget {
  final String uid;
  const _AssignedTeacherDirectory({super.key, required this.uid});
  @override
  State<_AssignedTeacherDirectory> createState() =>
      _AssignedTeacherDirectoryState();
}

class _AssignedTeacherDirectoryState extends State<_AssignedTeacherDirectory> {
  final _db = FirebaseFirestore.instance;
  late Future<_ClassScope> _scope;
  @override
  void initState() {
    super.initState();
    _scope = _load();
  }

  Future<_ClassScope> _load() async {
    const server = GetOptions(source: Source.server);
    final p =
        (await _db
                .collection('security_profiles')
                .doc(widget.uid)
                .get(server)
                .timeout(const Duration(seconds: 20)))
            .data();
    if (p == null || p['uid'] != widget.uid || p['role'] != 'Student') {
      throw StateError('Verified student profile required.');
    }
    final id = _str(p['className']);
    if (id.isEmpty) {
      throw StateError('No assigned class.');
    }
    final c =
        (await _db
                .collection('classes')
                .doc(id)
                .get(server)
                .timeout(const Duration(seconds: 20)))
            .data();
    if (c == null ||
        c['className'] != id ||
        ['department', 'year', 'section'].any((k) => _str(c[k]).isEmpty)) {
      throw StateError('Class details are incomplete.');
    }
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
      throw StateError('Account changed.');
    }
    return _ClassScope(id);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_ClassScope>(
    future: _scope,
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
                const Text(
                  'Could not verify your class. Check your connection or contact your Mentor.',
                  textAlign: TextAlign.center,
                ),
                TextButton(
                  onPressed: () => setState(() {
                    _scope = _load();
                  }),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        );
      }
      final scope = snapshot.data!;
      return _TeacherList(
        key: ValueKey(scope.id),
        scope: scope,
        uid: widget.uid,
      );
    },
  );
}

class _TeacherContact {
  final String uid;
  String name;
  final Set<String> subjects = {};
  _TeacherContact(this.uid, this.name);
}

class _TeacherList extends StatefulWidget {
  final _ClassScope scope;
  final String uid;
  const _TeacherList({super.key, required this.scope, required this.uid});
  @override
  State<_TeacherList> createState() => _TeacherListState();
}

class _TeacherListState extends State<_TeacherList> {
  late Stream<QuerySnapshot<Map<String, dynamic>>> _subjects;
  final _search = TextEditingController();
  bool _opening = false;
  @override
  void initState() {
    super.initState();
    _subjects = FirebaseFirestore.instance
        .collection('subjects')
        .where('className', isEqualTo: widget.scope.id)
        .snapshots(includeMetadataChanges: true);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _open(_TeacherContact teacher) async {
    if (_opening || FirebaseAuth.instance.currentUser?.uid != widget.uid) {
      return;
    }
    setState(() {
      _opening = true;
    });
    try {
      final assignments = await FirebaseFirestore.instance
          .collection('subjects')
          .where('className', isEqualTo: widget.scope.id)
          .get(const GetOptions(source: Source.server));
      if (!assignments.docs.any((d) => d.data()['teacherUid'] == teacher.uid)) {
        throw StateError('Teacher assignment changed.');
      }
      final q = await FirebaseFirestore.instance
          .collection('users')
          .where('uid', isEqualTo: teacher.uid)
          .limit(2)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 20));
      if (q.docs.length != 1 ||
          q.docs.single.data()['role'] != 'Subject Teacher') {
        throw StateError('Teacher account is unavailable. Ask your Mentor.');
      }
      final name = _str(q.docs.single.data()['name']);
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != widget.uid) {
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChatScreen(
            otherUserName: name.isEmpty ? teacher.name : name,
            otherUserId: teacher.uid,
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Teacher account could not be verified. Check your connection or contact your Mentor.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _opening = false;
        });
      }
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _subjects,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Center(
          child: Text('Assigned subjects could not be loaded.'),
        );
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final contacts = <String, _TeacherContact>{};
      int unassigned = 0;
      for (final doc in snapshot.data!.docs) {
        final d = doc.data();
        final className = _str(d['className']);
        if (className != widget.scope.id) {
          continue;
        }
        final uid = _str(d['teacherUid']);
        if (uid.isEmpty || uid == widget.uid) {
          unassigned++;
          continue;
        }
        final name = _str(d['teacher']);
        final subject = _str(d['name']);
        final contact = contacts.putIfAbsent(
          uid,
          () => _TeacherContact(uid, name.isEmpty ? 'Assigned teacher' : name),
        );
        if (contact.name == 'Assigned teacher' && name.isNotEmpty) {
          contact.name = name;
        }
        if (subject.isNotEmpty) {
          contact.subjects.add(subject);
        }
      }
      final query = _search.text.trim().toLowerCase();
      final filtered =
          contacts.values
              .where(
                (t) => '${t.name} ${t.subjects.join(' ')}'
                    .toLowerCase()
                    .contains(query),
              )
              .toList()
            ..sort(
              (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
            );
      final cached = snapshot.data!.metadata.isFromCache;
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          Text(
            widget.scope.id,
            style: const TextStyle(
              color: _teal,
              letterSpacing: 1.4,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Find your teachers',
            style: TextStyle(
              color: _ink,
              fontSize: 27,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search teacher or subject',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _search.clear();
                        setState(() {});
                      },
                    ),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '${contacts.length} assigned teachers${cached ? ' - cached data' : ''}',
            style: const TextStyle(color: _muted, fontSize: 13),
          ),
          if (_opening)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(),
            ),
          if (unassigned > 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                '$unassigned subject(s) have no verified teacher UID. Contact your Mentor.',
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
            ),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 36),
              child: Text(
                contacts.isEmpty
                    ? 'No assigned teachers found. Ask your Mentor to assign a teacher to your class subjects.'
                    : 'No matching teachers.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: _muted),
              ),
            ),
          for (final teacher in filtered) ...[
            ListTile(
              enabled: !_opening,
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
              leading: CircleAvatar(
                radius: 25,
                backgroundColor: const Color(0xFFD8EBE6),
                foregroundColor: _teal,
                child: Text(
                  String.fromCharCode(teacher.name.runes.first).toUpperCase(),
                ),
              ),
              title: Text(
                teacher.name,
                style: const TextStyle(
                  color: _ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                teacher.subjects.isEmpty
                    ? 'Assigned subject teacher'
                    : (teacher.subjects.toList()..sort()).join(' / '),
                style: const TextStyle(color: _muted),
              ),
              trailing: const Icon(
                Icons.chat_bubble_outline_rounded,
                color: _teal,
              ),
              onTap: () => _open(teacher),
            ),
            const Divider(height: 1, color: Color(0xFFD6E3DF)),
          ],
        ],
      );
    },
  );
}
