import 'package:material_ui/material_ui.dart';

import '../../models/timetable_model.dart';
import '../../services/od_service.dart';
import '../../services/timetable_service.dart';

class ODRequestScreen extends StatefulWidget {
  const ODRequestScreen({super.key});

  @override
  State<ODRequestScreen> createState() => _ODRequestScreenState();
}

class _ODRequestScreenState extends State<ODRequestScreen> {
  static const primary = Color(0xFF0B1F4D);

  final service = ODService();
  final reason = TextEditingController();
  final selected = <int>{};

  DateTime date = DateTime.now();
  Map<String, dynamic>? profile;
  ClassTimetable? timetable;

  bool loading = true;
  bool submitting = false;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
      selected.clear();
    });

    try {
      final data = await service.getStudentProfile();

      final schedule = await TimetableService().getTimetable(
        data['className'] as String,
      );

      if (schedule == null) {
        throw StateError('Class timetable is not published.');
      }

      if (!mounted) return;

      setState(() {
        profile = data;
        timetable = schedule;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        error = e is StateError
            ? e.message.toString()
            : 'Unable to load OD information.';
        loading = false;
      });
    }
  }

  List<TimetablePeriod> get periods {
    final result =
        timetable?.periods.where((p) => p.weekday == date.weekday).toList() ??
        <TimetablePeriod>[];

    result.sort((a, b) => a.startMinute.compareTo(b.startMinute));

    return result;
  }

  String timeLabel(int minute) {
    final hour = (minute ~/ 60).toString().padLeft(2, '0');
    final min = (minute % 60).toString().padLeft(2, '0');

    return '$hour:$min';
  }

  Future<void> chooseDate() async {
    final now = DateTime.now();

    final picked = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 1, 12, 31),
    );

    if (picked == null || !mounted) return;

    setState(() {
      date = picked;
      selected.clear();
    });
  }

  Future<void> submit() async {
    if (submitting) return;

    setState(() => submitting = true);

    try {
      await service.submitRequest(
        date: date,
        periods: selected.toList(),
        reason: reason.text,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('OD request submitted successfully.'),
          backgroundColor: Colors.green,
        ),
      );

      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is StateError
                ? e.message.toString()
                : 'Unable to submit OD request.',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheduled = periods;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FC),
      appBar: AppBar(
        title: const Text('Apply for OD'),
        backgroundColor: primary,
        foregroundColor: Colors.white,
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(error!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    ElevatedButton(onPressed: load, child: const Text('Retry')),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'On Duty Application',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: primary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(profile?['name']?.toString() ?? ''),
                        Text(profile?['registerNo']?.toString() ?? ''),
                        Text(profile?['className']?.toString() ?? ''),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.calendar_month),
                    title: const Text('OD date'),
                    subtitle: Text(service.dateKey(date)),
                    trailing: const Icon(Icons.edit_calendar),
                    onTap: submitting ? null : chooseDate,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Select academic hours',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                if (scheduled.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No academic hours scheduled for this date.'),
                  ),
                if (scheduled.isNotEmpty)
                  CheckboxListTile(
                    title: const Text('Entire working day'),
                    value: selected.length == scheduled.length,
                    onChanged: submitting
                        ? null
                        : (value) {
                            setState(() {
                              selected.clear();

                              if (value == true) {
                                selected.addAll(
                                  scheduled.map((p) => p.periodNumber),
                                );
                              }
                            });
                          },
                  ),
                ...scheduled.map(
                  (period) => Card(
                    child: CheckboxListTile(
                      value: selected.contains(period.periodNumber),
                      title: Text(
                        'Hour ${period.periodNumber}: '
                        '${period.subjectName}',
                      ),
                      subtitle: Text(
                        '${timeLabel(period.startMinute)} - '
                        '${timeLabel(period.endMinute)}',
                      ),
                      onChanged: submitting
                          ? null
                          : (value) {
                              setState(() {
                                if (value == true) {
                                  selected.add(period.periodNumber);
                                } else {
                                  selected.remove(period.periodNumber);
                                }
                              });
                            },
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: reason,
                  enabled: !submitting,
                  maxLines: 5,
                  maxLength: 1000,
                  decoration: const InputDecoration(
                    labelText: 'Reason for OD',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Text('${selected.length} academic hours selected'),
                const SizedBox(height: 12),
                const Text(
                  'Mentor and Associate Dean approval are required. '
                  'Approval alone does not change attendance.',
                ),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.all(16),
                  ),
                  onPressed: submitting || selected.isEmpty ? null : submit,
                  icon: submitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send),
                  label: Text(
                    submitting ? 'Submitting...' : 'Submit OD Request',
                  ),
                ),
              ],
            ),
    );
  }
}
