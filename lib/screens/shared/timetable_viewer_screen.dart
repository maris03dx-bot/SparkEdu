import 'package:material_ui/material_ui.dart';

import '../../models/timetable_model.dart';
import '../../services/timetable_service.dart';

class TimetableViewerScreen extends StatefulWidget {
  const TimetableViewerScreen({super.key});

  @override
  State<TimetableViewerScreen> createState() => _TimetableViewerScreenState();
}

class _TimetableViewerScreenState extends State<TimetableViewerScreen> {
  final service = TimetableService();

  late Stream<List<ClassTimetable>> stream;

  int day = 1;

  static const days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  @override
  void initState() {
    super.initState();
    day = service.collegeTime().weekday;
    stream = load();
  }

  Stream<List<ClassTimetable>> load() async* {
    final role = await service.getTrustedRole();

    if (role == 'Student') {
      final className = await service.getStudentClass();

      await for (final timetable in service.watchTimetable(className)) {
        yield timetable == null ? [] : [timetable];
      }
    } else {
      yield* service.watchAcademicTimetables();
    }
  }

  String time(int minute) {
    return '${(minute ~/ 60).toString().padLeft(2, '0')}:'
        '${(minute % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FC),
      appBar: AppBar(
        title: const Text('Smart Timetable'),
        backgroundColor: const Color(0xFF0B1F4D),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(() => stream = load());
            },
          ),
        ],
      ),
      body: StreamBuilder<List<ClassTimetable>>(
        stream: stream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(snapshot.error.toString()),
              ),
            );
          }

          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final timetables = snapshot.data!;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                days[day - 1],
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: List.generate(7, (index) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(days[index].substring(0, 3)),
                        selected: day == index + 1,
                        onSelected: (_) {
                          setState(() => day = index + 1);
                        },
                      ),
                    );
                  }),
                ),
              ),
              const SizedBox(height: 20),
              if (timetables.isEmpty)
                const Text('No published timetable available.')
              else if (day == 7)
                const Text('Sunday - Holiday')
              else if (!timetables.any((t) => t.periodsForDay(day).isNotEmpty))
                const Text('No scheduled classes for this day.')
              else
                for (final timetable in timetables)
                  if (timetable.periodsForDay(day).isNotEmpty) ...[
                    Text(
                      timetable.className,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final period in timetable.periodsForDay(day))
                      Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.all(12),
                          leading: CircleAvatar(
                            backgroundColor: const Color(0xFF0B1F4D),
                            foregroundColor: Colors.white,
                            child: Text('H${period.periodNumber}'),
                          ),
                          title: Text(period.subjectName),
                          subtitle: Text(
                            '${period.subjectCode}\n'
                            '${period.teacherName}\n'
                            '${time(period.startMinute)} - '
                            '${time(period.endMinute)}',
                          ),
                          isThreeLine: true,
                          trailing: period.containsTime(service.collegeTime())
                              ? const Icon(
                                  Icons.access_time_filled,
                                  color: Colors.green,
                                )
                              : null,
                        ),
                      ),
                    const SizedBox(height: 16),
                  ],
            ],
          );
        },
      ),
    );
  }
}
