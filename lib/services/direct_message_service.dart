import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class DirectMessageService {
  static Future<void> send({
    required String otherUid,
    required String text,
    required DocumentReference<Map<String, dynamic>> messageRef,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid == otherUid || text.isEmpty || text.length > 4000) {
      throw StateError('Invalid message or account.');
    }
    final db = FirebaseFirestore.instance;
    const server = GetOptions(source: Source.server);
    final own = (await db.collection('security_profiles').doc(uid).get(server))
        .data();
    final role = own?['role'];
    if (own?['uid'] != uid ||
        (role != 'Student' && role != 'Subject Teacher')) {
      throw StateError('Verified academic account required.');
    }
    final studentUid = role == 'Student' ? uid : otherUid;
    final teacherUid = role == 'Subject Teacher' ? uid : otherUid;
    final studentDocs = await db
        .collection('users')
        .where('uid', isEqualTo: studentUid)
        .limit(2)
        .get(server);
    if (studentDocs.docs.length != 1 ||
        studentDocs.docs.single.data()['role'] != 'Student') {
      throw StateError('Student profile unavailable.');
    }
    final student = studentDocs.docs.single.data();
    final className = role == 'Student'
        ? (own?['className'])
        : student['className'];
    if (className is! String || className.isEmpty) {
      throw StateError('Student class unavailable.');
    }
    final subjects = await db
        .collection('subjects')
        .where('teacherUid', isEqualTo: teacherUid)
        .where('className', isEqualTo: className)
        .get(server);
    final matching =
        subjects.docs
            .where(
              (d) =>
                  d.data()['name'] is String && d.data()['teacher'] is String,
            )
            .toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    if (matching.isEmpty) {
      throw StateError('No current teaching assignment for this student.');
    }
    final subject = matching.first;
    final ids = [studentUid, teacherUid]..sort();
    final room = db.collection('direct_chats').doc(ids.join('_'));
    if (messageRef.parent.parent?.path != room.path ||
        FirebaseAuth.instance.currentUser?.uid != uid) {
      throw StateError('Conversation or account changed.');
    }
    final batch = db.batch();
    batch.set(room, {
      'studentId': studentUid,
      'teacherId': teacherUid,
      'studentName': student['name']?.toString() ?? 'Student',
      'teacherName': subject.data()['teacher'],
      'className': className,
      'subjectId': subject.id,
      'subjectName': subject.data()['name'],
      'lastMessage': text,
      'lastMessageTime': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    batch.set(messageRef, {
      'senderId': uid,
      'receiverId': otherUid,
      'message': text,
      'timestamp': FieldValue.serverTimestamp(),
      'status': 'sent',
      'seen': false,
      'seenAt': null,
    });
    await batch.commit();
  }
}
