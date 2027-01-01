import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'dean_access.dart';

class DeanProfileScreen extends StatelessWidget {
  const DeanProfileScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('My profile'),
      backgroundColor: const Color(0xFF164D4B),
      foregroundColor: Colors.white,
    ),
    body: const DeanAccess(child: _Profile()),
  );
}

class _Profile extends StatefulWidget {
  const _Profile();
  @override
  State<_Profile> createState() => _ProfileState();
}

class _ProfileState extends State<_Profile> {
  late Future<Map<String, dynamic>> profile = load();
  Future<Map<String, dynamic>> load() async {
    final uid = await requireDean();
    final d =
        (await FirebaseFirestore.instance
                .collection('users')
                .doc(uid)
                .get(const GetOptions(source: Source.server)))
            .data();
    if (d == null || FirebaseAuth.instance.currentUser?.uid != uid) {
      throw StateError('Profile unavailable.');
    }
    return d;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: profile,
    builder: (context, s) {
      if (s.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (s.hasError || !s.hasData) {
        return Center(
          child: TextButton(
            onPressed: () => setState(() {
              profile = load();
            }),
            child: const Text('Profile unavailable - retry'),
          ),
        );
      }
      final d = s.data!;
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const CircleAvatar(radius: 32, child: Icon(Icons.person, size: 34)),
          const SizedBox(height: 12),
          Text(
            deanText(d['name']),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const ListTile(
            title: Text('Verified role'),
            subtitle: Text('Associate Dean'),
          ),
          for (final entry in {
            'Email': 'email',
            'Employee ID': 'employeeId',
            'Department': 'department',
            'Phone': 'phone',
          }.entries)
            ListTile(
              title: Text(entry.key),
              subtitle: Text(
                deanText(d[entry.value]).isEmpty
                    ? 'Not recorded'
                    : deanText(d[entry.value]),
              ),
            ),
        ],
      );
    },
  );
}
