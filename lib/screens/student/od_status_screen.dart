import 'package:material_ui/material_ui.dart';

import '../../models/od_request_model.dart';
import '../../services/od_service.dart';

class ODStatusScreen extends StatefulWidget {
  const ODStatusScreen({super.key});

  @override
  State<ODStatusScreen> createState() => _ODStatusScreenState();
}

class _ODStatusScreenState extends State<ODStatusScreen> {
  final service = ODService();

  late final Stream<List<ODRequest>> requests;

  @override
  void initState() {
    super.initState();
    requests = service.watchMyRequests();
  }

  Color statusColor(String status) {
    if (status == 'Approved') return Colors.green;
    if (status == 'Rejected') return Colors.red;
    return Colors.orange;
  }

  Widget approval(String title, String status) {
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        status == 'Approved'
            ? Icons.check_circle
            : status == 'Rejected'
            ? Icons.cancel
            : Icons.schedule,
        color: statusColor(status),
      ),
      title: Text(title),
      trailing: Text(
        status,
        style: TextStyle(
          color: statusColor(status),
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FC),
      appBar: AppBar(
        title: const Text('My OD Requests'),
        backgroundColor: const Color(0xFF0B1F4D),
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<List<ODRequest>>(
        stream: requests,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Unable to load OD requests.'));
          }

          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final items = snapshot.data!;

          if (items.isEmpty) {
            return const Center(child: Text('No OD applications submitted.'));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];

              return Card(
                margin: const EdgeInsets.only(bottom: 16),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.date,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text('Academic hours: ${item.periods.join(", ")}'),
                      const SizedBox(height: 8),
                      Text(item.reason),
                      const Divider(),
                      approval('Mentor', item.mentorStatus),
                      approval('Associate Dean', item.deanStatus),
                      const Divider(),
                      Text(
                        item.status,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      if (item.fullyApproved)
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(
                            'OD approved. Attendance correction '
                            'must be performed separately by the Mentor.',
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
