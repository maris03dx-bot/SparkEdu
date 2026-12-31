import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'mentor_class_scope.dart';
import 'mentor_subjects_screen.dart';

class MentorTeachingPortfolio extends StatelessWidget {
  const MentorTeachingPortfolio({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF0F5F2),
    appBar: AppBar(
      title: const Text('Teaching assignments'),
      backgroundColor: const Color(0xFF315E57),
      foregroundColor: Colors.white,
      actions: [
        IconButton(
          tooltip: 'Manage subjects',
          icon: const Icon(Icons.edit),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const MentorSubjectsScreen(),
            ),
          ),
        ),
      ],
    ),
    body: MentorClassScope(
      builder: (context, classId) =>
          _TeachingClass(key: ValueKey(classId), classId: classId),
    ),
  );
}

class _TeachingClass extends StatefulWidget {
  final String classId;
  const _TeachingClass({super.key, required this.classId});
  @override
  State<_TeachingClass> createState() => _TeachingClassState();
}

class _TeachingClassState extends State<_TeachingClass> {
  late final subjects = FirebaseFirestore.instance
      .collection('subjects')
      .where('className', isEqualTo: widget.classId)
      .snapshots();
  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: subjects,
    builder: (context, s) {
      if (s.hasError) {
        return const Center(child: Text('Teaching assignments unavailable.'));
      }
      if (!s.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final groups = <String, List<Map<String, dynamic>>>{};
      for (final doc in s.data!.docs) {
        final d = doc.data();
        groups.putIfAbsent(mentorText(d['teacherUid']), () => []).add(d);
      }
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            '${groups.keys.where((uid) => uid.isNotEmpty).length} assigned teacher IDs · ${s.data!.docs.length} subjects',
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          if (groups.isEmpty)
            const Text(
              'No assigned subjects. Use Manage subjects to add them.',
            ),
          for (final entry in groups.entries)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.key.isEmpty
                          ? 'Assignment needs review'
                          : mentorText(entry.value.first['teacher']),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Divider(),
                    for (final d in entry.value)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.menu_book),
                        title: Text(mentorText(d['name'])),
                        subtitle: Text(mentorText(d['code'])),
                      ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}
