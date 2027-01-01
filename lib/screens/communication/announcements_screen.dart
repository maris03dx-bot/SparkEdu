import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

class AnnouncementsScreen extends StatefulWidget {
  const AnnouncementsScreen({super.key});
  @override
  State<AnnouncementsScreen> createState() => _AnnouncementsScreenState();
}

class _AnnouncementsScreenState extends State<AnnouncementsScreen> {
  static const _paper = Color(0xFFF3F8F7);
  static const _ink = Color(0xFF183333);
  static const _teal = Color(0xFF126B66);
  late Stream<QuerySnapshot<Map<String, dynamic>>> _stream;
  late Timer _timer;
  @override
  void initState() {
    super.initState();
    _stream = FirebaseFirestore.instance
        .collection('announcements')
        .where('expiryAt', isGreaterThan: Timestamp.now())
        .snapshots(includeMetadataChanges: true);
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  String _str(dynamic v) => v?.toString().trim() ?? '';
  int _millis(dynamic v) => v is Timestamp ? v.millisecondsSinceEpoch : 0;
  String _date(dynamic v) {
    if (v is! Timestamp) {
      return 'Date unavailable';
    }
    final t = v.toDate().toUtc().add(const Duration(hours: 5, minutes: 30));
    return '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')}/${t.year}';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _paper,
    appBar: AppBar(
      backgroundColor: _paper,
      foregroundColor: _ink,
      title: const Text('Announcements'),
    ),
    body: StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, auth) {
        if (auth.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (auth.hasError || auth.data == null) {
          return const Center(child: Text('Please sign in.'));
        }
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          key: ValueKey(auth.data!.uid),
          stream: _stream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(
                child: Text('Announcements could not be loaded.'),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final now = DateTime.now().millisecondsSinceEpoch;
            // Existing campus announcements use global visibility. Do not expose records with an explicit class or student target.
            final docs =
                snapshot.data!.docs.where((doc) {
                  final d = doc.data();
                  return _millis(d['expiryAt']) > now &&
                      [
                        'className',
                        'classId',
                        'studentUid',
                        'department',
                        'year',
                        'section',
                      ].every((k) => _str(d[k]).isEmpty);
                }).toList()..sort((a, b) {
                  final pinned = (b.data()['isPinned'] == true ? 1 : 0)
                      .compareTo(a.data()['isPinned'] == true ? 1 : 0);
                  return pinned == 0
                      ? _millis(
                          b.data()['createdAt'],
                        ).compareTo(_millis(a.data()['createdAt']))
                      : pinned;
                });
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Text(
                  'CAMPUS NOTICEBOARD',
                  style: TextStyle(
                    color: _teal,
                    fontSize: 12,
                    letterSpacing: 1.4,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Latest notices',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '${docs.length} active notices${snapshot.data!.metadata.isFromCache ? ' - cached data' : ''}',
                ),
                const SizedBox(height: 16),
                if (docs.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 30),
                    child: Center(
                      child: Text('No active campus announcements.'),
                    ),
                  ),
                for (final doc in docs) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (doc.data()['isPinned'] == true)
                              const Padding(
                                padding: EdgeInsets.only(right: 8),
                                child: Icon(
                                  Icons.push_pin,
                                  size: 16,
                                  color: _teal,
                                ),
                              ),
                            Expanded(
                              child: Text(
                                _str(doc.data()['category']).isEmpty
                                    ? 'Campus notice'
                                    : _str(doc.data()['category']),
                                style: const TextStyle(
                                  color: _teal,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              _date(doc.data()['createdAt']),
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        Text(
                          _str(doc.data()['title']).isEmpty
                              ? 'Untitled notice'
                              : _str(doc.data()['title']),
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SelectableText(
                          _str(doc.data()['message']),
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 14,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(color: Color(0xFFD6E3DF)),
                ],
              ],
            );
          },
        );
      },
    ),
  );
}
