import 'mentor_timetable_import_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/timetable_model.dart';
import '../../services/timetable_service.dart';

class MentorTimetableScreen extends StatefulWidget {
  const MentorTimetableScreen({super.key});

  @override
  State<MentorTimetableScreen> createState() => _MentorTimetableScreenState();
}

class _MentorTimetableScreenState extends State<MentorTimetableScreen> {
  final service = TimetableService();

  static const navy = Color(0xFF365B81);

  static const days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
  ];

  List<QueryDocumentSnapshot<Map<String, dynamic>>> classes = [];
  List<QueryDocumentSnapshot<Map<String, dynamic>>> subjects = [];

  List<TimetablePeriod> periods = [];

  String? selectedClass;
  String? error;

  int selectedDay = 1;
  bool loading = true;
  bool dirty = false;
  int revision = 0;

  @override
  void initState() {
    super.initState();
    loadClasses();
  }

  Future<void> loadClasses() async {
    setState(() {
      loading = true;
      error = null;
    });

    try {
      final result = await service.getMentorClasses();

      if (!mounted) return;

      setState(() {
        classes = result;
        if (selectedClass != null &&
            !result.any((doc) => doc.id == selectedClass)) {
          selectedClass = null;
          subjects = [];
          periods = [];
          revision = 0;
          dirty = false;
        }
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> selectClass(String className) async {
    if (dirty) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Discard draft?'),
          content: const Text('Your unsaved timetable changes will be lost.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Discard'),
            ),
          ],
        ),
      );

      if (discard != true || !mounted) return;
    }

    if (!mounted) return;

    setState(() {
      selectedClass = className;
      subjects = [];
      periods = [];
      revision = 0;
      loading = true;
      dirty = false;
      error = null;
    });

    try {
      final result = await service.getClassSubjects(className);
      final published = await service.getTimetable(className);

      if (!mounted) return;

      final byId = {for (final d in result) d.id: d.data()};
      final updated = <TimetablePeriod>[];
      var changed = false;
      var missing = false;
      for (final old in published?.periods ?? <TimetablePeriod>[]) {
        final d = byId[old.subjectId];
        if (d == null) {
          missing = true;
          updated.add(old);
          continue;
        }
        final current = TimetablePeriod(
          weekday: old.weekday,
          periodNumber: old.periodNumber,
          startMinute: old.startMinute,
          endMinute: old.endMinute,
          subjectId: old.subjectId,
          subjectName: field(d, 'name'),
          subjectCode: field(d, 'code'),
          teacherUid: field(d, 'teacherUid'),
          teacherName: field(d, 'teacher'),
        );
        changed =
            changed ||
            current.teacherUid != old.teacherUid ||
            current.teacherName != old.teacherName ||
            current.subjectName != old.subjectName ||
            current.subjectCode != old.subjectCode;
        updated.add(current);
      }
      setState(() {
        subjects = result;
        periods = updated;
        revision = published?.revision ?? 0;
        dirty = changed;
        loading = false;
      });
      if (missing) {
        message(
          'Some scheduled subjects are no longer assigned. Replace or remove them before publishing.',
        );
      } else if (changed) {
        message(
          'Teacher or subject changes loaded into draft. Review and publish to update the timetable.',
        );
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  String field(Map<String, dynamic> data, String key) {
    return data[key]?.toString().trim() ?? '';
  }

  String formatMinute(int minute) {
    final h = minute ~/ 60;
    final m = minute % 60;

    return '${h.toString().padLeft(2, '0')}:'
        '${m.toString().padLeft(2, '0')}';
  }

  TimetablePeriod? findPeriod(int number) {
    for (final period in periods) {
      if (period.weekday == selectedDay && period.periodNumber == number) {
        return period;
      }
    }

    return null;
  }

  void message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> editPeriod(int number) async {
    if (subjects.isEmpty) {
      message('No assigned subjects available for this class.');
      return;
    }

    final existing = findPeriod(number);
    final day = selectedDay;

    String? subjectId = existing?.subjectId;
    int? start = existing?.startMinute;
    int? end = existing?.endMinute;

    if (!subjects.any((doc) => doc.id == subjectId)) {
      subjectId = null;
    }

    final result = await showDialog<TimetablePeriod>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, update) {
            Map<String, dynamic>? selectedSubject;

            for (final doc in subjects) {
              if (doc.id == subjectId) {
                selectedSubject = doc.data();
                break;
              }
            }

            return AlertDialog(
              title: Text('${days[day - 1]} - Hour $number'),
              content: SizedBox(
                width: 420,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: subjectId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Subject',
                          border: OutlineInputBorder(),
                        ),
                        items: subjects.map((doc) {
                          final data = doc.data();

                          return DropdownMenuItem(
                            value: doc.id,
                            child: Text(
                              '${field(data, 'code')} - '
                              '${field(data, 'name')}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: (value) {
                          update(() => subjectId = value);
                        },
                      ),
                      const SizedBox(height: 16),
                      const Text('Assigned teacher'),
                      const SizedBox(height: 6),
                      Text(
                        selectedSubject == null
                            ? 'Select a subject'
                            : field(selectedSubject, 'teacher'),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 16),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.access_time),
                        title: const Text('Start time'),
                        subtitle: Text(
                          start == null ? 'Select time' : formatMinute(start!),
                        ),
                        onTap: () async {
                          final time = await showTimePicker(
                            context: context,
                            initialTime: start == null
                                ? TimeOfDay.now()
                                : TimeOfDay(
                                    hour: start! ~/ 60,
                                    minute: start! % 60,
                                  ),
                          );

                          if (time != null && context.mounted) {
                            update(() {
                              start = time.hour * 60 + time.minute;
                            });
                          }
                        },
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.access_time),
                        title: const Text('End time'),
                        subtitle: Text(
                          end == null ? 'Select time' : formatMinute(end!),
                        ),
                        onTap: () async {
                          final time = await showTimePicker(
                            context: context,
                            initialTime: end == null
                                ? TimeOfDay.now()
                                : TimeOfDay(
                                    hour: end! ~/ 60,
                                    minute: end! % 60,
                                  ),
                          );

                          if (time != null && context.mounted) {
                            update(() {
                              end = time.hour * 60 + time.minute;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed:
                      selectedSubject == null ||
                          start == null ||
                          end == null ||
                          end! <= start!
                      ? null
                      : () {
                          final data = selectedSubject!;

                          final period = TimetablePeriod(
                            weekday: day,
                            periodNumber: number,
                            startMinute: start!,
                            endMinute: end!,
                            subjectId: subjectId!,
                            subjectName: field(data, 'name'),
                            subjectCode: field(data, 'code'),
                            teacherUid: field(data, 'teacherUid'),
                            teacherName: field(data, 'teacher'),
                          );

                          Navigator.pop(dialogContext, period);
                        },
                  child: const Text('Save period'),
                ),
              ],
            );
          },
        );
      },
    );

    if (!mounted || result == null) return;

    final updated = periods.where((period) {
      return period.weekday != day || period.periodNumber != number;
    }).toList()..add(result);

    try {
      ClassTimetable(className: selectedClass!, revision: 1, periods: updated);

      setState(() {
        periods = updated;
        dirty = true;
      });
    } catch (e) {
      message(e.toString());
    }
  }

  void removePeriod(TimetablePeriod period) {
    setState(() {
      periods.remove(period);
      dirty = true;
    });
  }

  Future<void> validateDraft() async {
    if (selectedClass == null || periods.isEmpty || loading) {
      return;
    }

    setState(() => loading = true);

    try {
      final saved = await service.publishTimetable(
        className: selectedClass!,
        expectedRevision: revision,
        periods: periods,
      );

      if (!mounted) return;

      setState(() {
        periods = saved.periods.toList();
        revision = saved.revision;
        dirty = false;
      });

      message('Timetable published successfully.');
    } catch (e) {
      if (mounted) message(e.toString());
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  Widget periodCard(int number) {
    final period = findPeriod(number);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.all(12),
        leading: CircleAvatar(
          backgroundColor: navy,
          foregroundColor: Colors.white,
          child: Text('H$number'),
        ),
        title: Text(
          period?.subjectName ?? 'Unscheduled period',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          period == null
              ? 'Tap to configure'
              : '${formatMinute(period.startMinute)} - '
                    '${formatMinute(period.endMinute)}\n'
                    '${period.teacherName}',
        ),
        onTap: () => editPeriod(number),
        trailing: period == null
            ? const Icon(Icons.add_circle_outline)
            : IconButton(
                tooltip: 'Remove period',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => removePeriod(period),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || !dirty) return;

        final discard = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Leave timetable editor?'),
            content: const Text('Your local draft has not been published.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Stay'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Discard draft'),
              ),
            ],
          ),
        );

        if (discard == true && mounted) {
          setState(() => dirty = false);

          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) Navigator.pop(context);
          });
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFEEF3F8),
        appBar: AppBar(
          actions: [
            IconButton(
              tooltip: 'Import timetable from photo or file',
              icon: const Icon(Icons.upload_file),
              onPressed: loading || dirty
                  ? null
                  : () async {
                      final published = await Navigator.of(context).push<bool>(
                        MaterialPageRoute(
                          builder: (_) => const MentorTimetableImportScreen(),
                        ),
                      );
                      if (published == true && mounted) {
                        final active = selectedClass;
                        await loadClasses();
                        if (mounted &&
                            active != null &&
                            classes.any((doc) => doc.id == active)) {
                          await selectClass(active);
                        }
                      }
                    },
            ),
          ],

          title: const Text('Timetable Manager'),
          backgroundColor: navy,
          foregroundColor: Colors.white,
        ),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: navy,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Smart Timetable',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Monday - Saturday | Up to 10 periods',
                          style: TextStyle(color: Colors.white70),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${periods.length} configured periods · ${dirty
                              ? "Unsaved draft"
                              : revision == 0
                              ? "Not published"
                              : "Revision $revision"}',
                          style: const TextStyle(color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: selectedClass,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Assigned class',
                      border: OutlineInputBorder(),
                      filled: true,
                      fillColor: Colors.white,
                    ),
                    items: classes.map((doc) {
                      return DropdownMenuItem(
                        value: doc.id,
                        child: Text(doc.id),
                      );
                    }).toList(),
                    onChanged: (value) {
                      if (value != null && value != selectedClass) {
                        selectClass(value);
                      }
                    },
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 16),
                    Text(error!, style: const TextStyle(color: Colors.red)),
                    TextButton(
                      onPressed: () {
                        if (selectedClass == null) {
                          loadClasses();
                        } else {
                          selectClass(selectedClass!);
                        }
                      },
                      child: const Text('Retry'),
                    ),
                  ] else if (classes.isEmpty) ...[
                    const SizedBox(height: 24),
                    const Text('No classes assigned to your account.'),
                    TextButton(
                      onPressed: loadClasses,
                      child: const Text('Refresh'),
                    ),
                  ] else if (selectedClass != null) ...[
                    const SizedBox(height: 16),
                    Text('${subjects.length} assigned subjects'),
                    const SizedBox(height: 12),
                    if (subjects.isEmpty)
                      const Text(
                        'Create and assign subjects for this class first.',
                      ),
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: List.generate(6, (index) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(days[index].substring(0, 3)),
                              selected: selectedDay == index + 1,
                              onSelected: (_) {
                                setState(() {
                                  selectedDay = index + 1;
                                });
                              },
                            ),
                          );
                        }),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      days[selectedDay - 1],
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Gaps between periods are treated as breaks. Save or discard a draft before importing.',
                    ),
                    const SizedBox(height: 12),
                    ...List.generate(10, (index) {
                      return periodCard(index + 1);
                    }),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: periods.isEmpty ? null : validateDraft,
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text('Publish timetable'),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Published timetables are shared with academic users. '
                      'Review all periods before publishing.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}
