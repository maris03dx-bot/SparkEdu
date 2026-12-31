import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';

class MentorSubjectsScreen extends StatefulWidget {
  const MentorSubjectsScreen({super.key});

  @override
  State<MentorSubjectsScreen> createState() => _MentorSubjectsScreenState();
}

const _subjectUnassignEnabled = bool.fromEnvironment(
  'SPARKEDU_SUBJECT_UNASSIGN_ENABLED',
);
const _subjectPaper = Color(0xFFF0F4F8);
const _subjectInk = Color(0xFF253A4C);
const _subjectBlue = Color(0xFF376B83);
const _subjectPale = Color(0xFFDFEDF1);
String _subjectText(Object? value) => value?.toString().trim() ?? '';

class _MentorSubjectsScreenState extends State<MentorSubjectsScreen> {
  late final Stream<User?> _auth = FirebaseAuth.instance.authStateChanges();

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: _auth,
    builder: (context, auth) {
      if (auth.hasError) {
        return const Scaffold(
          body: Center(child: Text('Unable to check account.')),
        );
      }
      if (auth.connectionState == ConnectionState.waiting) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final user = auth.data;
      if (user == null) {
        return const Scaffold(body: Center(child: Text('Sign in again.')));
      }
      return _MentorSubjectCatalogue(key: ValueKey(user.uid), uid: user.uid);
    },
  );
}

class _MentorSubjectCatalogue extends StatefulWidget {
  final String uid;
  const _MentorSubjectCatalogue({super.key, required this.uid});

  @override
  State<_MentorSubjectCatalogue> createState() =>
      _MentorSubjectCatalogueState();
}

class _MentorSubjectCatalogueState extends State<_MentorSubjectCatalogue> {
  final _db = FirebaseFirestore.instance;
  late final _profile = _db
      .collection('security_profiles')
      .doc(widget.uid)
      .snapshots();
  late final _classes = _db
      .collection('classes')
      .where('mentorUid', isEqualTo: widget.uid)
      .snapshots();
  late final _subjects = _db.collection('subjects').snapshots();
  String _class = '';
  String _search = '';
  bool _legacyOnly = false;
  bool _busy = false;

  bool _validClass(QueryDocumentSnapshot<Map<String, dynamic>> c) {
    final d = c.data();
    return d['className'] == c.id &&
        d['mentorUid'] == widget.uid &&
        [
          'department',
          'year',
          'section',
        ].every((k) => d[k] is String && _subjectText(d[k]).isNotEmpty);
  }

  String? _classFor(
    Map<String, dynamic> d,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> classes,
  ) {
    final explicit = _subjectText(d['className']);
    final matches = classes.where((c) {
      final data = c.data();
      if (explicit.isNotEmpty) {
        return c.id == explicit;
      }
      return data['department'] == d['department'] &&
          data['year'] == d['year'] &&
          data['section'] == d['section'];
    }).toList();
    return matches.length == 1 ? matches.single.id : null;
  }

  void _message(String message) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _checkRole() async {
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
      throw StateError('Account changed.');
    }
    final p =
        (await _db
                .collection('security_profiles')
                .doc(widget.uid)
                .get(const GetOptions(source: Source.server)))
            .data();
    if (p == null || p['uid'] != widget.uid || p['role'] != 'Mentor') {
      throw StateError('Mentor authorization is unavailable.');
    }
  }

  Future<void> _edit([DocumentSnapshot<Map<String, dynamic>>? existing]) async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);
    try {
      await _checkRole();
      final classes = await _db
          .collection('classes')
          .where('mentorUid', isEqualTo: widget.uid)
          .get(const GetOptions(source: Source.server));
      final owned = classes.docs.where(_validClass).toList();
      if (owned.isEmpty) {
        throw StateError('No valid class assignment.');
      }
      DocumentSnapshot<Map<String, dynamic>>? fresh;
      if (existing != null) {
        fresh = await existing.reference.get(
          const GetOptions(source: Source.server),
        );
        final data = fresh.data();
        if (data == null || _classFor(data, owned) == null) {
          throw StateError('Subject or class assignment changed.');
        }
      }
      final people = await _db
          .collection('users')
          .where('role', isEqualTo: 'Subject Teacher')
          .get(const GetOptions(source: Source.server));
      final grouped =
          <String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>{};
      for (final person in people.docs) {
        final data = person.data();
        final uid = _subjectText(data['uid']);
        if (uid.isNotEmpty && _subjectText(data['name']).isNotEmpty) {
          grouped.putIfAbsent(uid, () => []).add(person);
        }
      }
      final teachers =
          grouped.values
              .where((items) => items.length == 1)
              .map((items) => items.single)
              .toList()
            ..sort(
              (a, b) => _subjectText(
                a.data()['name'],
              ).compareTo(_subjectText(b.data()['name'])),
            );
      if (teachers.isEmpty) {
        throw StateError('No unambiguous teacher profiles found.');
      }
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != widget.uid) {
        return;
      }
      final saved = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => _SubjectDialog(
          firestore: _db,
          teachers: teachers,
          classes: owned,
          existingSubject: fresh,
        ),
      );
      if (saved == true) {
        _message(
          existing == null
              ? 'Subject created.'
              : 'Subject updated. Review the published timetable if the teacher or subject details changed.',
        );
      }
    } catch (e) {
      _message('Unable to open subject editor: $e');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _unassign(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) async {
    if (_busy || !_subjectUnassignEnabled) {
      return;
    }
    setState(() => _busy = true);
    try {
      const reasons = [
        'Wrong assignment',
        'Teacher transferred',
        'Teacher resigned',
        'Teaching period completed',
        'Other',
      ];
      final reason = await showDialog<String>(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          title: const Text('Reason for unassignment'),
          children: [
            for (final item in reasons)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialogContext, item),
                child: Text(item),
              ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
          ],
        ),
      );
      if (reason == null || !mounted) {
        return;
      }
      final selected = doc.data();
      final classId = _subjectText(selected['className']);
      final teacherUid = _subjectText(selected['teacherUid']);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Unassign teacher?'),
          content: Text(
            '${_subjectText(selected['teacher'])} will be removed from '
            '${_subjectText(selected['name'])} in $classId only.\n\n'
            'Reason: $reason\n\n'
            'Remove this subject from the published timetable first. '
            'Finish or arrange outstanding assignments and attendance before removing the teacher: '
            'new submissions and grading of the old assignments may be blocked. '
            'The subject, historical records and teacher account are retained.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Unassign'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) {
        return;
      }
      await _checkRole();
      if (classId.isEmpty || teacherUid.isEmpty) {
        throw StateError(
          'Choose a currently assigned, verified class subject.',
        );
      }
      await _db.runTransaction<void>((transaction) async {
        final fresh = (await transaction.get(doc.reference)).data();
        final cls = (await transaction.get(
          _db.collection('classes').doc(classId),
        )).data();
        final timetable = await transaction.get(
          _db.collection('timetables').doc(classId),
        );
        final role = (await transaction.get(
          _db.collection('security_profiles').doc(widget.uid),
        )).data();
        if (!mounted ||
            FirebaseAuth.instance.currentUser?.uid != widget.uid ||
            role?['uid'] != widget.uid ||
            role?['role'] != 'Mentor' ||
            cls == null ||
            cls['className'] != classId ||
            cls['mentorUid'] != widget.uid ||
            fresh == null ||
            fresh['className'] != classId ||
            fresh['teacherUid'] != teacherUid ||
            fresh['updatedAt'] != selected['updatedAt'] ||
            fresh['teacher'] != selected['teacher'] ||
            fresh['name'] != selected['name'] ||
            fresh['code'] != selected['code']) {
          throw StateError(
            'Account or subject assignment changed. Reopen the catalogue.',
          );
        }
        for (final key in ['department', 'year', 'section']) {
          if (cls[key] != fresh[key]) {
            throw StateError(
              'Subject academic details do not match the class.',
            );
          }
        }
        final previous = fresh['updatedAt'];
        final teacherName = fresh['teacher'];
        if (previous is! Timestamp || teacherName is! String) {
          throw StateError(
            'Legacy subject: verify and save its assignment before unassigning.',
          );
        }
        if (timetable.exists) {
          final periods = timetable.data()?['periods'];
          if (periods is! List ||
              periods.length > 60 ||
              periods.any((p) => p is! Map || p['subjectId'] is! String)) {
            throw StateError('Published timetable needs review.');
          }
          if (periods.any((p) => p is Map && p['subjectId'] == doc.id)) {
            throw StateError(
              'Remove all periods of this subject and republish the timetable first.',
            );
          }
        }
        final eventId = '${teacherUid}_${previous.millisecondsSinceEpoch}';
        final history = doc.reference
            .collection('assignment_history')
            .doc(eventId);
        transaction.update(doc.reference, {
          'teacher': '',
          'teacherUid': '',
          'updatedAt': FieldValue.serverTimestamp(),
        });
        transaction.set(history, {
          'className': classId,
          'subjectId': doc.id,
          'oldTeacherUid': teacherUid,
          'oldTeacherName': teacherName,
          'mentorUid': widget.uid,
          'reason': reason,
          'createdAt': FieldValue.serverTimestamp(),
        });
      });
      _message(
        'Teacher unassigned. Subject retained; assign a replacement when ready.',
      );
    } catch (e) {
      _message('Could not unassign teacher: $e');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _delete(QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    if (_busy) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete subject?'),
        content: Text(
          'Delete ${_subjectText(doc.data()['name'])}? Existing attendance, assignments and materials are not deleted. This may affect access to linked resources.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() => _busy = true);
    try {
      await _checkRole();
      final fresh = await doc.reference.get(
        const GetOptions(source: Source.server),
      );
      final data = fresh.data();
      final classId = _subjectText(data?['className']);
      if (classId.isEmpty || classId != _subjectText(doc.data()['className'])) {
        throw StateError(
          'Subject assignment changed or requires legacy repair.',
        );
      }
      final c =
          (await _db
                  .collection('classes')
                  .doc(classId)
                  .get(const GetOptions(source: Source.server)))
              .data();
      if (c == null ||
          c['mentorUid'] != widget.uid ||
          c['className'] != classId) {
        throw StateError('Class assignment changed.');
      }
      final timetable =
          (await _db
                  .collection('timetables')
                  .doc(classId)
                  .get(const GetOptions(source: Source.server)))
              .data();
      final periods = timetable?['periods'];
      if (periods is List &&
          periods.any((p) => p is Map && p['subjectId'] == doc.id)) {
        throw StateError(
          'Remove this subject from the published timetable first.',
        );
      }
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
        throw StateError('Account changed.');
      }
      await doc.reference.delete();
      _message('Subject deleted.');
    } catch (e) {
      _message('Could not delete subject: $e');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Widget _notice(String message) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(message, textAlign: TextAlign.center),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _subjectPaper,
    appBar: AppBar(
      title: const Text('Subject catalogue'),
      backgroundColor: _subjectPaper,
      foregroundColor: _subjectInk,
      elevation: 0,
    ),
    body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _profile,
      builder: (context, profile) {
        if (profile.hasError) {
          return _notice('Could not verify your Mentor profile.');
        }
        if (!profile.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final p = profile.data!.data();
        if (p == null || p['uid'] != widget.uid || p['role'] != 'Mentor') {
          return _notice('Mentor authorization is required.');
        }
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _classes,
          builder: (context, classSnap) {
            if (classSnap.hasError) {
              return _notice('Could not load your assigned classes.');
            }
            if (!classSnap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final classes = classSnap.data!.docs.where(_validClass).toList()
              ..sort((a, b) => a.id.compareTo(b.id));
            if (classes.isEmpty) {
              return _notice(
                'No valid classes are assigned to your Mentor account.',
              );
            }
            final active = classes.any((c) => c.id == _class) ? _class : '';
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _subjects,
              builder: (context, subjectSnap) {
                if (subjectSnap.hasError) {
                  return _notice(
                    'Could not load subjects. Check your connection.',
                  );
                }
                if (!subjectSnap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final all = subjectSnap.data!.docs
                    .where((d) => _classFor(d.data(), classes) != null)
                    .toList();
                final scoped = all
                    .where(
                      (d) =>
                          active.isEmpty ||
                          _classFor(d.data(), classes) == active,
                    )
                    .toList();
                final legacy = scoped
                    .where((d) => _subjectText(d.data()['className']).isEmpty)
                    .length;
                final staff = scoped
                    .map((d) => _subjectText(d.data()['teacherUid']))
                    .where((id) => id.isNotEmpty)
                    .toSet()
                    .length;
                final visible =
                    scoped.where((doc) {
                      final d = doc.data();
                      final old = _subjectText(d['className']).isEmpty;
                      final search = [
                        d['code'],
                        d['name'],
                        d['teacher'],
                        _classFor(d, classes),
                      ].map(_subjectText).join(' ').toLowerCase();
                      return (!_legacyOnly || old) && search.contains(_search);
                    }).toList()..sort(
                      (a, b) => _subjectText(a.data()['name'])
                          .toLowerCase()
                          .compareTo(
                            _subjectText(b.data()['name']).toLowerCase(),
                          ),
                    );
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: _subjectInk,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'CURRICULUM / CLASS ASSIGNMENTS',
                            style: TextStyle(
                              color: Color(0xFFB7D7E3),
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            '${scoped.length} subjects',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 30,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '$staff assigned teacher IDs â€¢ ${classes.length} owned classes',
                            style: const TextStyle(color: Colors.white70),
                          ),
                          const SizedBox(height: 14),
                          ElevatedButton.icon(
                            onPressed: _busy ? null : () => _edit(),
                            icon: const Icon(Icons.add),
                            label: const Text('Add subject'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: _subjectInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    DropdownButtonFormField<String>(
                      key: ValueKey(active),
                      initialValue: active,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Assigned class',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('All my classes'),
                        ),
                        ...classes.map(
                          (c) => DropdownMenuItem(
                            value: c.id,
                            child: Text(c.id, overflow: TextOverflow.ellipsis),
                          ),
                        ),
                      ],
                      onChanged: (value) =>
                          setState(() => _class = value ?? ''),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      onChanged: (value) =>
                          setState(() => _search = value.trim().toLowerCase()),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Search subject, code or teacher',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilterChip(
                      label: Text('Legacy review ($legacy)'),
                      selected: _legacyOnly,
                      onSelected: (value) =>
                          setState(() => _legacyOnly = value),
                      selectedColor: _subjectPale,
                    ),
                    const SizedBox(height: 10),
                    if (_busy) const LinearProgressIndicator(),
                    Text(
                      '${visible.length} shown',
                      style: const TextStyle(
                        color: _subjectBlue,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (visible.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(20),
                        child: Text('No matching subjects.'),
                      ),
                    ...visible.map((doc) {
                      final d = doc.data();
                      final old = _subjectText(d['className']).isEmpty;
                      final id = _classFor(d, classes) ?? '';
                      final cls = classes.firstWhere((c) => c.id == id).data();
                      final mismatch = [
                        'department',
                        'year',
                        'section',
                      ].any((k) => cls[k] != d[k]);
                      final code = _subjectText(d['code']);
                      final name = _subjectText(d['name']);
                      final teacher = _subjectText(d['teacher']);
                      final duplicates =
                          code.isNotEmpty &&
                          all
                                  .where(
                                    (other) =>
                                        _classFor(other.data(), classes) ==
                                            id &&
                                        _subjectText(
                                              other.data()['code'],
                                            ).toLowerCase() ==
                                            code.toLowerCase(),
                                  )
                                  .length >
                              1;
                      return Card(
                        color: Colors.white,
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: _subjectPale,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Icon(
                                      Icons.menu_book_rounded,
                                      color: _subjectBlue,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          name.isEmpty
                                              ? 'Unnamed subject'
                                              : name,
                                          style: const TextStyle(
                                            fontSize: 17,
                                            color: _subjectInk,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          '$code Â· $id',
                                          style: const TextStyle(
                                            color: _subjectBlue,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  PopupMenuButton<String>(
                                    enabled: !_busy,
                                    onSelected: (value) {
                                      if (value == 'edit') {
                                        _edit(doc);
                                      } else if (value == 'unassign') {
                                        _unassign(doc);
                                      } else if (value == 'delete') {
                                        _delete(doc);
                                      }
                                    },
                                    itemBuilder: (context) => [
                                      const PopupMenuItem(
                                        value: 'edit',
                                        child: Text('Edit / assign teacher'),
                                      ),
                                      if (_subjectUnassignEnabled &&
                                          !old &&
                                          !mismatch &&
                                          _subjectText(
                                            d['teacherUid'],
                                          ).isNotEmpty)
                                        const PopupMenuItem(
                                          value: 'unassign',
                                          child: Text('Unassign teacher'),
                                        ),
                                      if (!old)
                                        const PopupMenuItem(
                                          value: 'delete',
                                          child: Text('Delete subject'),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                teacher.isEmpty
                                    ? (_subjectText(d['teacherUid']).isEmpty &&
                                              !old
                                          ? 'Unassigned / teacher needed'
                                          : 'Teacher name missing')
                                    : teacher,
                                style: const TextStyle(
                                  color: _subjectInk,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (_subjectText(d['teacherUid']).isEmpty)
                                const Text(
                                  'Teacher assignment needed. Use Edit / assign teacher.',
                                  style: TextStyle(color: Colors.deepOrange),
                                ),
                              if (old)
                                const Text(
                                  'Legacy subject: open and save to verify its class.',
                                  style: TextStyle(color: Colors.deepOrange),
                                ),
                              if (mismatch)
                                const Text(
                                  'Academic details differ from class; administrator review needed.',
                                  style: TextStyle(color: Colors.deepOrange),
                                ),
                              if (duplicates)
                                const Text(
                                  'Duplicate code in this class â€” review.',
                                  style: TextStyle(color: Colors.deepOrange),
                                ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                );
              },
            );
          },
        );
      },
    ),
  );
}

class _SubjectDialog extends StatefulWidget {
  final FirebaseFirestore firestore;

  final List<QueryDocumentSnapshot<Map<String, dynamic>>> teachers;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> classes;

  final DocumentSnapshot<Map<String, dynamic>>? existingSubject;

  const _SubjectDialog({
    required this.firestore,
    required this.teachers,
    required this.classes,
    this.existingSubject,
  });

  @override
  State<_SubjectDialog> createState() => _SubjectDialogState();
}

class _SubjectDialogState extends State<_SubjectDialog> {
  late final TextEditingController codeController;
  late final TextEditingController nameController;
  late final TextEditingController departmentController;
  late final TextEditingController yearController;
  late final TextEditingController sectionController;

  String? selectedClassName;
  String? selectedTeacherUid;
  String? selectedTeacherName;

  bool isSaving = false;

  bool get isEditing => widget.existingSubject != null;

  @override
  void initState() {
    super.initState();

    final Map<String, dynamic> data = widget.existingSubject?.data() ?? {};

    codeController = TextEditingController(
      text: data["code"]?.toString() ?? "",
    );

    nameController = TextEditingController(
      text: data["name"]?.toString() ?? "",
    );

    departmentController = TextEditingController(
      text: data["department"]?.toString() ?? "",
    );

    yearController = TextEditingController(
      text: data["year"]?.toString() ?? "",
    );

    sectionController = TextEditingController(
      text: data["section"]?.toString() ?? "",
    );

    selectedTeacherUid = data["teacherUid"]?.toString().trim();

    selectedTeacherName = data["teacher"]?.toString().trim();

    final explicit = data['className'];
    final matches = widget.classes
        .where(
          (c) => explicit is String && explicit.isNotEmpty
              ? c.id == explicit
              : c.data()['department'] == data['department'] &&
                    c.data()['year'] == data['year'] &&
                    c.data()['section'] == data['section'],
        )
        .toList();
    if (matches.length == 1) {
      selectedClassName = matches.single.id;
    }
    _resolveTeacher();
  }

  // ==========================================================
  // RESOLVE TEACHER
  // ==========================================================

  void _resolveTeacher() {
    if (selectedTeacherUid != null && selectedTeacherUid!.isNotEmpty) {
      final bool exists = widget.teachers.any((teacher) {
        final Map<String, dynamic> data = teacher.data();

        final String uid = data["uid"]?.toString().trim() ?? teacher.id;

        return uid == selectedTeacherUid;
      });

      if (exists) {
        return;
      }

      selectedTeacherUid = null;
    }

    selectedTeacherUid = null;
    selectedTeacherName = null;
  }

  // ==========================================================
  // GET TEACHER NAME
  // ==========================================================

  String _getTeacherName(String uid) {
    for (final teacher in widget.teachers) {
      final Map<String, dynamic> data = teacher.data();

      final String teacherUid = data["uid"]?.toString().trim() ?? teacher.id;

      if (teacherUid == uid) {
        return data["name"]?.toString().trim() ?? "Subject Teacher";
      }
    }

    return "Subject Teacher";
  }

  // ==========================================================
  // SAVE SUBJECT
  // ==========================================================

  Future<void> _saveSubject() async {
    final String code = codeController.text.trim();

    final String name = nameController.text.trim();

    final String department = departmentController.text.trim();

    final String year = yearController.text.trim();

    final String section = sectionController.text.trim();

    if (selectedClassName == null ||
        code.isEmpty ||
        name.isEmpty ||
        department.isEmpty ||
        year.isEmpty ||
        section.isEmpty) {
      _showMessage("Please fill all subject details.", Colors.orange);
      return;
    }

    if (selectedTeacherUid == null || selectedTeacherUid!.trim().isEmpty) {
      _showMessage("Please select a Subject Teacher.", Colors.orange);
      return;
    }

    setState(() {
      isSaving = true;
    });

    try {
      final String teacherUid = selectedTeacherUid!.trim();

      final String teacherName = selectedTeacherName?.trim().isNotEmpty == true
          ? selectedTeacherName!.trim()
          : _getTeacherName(teacherUid);

      // SparkEdu: verify subject class before save
      final mentor = FirebaseAuth.instance.currentUser;
      if (mentor == null) {
        throw StateError('Please sign in again.');
      }
      final profile =
          (await widget.firestore
                  .collection('security_profiles')
                  .doc(mentor.uid)
                  .get(const GetOptions(source: Source.server)))
              .data();
      if (profile == null ||
          profile['uid'] != mentor.uid ||
          profile['role'] != 'Mentor') {
        throw StateError('Mentor authorization is unavailable.');
      }
      final className = selectedClassName!;
      final c =
          (await widget.firestore
                  .collection('classes')
                  .doc(className)
                  .get(const GetOptions(source: Source.server)))
              .data();
      if (c == null ||
          c['className'] != className ||
          c['mentorUid'] != mentor.uid ||
          c['department'] != department ||
          c['year'] != year ||
          c['section'] != section) {
        throw StateError(
          'Class assignment changed. Reload and select your class.',
        );
      }
      final existing = widget.existingSubject;
      if (existing != null) {
        final fresh =
            (await widget.firestore
                    .collection('subjects')
                    .doc(existing.id)
                    .get(const GetOptions(source: Source.server)))
                .data();
        if (fresh != null &&
            (fresh['className'] ?? '').toString().trim().isEmpty) {
          final same = await widget.firestore
              .collection('classes')
              .where('department', isEqualTo: department)
              .get(const GetOptions(source: Source.server));
          if (same.docs
                  .where(
                    (d) =>
                        d.data()['year'] == year &&
                        d.data()['section'] == section,
                  )
                  .length !=
              1) {
            throw StateError(
              'Legacy subject has an ambiguous class. Administrator must resolve it.',
            );
          }
        }
        if (fresh == null ||
            fresh['department'] != department ||
            fresh['year'] != year ||
            fresh['section'] != section ||
            ((fresh['className'] ?? '').toString().trim().isNotEmpty &&
                fresh['className'] != className)) {
          throw StateError(
            'Cannot move an existing subject to another class. Create a separate subject assignment instead.',
          );
        }
      }
      final teacherDocs = await widget.firestore
          .collection('users')
          .where('uid', isEqualTo: teacherUid)
          .get(const GetOptions(source: Source.server));
      if (teacherDocs.docs.length != 1 ||
          teacherDocs.docs.single.data()['role'] != 'Subject Teacher' ||
          (teacherDocs.docs.single.data()['name'] ?? '').toString().trim() !=
              teacherName) {
        throw StateError(
          'Teacher record changed or is ambiguous. Reload teachers and select again.',
        );
      }
      if (FirebaseAuth.instance.currentUser?.uid != mentor.uid) {
        throw StateError('Account changed. Sign in again.');
      }
      if (!mounted) {
        return;
      }
      final Map<String, dynamic> subjectData = {
        'className': className,
        "code": code,
        "name": name,
        "teacher": teacherName,

        // IMPORTANT:
        // This connects the subject directly
        // to the Firebase Authentication UID.
        "teacherUid": teacherUid,

        "department": department,
        "year": year,
        "section": section,
        "updatedAt": FieldValue.serverTimestamp(),
      };

      if (widget.existingSubject == null) {
        subjectData["createdAt"] = FieldValue.serverTimestamp();

        await widget.firestore.collection("subjects").add(subjectData);
      } else {
        await widget.firestore
            .collection("subjects")
            .doc(widget.existingSubject!.id)
            .update(subjectData);
      }

      if (!mounted) return;

      Navigator.of(context).pop(true);
    } catch (e) {
      debugPrint("Error saving subject: $e");

      if (!mounted) return;

      setState(() {
        isSaving = false;
      });

      _showMessage("Could not save subject: $e", Colors.red);
    }
  }

  // ==========================================================
  // MESSAGE
  // ==========================================================

  void _showMessage(String message, Color color) {
    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(backgroundColor: color, content: Text(message)));
  }

  // ==========================================================
  // BUILD DIALOG
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      title: Text(isEditing ? "Edit Subject" : "Create Subject"),

      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ========================================================
              // SUBJECT CODE
              // ========================================================

              TextField(
                controller: codeController,
                enabled: !isSaving,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: "Subject Code",
                  hintText: "Example: CS101",
                  prefixIcon: Icon(Icons.code_rounded),
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: 14),

              // ========================================================
              // SUBJECT NAME
              // ========================================================
              TextField(
                controller: nameController,
                enabled: !isSaving,
                decoration: const InputDecoration(
                  labelText: "Subject Name",
                  hintText: "Example: Data Structures",
                  prefixIcon: Icon(Icons.menu_book_rounded),
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: 14),

              // ========================================================
              // SUBJECT TEACHER
              // ========================================================
              DropdownButtonFormField<String>(
                initialValue: selectedTeacherUid,
                isExpanded: true,
                menuMaxHeight: 280,
                decoration: const InputDecoration(
                  labelText: "Subject Teacher",
                  prefixIcon: Icon(Icons.person_rounded),
                  border: OutlineInputBorder(),
                ),
                items: widget.teachers.map((
                  QueryDocumentSnapshot<Map<String, dynamic>> teacher,
                ) {
                  final Map<String, dynamic> data = teacher.data();

                  final String uid =
                      data["uid"]?.toString().trim() ?? teacher.id;

                  final String name =
                      data["name"]?.toString().trim() ?? "Unnamed Teacher";

                  final String employeeId =
                      data["employeeId"]?.toString().trim() ?? "";

                  final String department =
                      data["department"]?.toString().trim() ?? "";

                  String displayName = name;

                  if (employeeId.isNotEmpty) {
                    displayName = "$displayName • $employeeId";
                  }

                  if (department.isNotEmpty) {
                    displayName = "$displayName • $department";
                  }

                  return DropdownMenuItem<String>(
                    value: uid,
                    child: Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  );
                }).toList(),
                onChanged: isSaving
                    ? null
                    : (String? value) {
                        if (value == null) {
                          return;
                        }

                        final String name = _getTeacherName(value);

                        setState(() {
                          selectedTeacherUid = value;
                          selectedTeacherName = name;
                        });
                      },
              ),

              const SizedBox(height: 14),

              DropdownButtonFormField<String>(
                initialValue: selectedClassName,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Assigned class',
                  border: OutlineInputBorder(),
                ),
                items: widget.classes
                    .map(
                      (c) => DropdownMenuItem(
                        value: c.id,
                        child: Text(c.id, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: isSaving || isEditing && selectedClassName != null
                    ? null
                    : (id) {
                        if (id == null) return;
                        final c = widget.classes
                            .firstWhere((d) => d.id == id)
                            .data();
                        setState(() {
                          selectedClassName = id;
                          departmentController.text = (c['department'] ?? '')
                              .toString();
                          yearController.text = (c['year'] ?? '').toString();
                          sectionController.text = (c['section'] ?? '')
                              .toString();
                        });
                      },
              ),
              const SizedBox(height: 12),
              Text(
                '${departmentController.text} • Year ${yearController.text} • ${sectionController.text}',
              ),
            ],
          ),
        ),
      ),

      // ==========================================================
      // ACTIONS
      // ==========================================================
      actions: [
        TextButton(
          onPressed: isSaving
              ? null
              : () {
                  Navigator.of(context).pop(false);
                },
          child: const Text("Cancel"),
        ),

        ElevatedButton(
          onPressed: isSaving ? null : _saveSubject,
          child: isSaving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(isEditing ? "Save" : "Create"),
        ),
      ],
    );
  }

  // ==========================================================
  // DISPOSE
  // ==========================================================

  @override
  void dispose() {
    codeController.dispose();
    nameController.dispose();
    departmentController.dispose();
    yearController.dispose();
    sectionController.dispose();

    super.dispose();
  }
}
