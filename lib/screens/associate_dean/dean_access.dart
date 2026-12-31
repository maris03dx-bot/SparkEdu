import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

String deanText(Object? value) => value?.toString().trim() ?? '';
String deanDate(Object? value) {
  if (value is! Timestamp) {
    return 'Not recorded';
  }
  final d = value.toDate().toUtc().add(const Duration(minutes: 330));
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

Future<String> requireDean() async {
  final uid = FirebaseAuth.instance.currentUser?.uid;
  if (uid == null) {
    throw StateError('Sign in again.');
  }
  final p =
      (await FirebaseFirestore.instance
              .collection('security_profiles')
              .doc(uid)
              .get(const GetOptions(source: Source.server)))
          .data();
  if (p?['uid'] != uid ||
      p?['role'] != 'Associate Dean' ||
      FirebaseAuth.instance.currentUser?.uid != uid) {
    throw StateError('Verified Associate Dean required.');
  }
  return uid;
}

// UI access guard; server rules remain the security boundary.
class DeanAccess extends StatefulWidget {
  final Widget child;
  const DeanAccess({super.key, required this.child});
  @override
  State<DeanAccess> createState() => _DeanAccessState();
}

class _DeanAccessState extends State<DeanAccess> {
  late final auth = FirebaseAuth.instance.authStateChanges();
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: auth,
    builder: (context, s) {
      if (s.hasError) {
        return const Center(child: Text('Account unavailable.'));
      }
      if (s.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      final uid = s.data?.uid;
      if (uid == null) {
        return const Center(child: Text('Sign in again.'));
      }
      return _DeanProfileGate(
        key: ValueKey(uid),
        uid: uid,
        child: widget.child,
      );
    },
  );
}

class _DeanProfileGate extends StatefulWidget {
  final String uid;
  final Widget child;
  const _DeanProfileGate({super.key, required this.uid, required this.child});
  @override
  State<_DeanProfileGate> createState() => _DeanProfileGateState();
}

class _DeanProfileGateState extends State<_DeanProfileGate> {
  late final profile = FirebaseFirestore.instance
      .collection('security_profiles')
      .doc(widget.uid)
      .snapshots(includeMetadataChanges: true);
  @override
  Widget build(BuildContext context) =>
      StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: profile,
        builder: (context, s) {
          if (s.hasError) {
            return const Center(child: Text('Authorization unavailable.'));
          }
          if (!s.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (s.data!.metadata.isFromCache ||
              s.data!.metadata.hasPendingWrites) {
            return const Center(child: Text('Connect to verify your role.'));
          }
          final p = s.data!.data();
          if (p?['uid'] != widget.uid ||
              p?['role'] != 'Associate Dean' ||
              FirebaseAuth.instance.currentUser?.uid != widget.uid) {
            return const Center(
              child: Text('Associate Dean authorization required.'),
            );
          }
          return widget.child;
        },
      );
}
