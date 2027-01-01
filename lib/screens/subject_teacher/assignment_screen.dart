import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../../services/teaching_assignment_service.dart';
import '../shared/assignment_pdf.dart';

class AssignmentScreen extends StatefulWidget {
  const AssignmentScreen({super.key});
  @override
  State<AssignmentScreen> createState() => _AssignmentScreenState();
}

class _AssignmentScreenState extends State<AssignmentScreen> {
  final _db = FirebaseFirestore.instance;
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _marks = TextEditingController();
  late Future<List<TeachingAssignment>> _courses;
  TeachingAssignment? _selected;
  DateTime? _due;
  AssignmentPdf? _pdf;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _courses = _load();
  }

  Future<List<TeachingAssignment>> _load() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw StateError('Sign in again.');
    return TeachingAssignmentService.load(uid);
  }

  Future<void> _chooseDate() async {
    final now = DateTime.now().toUtc().add(
      const Duration(hours: 5, minutes: 30),
    );
    final today = DateTime(now.year, now.month, now.day);
    final date = await showDatePicker(
      context: context,
      initialDate: today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    // End of selected calendar day in India, independent of device zone.
    setState(
      () =>
          _due = DateTime.utc(date.year, date.month, date.day, 18, 29, 59, 999),
    );
  }

  Future<void> _pick(bool all) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final pdf = await AssignmentPdf.pick(allFiles: all);
      if (mounted && pdf != null) setState(() => _pdf = pdf);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _publish() async {
    if (_busy) return;
    final course = _selected;
    final due = _due;
    final marks = int.tryParse(_marks.text.trim());
    final title = _title.text.trim();
    final description = _description.text.trim();
    final pdf = _pdf;
    if (course == null ||
        due == null ||
        !due.isAfter(DateTime.now()) ||
        marks == null ||
        marks < 1 ||
        marks > 1000 ||
        title.isEmpty ||
        title.length > 150 ||
        description.length > 10000 ||
        (description.isEmpty && pdf == null)) {
      setState(
        () => _error =
            'Select a course and future deadline, enter a title, instructions or PDF, and maximum marks (1–1000).',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) throw StateError('Sign in again.');
      final courses = await TeachingAssignmentService.load(uid);
      final matches = courses
          .where(
            (c) =>
                c.className == course.className &&
                c.subjectId == course.subjectId &&
                c.subjectName == course.subjectName,
          )
          .toList();
      if (matches.length != 1) {
        throw StateError('Teaching assignment changed. Reload courses.');
      }
      const server = GetOptions(source: Source.server);
      final users = await _db
          .collection('users')
          .where('uid', isEqualTo: uid)
          .limit(2)
          .get(server);
      if (users.docs.length != 1 ||
          users.docs.single.data()['role'] != 'Subject Teacher') {
        throw StateError('Teacher profile unavailable.');
      }
      final user = users.docs.single.data();
      if (FirebaseAuth.instance.currentUser?.uid != uid) {
        throw StateError('Account changed.');
      }
      final ref = _db.collection('assignments').doc();
      final batch = _db.batch();
      batch.set(ref, {
        'submissionVersion': 2,
        'teacherUid': uid,
        'teacherName': (user['name'] ?? '').toString(),
        'employeeId': (user['employeeId'] ?? '').toString(),
        'className': course.className,
        'subjectId': course.subjectId,
        'subject': course.subjectName,
        'department': course.department,
        'year': course.year,
        'section': course.section,
        'title': title,
        'description': description,
        'dueDate': Timestamp.fromDate(due),
        'maxMarks': marks,
        'pdfName': pdf?.name ?? '',
        'pdfSize': pdf?.bytes.length ?? 0,
        'pdfUrl': '',
        'pdfUploaded': pdf != null,
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (pdf != null) {
        batch.set(ref.collection('attachments').doc('pdf'), {
          'bytes': Blob(pdf.bytes),
        });
      }
      await batch.commit();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Assignment published to the selected class.'),
        ),
      );
      Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not publish: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _marks.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Create Assignment'),
      actions: [
        IconButton(
          onPressed: _busy
              ? null
              : () => setState(() {
                  _selected = null;
                  _courses = _load();
                }),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder<List<TeachingAssignment>>(
      future: _courses,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Assigned courses unavailable. Tap refresh.'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final courses = snapshot.data!;
        if (courses.isEmpty) {
          return const Center(
            child: Text(
              'No assigned courses. Ask your Mentor to save your class subjects.',
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            DropdownButtonFormField<TeachingAssignment>(
              initialValue: _selected,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Class and subject'),
              items: courses
                  .map(
                    (c) => DropdownMenuItem(
                      value: c,
                      child: Text(
                        '${c.className} · ${c.subjectName}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: _busy ? null : (c) => setState(() => _selected = c),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _title,
              enabled: !_busy,
              maxLength: 150,
              decoration: const InputDecoration(labelText: 'Assignment title'),
            ),
            TextField(
              controller: _description,
              enabled: !_busy,
              maxLines: 5,
              maxLength: 10000,
              decoration: const InputDecoration(labelText: 'Instructions'),
            ),
            TextField(
              controller: _marks,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Maximum marks'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                _due == null
                    ? 'Choose deadline'
                    : '${DateFormat('dd MMM yyyy').format(_due!.add(const Duration(hours: 5, minutes: 30)))} · 11:59 PM IST',
              ),
              trailing: const Icon(Icons.calendar_month),
              onTap: _busy ? null : _chooseDate,
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _pick(false),
              icon: const Icon(Icons.attach_file),
              label: Text(_pdf?.name ?? 'Attach optional PDF (750 KB)'),
            ),
            TextButton(
              onPressed: _busy ? null : () => _pick(true),
              child: const Text('Browse all files'),
            ),
            if (_pdf != null)
              TextButton(
                onPressed: _busy ? null : () => setState(() => _pdf = null),
                child: const Text('Remove attachment'),
              ),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy ? null : _publish,
              child: Text(_busy ? 'Working...' : 'Publish assignment'),
            ),
          ],
        );
      },
    ),
  );
}
