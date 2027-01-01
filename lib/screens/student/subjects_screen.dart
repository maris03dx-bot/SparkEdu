import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/timetable_model.dart';
import '../../services/performance_analysis_service.dart';
import '../../services/timetable_service.dart';
import '../shared/study_materials_screen.dart';
import '../shared/timetable_viewer_screen.dart';

const _paper = Color(0xFFF9F6EF);
const _ink = Color(0xFF26392F);
const _quiet = Color(0xFF526358);
const _forest = Color(0xFF275847);
const _rule = Color(0xFFE2DDD1);
const _accents = [
  Color(0xFF2B6958),
  Color(0xFFA34D36),
  Color(0xFF62639A),
  Color(0xFF8A681F),
  Color(0xFF306C83),
  Color(0xFF8C4E70),
];
const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
String _str(dynamic value) => value?.toString().trim() ?? '';
String _clock(int minute) =>
    '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';
String _rate(AttendanceTotals? totals) => totals?.rate == null
    ? 'No records'
    : '${(totals!.rate! * 100).toStringAsFixed(1)}%';

class SubjectsScreen extends StatelessWidget {
  const SubjectsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _paper,
    appBar: AppBar(
      backgroundColor: _paper,
      foregroundColor: _ink,
      elevation: 0,
      title: const Text('My subjects'),
    ),
    body: StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, auth) {
        if (auth.hasError) {
          return const Center(child: Text('Account unavailable.'));
        }
        if (auth.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final uid = auth.data?.uid;
        if (uid == null) {
          return const Center(child: Text('Please sign in.'));
        }
        return _CourseLibrary(key: ValueKey(uid), uid: uid);
      },
    ),
  );
}

class _Scope {
  final String className;
  final Map<String, dynamic> data;
  const _Scope(this.className, this.data);
}

class _Course {
  final String id, name, code, teacher, teacherUid;
  const _Course(this.id, this.name, this.code, this.teacher, this.teacherUid);
  factory _Course.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    return _Course(
      doc.id,
      _str(d['name']),
      _str(d['code']),
      _str(d['teacher']),
      _str(d['teacherUid']),
    );
  }
  Color get accent =>
      _accents[id.codeUnits.fold<int>(0, (a, b) => a + b) % _accents.length];
  String get label => name.isEmpty ? 'Unnamed subject' : name;
  String get instructor => teacher.isEmpty
      ? 'Teacher not assigned'
      : teacherUid.isEmpty
      ? '$teacher (assignment not verified)'
      : teacher;
}

class _CourseLibrary extends StatefulWidget {
  final String uid;
  const _CourseLibrary({super.key, required this.uid});
  @override
  State<_CourseLibrary> createState() => _CourseLibraryState();
}

class _CourseLibraryState extends State<_CourseLibrary> {
  final _db = FirebaseFirestore.instance;
  late Future<_Scope> _scope;
  int _revision = 0;
  @override
  void initState() {
    super.initState();
    _scope = _load();
  }

  Future<_Scope> _load() async {
    const server = GetOptions(source: Source.server);
    final profile =
        (await _db
                .collection('security_profiles')
                .doc(widget.uid)
                .get(server)
                .timeout(const Duration(seconds: 25)))
            .data();
    if (profile == null ||
        profile['uid'] != widget.uid ||
        profile['role'] != 'Student') {
      throw StateError('A verified student profile is required.');
    }
    final id = _str(profile['className']);
    if (id.isEmpty) {
      throw StateError('Your class has not been assigned.');
    }
    final data =
        (await _db
                .collection('classes')
                .doc(id)
                .get(server)
                .timeout(const Duration(seconds: 25)))
            .data();
    if (data == null ||
        data['className'] != id ||
        [
          'department',
          'year',
          'section',
        ].any((key) => _str(data[key]).isEmpty)) {
      throw StateError('Your class details are incomplete.');
    }
    if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
      throw StateError('Account changed.');
    }
    return _Scope(id, data);
  }

  Future<void> _refresh() async {
    if (!mounted) {
      return;
    }
    final next = _load();
    setState(() {
      _scope = next;
      _revision++;
    });
    try {
      await next;
    } catch (_) {
      /* FutureBuilder handles errors. */
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_Scope>(
    future: _scope,
    builder: (context, state) {
      if (state.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (state.hasError || !state.hasData) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.menu_book_outlined, size: 42, color: _forest),
                const SizedBox(height: 14),
                Text(
                  state.error is StateError
                      ? (state.error as StateError).message.toString()
                      : 'Could not verify your class. Check your connection.',
                  textAlign: TextAlign.center,
                ),
                TextButton(onPressed: _refresh, child: const Text('Retry')),
              ],
            ),
          ),
        );
      }
      return _Catalogue(
        key: ValueKey('${widget.uid}:$_revision'),
        uid: widget.uid,
        scope: state.data!,
        refresh: _refresh,
      );
    },
  );
}

class _Catalogue extends StatefulWidget {
  final String uid;
  final _Scope scope;
  final Future<void> Function() refresh;
  const _Catalogue({
    super.key,
    required this.uid,
    required this.scope,
    required this.refresh,
  });
  @override
  State<_Catalogue> createState() => _CatalogueState();
}

class _CatalogueState extends State<_Catalogue> {
  final _db = FirebaseFirestore.instance;
  final _search = TextEditingController();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _subjects, _attendance;
  late final Stream<ClassTimetable?> _schedule;
  String _filter = 'All';
  bool _byCode = false;

  @override
  void initState() {
    super.initState();
    _subjects = _db
        .collection('subjects')
        .where('className', isEqualTo: widget.scope.className)
        .snapshots(includeMetadataChanges: true);
    _attendance = _db
        .collection('attendance')
        .where('studentUid', isEqualTo: widget.uid)
        .snapshots(includeMetadataChanges: true);
    _schedule = TimetableService().watchTimetable(widget.scope.className);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _openTimetable() => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const TimetableViewerScreen()));

  AttendanceTotals? _totals(
    _Course course,
    List<_Course> all,
    AttendanceAnalysis? analysis,
  ) {
    // The shared historical aggregation uses subject names, not IDs.
    if (analysis == null ||
        course.name.isEmpty ||
        all
                .where((c) => c.name.toLowerCase() == course.name.toLowerCase())
                .length !=
            1) {
      return null;
    }
    return analysis.subjects[course.name];
  }

  List<TimetablePeriod> _periods(_Course course, ClassTimetable? schedule) =>
      (schedule?.periods.where((p) => p.subjectId == course.id).toList() ??
            <TimetablePeriod>[])
        ..sort(
          (a, b) => a.weekday == b.weekday
              ? a.startMinute.compareTo(b.startMinute)
              : a.weekday.compareTo(b.weekday),
        );

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _subjects,
        builder: (context, subjects) =>
            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _attendance,
              builder: (context, attendance) => StreamBuilder<ClassTimetable?>(
                stream: _schedule,
                builder: (context, timetable) {
                  final docs = subjects.hasError ? null : subjects.data?.docs;
                  final all =
                      (docs ?? <QueryDocumentSnapshot<Map<String, dynamic>>>[])
                          .where((doc) {
                            final explicit = _str(doc.data()['className']);
                            return explicit == widget.scope.className;
                          })
                          .map(_Course.fromDoc)
                          .toList();
                  final analysis = attendance.hasError || !attendance.hasData
                      ? null
                      : PerformanceAnalysisService.summarizeAttendance(
                          widget.uid,
                          attendance.data!.docs,
                        );
                  final schedule = timetable.hasError ? null : timetable.data;
                  return _content(
                    subjects,
                    attendance,
                    timetable,
                    all,
                    analysis,
                    schedule,
                  );
                },
              ),
            ),
      );

  Widget _content(
    AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> subjects,
    AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> attendance,
    AsyncSnapshot<ClassTimetable?> timetable,
    List<_Course> all,
    AttendanceAnalysis? analysis,
    ClassTimetable? schedule,
  ) {
    final q = _search.text.trim().toLowerCase();
    final visible =
        all.where((c) {
          final periods = _periods(c, schedule);
          final matches = '${c.name} ${c.code} ${c.teacher}'
              .toLowerCase()
              .contains(q);
          return matches &&
              (_filter == 'All' ||
                  (_filter == 'Scheduled' && periods.isNotEmpty) ||
                  (_filter == 'Teacher pending' &&
                      (c.teacherUid.isEmpty || c.teacher.isEmpty)));
        }).toList()..sort(
          (a, b) => (_byCode ? a.code.toLowerCase() : a.label.toLowerCase())
              .compareTo(
                _byCode ? b.code.toLowerCase() : b.label.toLowerCase(),
              ),
        );
    return RefreshIndicator(
      onRefresh: widget.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          Text(
            widget.scope.className,
            style: const TextStyle(
              color: _forest,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Course library',
            style: TextStyle(
              fontSize: 34,
              height: 1.1,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${widget.scope.data['department']} / ${widget.scope.data['year']} / Section ${widget.scope.data['section']}',
            style: const TextStyle(color: _quiet, fontSize: 13),
          ),
          const SizedBox(height: 18),
          Container(height: 3, decoration: const BoxDecoration(color: _forest)),
          const SizedBox(height: 14),
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white,
              prefixIcon: const Icon(Icons.search),
              hintText: 'Find a course or teacher',
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _search.clear();
                        setState(() {});
                      },
                    ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: _rule),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 7,
            runSpacing: 4,
            children: [
              for (final label in ['All', 'Scheduled', 'Teacher pending'])
                ChoiceChip(
                  label: Text(label),
                  selected: _filter == label,
                  selectedColor: const Color(0xFFD9E7DD),
                  onSelected: (_) => setState(() => _filter = label),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  subjects.hasError || !subjects.hasData
                      ? 'Course catalogue'
                      : '${visible.length} of ${all.length} courses',
                  style: const TextStyle(
                    color: _quiet,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _byCode = !_byCode),
                icon: const Icon(Icons.sort, size: 18),
                label: Text(_byCode ? 'Code' : 'Name'),
              ),
            ],
          ),
          if (subjects.data?.metadata.isFromCache == true ||
              attendance.data?.metadata.isFromCache == true)
            const Text(
              'Showing cached records. Pull to refresh when online.',
              style: TextStyle(color: _quiet, fontSize: 12),
            ),
          if (attendance.hasError)
            const Text(
              'Attendance unavailable; course details remain accessible.',
              style: TextStyle(color: _quiet),
            ),
          if (timetable.hasError)
            const Text(
              'Timetable unavailable; scheduled hours cannot be verified.',
              style: TextStyle(color: _quiet),
            ),
          if (!timetable.hasError &&
              timetable.connectionState != ConnectionState.waiting &&
              schedule == null)
            const Text(
              'No timetable published yet.',
              style: TextStyle(color: _quiet),
            ),
          if (subjects.hasError)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text('Could not load subjects. Pull to refresh.'),
            )
          else if (!subjects.hasData)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 36),
              child: Center(
                child: Text(
                  all.isEmpty
                      ? 'No subjects assigned to your class.'
                      : _filter == 'Scheduled' && schedule == null
                      ? 'Published timetable is unavailable.'
                      : 'No matching courses.',
                ),
              ),
            )
          else
            for (final course in visible)
              _tile(
                course,
                _totals(course, all, analysis),
                analysis != null &&
                    course.name.isNotEmpty &&
                    all
                            .where(
                              (c) =>
                                  c.name.toLowerCase() ==
                                  course.name.toLowerCase(),
                            )
                            .length ==
                        1,
                _periods(course, schedule),
                schedule != null,
              ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _openTimetable,
            icon: const Icon(Icons.calendar_month_outlined),
            label: const Text('Open full weekly timetable'),
          ),
        ],
      ),
    );
  }

  Widget _tile(
    _Course course,
    AttendanceTotals? totals,
    bool attendanceKnown,
    List<TimetablePeriod> periods,
    bool scheduleKnown,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: _rule),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () =>
            _details(course, totals, attendanceKnown, periods, scheduleKnown),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(width: 8, height: 112, color: course.accent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(13, 12, 8, 13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      course.code.isEmpty ? 'CODE UNAVAILABLE' : course.code,
                      style: TextStyle(
                        color: course.accent,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      course.label,
                      style: const TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w700,
                        fontSize: 19,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      course.instructor,
                      style: const TextStyle(color: _quiet, fontSize: 13),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 12,
                      runSpacing: 6,
                      children: [
                        Text(
                          scheduleKnown
                              ? '${periods.length} periods/week'
                              : 'Schedule unavailable',
                          style: const TextStyle(color: _quiet, fontSize: 12),
                        ),
                        Text(
                          attendanceKnown
                              ? _rate(totals)
                              : 'Attendance unavailable',
                          style: TextStyle(
                            color: course.accent,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 18, right: 8),
              child: Icon(Icons.chevron_right, color: _quiet),
            ),
          ],
        ),
      ),
    ),
  );

  void _details(
    _Course course,
    AttendanceTotals? totals,
    bool attendanceKnown,
    List<TimetablePeriod> periods,
    bool scheduleKnown,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StreamBuilder<User?>(
          stream: FirebaseAuth.instance.authStateChanges(),
          builder: (context, auth) {
            if (auth.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }
            if (auth.hasError || auth.data?.uid != widget.uid) {
              return Scaffold(
                appBar: AppBar(),
                body: const Center(child: Text('Account changed.')),
              );
            }
            return _CourseDetail(
              course: course,
              totals: totals,
              attendanceKnown: attendanceKnown,
              periods: periods,
              scheduleKnown: scheduleKnown,
            );
          },
        ),
      ),
    );
  }
}

class _CourseDetail extends StatelessWidget {
  final _Course course;
  final AttendanceTotals? totals;
  final bool attendanceKnown, scheduleKnown;
  final List<TimetablePeriod> periods;
  const _CourseDetail({
    required this.course,
    required this.totals,
    required this.attendanceKnown,
    required this.periods,
    required this.scheduleKnown,
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _paper,
    appBar: AppBar(
      backgroundColor: _paper,
      foregroundColor: _ink,
      title: Text(course.code.isEmpty ? 'Course details' : course.code),
      elevation: 0,
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: course.accent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.menu_book_outlined,
                size: 38,
                color: Colors.white,
              ),
              const SizedBox(height: 20),
              Text(
                course.label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 29,
                  height: 1.12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                course.code.isEmpty ? 'Subject code unavailable' : course.code,
                style: const TextStyle(color: Colors.white, letterSpacing: 1),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const Text(
          'YOUR INSTRUCTOR',
          style: TextStyle(
            color: _quiet,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.4,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          course.instructor,
          style: const TextStyle(
            color: _ink,
            fontSize: 21,
            fontWeight: FontWeight.w600,
          ),
        ),
        const Divider(height: 36, color: _rule),
        const Text(
          'Attendance record',
          style: TextStyle(
            color: _ink,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        if (!attendanceKnown)
          const Text(
            'Attendance unavailable or subject name is ambiguous.',
            style: TextStyle(color: _quiet),
          )
        else if (totals == null || totals!.total == 0)
          const Text(
            'No recorded attendance for this subject.',
            style: TextStyle(color: _quiet),
          )
        else ...[
          Text(
            _rate(totals),
            style: TextStyle(
              color: course.accent,
              fontSize: 40,
              fontWeight: FontWeight.bold,
            ),
          ),
          LinearProgressIndicator(
            value: totals!.rate,
            color: course.accent,
            backgroundColor: _rule,
            minHeight: 7,
          ),
          const SizedBox(height: 10),
          Text(
            '${totals!.present} present / ${totals!.total} recorded periods',
            style: const TextStyle(color: _quiet),
          ),
          Text(
            '${totals!.absent} absent, ${totals!.late} late, ${totals!.leave} leave',
            style: const TextStyle(color: _quiet),
          ),
          const Text(
            'All available history matched by subject name. Late and leave count as not present.',
            style: TextStyle(color: _quiet, fontSize: 12),
          ),
        ],
        const Divider(height: 36, color: _rule),
        const Text(
          'Weekly classes',
          style: TextStyle(
            color: _ink,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        if (!scheduleKnown)
          const Text(
            'Published timetable unavailable.',
            style: TextStyle(color: _quiet),
          )
        else if (periods.isEmpty)
          const Text(
            'No periods assigned in the published timetable.',
            style: TextStyle(color: _quiet),
          )
        else
          for (final p in periods)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 48,
                    child: Text(
                      _days[p.weekday - 1],
                      style: TextStyle(
                        color: course.accent,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Hour ${p.periodNumber}  /  ${_clock(p.startMinute)} - ${_clock(p.endMinute)}',
                          style: const TextStyle(
                            color: _ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          p.teacherName,
                          style: const TextStyle(color: _quiet, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => StudyMaterialsScreen(subjectId: course.id),
            ),
          ),
          icon: const Icon(Icons.folder_open),
          label: const Text('Study materials'),
        ),

        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const TimetableViewerScreen()),
          ),
          icon: const Icon(Icons.calendar_month_outlined),
          label: const Text('Full timetable'),
        ),
        const SizedBox(height: 12),
        const Text(
          'Details reflect the records available when this page was opened. Return to the catalogue for updates.',
          style: TextStyle(color: _quiet, fontSize: 12),
        ),
      ],
    ),
  );
}
