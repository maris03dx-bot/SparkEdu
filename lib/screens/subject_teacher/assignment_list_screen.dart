import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../shared/assignment_pdf.dart';
import 'assignment_screen.dart';

String _text(dynamic v) => v?.toString().trim() ?? '';
String _due(dynamic v) {
  if (v is! Timestamp) return 'No deadline';
  final t = v.toDate().toUtc().add(const Duration(hours: 5, minutes: 30));
  return '${t.day}/${t.month}/${t.year} · ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')} IST';
}

// SparkEdu Teacher Assignment Management V2.
const _assignmentGold = Color(0xFFF3C969);
const _assignmentInk = Color(0xFF352E20);
const _assignmentPaper = Color(0xFFFAF6EC);

Color? _assignmentBackground(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? null : _assignmentPaper;

bool _modernAssignment(Map<String, dynamic> a) =>
    a['submissionVersion'] == 2 && a['maxMarks'] is int;

String _assignmentState(Map<String, dynamic> a) {
  if (!_modernAssignment(a)) {
    return 'Legacy';
  }
  final due = a['dueDate'];
  if (due is! Timestamp) {
    return 'No deadline';
  }
  return due.toDate().isAfter(DateTime.now()) ? 'Open' : 'Closed';
}

Widget _assignmentPanel(Widget child) => Card(
  margin: EdgeInsets.zero,
  elevation: 0,
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
  child: Padding(padding: const EdgeInsets.all(16), child: child),
);

Widget _assignmentHeading(String title) => Text(
  title,
  style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
);

Widget _assignmentMetric(String label, int value) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(
      '$value',
      style: const TextStyle(
        color: _assignmentInk,
        fontSize: 28,
        fontWeight: FontWeight.w800,
      ),
    ),
    Text(label, style: const TextStyle(color: _assignmentInk, fontSize: 12)),
  ],
);

class AssignmentListScreen extends StatelessWidget {
  const AssignmentListScreen({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: FirebaseAuth.instance.authStateChanges(),
    builder: (context, auth) {
      final uid = auth.data?.uid;
      return Scaffold(
        backgroundColor: _assignmentBackground(context),
        appBar: AppBar(title: const Text('Assignment studio')),
        floatingActionButton: uid == null
            ? null
            : FloatingActionButton.extended(
                backgroundColor: _assignmentGold,
                foregroundColor: _assignmentInk,
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(builder: (_) => const AssignmentScreen()),
                ),
                icon: const Icon(Icons.add),
                label: const Text('New assignment'),
              ),
        body: uid == null
            ? Center(
                child: auth.connectionState == ConnectionState.waiting
                    ? const CircularProgressIndicator()
                    : const Text('Sign in with your teacher account.'),
              )
            : _TeacherAssignmentList(key: ValueKey(uid), uid: uid),
      );
    },
  );
}

class _TeacherAssignmentList extends StatefulWidget {
  final String uid;
  const _TeacherAssignmentList({super.key, required this.uid});
  @override
  State<_TeacherAssignmentList> createState() => _TeacherAssignmentListState();
}

class _TeacherAssignmentListState extends State<_TeacherAssignmentList> {
  String _search = '';
  String? _classId, _subjectKey;
  String _state = 'All';
  late Stream<QuerySnapshot<Map<String, dynamic>>> _stream;
  @override
  void initState() {
    super.initState();
    _listen();
  }

  void _listen() {
    _stream = FirebaseFirestore.instance
        .collection('assignments')
        .where('teacherUid', isEqualTo: widget.uid)
        .snapshots(includeMetadataChanges: true);
  }

  String _key(Map<String, dynamic> data) {
    final id = _text(data['subjectId']);
    return '${_text(data['className'])} / ${id.isEmpty ? _text(data['subject']) : id}';
  }

  Widget _filter(
    String label,
    String? selected,
    Map<String, String> values,
    ValueChanged<String?> change,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
      DropdownButton<String>(
        isExpanded: true,
        value: selected == null ? 'all:' : 'value:$selected',
        items: [
          DropdownMenuItem<String>(value: 'all:', child: Text('All $label')),
          for (final entry in values.entries)
            DropdownMenuItem<String>(
              value: 'value:${entry.key}',
              child: Text(entry.value, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (value) => change(
          value == null || value == 'all:' ? null : value.substring(6),
        ),
      ),
    ],
  );
  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _stream,
    builder: (context, snap) {
      if (snap.hasError) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Assignments unavailable. Check your account and connection.',
                ),
                TextButton(
                  onPressed: () => setState(_listen),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        );
      }
      if (!snap.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final all = snap.data!.docs;
      final classes = <String, String>{};
      for (final doc in all) {
        final id = _text(doc.data()['className']);
        if (id.isNotEmpty) {
          classes[id] = id;
        }
      }
      final cls = classes.containsKey(_classId) ? _classId : null;
      final subjects = <String, String>{};
      for (final doc in all) {
        final data = doc.data();
        if (cls == null || _text(data['className']) == cls) {
          subjects[_key(data)] =
              '${_text(data['subject'])} (${_text(data['className'])})';
        }
      }
      final subject = subjects.containsKey(_subjectKey) ? _subjectKey : null;
      final scope = all.where((doc) {
        final data = doc.data();
        return (cls == null || _text(data['className']) == cls) &&
            (subject == null || _key(data) == subject);
      }).toList();
      final docs =
          scope.where((doc) {
            final a = doc.data();
            return (_state == 'All' || _assignmentState(a) == _state) &&
                '${a['className']} ${a['subject']} ${a['title']}'
                    .toLowerCase()
                    .contains(_search);
          }).toList()..sort((a, b) {
            final x = a.data()['dueDate'], y = b.data()['dueDate'];
            if (x is Timestamp && y is Timestamp) {
              return x.compareTo(y);
            }
            if (x is Timestamp) {
              return -1;
            }
            if (y is Timestamp) {
              return 1;
            }
            return a.id.compareTo(b.id);
          });
      final open = scope
          .where((doc) => _assignmentState(doc.data()) == 'Open')
          .length;
      final closed = scope
          .where((doc) => _assignmentState(doc.data()) == 'Closed')
          .length;
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 105),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _assignmentGold,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'TEACHING WORKSPACE',
                  style: TextStyle(
                    color: _assignmentInk,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Plan. Publish. Review.',
                  style: TextStyle(
                    color: _assignmentInk,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: _assignmentMetric('Published', scope.length),
                    ),
                    Expanded(child: _assignmentMetric('Open', open)),
                    Expanded(child: _assignmentMetric('Closed', closed)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (snap.data!.metadata.isFromCache)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text('Showing cached assignments. Connect to refresh.'),
            ),
          _assignmentPanel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  onChanged: (value) =>
                      setState(() => _search = value.trim().toLowerCase()),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Find an assignment',
                  ),
                ),
                const SizedBox(height: 12),
                _filter(
                  'classes',
                  cls,
                  classes,
                  (value) => setState(() {
                    _classId = value;
                    _subjectKey = null;
                  }),
                ),
                _filter(
                  'subjects',
                  subject,
                  subjects,
                  (value) => setState(() => _subjectKey = value),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final status in [
                      'All',
                      'Open',
                      'Closed',
                      'Legacy',
                      'No deadline',
                    ])
                      ChoiceChip(
                        label: Text(status),
                        selected: _state == status,
                        onSelected: (_) => setState(() => _state = status),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _assignmentHeading('${docs.length} assignments'),
          const SizedBox(height: 6),
          const Text(
            'Open an assignment to review received submissions and marks.',
          ),
          const SizedBox(height: 12),
          if (docs.isEmpty)
            _assignmentPanel(
              const Text(
                'No assignments match these filters. Use New assignment to publish to a currently assigned class and subject.',
              ),
            ),
          for (final doc in docs)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _assignmentPanel(
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: _assignmentGold,
                    foregroundColor: _assignmentInk,
                    child: const Icon(Icons.assignment_outlined),
                  ),
                  title: Text(
                    _text(doc.data()['title']),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${_text(doc.data()['className'])} · ${_text(doc.data()['subject'])}\n${_due(doc.data()['dueDate'])}\n${_assignmentState(doc.data())}${_modernAssignment(doc.data()) ? ' · ${doc.data()['maxMarks']} marks' : ' · Read-only'}',
                  ),
                  isThreeLine: true,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => _AssignmentReview(
                        reference: doc.reference,
                        uid: widget.uid,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _AssignmentReview extends StatelessWidget {
  final DocumentReference<Map<String, dynamic>> reference;
  final String uid;
  const _AssignmentReview({required this.reference, required this.uid});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _assignmentBackground(context),
    appBar: AppBar(title: const Text('Assignment review')),
    body: StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, auth) {
        if (auth.data?.uid != uid) {
          return const Center(
            child: Text('Sign in with the original teacher account.'),
          );
        }
        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: reference.snapshots(),
          builder: (context, snap) {
            if (snap.hasError) {
              return const Center(child: Text('Assignment unavailable.'));
            }
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final a = snap.data!.data();
            if (a == null || a['teacherUid'] != uid) {
              return const Center(child: Text('Assignment unavailable.'));
            }
            final size = a['pdfSize'];
            final legacyUrl = Uri.tryParse(_text(a['pdfUrl']));
            final modern = _modernAssignment(a);
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: _assignmentGold,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_text(a['className'])} · ${_text(a['subject'])}',
                        style: const TextStyle(
                          color: _assignmentInk,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _text(a['title']),
                        style: const TextStyle(
                          color: _assignmentInk,
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${_assignmentState(a)} · ${_due(a['dueDate'])}',
                        style: const TextStyle(color: _assignmentInk),
                      ),
                      if (modern)
                        Text(
                          'Maximum marks: ${a['maxMarks']}',
                          style: const TextStyle(color: _assignmentInk),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _assignmentPanel(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _assignmentHeading('Instructions'),
                      const SizedBox(height: 8),
                      SelectableText(_text(a['description'])),
                      if (size is int && size > 0)
                        AssignmentPdfButton(
                          reference: reference,
                          name: _text(a['pdfName']),
                          size: size,
                        ),
                      if (legacyUrl != null &&
                          legacyUrl.scheme == 'https' &&
                          legacyUrl.host.isNotEmpty &&
                          legacyUrl.userInfo.isEmpty)
                        TextButton(
                          onPressed: () async {
                            await launchUrl(
                              legacyUrl,
                              mode: LaunchMode.externalApplication,
                            );
                          },
                          child: const Text('Open existing attachment link'),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                _assignmentHeading('Submission review queue'),
                const SizedBox(height: 10),
                if (!modern)
                  const Text(
                    'Legacy assignment: read-only. Reissue using the existing publisher if new submissions are required.',
                  ),
                if (modern)
                  _AssignmentInbox(
                    key: ValueKey(reference.id),
                    reference: reference,
                    uid: uid,
                    assignment: a,
                  ),
              ],
            );
          },
        );
      },
    ),
  );
}

class _AssignmentInbox extends StatefulWidget {
  final DocumentReference<Map<String, dynamic>> reference;
  final String uid;
  final Map<String, dynamic> assignment;
  const _AssignmentInbox({
    super.key,
    required this.reference,
    required this.uid,
    required this.assignment,
  });
  @override
  State<_AssignmentInbox> createState() => _AssignmentInboxState();
}

class _AssignmentInboxState extends State<_AssignmentInbox> {
  String _query = '', _filter = 'All';
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _submissions;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>>? _subject;
  @override
  void initState() {
    super.initState();
    final db = FirebaseFirestore.instance;
    _submissions = db
        .collection('assignment_submissions')
        .where('teacherUid', isEqualTo: widget.uid)
        .where('assignmentId', isEqualTo: widget.reference.id)
        .snapshots(includeMetadataChanges: true);
    final id = _text(widget.assignment['subjectId']);
    _subject = id.isEmpty || id.contains('/')
        ? null
        : db
              .collection('subjects')
              .doc(id)
              .snapshots(includeMetadataChanges: true);
  }

  bool _evaluated(Map<String, dynamic> data) =>
      data['status'] == 'Evaluated' && data['marks'] is num;
  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
    stream: _subject,
    builder: (context, assignment) {
      final a = widget.assignment, s = assignment.data?.data();
      final allowed =
          !assignment.hasError &&
          assignment.data?.metadata.isFromCache == false &&
          assignment.data?.metadata.hasPendingWrites == false &&
          s != null &&
          s['teacherUid'] == widget.uid &&
          s['className'] == a['className'] &&
          s['name'] == a['subject'] &&
          s['department'] == a['department'] &&
          s['year'] == a['year'] &&
          s['section'] == a['section'];
      return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _submissions,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Text(
              'Submissions could not be loaded. Check access and connection.',
            );
          }
          if (!snapshot.hasData) {
            return const LinearProgressIndicator();
          }
          final docs = snapshot.data!.docs.toList()
            ..sort(
              (x, y) => _text(
                x.data()['studentRegisterNo'],
              ).compareTo(_text(y.data()['studentRegisterNo'])),
            );
          final graded = docs.where((doc) => _evaluated(doc.data())).length;
          final matches = docs.where((doc) {
            final data = doc.data();
            return (_filter == 'All' ||
                    (_filter == 'Evaluated'
                        ? _evaluated(data)
                        : !_evaluated(data))) &&
                '${data['studentName']} ${data['studentRegisterNo']}'
                    .toLowerCase()
                    .contains(_query);
          });
          final cached = snapshot.data!.metadata.isFromCache;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _assignmentPanel(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${docs.length} received · $graded evaluated · ${docs.length - graded} awaiting review',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    if (docs.isNotEmpty)
                      LinearProgressIndicator(value: graded / docs.length),
                    if (cached)
                      const Text(
                        'Showing cached submissions. Connect to evaluate.',
                      ),
                    if (!allowed)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'Read-only: current teaching assignment is not verified or has changed.',
                        ),
                      ),
                    const SizedBox(height: 8),
                    TextField(
                      onChanged: (value) =>
                          setState(() => _query = value.trim().toLowerCase()),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Student name or register number',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final filter in [
                          'All',
                          'Awaiting review',
                          'Evaluated',
                        ])
                          ChoiceChip(
                            label: Text(filter),
                            selected: _filter == filter,
                            onSelected: (_) => setState(() => _filter = filter),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (matches.isEmpty) const Text('No matching submissions.'),
              for (final doc in matches)
                if (allowed && !cached)
                  _SubmissionReview(
                    key: ValueKey(doc.id),
                    document: doc,
                    maxMarks: a['maxMarks'] as int,
                  )
                else
                  _HistoricalSubmission(
                    key: ValueKey(doc.id),
                    document: doc,
                    maxMarks: a['maxMarks'] as int,
                  ),
              const SizedBox(height: 8),
              const Text(
                'Counts are received submissions only. Students who have not submitted are not counted as awaiting review.',
              ),
            ],
          );
        },
      );
    },
  );
}

class _HistoricalSubmission extends StatelessWidget {
  final QueryDocumentSnapshot<Map<String, dynamic>> document;
  final int maxMarks;
  const _HistoricalSubmission({
    super.key,
    required this.document,
    required this.maxMarks,
  });
  @override
  Widget build(BuildContext context) {
    final data = document.data(), size = data['pdfSize'];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _text(data['studentName']),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(_text(data['studentRegisterNo'])),
            Text(
              data['marks'] == null
                  ? 'Not evaluated'
                  : '${data['marks']} / $maxMarks',
            ),
            if (_text(data['remarks']).isNotEmpty) Text(_text(data['remarks'])),
            if (size is int && size > 0)
              AssignmentPdfButton(
                reference: document.reference,
                name: _text(data['pdfName']),
                size: size,
              ),
          ],
        ),
      ),
    );
  }
}

class _SubmissionReview extends StatefulWidget {
  final QueryDocumentSnapshot<Map<String, dynamic>> document;
  final int maxMarks;
  const _SubmissionReview({
    super.key,
    required this.document,
    required this.maxMarks,
  });
  @override
  State<_SubmissionReview> createState() => _SubmissionReviewState();
}

class _SubmissionReviewState extends State<_SubmissionReview> {
  bool _busy = false;
  Future<void> _evaluate() async {
    if (_busy) return;
    final data = widget.document.data();
    final marks = TextEditingController(text: _text(data['marks']));
    final remarks = TextEditingController(text: _text(data['remarks']));
    try {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Evaluate submission'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: marks,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Marks out of ${widget.maxMarks}',
                  ),
                ),
                TextField(
                  controller: remarks,
                  maxLength: 2000,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Feedback'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        ),
      );
      if (accepted != true || !mounted) return;
      final score = double.tryParse(marks.text.trim());
      if (score == null ||
          !score.isFinite ||
          score < 0 ||
          score > widget.maxMarks) {
        throw StateError('Marks must be between 0 and ${widget.maxMarks}.');
      }
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) throw StateError('Sign in again.');
      setState(() => _busy = true);
      await widget.document.reference.update({
        'marks': score,
        'remarks': remarks.text.trim(),
        'status': 'Evaluated',
        'evaluatedBy': uid,
        'evaluatedAt': FieldValue.serverTimestamp(),
      });
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Evaluation saved.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Evaluation failed: $e')));
      }
    } finally {
      marks.dispose();
      remarks.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.document.data();
    final size = d['pdfSize'];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _text(d['studentName']),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(_text(d['studentRegisterNo'])),
            Text(
              d['marks'] == null
                  ? 'Not evaluated'
                  : '${d['marks']} / ${widget.maxMarks}',
            ),
            if (_text(d['remarks']).isNotEmpty) Text(_text(d['remarks'])),
            if (size is int && size > 0)
              AssignmentPdfButton(
                reference: widget.document.reference,
                name: _text(d['pdfName']),
                size: size,
              ),
            FilledButton(
              onPressed: _busy ? null : _evaluate,
              child: Text(_busy ? 'Saving...' : 'Evaluate'),
            ),
          ],
        ),
      ),
    );
  }
}
