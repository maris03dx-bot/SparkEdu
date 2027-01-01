import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'dean_access.dart';

const teacherDeanApprovalEnabled = bool.fromEnvironment(
  'SPARKEDU_TEACHER_DEAN_APPROVAL_ENABLED',
);

class DeanTeacherRequestsScreen extends StatelessWidget {
  const DeanTeacherRequestsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Teacher deactivation requests'),
      backgroundColor: const Color(0xFF164D4B),
      foregroundColor: Colors.white,
    ),
    body: teacherDeanApprovalEnabled
        ? const DeanAccess(child: _RequestsDesk())
        : const Center(child: Text('Approval is not enabled in this build.')),
  );
}

class _RequestsDesk extends StatefulWidget {
  const _RequestsDesk();

  @override
  State<_RequestsDesk> createState() => _RequestsDeskState();
}

class _RequestsDeskState extends State<_RequestsDesk> {
  final _db = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;
  final _busy = <String>{};
  final _names = <String, Future<DocumentSnapshot<Map<String, dynamic>>>>{};
  bool _history = false;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _requests = _stream(false);

  Stream<QuerySnapshot<Map<String, dynamic>>> _stream(bool history) => _db
      .collection('teacher_deactivation_requests')
      .where(
        'status',
        whereIn: history
            ? ['Rejected', 'Deactivated']
            : ['Pending', 'Revocation pending'],
      )
      .limit(100)
      .snapshots(includeMetadataChanges: true);

  Future<DocumentSnapshot<Map<String, dynamic>>> _teacher(String uid) =>
      _names.putIfAbsent(
        uid,
        () => _db
            .collection('users')
            .doc(uid)
            .get(const GetOptions(source: Source.server)),
      );

  Future<Map<String, dynamic>> _call(
    String actor,
    String teacherUid,
    String employee,
    int createdAt,
    String action,
  ) async {
    if (await requireDean() != actor || _auth.currentUser?.uid != actor) {
      throw StateError('Account changed. Sign in again.');
    }
    final user = _auth.currentUser;
    final token = await user?.getIdToken();
    final appToken = await FirebaseAppCheck.instance.getToken();
    if (token == null ||
        token.isEmpty ||
        appToken == null ||
        appToken.isEmpty ||
        _auth.currentUser?.uid != actor) {
      throw StateError('Verified account and App Check required.');
    }
    final response = await http
        .post(
          Uri.parse(
            'https://sparkedu-academic-auth.netlify.app/api/teacher-deactivation',
          ),
          headers: {
            'Authorization': 'Bearer $token',
            'X-Firebase-AppCheck': appToken,
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'teacherUid': teacherUid,
            'employeeId': employee,
            'requestCreatedAt': createdAt,
            'action': action,
          }),
        )
        .timeout(const Duration(seconds: 40));
    if (_auth.currentUser?.uid != actor) {
      throw StateError('Account changed. Reopen the requests screen.');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw StateError(
        'Approval service unavailable. Refresh before retrying.',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw StateError('Unexpected server response. Refresh before retrying.');
    }
    if (response.statusCode != 200) {
      final message = decoded['error'];
      throw StateError(
        message is String && message.length <= 3000
            ? message
            : 'Request could not be confirmed. Refresh before retrying.',
      );
    }
    return decoded;
  }

  void _notice(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _review(
    QueryDocumentSnapshot<Map<String, dynamic>> request,
  ) async {
    final uid = request.id;
    if (_busy.contains(uid)) {
      return;
    }
    setState(() => _busy.add(uid));
    final actor = _auth.currentUser?.uid;
    try {
      if (actor == null || await requireDean() != actor) {
        throw StateError('Verified Associate Dean required.');
      }
      final fresh = await request.reference.get(
        const GetOptions(source: Source.server),
      );
      final profile = await _db
          .collection('users')
          .doc(uid)
          .get(const GetOptions(source: Source.server));
      final data = fresh.data();
      final teacher = profile.data();
      final created = data?['createdAt'];
      final employee = deanText(teacher?['employeeId']);
      if (data == null ||
          data['teacherUid'] != uid ||
          teacher?['uid'] != uid ||
          employee.isEmpty ||
          created is! Timestamp ||
          !['Pending', 'Revocation pending'].contains(data['status'])) {
        throw StateError('Request is no longer available for review.');
      }
      final result = await _call(
        actor,
        uid,
        employee,
        created.millisecondsSinceEpoch,
        'review',
      );
      if (!mounted || _auth.currentUser?.uid != actor) {
        return;
      }
      final status = deanText(result['status']);
      final blockers = result['blockers'];
      if (result['teacherUid'] != uid ||
          result['employeeId'] != employee ||
          blockers is! List ||
          blockers.any((item) => item is! String) ||
          !['Pending', 'Revocation pending'].contains(status)) {
        throw StateError('Request changed. Refresh before deciding.');
      }
      final choice = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(
            status == 'Revocation pending'
                ? 'Resume account revocation'
                : 'Review Teacher deactivation',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${deanText(result['name'])} · $employee'),
                Text('Reason: ${deanText(result['reason'])}'),
                const SizedBox(height: 12),
                Text('Status: $status'),
                const SizedBox(height: 8),
                if (blockers.isNotEmpty) ...[
                  const Text('Resolve these dependencies before approving:'),
                  for (final item in blockers) Text('• $item'),
                ] else
                  const Text(
                    'No blockers found in the checked academic collections.',
                  ),
                const SizedBox(height: 12),
                const Text(
                  'Approval disables this Teacher account across the college. Academic documents are retained. This is not subject-only removal.',
                ),
                if (status == 'Pending')
                  const Text(
                    'Rejecting keeps the account active. This request cannot be resubmitted from the app after rejection.',
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Close'),
            ),
            if (status == 'Pending')
              TextButton(
                onPressed: () => Navigator.pop(c, 'reject'),
                child: const Text('Reject'),
              ),
            if (blockers.isEmpty)
              FilledButton(
                onPressed: () => Navigator.pop(c, 'approve'),
                child: Text(
                  status == 'Revocation pending' ? 'Resume' : 'Approve',
                ),
              ),
          ],
        ),
      );
      if (!mounted || _auth.currentUser?.uid != actor || choice == null) {
        return;
      }
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(
            choice == 'reject'
                ? 'Reject $employee?'
                : 'Confirm deactivation of $employee?',
          ),
          content: Text(
            choice == 'reject'
                ? 'The Teacher account will remain active.'
                : 'The secure backend will recheck all dependencies before disabling this account. Continue only if you authorize this college-wide action.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Confirm'),
            ),
          ],
        ),
      );
      if (!mounted || _auth.currentUser?.uid != actor || confirmed != true) {
        return;
      }
      final decision = await _call(
        actor,
        uid,
        employee,
        created.millisecondsSinceEpoch,
        choice,
      );
      final expected = choice == 'reject' ? 'Rejected' : 'Deactivated';
      if (decision['status'] != expected) {
        throw StateError(
          'Decision could not be confirmed. Refresh the request.',
        );
      }
      if (_auth.currentUser?.uid == actor) {
        _notice('Request: $expected.');
      }
    } on StateError catch (e) {
      if (_auth.currentUser?.uid == actor) {
        _notice(e.message.toString());
      }
    } catch (_) {
      if (_auth.currentUser?.uid == actor) {
        _notice(
          'Operation could not be confirmed. Refresh request status before retrying.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy.remove(uid));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Open requests'),
              selected: !_history,
              onSelected: (_) => setState(() {
                _history = false;
                _requests = _stream(false);
              }),
            ),
            ChoiceChip(
              label: const Text('History'),
              selected: _history,
              onSelected: (_) => setState(() {
                _history = true;
                _requests = _stream(true);
              }),
            ),
          ],
        ),
      ),
      Expanded(
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _requests,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(
                child: Text(
                  'Requests unavailable. Check access and connection.',
                ),
              );
            }
            final result = snapshot.data;
            if (result == null ||
                result.metadata.isFromCache ||
                result.metadata.hasPendingWrites) {
              return const Center(
                child: Text('Connecting to verify current requests.'),
              );
            }
            final docs = result.docs.toList()
              ..sort((a, b) {
                final x = a.data()['createdAt'];
                final y = b.data()['createdAt'];
                return (y is Timestamp ? y.millisecondsSinceEpoch : 0)
                    .compareTo(x is Timestamp ? x.millisecondsSinceEpoch : 0);
              });
            if (docs.isEmpty) {
              return const Center(child: Text('No requests in this view.'));
            }
            return ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: docs.length,
              itemBuilder: (context, i) {
                final doc = docs[i];
                final data = doc.data();
                final status = deanText(data['status']);
                final busy = _busy.contains(doc.id);
                return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                  future: _teacher(doc.id),
                  builder: (context, teacher) {
                    final info = teacher.data?.data();
                    final name = deanText(info?['name']);
                    final employee = deanText(info?['employeeId']);
                    return Card(
                      child: ListTile(
                        title: Text(
                          name.isEmpty
                              ? 'Teacher profile'
                              : '$name · $employee',
                        ),
                        subtitle: Text(
                          '$status\n${deanText(data['reason'])}\n${deanDate(data['createdAt'])}',
                        ),
                        isThreeLine: true,
                        trailing: busy
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : (!_history &&
                                  [
                                    'Pending',
                                    'Revocation pending',
                                  ].contains(status))
                            ? TextButton(
                                onPressed: () => _review(doc),
                                child: const Text('Review'),
                              )
                            : null,
                      ),
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    ],
  );
}
