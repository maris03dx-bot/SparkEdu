import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

class ClassCommunicationScreen extends StatefulWidget {
  final bool anonymous;
  const ClassCommunicationScreen({super.key, this.anonymous = false});
  @override
  State<ClassCommunicationScreen> createState() =>
      _ClassCommunicationScreenState();
}

class _ClassCommunicationScreenState extends State<ClassCommunicationScreen> {
  final db = FirebaseFirestore.instance;
  late Future<Map<String, dynamic>> profile;
  @override
  void initState() {
    super.initState();
    profile = load();
  }

  Future<Map<String, dynamic>> load() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      throw StateError('Sign in first.');
    }
    final p =
        (await db
                .collection('security_profiles')
                .doc(uid)
                .get(const GetOptions(source: Source.server)))
            .data();
    if (p == null ||
        p['uid'] != uid ||
        !['Student', 'Subject Teacher'].contains(p['role'])) {
      throw StateError('Verified academic account required.');
    }
    return p;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.anonymous ? 'Anonymous doubts' : 'Subject discussions',
      ),
    ),
    body: FutureBuilder<Map<String, dynamic>>(
      future: profile,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: () => setState(() {
                profile = load();
              }),
              child: const Text('Account verification failed. Retry'),
            ),
          );
        }
        final p = snapshot.data;
        if (p == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final teacher = p['role'] == 'Subject Teacher';
        final q = db
            .collection('subjects')
            .where(
              teacher ? 'teacherUid' : 'className',
              isEqualTo: teacher ? p['uid'] : p['className'],
            );
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: q.snapshots(),
          builder: (context, subjects) {
            if (subjects.hasError) {
              return const Center(
                child: Text('Could not load assigned subjects.'),
              );
            }
            if (!subjects.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final docs = subjects.data!.docs
                .where(
                  (d) => (d.data()['className'] ?? '').toString().isNotEmpty,
                )
                .toList();
            if (docs.isEmpty) {
              return const Center(
                child: Text(
                  'No verified subject assignments. Contact your Mentor.',
                ),
              );
            }
            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: docs.length,
              itemBuilder: (context, i) {
                final d = docs[i];
                final data = d.data();
                return Card(
                  child: ListTile(
                    leading: Icon(
                      widget.anonymous ? Icons.visibility_off : Icons.groups,
                    ),
                    title: Text((data['name'] ?? 'Subject').toString()),
                    subtitle: Text(
                      '${data['className']} - ${data['code'] ?? ''}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => _ClassRoom(
                          subjectId: d.id,
                          title: '${data['className']} - ${data['name']}',
                          anonymous: widget.anonymous,
                          profile: p,
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    ),
  );
}

class _ClassRoom extends StatefulWidget {
  final String subjectId;
  final String title;
  final bool anonymous;
  final Map<String, dynamic> profile;
  const _ClassRoom({
    required this.subjectId,
    required this.title,
    required this.anonymous,
    required this.profile,
  });
  @override
  State<_ClassRoom> createState() => _ClassRoomState();
}

class _ClassRoomState extends State<_ClassRoom> {
  final db = FirebaseFirestore.instance;
  final input = TextEditingController();
  bool busy = false;
  CollectionReference<Map<String, dynamic>> get messages => db
      .collection('subjects')
      .doc(widget.subjectId)
      .collection('communication')
      .doc(widget.anonymous ? 'anonymous' : 'group')
      .collection('messages');
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final text = input.text.trim();
    if (busy || text.isEmpty || text.length > 4000) {
      return;
    }
    setState(() {
      busy = true;
    });
    try {
      final p = widget.profile;
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null || uid != p['uid']) {
        throw StateError('Account changed.');
      }
      final teacher = p['role'] == 'Subject Teacher';
      final s =
          (await db
                  .collection('subjects')
                  .doc(widget.subjectId)
                  .get(const GetOptions(source: Source.server)))
              .data();
      if (s == null) {
        throw StateError('Subject unavailable.');
      }
      final author = widget.anonymous
          ? (teacher ? 'Subject teacher' : 'Anonymous student')
          : (teacher ? s['teacher'] : p['studentName']);
      if (author is! String || author.isEmpty) {
        throw StateError('Author profile unavailable.');
      }
      final ref = messages.doc();
      final batch = db.batch();
      batch.set(ref, {
        'text': text,
        'author': author,
        'senderUid': widget.anonymous ? '' : uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (widget.anonymous) {
        batch.set(ref.collection('private').doc('author'), {'uid': uid});
      }
      await batch.commit();
      if (mounted && input.text.trim() == text) {
        input.clear();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Message not sent. Check your connection and assignment.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: SafeArea(
      child: Column(
        children: [
          if (widget.anonymous)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Your name is hidden from the class. Administrators can investigate abuse. Avoid sharing identifying details.',
              ),
            ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: messages
                  .orderBy('createdAt', descending: true)
                  .limit(100)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Text('Channel unavailable or assignment changed.'),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final docs = snapshot.data!.docs;
                if (docs.isEmpty) {
                  return const Center(child: Text('Start the discussion.'));
                }
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(12),
                  itemCount: docs.length,
                  itemBuilder: (context, i) {
                    final d = docs[i].data();
                    return Card(
                      child: ListTile(
                        title: Text((d['author'] ?? '').toString()),
                        subtitle: Text((d['text'] ?? '').toString()),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: input,
                    enabled: !busy,
                    maxLength: 4000,
                    minLines: 1,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      hintText: 'Write a message',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: busy ? null : send,
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
