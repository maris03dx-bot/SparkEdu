import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import '../shared/assignment_pdf.dart';

class SubmitAssignmentScreen extends StatefulWidget {
  final String assignmentId, assignmentTitle;
  const SubmitAssignmentScreen({
    super.key,
    required this.assignmentId,
    required this.assignmentTitle,
  });
  @override
  State<SubmitAssignmentScreen> createState() => _SubmitAssignmentScreenState();
}

class _SubmitAssignmentScreenState extends State<SubmitAssignmentScreen> {
  final _db = FirebaseFirestore.instance;
  AssignmentPdf? _pdf;
  bool _busy = false;
  String? _error;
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

  Future<void> _submit() async {
    final pdf = _pdf;
    if (_busy || pdf == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) throw StateError('Sign in again.');
      const server = GetOptions(source: Source.server);
      final p = (await _db.collection('security_profiles').doc(uid).get(server))
          .data();
      final a =
          (await _db
                  .collection('assignments')
                  .doc(widget.assignmentId)
                  .get(server))
              .data();
      if (p == null ||
          p['uid'] != uid ||
          p['role'] != 'Student' ||
          a == null ||
          a['submissionVersion'] != 2 ||
          a['className'] != p['className']) {
        throw StateError('Assignment or class could not be verified.');
      }
      final subject =
          (await _db
                  .collection('subjects')
                  .doc(a['subjectId'] as String)
                  .get(server))
              .data();
      if (subject == null ||
          subject['className'] != a['className'] ||
          subject['teacherUid'] != a['teacherUid']) {
        throw StateError(
          'The teacher assignment changed. Ask your new teacher to reissue this work.',
        );
      }
      final due = a['dueDate'];
      if (due is! Timestamp || !due.toDate().isAfter(DateTime.now())) {
        throw StateError('Submission deadline has passed.');
      }
      final prior = await _db
          .collection('assignment_submissions')
          .where('studentUid', isEqualTo: uid)
          .get(server);
      if (prior.docs.any(
        (d) => d.data()['assignmentId'] == widget.assignmentId,
      )) {
        throw StateError('Already submitted.');
      }
      if (FirebaseAuth.instance.currentUser?.uid != uid) {
        throw StateError('Account changed.');
      }
      final ref = _db
          .collection('assignment_submissions')
          .doc('${widget.assignmentId}~$uid');
      final batch = _db.batch();
      batch.set(ref, {
        'assignmentId': widget.assignmentId,
        'assignmentTitle': a['title'],
        'studentUid': uid,
        'studentId': p['registerNo'],
        'studentRegisterNo': p['registerNo'],
        'studentName': p['studentName'],
        'className': a['className'],
        'subjectId': a['subjectId'],
        'teacherUid': a['teacherUid'],
        'pdfName': pdf.name,
        'pdfSize': pdf.bytes.length,
        'submittedAt': FieldValue.serverTimestamp(),
        'marks': null,
        'remarks': '',
        'status': 'Submitted',
      });
      batch.set(ref.collection('attachments').doc('pdf'), {
        'bytes': Blob(pdf.bytes),
      });
      await batch.commit();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Assignment submitted successfully.')),
      );
      Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = 'Submission failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Submit Assignment')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          widget.assignmentTitle,
          style: const TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        const Text(
          'Attach one PDF up to 750 KB. Your work is private to authorized academic staff. Submissions cannot be replaced after publishing.',
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: _busy ? null : () => _pick(false),
          icon: const Icon(Icons.picture_as_pdf),
          label: Text(_pdf?.name ?? 'Select PDF'),
        ),
        TextButton(
          onPressed: _busy ? null : () => _pick(true),
          child: const Text('Browse all files'),
        ),
        if (_pdf != null)
          Text('${(_pdf!.bytes.length / 1024).toStringAsFixed(1)} KB'),
        if (_error != null)
          Text(_error!, style: const TextStyle(color: Colors.red)),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy || _pdf == null ? null : _submit,
          child: Text(_busy ? 'Working...' : 'Submit assignment'),
        ),
      ],
    ),
  );
}
