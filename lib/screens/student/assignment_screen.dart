import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/performance_analysis_service.dart';
import 'submit_assignment_screen.dart';
import '../shared/assignment_pdf.dart';

const _navy = Color(0xFF0B1F4D);
const _bg = Color(0xFFF4F6FC);
const _green = Color(0xFF147D61);
const _red = Color(0xFFB42335);
const _amber = Color(0xFF9A5700);
const _muted = Color(0xFF56647B);
const _line = Color(0xFFE3E8F2);
String _text(dynamic value) => value?.toString().trim() ?? '';

String _dateLabel(DateTime date) =>
    DateFormat('dd MMM yyyy, hh:mm a').format(date);

class AssignmentScreen extends StatelessWidget {
  const AssignmentScreen({super.key});

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: FirebaseAuth.instance.authStateChanges(),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final uid = snapshot.data?.uid;
      if (snapshot.hasError || uid == null) {
        return Scaffold(
          appBar: AppBar(title: const Text('Assignments')),
          body: const Center(child: Text('Sign in with your student account.')),
        );
      }
      return _StudentAssignmentsV2(key: ValueKey(uid), uid: uid);
    },
  );
}

class _AssignmentPageData {
  final String className;
  final AssignmentAnalysis analysis;
  const _AssignmentPageData(this.className, this.analysis);
}

class _StudentAssignmentsV2 extends StatefulWidget {
  final String uid;
  const _StudentAssignmentsV2({super.key, required this.uid});
  @override
  State<_StudentAssignmentsV2> createState() => _StudentAssignmentsV2State();
}

class _StudentAssignmentsV2State extends State<_StudentAssignmentsV2> {
  final _db = FirebaseFirestore.instance;
  final _search = TextEditingController();
  late Future<_AssignmentPageData> _future;
  String _status = 'All';
  String? _subject;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _assertAccount() {
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
      throw StateError('Account changed.');
    }
  }

  Future<_AssignmentPageData> _load() async {
    _assertAccount();
    const server = GetOptions(source: Source.server);
    final identity =
        (await _db
                .collection('security_profiles')
                .doc(widget.uid)
                .get(server)
                .timeout(const Duration(seconds: 25)))
            .data();
    if (identity == null ||
        identity['uid'] != widget.uid ||
        identity['role'] != 'Student') {
      throw StateError('Verified student account required.');
    }
    final className = _text(identity['className']);
    if (className.isEmpty) {
      throw StateError('Verified class membership is missing.');
    }
    final classData =
        (await _db
                .collection('classes')
                .doc(className)
                .get(server)
                .timeout(const Duration(seconds: 25)))
            .data();
    if (classData == null ||
        classData['className'] != className ||
        [
          'department',
          'year',
          'section',
        ].any((key) => _text(classData[key]).isEmpty)) {
      throw StateError('Class details unavailable.');
    }
    final result =
        await PerformanceAnalysisService.loadHomeAssignments(widget.uid, {
          'className': className,
          'department': classData['department'],
          'year': classData['year'],
          'section': classData['section'],
        });
    _assertAccount();
    final analysis = result.data;
    if (analysis == null) {
      throw StateError(result.error ?? 'Assignments could not be loaded.');
    }
    return _AssignmentPageData(className, analysis);
  }

  Future<void> _refresh() async {
    if (!mounted) {
      return;
    }
    final next = _load();
    setState(() {
      _future = next;
    });
    try {
      await next;
    } catch (_) {
      // FutureBuilder presents the error, without stale account data.
    }
  }

  void _message(String message) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _openPdf(String value) async {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      _message('Attachment link is invalid or unavailable.');
      return;
    }
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
      return;
    }
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Open assignment attachment?'),
        content: Text(
          'This opens a link supplied by the teacher in an external app.\n\nHost: ${uri.host}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Open'),
          ),
        ],
      ),
    );
    if (accepted != true ||
        !mounted ||
        FirebaseAuth.instance.currentUser?.uid != widget.uid) {
      return;
    }
    try {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        _message('Unable to open attachment.');
      }
    } catch (_) {
      _message('Unable to open attachment.');
    }
  }

  Future<void> _submit(AssignmentActivity item) async {
    // Recheck submission availability before opening the existing uploader.
    try {
      final fresh = await _load();
      final found = fresh.analysis.items.where((a) => a.id == item.id).toList();
      if (!mounted) {
        return;
      }
      if (!fresh.analysis.submissionsAvailable ||
          found.length != 1 ||
          found.single.submitted != false ||
          found.single.submissionVersion != 2 ||
          found.single.due == null ||
          !found.single.due!.isAfter(DateTime.now())) {
        _message(
          'Submission status cannot be verified or is already submitted. Refresh and retry.',
        );
        await _refresh();
        return;
      }
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => SubmitAssignmentScreen(
            assignmentId: item.id,
            assignmentTitle: found.single.title,
          ),
        ),
      );
      if (mounted) {
        await _refresh();
      }
    } catch (_) {
      _message('Unable to verify this assignment.');
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'Submitted':
        return _green;
      case 'Overdue':
        return _red;
      case 'Pending':
        return _amber;
      default:
        return _muted;
    }
  }

  Widget _panel(Widget child) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: _line),
    ),
    child: child,
  );

  Widget _metric(String title, String value, Color color) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        Text(title, style: const TextStyle(color: _muted, fontSize: 12)),
      ],
    ),
  );

  Widget _summary(_AssignmentPageData data) {
    final analysis = data.analysis;
    final available = analysis.submissionsAvailable;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: _navy,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                data.className,
                style: const TextStyle(color: Color(0xFFCFDCF4)),
              ),
              const SizedBox(height: 5),
              Text(
                '${analysis.items.length} assignments',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Your class assignments and submission progress',
                style: TextStyle(color: Color(0xFFCFDCF4)),
              ),
              if (available && analysis.items.isNotEmpty) ...[
                const SizedBox(height: 16),
                LinearProgressIndicator(
                  value: analysis.count('Submitted') / analysis.items.length,
                  backgroundColor: const Color(0xFF40547C),
                  color: const Color(0xFF8BE1BD),
                ),
                const SizedBox(height: 8),
                Text(
                  '${analysis.count('Submitted')} of ${analysis.items.length} submitted',
                  style: const TextStyle(color: Colors.white),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        _panel(
          Row(
            children: [
              _metric(
                'Pending',
                available ? '${analysis.count('Pending')}' : '—',
                _amber,
              ),
              _metric(
                'Overdue',
                available ? '${analysis.count('Overdue')}' : '—',
                _red,
              ),
              _metric(
                'Submitted',
                available ? '${analysis.count('Submitted')}' : '—',
                _green,
              ),
            ],
          ),
        ),
        if (!available) ...[
          const SizedBox(height: 12),
          _panel(
            const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, color: _amber),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Submission records are unavailable. Status and upload are disabled until Firebase access is restored. Assignment instructions are still available.',
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _assignment(AssignmentActivity item, bool available) {
    final status = item.status;
    final color = _statusColor(status);
    final receipt = item.receipts.length == 1 ? item.receipts.single : null;
    return _panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.assignment_outlined, color: _navy, size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                        color: _navy,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(item.subject, style: const TextStyle(color: _muted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Chip(
                label: Text(
                  status == 'Unknown' ? 'Status unavailable' : status,
                ),
                labelStyle: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
                backgroundColor: color.withValues(alpha: 0.08),
                side: BorderSide.none,
              ),
              if (item.teacherName.isNotEmpty)
                Chip(
                  label: Text(
                    item.teacherName,
                    style: const TextStyle(fontSize: 12),
                  ),
                  side: BorderSide.none,
                  backgroundColor: _bg,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.calendar_today_outlined,
                color: _muted,
                size: 17,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item.due == null
                      ? 'Deadline not recorded'
                      : 'Due: ${_dateLabel(item.due!)}',
                  style: const TextStyle(color: _muted),
                ),
              ),
            ],
          ),
          if (item.description.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              'Instructions',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            SelectableText(item.description),
          ],
          if (item.maxMarks != null) Text('Maximum marks: ${item.maxMarks}'),
          if (item.pdfSize > 0)
            AssignmentPdfButton(
              reference: _db.collection('assignments').doc(item.id),
              name: item.pdfName,
              size: item.pdfSize,
            ),
          if (item.submissionVersion != 2)
            const Text(
              'Legacy assignment: read-only. Ask your teacher to reissue it if needed.',
            ),
          if (item.pdfUrl.isNotEmpty) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _openPdf(item.pdfUrl),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: Text(
                item.pdfName.isEmpty ? 'Open assignment PDF' : item.pdfName,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
          if (item.submitted == true) ...[
            const Divider(height: 26),
            const Text(
              'Submission received',
              style: TextStyle(color: _green, fontWeight: FontWeight.w700),
            ),
            if (item.receipts.length > 1)
              const Text(
                'Multiple submission records found. Ask your teacher to verify the final evaluation.',
              ),
            if (receipt != null) ...[
              if (receipt.submittedAt != null)
                Text('Submitted: ${_dateLabel(receipt.submittedAt!)}'),
              if (receipt.pdfName.isNotEmpty) Text('File: ${receipt.pdfName}'),
              if (receipt.id.isNotEmpty && receipt.pdfSize > 0)
                AssignmentPdfButton(
                  reference: _db
                      .collection('assignment_submissions')
                      .doc(receipt.id),
                  name: receipt.pdfName,
                  size: receipt.pdfSize,
                ),
              Text(
                receipt.marks.isEmpty
                    ? 'Not evaluated'
                    : 'Marks: ${receipt.marks}',
              ),
              if (receipt.remarks.isNotEmpty)
                SelectableText('Teacher feedback: ${receipt.remarks}'),
            ],
          ] else ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _navy),
                onPressed:
                    available &&
                        item.submitted == false &&
                        item.id.isNotEmpty &&
                        item.submissionVersion == 2 &&
                        item.due != null &&
                        item.due!.isAfter(DateTime.now())
                    ? () => _submit(item)
                    : null,
                icon: const Icon(Icons.upload_file),
                label: Text(
                  !available
                      ? 'Submission unavailable'
                      : item.submissionVersion != 2
                      ? 'Legacy assignment'
                      : item.due == null || !item.due!.isAfter(DateTime.now())
                      ? 'Deadline closed'
                      : 'Submit assignment',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _body(_AssignmentPageData data) {
    final items = data.analysis.items;
    final subjects = items.map((a) => a.subject).toSet().toList()..sort();
    final selectedSubject = subjects.contains(_subject) ? _subject : null;
    final term = _search.text.trim().toLowerCase();
    final filtered = items.where((a) {
      final matchesStatus = _status == 'All' || a.status == _status;
      final matchesSubject =
          selectedSubject == null || a.subject == selectedSubject;
      final matchesSearch =
          term.isEmpty ||
          '${a.title} ${a.subject} ${a.teacherName} ${a.description}'
              .toLowerCase()
              .contains(term);
      return matchesStatus && matchesSubject && matchesSearch;
    }).toList();
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          _summary(data),
          const SizedBox(height: 18),
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search assignments',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _search.clear();
                        setState(() {});
                      },
                    ),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 7,
            runSpacing: 4,
            children:
                [
                      'All',
                      'Pending',
                      'Overdue',
                      'Submitted',
                      'No deadline',
                      'Unknown',
                    ]
                    .map(
                      (status) => ChoiceChip(
                        label: Text(
                          status == 'Unknown' ? 'Unavailable' : status,
                        ),
                        selected: _status == status,
                        onSelected: (_) => setState(() => _status = status),
                      ),
                    )
                    .toList(),
          ),
          if (subjects.isNotEmpty) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: selectedSubject ?? '',
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Subject',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem(value: '', child: Text('All subjects')),
                ...subjects.map(
                  (s) => DropdownMenuItem(
                    value: s,
                    child: Text(s, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
              onChanged: (value) =>
                  setState(() => _subject = value == '' ? null : value),
            ),
          ],
          const SizedBox(height: 18),
          Text(
            '${filtered.length} assignments shown',
            style: const TextStyle(fontWeight: FontWeight.w700, color: _navy),
          ),
          const SizedBox(height: 10),
          if (filtered.isEmpty)
            _panel(
              Text(
                items.isEmpty
                    ? 'No assignments match your verified class. Teachers must target the class or its department, year and section.'
                    : 'No assignments match these filters.',
              ),
            ),
          for (final item in filtered) ...[
            _assignment(item, data.analysis.submissionsAvailable),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 16),
          const Text(
            'Recorded deadlines and submission status are shared with the Academic Dashboard. Refresh to load new assignments and feedback.',
            style: TextStyle(color: _muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _bg,
    appBar: AppBar(
      title: const Text('My Assignments'),
      backgroundColor: _navy,
      foregroundColor: Colors.white,
      actions: [
        IconButton(
          tooltip: 'Refresh assignments',
          onPressed: _refresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder<_AssignmentPageData>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError || !snapshot.hasData) {
          final error = snapshot.error;
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off, size: 44, color: _muted),
                  const SizedBox(height: 12),
                  Text(
                    error is StateError
                        ? error.message.toString()
                        : 'Unable to load assignments. Check your connection and retry.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: _refresh, child: const Text('Retry')),
                ],
              ),
            ),
          );
        }
        return _body(snapshot.data!);
      },
    ),
  );
}
