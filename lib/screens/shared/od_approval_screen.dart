import '../../services/od_attendance_service.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/od_request_model.dart';
import '../../services/od_approval_service.dart';

class ODApprovalScreen extends StatefulWidget {
  const ODApprovalScreen({super.key});

  @override
  State<ODApprovalScreen> createState() => _ODApprovalScreenState();
}

class _ODApprovalScreenState extends State<ODApprovalScreen> {
  static const primary = Color(0xFF0B1F4D);

  final service = ODApprovalService();

  late final Future<String> roleFuture;
  late final Stream<List<ODRequest>> requests;

  bool busy = false;
  bool pendingOnly = true;

  @override
  void initState() {
    super.initState();

    roleFuture = service.trustedRole();
    requests = service.watchRequests();
  }

  void message(String text) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<bool> confirm(String title, String content) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
            content: Text(content),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Confirm'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> decide(ODRequest item, bool approve) async {
    if (busy) return;

    final action = approve ? 'Approve' : 'Reject';

    final confirmed = await confirm(
      '$action OD',
      '$action the OD request of ${item.studentName} '
          'for ${item.date}?',
    );

    if (!confirmed || !mounted || busy) return;

    setState(() => busy = true);

    try {
      await service.decide(requestId: item.id, approve: approve);

      message(approve ? 'OD approved.' : 'OD rejected.');
    } catch (e) {
      message(
        e is StateError ? e.message.toString() : 'Unable to update OD request.',
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> approveGroup(String className, String date, int count) async {
    if (busy) return;

    final confirmed = await confirm(
      'Approve class OD requests',
      'Approve eligible Mentor-approved OD requests for '
          '$className on $date?\n\n'
          '$count requests currently displayed.\n\n'
          'Attendance will not change automatically.',
    );

    if (!confirmed || !mounted || busy) return;

    setState(() => busy = true);

    try {
      final result = await service.approveClass(
        className: className,
        date: date,
      );

      message(
        'Approved: ${result["approved"]}. '
        'Failed or changed: ${result["failed"]}.',
      );
    } catch (e) {
      message('Bulk approval interrupted. Refresh and check statuses.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> correctODAttendance(ODRequest item) async {
    if (busy || !item.fullyApproved) return;

    final confirmed = await confirm(
      'Correct OD attendance',
      'Change eligible Absent records to Present for '
          '${item.studentName} on ${item.date}?\n\n'
          'Approved hours: ${item.periods.join(", ")}.\n\n'
          'Existing Present, Late and Leave records '
          'will not be modified.',
    );

    if (!confirmed || !mounted || busy) return;

    setState(() => busy = true);

    try {
      final result = await ODAttendanceService().correctAttendance(item.id);

      message(
        'Corrected: ${result["corrected"]} | '
        'Skipped: ${result["skipped"]} | '
        'Missing hours: ${result["missingHours"]} | '
        'Failed: ${result["failed"]}',
      );
    } catch (e) {
      message(
        e is StateError
            ? e.message.toString()
            : 'Attendance correction failed.',
      );
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  bool eligible(ODRequest item, String role) {
    return role == 'Mentor'
        ? item.mentorStatus == 'Pending' && item.deanStatus == 'Pending'
        : item.mentorStatus == 'Approved' && item.deanStatus == 'Pending';
  }

  Widget requestCard(ODRequest item, String role) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              item.studentName,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Text('${item.registerNo} | ${item.className}'),
            const SizedBox(height: 8),
            Text('OD date: ${item.date}'),
            Text('Academic hours: ${item.periods.join(", ")}'),
            const SizedBox(height: 8),
            Text(item.reason),
            const Divider(),
            Text('Mentor: ${item.mentorStatus}'),
            Text('Associate Dean: ${item.deanStatus}'),
            const SizedBox(height: 8),
            Text(
              item.status,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            if (role == 'Mentor' && item.fullyApproved) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.teal,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: busy ? null : () => correctODAttendance(item),
                  icon: const Icon(Icons.fact_check),
                  label: const Text('Correct OD Attendance'),
                ),
              ),
            ],
            if (eligible(item, role)) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: busy ? null : () => decide(item, false),
                      child: const Text('Reject'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: busy ? null : () => decide(item, true),
                      child: const Text('Approve'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FC),
      appBar: AppBar(
        title: const Text('OD Approvals'),
        backgroundColor: primary,
        foregroundColor: Colors.white,
      ),
      body: FutureBuilder<String>(
        future: roleFuture,
        builder: (context, roleSnapshot) {
          if (roleSnapshot.hasError) {
            return const Center(child: Text('OD approval access unavailable.'));
          }

          if (!roleSnapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final role = roleSnapshot.data!;

          return StreamBuilder<List<ODRequest>>(
            stream: requests,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Center(child: Text('Unable to load OD requests.'));
              }

              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final all = snapshot.data!;

              final visible = pendingOnly
                  ? all.where((item) => eligible(item, role)).toList()
                  : all;

              final groups = <String, List<ODRequest>>{};

              for (final item in visible) {
                final key = '${item.className}|${item.date}';
                groups.putIfAbsent(key, () => []).add(item);
              }

              return Column(
                children: [
                  if (busy) const LinearProgressIndicator(),
                  SwitchListTile(
                    title: Text(role),
                    subtitle: const Text('Show pending requests only'),
                    value: pendingOnly,
                    onChanged: busy
                        ? null
                        : (value) {
                            setState(() => pendingOnly = value);
                          },
                  ),
                  Expanded(
                    child: visible.isEmpty
                        ? const Center(
                            child: Text('No OD requests to display.'),
                          )
                        : ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              for (final group in groups.values) ...[
                                Text(
                                  '${group.first.className} - '
                                  '${group.first.date}',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                if (role == 'Associate Dean' &&
                                    group.any((i) => eligible(i, role)))
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                    ),
                                    child: ElevatedButton.icon(
                                      onPressed: busy
                                          ? null
                                          : () => approveGroup(
                                              group.first.className,
                                              group.first.date,
                                              group
                                                  .where(
                                                    (i) => eligible(i, role),
                                                  )
                                                  .length,
                                            ),
                                      icon: const Icon(Icons.groups),
                                      label: const Text(
                                        'Approve Eligible Class Requests',
                                      ),
                                    ),
                                  ),
                                ...group.map((item) => requestCard(item, role)),
                                const SizedBox(height: 20),
                              ],
                            ],
                          ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
