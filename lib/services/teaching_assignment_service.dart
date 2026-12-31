import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class TeachingAssignment {
  final String className, subjectId, subjectName, department, year, section;
  const TeachingAssignment(
    this.className,
    this.subjectId,
    this.subjectName,
    this.department,
    this.year,
    this.section,
  );
}

class TeachingAssignmentService {
  static Future<List<TeachingAssignment>> load(String uid) async {
    final db = FirebaseFirestore.instance;
    const server = GetOptions(source: Source.server);
    final profile =
        (await db.collection('security_profiles').doc(uid).get(server)).data();
    if (FirebaseAuth.instance.currentUser?.uid != uid ||
        profile?['uid'] != uid ||
        profile?['role'] != 'Subject Teacher') {
      throw StateError('Verified teacher required.');
    }
    final docs = await db
        .collection('subjects')
        .where('teacherUid', isEqualTo: uid)
        .get(server);
    final classes = <String, Map<String, dynamic>?>{};
    final result = <TeachingAssignment>[];
    for (final doc in docs.docs) {
      final d = doc.data();
      final id = d['className'];
      final name = d['name'];
      if (id is! String || id.isEmpty || name is! String || name.isEmpty) {
        continue;
      }
      if (!classes.containsKey(id)) {
        classes[id] = (await db.collection('classes').doc(id).get(server))
            .data();
      }
      final c = classes[id];
      if (c == null ||
          c['className'] != id ||
          c['department'] is! String ||
          c['year'] is! String ||
          c['section'] is! String ||
          c['department'] != d['department'] ||
          c['year'] != d['year'] ||
          c['section'] != d['section']) {
        continue;
      }
      result.add(
        TeachingAssignment(
          id,
          doc.id,
          name,
          c['department'] as String,
          c['year'] as String,
          c['section'] as String,
        ),
      );
    }
    if (FirebaseAuth.instance.currentUser?.uid != uid) {
      throw StateError('Account changed.');
    }
    result.sort(
      (a, b) => '${a.className} ${a.subjectName}'.compareTo(
        '${b.className} ${b.subjectName}',
      ),
    );
    return result;
  }
}
