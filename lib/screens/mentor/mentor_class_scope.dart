import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

String mentorText(Object? value) => value?.toString().trim() ?? '';

// UI scope only. Firestore rules remain the authority for writes and reads.
class MentorClassScope extends StatefulWidget {
  final Widget Function(BuildContext context, String classId) builder;
  final String? fixedClass;
  const MentorClassScope({super.key, required this.builder, this.fixedClass});
  @override
  State<MentorClassScope> createState() => _MentorClassScopeState();
}

class _MentorClassScopeState extends State<MentorClassScope> {
  late final Stream<User?> auth = FirebaseAuth.instance.authStateChanges();
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: auth,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Center(child: Text('Account unavailable.'));
      }
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      final uid = snapshot.data?.uid;
      if (uid == null) {
        return const Center(child: Text('Sign in again.'));
      }
      return _OwnedClasses(
        key: ValueKey(uid),
        uid: uid,
        fixedClass: widget.fixedClass,
        builder: widget.builder,
      );
    },
  );
}

class _OwnedClasses extends StatefulWidget {
  final String uid;
  final String? fixedClass;
  final Widget Function(BuildContext context, String classId) builder;
  const _OwnedClasses({
    super.key,
    required this.uid,
    required this.fixedClass,
    required this.builder,
  });
  @override
  State<_OwnedClasses> createState() => _OwnedClassesState();
}

class _OwnedClassesState extends State<_OwnedClasses> {
  final db = FirebaseFirestore.instance;
  late final profile = db
      .collection('security_profiles')
      .doc(widget.uid)
      .snapshots(includeMetadataChanges: true);
  late final classes = db
      .collection('classes')
      .where('mentorUid', isEqualTo: widget.uid)
      .snapshots(includeMetadataChanges: true);
  String? selected;
  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
    stream: profile,
    builder: (context, p) {
      if (p.hasError) {
        return const Center(child: Text('Authorization unavailable.'));
      }
      if (!p.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      if (p.data!.metadata.isFromCache || p.data!.metadata.hasPendingWrites) {
        return const Center(child: Text('Connect to verify your account.'));
      }
      final d = p.data!.data();
      if (d?['uid'] != widget.uid ||
          d?['role'] != 'Mentor' ||
          FirebaseAuth.instance.currentUser?.uid != widget.uid) {
        return const Center(child: Text('Mentor authorization required.'));
      }
      return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: classes,
        builder: (context, c) {
          if (c.hasError) {
            return const Center(child: Text('Assigned classes unavailable.'));
          }
          if (!c.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (c.data!.metadata.isFromCache ||
              c.data!.metadata.hasPendingWrites) {
            return const Center(
              child: Text('Connect to verify class ownership.'),
            );
          }
          final ids =
              c.data!.docs
                  .where(
                    (x) =>
                        x.data()['className'] == x.id &&
                        x.data()['mentorUid'] == widget.uid,
                  )
                  .map((x) => x.id)
                  .toList()
                ..sort();
          if (ids.isEmpty) {
            return const Center(child: Text('No classes assigned.'));
          }
          final fixed = widget.fixedClass;
          if (fixed != null && !ids.contains(fixed)) {
            return const Center(
              child: Text('Student class is no longer assigned to you.'),
            );
          }
          final active =
              fixed ?? (ids.contains(selected) ? selected! : ids.first);
          return Column(
            children: [
              if (fixed == null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Row(
                    children: [
                      const Text('Class'),
                      const SizedBox(width: 16),
                      Expanded(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          value: active,
                          items: [
                            for (final id in ids)
                              DropdownMenuItem(value: id, child: Text(id)),
                          ],
                          onChanged: (value) =>
                              setState(() => selected = value),
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: KeyedSubtree(
                  key: ValueKey(active),
                  child: widget.builder(context, active),
                ),
              ),
            ],
          );
        },
      );
    },
  );
}

// These collections still use legacy server permissions. Check scope and state
// atomically in the client, without claiming that this replaces rule hardening.
Future<void> mentorDecideRequest({
  required String collection,
  required String documentId,
  required String classId,
  required String decision,
}) async {
  if (!['leave_requests', 'event_requests'].contains(collection) ||
      !['Approved', 'Rejected'].contains(decision)) {
    throw StateError('Unsupported decision.');
  }
  final uid = FirebaseAuth.instance.currentUser?.uid;
  if (uid == null || classId.isEmpty) {
    throw StateError('Sign in again.');
  }
  final db = FirebaseFirestore.instance;
  final ref = db.collection(collection).doc(documentId);
  await db.runTransaction((tx) async {
    final p = (await tx.get(
      db.collection('security_profiles').doc(uid),
    )).data();
    final c = (await tx.get(db.collection('classes').doc(classId))).data();
    final r = (await tx.get(ref)).data();
    if (FirebaseAuth.instance.currentUser?.uid != uid ||
        p?['uid'] != uid ||
        p?['role'] != 'Mentor' ||
        c?['mentorUid'] != uid ||
        c?['className'] != classId ||
        r == null ||
        r['className'] != classId) {
      throw StateError('Class or request authorization changed.');
    }
    final studentUid = mentorText(r['studentUid']);
    if (studentUid.isEmpty) {
      throw StateError('Legacy request requires administrator review.');
    }
    final student = (await tx.get(
      db.collection('users').doc(studentUid),
    )).data();
    if (student?['uid'] != studentUid ||
        student?['role'] != 'Student' ||
        student?['className'] != classId) {
      throw StateError('Student class changed or profile unavailable.');
    }
    if (collection == 'leave_requests') {
      if (r['status'] != 'Pending') {
        throw StateError('Leave request already reviewed.');
      }
      tx.update(ref, {
        'status': decision,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } else {
      if (r['mentorStatus'] != 'Pending' ||
          r['deanStatus'] != 'Pending' ||
          r['status'] != 'Pending Mentor Approval') {
        throw StateError('Event request already reviewed.');
      }
      tx.update(ref, {
        'mentorStatus': decision,
        'status': decision == 'Approved'
            ? 'Pending Dean Approval'
            : 'Rejected by Mentor',
        'mentorReviewedAt': FieldValue.serverTimestamp(),
      });
    }
  });
}
