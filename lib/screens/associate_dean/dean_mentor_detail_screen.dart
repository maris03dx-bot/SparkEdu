import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';

class DeanMentorDetailScreen extends StatelessWidget {
  final Map<String, dynamic> mentorData;

  const DeanMentorDetailScreen({super.key, required this.mentorData});

  Widget detailTile(IconData icon, String title, String value) {
    return Card(
      elevation: 3,
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Colors.purple.shade100,
          child: Icon(icon, color: Colors.purple),
        ),
        title: Text(title),
        subtitle: Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Mentor Profile"),
        centerTitle: true,
        backgroundColor: Colors.purple,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const CircleAvatar(
              radius: 55,
              backgroundColor: Colors.purple,
              child: Icon(Icons.groups, color: Colors.white, size: 60),
            ),

            const SizedBox(height: 20),

            Text(
              mentorData["name"] ?? "No Name",
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 25),

            detailTile(Icons.email, "Email", mentorData["email"] ?? "N/A"),

            detailTile(
              Icons.school,
              "Department",
              mentorData["department"] ?? "N/A",
            ),

            detailTile(Icons.people, "Role", mentorData["role"] ?? "Mentor"),
            const SizedBox(height: 16),
            const Text(
              'Assigned classes',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
            if ((mentorData['uid'] ?? '').toString().trim().isEmpty)
              const Text('Profile ID unavailable.')
            else
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection('classes')
                    .where('mentorUid', isEqualTo: mentorData['uid'])
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const Text('Assignments unavailable.');
                  }
                  if (!snapshot.hasData) {
                    return const CircularProgressIndicator();
                  }
                  final docs = snapshot.data!.docs;
                  if (docs.isEmpty) {
                    return const Text('No recorded assignments.');
                  }
                  return Column(
                    children: [
                      for (final doc in docs)
                        ListTile(
                          title: Text(
                            (doc.data()['className'] ?? doc.id).toString(),
                          ),
                          subtitle: Text(
                            (doc.data()['department'] ?? '').toString(),
                          ),
                        ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
