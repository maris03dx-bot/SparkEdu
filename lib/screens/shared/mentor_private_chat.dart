import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

// Enable only in a release built after the matching rules are deployed.
const _enabled = bool.fromEnvironment('SPARKEDU_MENTOR_CHAT_ENABLED');
String _text(Object? v) => v is String ? v.trim() : '';

class _Contact {
  final String student, mentor, className, name;
  const _Contact(this.student, this.mentor, this.className, this.name);
}

class MentorPrivateChat extends StatelessWidget {
  final bool mentor;
  const MentorPrivateChat({super.key, required this.mentor});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(mentor ? 'Private student messages' : 'My Mentor'),
    ),
    body: !_enabled
        ? const Center(
            child: Text('Private messaging is awaiting secure activation.'),
          )
        : StreamBuilder<User?>(
            stream: FirebaseAuth.instance.authStateChanges(),
            builder: (context, snapshot) {
              final uid = snapshot.data?.uid;
              if (uid == null) {
                return const Center(child: Text('Sign in to continue.'));
              }
              return _Directory(key: ValueKey(uid), uid: uid, mentor: mentor);
            },
          ),
  );
}

class _Directory extends StatefulWidget {
  final String uid;
  final bool mentor;
  const _Directory({super.key, required this.uid, required this.mentor});
  @override
  State<_Directory> createState() => _DirectoryState();
}

class _DirectoryState extends State<_Directory> {
  final db = FirebaseFirestore.instance;
  late Future<List<_Contact>> contacts = _load();
  String search = '';
  Future<List<_Contact>> _load() async {
    const server = GetOptions(source: Source.server);
    final p =
        (await db.collection('security_profiles').doc(widget.uid).get(server))
            .data();
    if (p?['uid'] != widget.uid ||
        p?['role'] != (widget.mentor ? 'Mentor' : 'Student')) {
      throw StateError('Invalid profile');
    }
    if (!widget.mentor) {
      final cls = _text(p?['className']);
      if (cls.isEmpty) {
        return [];
      }
      final c = (await db.collection('classes').doc(cls).get(server)).data();
      final mentor = _text(c?['mentorUid']);
      if (mentor.isEmpty) {
        return [];
      }
      return [_Contact(widget.uid, mentor, cls, 'My Mentor')];
    }
    final classes = await db
        .collection('classes')
        .where('mentorUid', isEqualTo: widget.uid)
        .get(server);
    final result = <_Contact>[];
    for (final cls in classes.docs) {
      final students = await db
          .collection('users')
          .where('className', isEqualTo: cls.id)
          .get(server);
      for (final student in students.docs) {
        final d = student.data();
        final uid = _text(d['uid']);
        if (d['role'] == 'Student' && uid.isNotEmpty) {
          result.add(
            _Contact(
              uid,
              widget.uid,
              cls.id,
              _text(d['name']).isEmpty ? uid : _text(d['name']),
            ),
          );
        }
      }
    }
    result.sort((a, b) => a.name.compareTo(b.name));
    return result;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<_Contact>>(
    future: contacts,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return Center(
          child: TextButton(
            onPressed: () => setState(() => contacts = _load()),
            child: const Text('Could not verify contacts. Retry'),
          ),
        );
      }
      final rows = (snapshot.data ?? [])
          .where((c) => c.name.toLowerCase().contains(search.toLowerCase()))
          .toList();
      return Column(
        children: [
          if (widget.mentor)
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                decoration: const InputDecoration(
                  labelText: 'Search assigned students',
                ),
                onChanged: (v) => setState(() => search = v),
              ),
            ),
          Expanded(
            child: rows.isEmpty
                ? const Center(child: Text('No assigned contacts found.'))
                : ListView.builder(
                    itemCount: rows.length,
                    itemBuilder: (context, i) {
                      final c = rows[i];
                      return ListTile(
                        leading: const Icon(Icons.person_outline),
                        title: Text(c.name),
                        subtitle: Text(c.className),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => _Conversation(
                              uid: widget.uid,
                              mentor: widget.mentor,
                              contact: c,
                            ),
                          ),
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

class _Conversation extends StatefulWidget {
  final String uid;
  final bool mentor;
  final _Contact contact;
  const _Conversation({
    required this.uid,
    required this.mentor,
    required this.contact,
  });
  @override
  State<_Conversation> createState() => _ConversationState();
}

class _ConversationState extends State<_Conversation> {
  final controller = TextEditingController();
  final db = FirebaseFirestore.instance;
  bool sending = false;
  late final messages = db
      .collection('mentor_student_messages')
      .where(widget.mentor ? 'mentorUid' : 'studentUid', isEqualTo: widget.uid)
      .snapshots();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final text = controller.text.trim();
    if (sending ||
        text.isEmpty ||
        text.length > 4000 ||
        FirebaseAuth.instance.currentUser?.uid != widget.uid) {
      return;
    }
    setState(() => sending = true);
    try {
      final c = widget.contact;
      await db.collection('mentor_student_messages').add({
        'studentUid': c.student,
        'mentorUid': c.mentor,
        'className': c.className,
        'senderUid': widget.uid,
        'text': text,
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (mounted && controller.text.trim() == text) {
        controller.clear();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Message not sent. Verify connection and assignment.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => sending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.contact.name)),
    body: StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, auth) {
        if (auth.data?.uid != widget.uid) {
          return const Center(child: Text('Account unavailable.'));
        }
        return Column(
          children: [
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: messages,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const Center(child: Text('Messaging unavailable.'));
                  }
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final c = widget.contact;
                  final rows = snapshot.data!.docs
                      .where(
                        (d) =>
                            d.data()['studentUid'] == c.student &&
                            d.data()['mentorUid'] == c.mentor &&
                            d.data()['className'] == c.className,
                      )
                      .toList();
                  int time(Map<String, dynamic> d) {
                    final t = d['createdAt'];
                    return t is Timestamp ? t.millisecondsSinceEpoch : 0;
                  }

                  rows.sort((a, b) => time(b.data()).compareTo(time(a.data())));
                  return ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(12),
                    itemCount: rows.length,
                    itemBuilder: (context, i) {
                      final d = rows[i].data();
                      final own = d['senderUid'] == widget.uid;
                      final t = d['createdAt'];
                      return Align(
                        alignment: own
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(_text(d['text'])),
                                if (t is Timestamp)
                                  Text(
                                    t.toDate().toLocal().toString().substring(
                                      0,
                                      16,
                                    ),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: controller,
                        maxLength: 4000,
                        maxLines: 3,
                        minLines: 1,
                        decoration: const InputDecoration(
                          hintText: 'Write a message',
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: sending ? null : send,
                      icon: const Icon(Icons.send),
                      tooltip: 'Send',
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}
