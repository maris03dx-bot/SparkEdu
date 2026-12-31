import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'leave_status_screen.dart';

const _ink = Color(0xFF382D3E);
const _plum = Color(0xFF754566);
const _paper = Color(0xFFF7F2F8);
const _line = Color(0xFFDCCFDF);

class LeaveRequestScreen extends StatelessWidget {
  const LeaveRequestScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        final user = snapshot.data;
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (user == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Leave application')),
            body: const Center(child: Text('Sign in to continue.')),
          );
        }
        return _LeaveFormV2(key: ValueKey(user.uid), uid: user.uid);
      },
    );
  }
}

class _LeaveFormV2 extends StatefulWidget {
  const _LeaveFormV2({super.key, required this.uid});
  final String uid;

  @override
  State<_LeaveFormV2> createState() => _LeaveFormV2State();
}

class _LeaveFormV2State extends State<_LeaveFormV2> {
  final _reason = TextEditingController();
  final _picker = ImagePicker();
  DateTimeRange? _range;
  XFile? _letter;
  bool _busy = false;
  bool _picking = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  DateTime get _today => DateUtils.dateOnly(DateTime.now());
  int get _days {
    final r = _range;
    if (r == null) return 0;
    return DateTime.utc(r.end.year, r.end.month, r.end.day)
            .difference(DateTime.utc(r.start.year, r.start.month, r.start.day))
            .inDays +
        1;
  }

  Future<void> _pickDates() async {
    final today = _today;
    final chosen = await showDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: DateTime(today.year + 4, 12, 31),
      initialDateRange: _range != null && !_range!.start.isBefore(today)
          ? _range
          : null,
    );
    if (!mounted || chosen == null) return;
    setState(() {
      _range = chosen;
      _error = null;
    });
  }

  Future<void> _pickLetter(ImageSource source) async {
    if (_picking || _busy) return;
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final result = await _picker.pickImage(source: source, imageQuality: 75);
      if (mounted && result != null) setState(() => _letter = result);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Could not select an image. Check camera or photo permissions.',
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  String _s(Object? value) => value?.toString().trim() ?? '';

  Future<void> _submit() async {
    if (_busy || _picking) return;
    final range = _range;
    final reason = _reason.text.trim();
    final letter = _letter;
    if (range == null || range.start.isBefore(_today) || reason.isEmpty) {
      setState(() => _error = 'Choose valid leave dates and enter a reason.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    FocusScope.of(context).unfocus();
    Reference? uploaded;
    var writeStarted = false;
    try {
      final db = FirebaseFirestore.instance;
      final uid = widget.uid;
      if (FirebaseAuth.instance.currentUser?.uid != uid) {
        throw StateError('Account changed. Sign in again.');
      }
      final profile = await db
          .collection('security_profiles')
          .doc(uid)
          .get(const GetOptions(source: Source.server));
      final trusted = profile.data();
      if (trusted == null ||
          trusted['uid'] != uid ||
          trusted['role'] != 'Student') {
        throw StateError('Verified student profile required.');
      }
      final name = _s(trusted['studentName']);
      final register = _s(trusted['registerNo']);
      final className = _s(trusted['className']);
      if (name.isEmpty || register.isEmpty || className.isEmpty) {
        throw StateError(
          'Student identity or class is incomplete. Contact your Mentor.',
        );
      }
      final doc = db.collection('leave_requests').doc();
      String? imageUrl;
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != uid) return;
      if (letter != null) {
        // Preserve the existing optional Storage workflow; no new storage service.
        try {
          uploaded = FirebaseStorage.instance
              .ref()
              .child('leave_letters')
              .child('${doc.id}.jpg');
          await uploaded.putFile(File(letter.path));
          imageUrl = await uploaded.getDownloadURL();
        } catch (_) {
          throw StateError(
            'Letter upload unavailable. Remove the optional attachment and submit without it.',
          );
        }
      }
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != uid) {
        throw StateError('Account changed.');
      }
      writeStarted = true;
      await doc.set({
        'studentId': uid,
        'studentUid': uid,
        'studentName': name,
        'registerNo': register,
        'className': className,
        'fromDate': Timestamp.fromDate(range.start),
        'toDate': Timestamp.fromDate(range.end),
        'reason': reason,
        'status': 'Pending',
        'createdAt': FieldValue.serverTimestamp(),
        'letterImage': imageUrl,
      });
      if (!mounted) return;
      _reason.clear();
      setState(() {
        _range = null;
        _letter = null;
        _error = null;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Leave request submitted.')));
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const LeaveStatusScreen()),
      );
    } catch (e) {
      // Do not remove a letter if a Firestore write might already have committed.
      if (uploaded != null && !writeStarted) {
        try {
          await uploaded.delete();
        } catch (_) {
          /* Existing Storage may be unavailable. */
        }
      }
      if (mounted) {
        setState(
          () => _error = e is StateError
              ? e.message.toString()
              : 'Could not submit the request. Check your connection and request history before retrying.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _step(String n, String title, Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: 28),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _plum,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            n,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              child,
            ],
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd MMM yyyy');
    final range = _range;
    final disabled = _busy || _picking;
    return Theme(
      data: ThemeData.light().copyWith(
        colorScheme: ColorScheme.fromSeed(seedColor: _plum),
      ),
      child: Scaffold(
        backgroundColor: _paper,
        appBar: AppBar(
          backgroundColor: _paper,
          foregroundColor: _ink,
          title: const Text('Leave application'),
          actions: [
            IconButton(
              tooltip: 'My requests',
              onPressed: disabled
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const LeaveStatusScreen(),
                      ),
                    ),
              icon: const Icon(Icons.history),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            const Text(
              'STUDENT SERVICES',
              style: TextStyle(
                color: _plum,
                letterSpacing: 2,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Request time away',
              style: TextStyle(
                fontSize: 32,
                height: 1.1,
                color: _ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Send your leave application to the existing Mentor approval workflow. Leave approval does not mark attendance as Present.',
              style: TextStyle(color: _ink, height: 1.4),
            ),
            const SizedBox(height: 26),
            _step(
              '1',
              'Choose your dates',
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  OutlinedButton.icon(
                    onPressed: disabled ? null : _pickDates,
                    icon: const Icon(Icons.date_range),
                    label: Text(
                      range == null
                          ? 'Select date range'
                          : '${fmt.format(range.start)} - ${fmt.format(range.end)}',
                    ),
                  ),
                  if (range != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        '$_days calendar day(s)',
                        style: const TextStyle(
                          color: _plum,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            _step(
              '2',
              'Reason for leave',
              TextField(
                controller: _reason,
                enabled: !disabled,
                minLines: 4,
                maxLines: 7,
                decoration: const InputDecoration(
                  hintText: 'Enter a brief reason',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            _step(
              '3',
              'Supporting letter (optional)',
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Existing photo upload requires configured Firebase Storage. You can apply without a letter. Avoid sensitive medical information.',
                    style: TextStyle(color: _ink, fontSize: 13),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: disabled
                            ? null
                            : () => _pickLetter(ImageSource.camera),
                        icon: const Icon(Icons.camera_alt_outlined),
                        label: const Text('Camera'),
                      ),
                      OutlinedButton.icon(
                        onPressed: disabled
                            ? null
                            : () => _pickLetter(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Gallery'),
                      ),
                    ],
                  ),
                  if (_letter != null) ...[
                    const SizedBox(height: 8),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.attachment),
                      title: Text(
                        _letter!.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        tooltip: 'Remove letter',
                        onPressed: disabled
                            ? null
                            : () => setState(() => _letter = null),
                        icon: const Icon(Icons.close),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Divider(color: _line),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Color(0xFFA33140)),
                ),
              ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: disabled ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: _plum,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: _busy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Text('Submit application'),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: disabled
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const LeaveStatusScreen(),
                      ),
                    ),
              child: const Text('View my leave history'),
            ),
          ],
        ),
      ),
    );
  }
}
