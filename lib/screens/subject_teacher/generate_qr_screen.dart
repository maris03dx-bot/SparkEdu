import '../../services/teaching_assignment_service.dart';
import '../../services/attendance_period_service.dart';
import '../../services/timetable_service.dart';
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';

class GenerateQRScreen extends StatefulWidget {
  const GenerateQRScreen({super.key});

  @override
  State<GenerateQRScreen> createState() => _GenerateQRScreenState();
}

class _GenerateQRScreenState extends State<GenerateQRScreen> {
  String? department;
  String? year;
  String? section;
  String? className;
  String? subject;

  String qrData = "";
  String? sessionId;

  bool sessionActive = false;
  bool isProcessing = false;

  // ============================================================
  // SUBJECT DATA
  // ============================================================

  List<String> subjects = [];
  List<TeachingAssignment> _courses = [];
  bool isLoadingSubjects = true;

  // ============================================================
  // CLASS DATA
  // ============================================================

  List<String> classNames = [];
  bool isLoadingClasses = true;

  // Master class year data.
  //
  // Example:
  //
  // 25CSEB2 -> II
  // 25CSEB3 -> II
  //
  final Map<String, String> _classYearMap = {};
  final Map<String, String> _classDepartmentMap = {};
  final Map<String, String> _classSectionMap = {};

  static const int sessionDurationMinutes = 10;

  Timer? sessionTimer;

  List<String> get departments =>
      _classDepartmentMap.values.where((v) => v.isNotEmpty).toSet().toList()
        ..sort();
  List<String> get years =>
      _classYearMap.values.where((v) => v.isNotEmpty).toSet().toList()..sort();

  // ============================================================
  // INIT
  // ============================================================

  @override
  void initState() {
    super.initState();

    loadSubjects();
    loadClassNames();
  }

  // ============================================================
  // LOAD SUBJECTS
  // ============================================================

  Future<void> loadSubjects() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) {
        throw StateError('Sign in again.');
      }
      final courses = await TeachingAssignmentService.load(uid);
      if (!mounted) return;
      setState(() {
        _courses = courses;
        _syncSubjects();
        isLoadingSubjects = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _courses = [];
        subjects = [];
        isLoadingSubjects = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load teaching assignments: $e')),
      );
    }
  }

  void _syncSubjects() {
    subjects =
        _courses
            .where((a) => a.className == className)
            .map((a) => a.subjectName)
            .toSet()
            .toList()
          ..sort();
    if (!subjects.contains(subject)) {
      subject = null;
    }
  }

  // ============================================================
  // LOAD CLASS NAMES + MASTER CLASS DATA
  // ============================================================

  Future<void> loadClassNames() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) {
        throw StateError('Sign in again.');
      }
      final assigned = await TeachingAssignmentService.load(uid);
      final snapshot = await FirebaseFirestore.instance
          .collection('classes')
          .get(const GetOptions(source: Source.server));

      final Set<String> uniqueClasses = {};

      _classYearMap.clear();
      _classDepartmentMap.clear();
      _classSectionMap.clear();

      for (final doc in snapshot.docs) {
        if (!assigned.any((a) => a.className == doc.id)) {
          continue;
        }
        final data = doc.data();

        final value = data["className"]?.toString().trim() ?? doc.id.trim();

        if (value.isEmpty) {
          continue;
        }

        final normalizedClassName = value.toUpperCase();

        uniqueClasses.add(normalizedClassName);
        _classDepartmentMap[normalizedClassName] = (data['department'] ?? '')
            .toString();
        _classSectionMap[normalizedClassName] = (data['section'] ?? '')
            .toString();

        // ======================================================
        // STORE MASTER CLASS YEAR
        // ======================================================

        final masterYear = data["year"]?.toString().trim() ?? "";

        if (masterYear.isNotEmpty) {
          _classYearMap[normalizedClassName] = masterYear.toUpperCase();
        }
      }

      final loadedClasses = uniqueClasses.toList()..sort();

      if (!mounted) return;

      setState(() {
        _courses = assigned;
        classNames = loadedClasses;
        isLoadingClasses = false;

        if (className != null &&
            !classNames.contains(className!.toUpperCase())) {
          className = null;
          section = null;
        }

        // ======================================================
        // KEEP SELECTED CLASS VALID FOR SELECTED YEAR
        // ======================================================

        if (className != null &&
            year != null &&
            !_classYearMatches(className!, year!)) {
          className = null;
          section = null;
        }
        _syncSubjects();
      });
    } catch (e) {
      debugPrint("Error loading class names: $e");

      if (!mounted) return;

      setState(() {
        classNames = [];
        _classYearMap.clear();
        isLoadingClasses = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Could not load classes: $e"),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // ============================================================
  // GET TEACHER NAME
  // ============================================================

  Future<String> getTeacherName() async {
    final currentUser = FirebaseAuth.instance.currentUser;

    if (currentUser == null) {
      return "Teacher";
    }

    try {
      final query = await FirebaseFirestore.instance
          .collection("users")
          .where("uid", isEqualTo: currentUser.uid)
          .limit(1)
          .get();

      if (query.docs.isNotEmpty) {
        final data = query.docs.first.data();

        return data["name"]?.toString() ??
            currentUser.displayName ??
            currentUser.email ??
            "Teacher";
      }
    } catch (_) {}

    return currentUser.displayName ?? currentUser.email ?? "Teacher";
  }

  // ============================================================
  // EXTRACT DEPARTMENT FROM CLASS NAME
  // ============================================================

  String extractDepartmentFromClassName(String value) =>
      _classDepartmentMap[value] ?? '';

  // ============================================================
  // EXTRACT SECTION FROM CLASS NAME
  // ============================================================

  String extractSectionFromClassName(String value) =>
      _classSectionMap[value] ?? '';

  // ============================================================
  // GET CLASS STUDENTS
  // ============================================================

  Future<QuerySnapshot<Map<String, dynamic>>> getClassStudents() async {
    return FirebaseFirestore.instance
        .collection("users")
        .where("role", isEqualTo: "Student")
        .where("className", isEqualTo: className)
        .where("year", isEqualTo: year)
        .get();
  }

  // ============================================================
  // GENERATE QR
  // ============================================================

  Future<void> generateQR() async {
    if (department == null ||
        year == null ||
        className == null ||
        subject == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please select Department, Year, Class and Subject"),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (sessionActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("An attendance session is already active."),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() {
      isProcessing = true;
    });

    try {
      final selectedClassName = className!;
      final classData =
          (await FirebaseFirestore.instance
                  .collection('classes')
                  .doc(selectedClassName)
                  .get(const GetOptions(source: Source.server)))
              .data();
      if (classData == null || classData['className'] != selectedClassName) {
        throw StateError('Class not found.');
      }
      final selectedDepartment = classData['department'] as String;
      final selectedYear = classData['year'] as String;
      final selectedSection = classData['section'] as String;

      final timetableService = TimetableService();

      final academicPeriod = await timetableService.verifyTeacherPeriod(
        className: selectedClassName,
        subjectName: subject ?? (throw StateError('Select a subject first.')),
      );

      final publishedSchedule = await timetableService.getTimetable(
        selectedClassName,
      );

      if (publishedSchedule == null) {
        throw StateError('Class timetable is not published.');
      }

      final timetablePeriodIndex = publishedSchedule.periods.indexWhere(
        (period) =>
            period.weekday == academicPeriod.weekday &&
            period.periodNumber == academicPeriod.periodNumber &&
            period.subjectId == academicPeriod.subjectId &&
            period.teacherUid == academicPeriod.teacherUid &&
            period.startMinute == academicPeriod.startMinute &&
            period.endMinute == academicPeriod.endMinute,
      );

      if (timetablePeriodIndex < 0) {
        throw StateError('Timetable changed. Please generate the QR again.');
      }

      final now = DateTime.now();
      final collegeNow = now.toUtc().add(const Duration(minutes: 330));

      final collegeMidnight = DateTime.utc(
        collegeNow.year,
        collegeNow.month,
        collegeNow.day,
      ).subtract(const Duration(minutes: 330));

      final periodEnd = collegeMidnight.add(
        Duration(minutes: academicPeriod.endMinute),
      );

      final sessionDate = DateFormat("yyyy-MM-dd").format(collegeNow);

      final newSessionId =
          '$selectedClassName~$sessionDate~${academicPeriod.periodNumber}';

      final existingSession = await FirebaseFirestore.instance
          .collection("attendance_sessions")
          .doc(newSessionId)
          .get(const GetOptions(source: Source.server));

      if (existingSession.exists) {
        throw StateError(
          'Attendance already exists for this class and academic hour.',
        );
      }

      final teacherName = await getTeacherName();

      final normalExpiry = now.add(
        const Duration(minutes: sessionDurationMinutes),
      );

      final expiresAt = normalExpiry.isBefore(periodEnd)
          ? normalExpiry
          : periodEnd;

      if (!expiresAt.isAfter(DateTime.now())) {
        throw StateError('This academic hour has ended.');
      }

      // ========================================================
      // QR DATA
      // ========================================================

      final generatedQRData =
          "sessionId=$newSessionId;"
          "className=$selectedClassName;"
          "department=$selectedDepartment;"
          "year=$selectedYear;"
          "section=$selectedSection;"
          "subject=$subject;"
          "teacher=$teacherName;"
          "date=${DateFormat("yyyy-MM-dd").format(collegeNow)};"
          "time=${DateFormat("HH:mm").format(collegeNow)}";

      // ========================================================
      // CREATE ATTENDANCE SESSION
      // ========================================================

      await FirebaseFirestore.instance
          .collection("attendance_sessions")
          .doc(newSessionId)
          .set({
            "sessionId": newSessionId,
            "periodNumber": academicPeriod.periodNumber,
            "timetableRevision": publishedSchedule.revision,
            "timetablePeriodIndex": timetablePeriodIndex,
            "subjectId": academicPeriod.subjectId,
            "periodStartMinute": academicPeriod.startMinute,
            "periodEndMinute": academicPeriod.endMinute,
            "timetableVerified": true,

            // MAIN CLASS IDENTIFIER
            "className": selectedClassName,

            // COMPATIBILITY FIELDS
            "department": selectedDepartment,
            "year": selectedYear,
            "section": selectedSection,

            "subject": subject,

            "teacher": teacherName,

            "teacherUid": FirebaseAuth.instance.currentUser?.uid,

            "date": DateFormat("yyyy-MM-dd").format(collegeNow),

            "time": DateFormat("HH:mm").format(collegeNow),

            "createdAt": FieldValue.serverTimestamp(),

            "expiresAt": Timestamp.fromDate(expiresAt),

            "active": true,
          });

      if (!mounted) return;

      setState(() {
        sessionId = newSessionId;

        qrData = generatedQRData;

        sessionActive = true;

        isProcessing = false;

        section = selectedSection;

        department = selectedDepartment;
      });

      // ========================================================
      // AUTOMATIC SESSION CLOSE
      // ========================================================

      sessionTimer?.cancel();

      sessionTimer = Timer(expiresAt.difference(DateTime.now()), () {
        if (mounted && sessionActive) {
          closeSessionAndMarkAbsent(automatic: true);
        }
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Attendance QR generated successfully."),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isProcessing = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Failed to generate QR: $e"),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // ============================================================
  // CLOSE SESSION + MARK ABSENT
  // ============================================================

  Future<void> closeSessionAndMarkAbsent({bool automatic = false}) async {
    if (!sessionActive || sessionId == null) {
      return;
    }

    if (isProcessing) {
      return;
    }

    setState(() {
      isProcessing = true;
    });

    try {
      final firestore = FirebaseFirestore.instance;

      final originalSession = await firestore
          .collection("attendance_sessions")
          .doc(sessionId)
          .get(const GetOptions(source: Source.server));

      final originalData = originalSession.data();

      if (originalData == null) {
        throw StateError('Attendance session not found.');
      }

      if (originalData["teacherUid"] !=
          FirebaseAuth.instance.currentUser?.uid) {
        throw StateError('Session ownership mismatch.');
      }

      if (originalData['timetableVerified'] != true) {
        throw StateError('Legacy session needs administrator review.');
      }
      if (originalData['finalized'] == true) {
        if (mounted) {
          setState(() {
            sessionActive = false;
            isProcessing = false;
          });
        }
        return;
      }
      final teacherName = originalData["teacher"] as String;
      final selectedClassName = originalData["className"] as String;
      final selectedYear = originalData["year"] as String;
      final originalDate = originalData["date"] as String;
      if (originalDate !=
          DateFormat('yyyy-MM-dd').format(TimetableService().collegeTime())) {
        throw StateError(
          'Older attendance requires administrator review of the original roster.',
        );
      }
      final originalTime = originalData["time"] as String;
      final originalSubject = originalData["subject"] as String;

      // ========================================================
      // GET STUDENTS USING CLASS NAME
      // ========================================================

      final sessionRef = originalSession.reference;

      await firestore.runTransaction((transaction) async {
        final current = await transaction.get(sessionRef);
        final data = current.data();

        if (data == null ||
            data["teacherUid"] != FirebaseAuth.instance.currentUser?.uid) {
          throw StateError('Session authorization denied.');
        }

        if (data["active"] == true) {
          transaction.update(sessionRef, {
            "active": false,
            "closedAt": FieldValue.serverTimestamp(),
          });
        }
      });

      final studentsQuery = await firestore
          .collection("users")
          .where("role", isEqualTo: "Student")
          .where("className", isEqualTo: selectedClassName)
          .get(const GetOptions(source: Source.server));
      if (studentsQuery.docs.isEmpty) {
        throw StateError(
          'No class roster found. Ask your Mentor to verify student records.',
        );
      }

      // ========================================================
      // GET PRESENT STUDENTS
      // ========================================================

      final attendanceQuery = await firestore
          .collection("attendance")
          .where("sessionId", isEqualTo: sessionId)
          .get(const GetOptions(source: Source.server));

      final roster = <String, String>{};
      final rosterUids = <String>{};
      for (final doc in studentsQuery.docs) {
        final data = doc.data();
        final register = data['registerNo']?.toString().trim() ?? '';
        final uid = data['uid']?.toString().trim() ?? '';
        if (register.isEmpty ||
            uid.isEmpty ||
            data['className'] != selectedClassName ||
            roster.containsKey(register) ||
            !rosterUids.add(uid)) {
          throw StateError(
            'Invalid or duplicate class roster entry. Ask your Mentor to correct it.',
          );
        }
        roster[register] = uid;
      }
      Map<String, String> validateRecords(
        QuerySnapshot<Map<String, dynamic>> records,
      ) {
        final statuses = <String, String>{};
        for (final doc in records.docs) {
          final data = doc.data();
          final register = data['studentId']?.toString() ?? '';
          final status = data['status'];
          if (!roster.containsKey(register) ||
              roster[register] != data['studentUid'] ||
              data['className'] != selectedClassName ||
              data['sessionId'] != sessionId ||
              doc.id != '${register}_$sessionId' ||
              statuses.containsKey(register) ||
              (status != 'Present' && status != 'Absent')) {
            throw StateError(
              'Attendance records do not match the current roster. Administrator review required.',
            );
          }
          statuses[register] = status as String;
        }
        return statuses;
      }

      final existingStatuses = validateRecords(attendanceQuery);
      final presentStudentIds = existingStatuses.entries
          .where((entry) => entry.value == 'Present')
          .map((entry) => entry.key)
          .toSet();

      // ========================================================
      // MARK ABSENT
      // ========================================================

      final periodData = await AttendancePeriodService.loadPeriod(
        sessionId ?? (throw StateError('Session missing.')),
      );

      final List<Map<String, dynamic>> absentStudents = [];

      for (final studentDoc in studentsQuery.docs) {
        final data = studentDoc.data();

        // REGISTER NUMBER IS THE PRIMARY
        // STUDENT IDENTIFIER.
        final studentId =
            data["registerNo"]?.toString().trim() ?? studentDoc.id;

        final studentName = data["name"]?.toString().trim() ?? "Student";

        final studentDepartment = originalData["department"] as String;

        final studentYear = selectedYear;

        final studentSection = originalData["section"] as String;

        final studentClassName =
            data["className"]?.toString().trim() ?? selectedClassName;

        // ======================================================
        // EXTRA SAFETY CHECK
        //
        // Never create an absent record if the student's
        // actual class does not match this session class.
        // ======================================================

        if (studentClassName.toUpperCase() != selectedClassName.toUpperCase()) {
          continue;
        }

        // ======================================================
        // STUDENT DID NOT SCAN
        // ======================================================

        if (!presentStudentIds.contains(studentId)) {
          final absentStudentUid = data["uid"]?.toString().trim() ?? "";

          if (absentStudentUid.isEmpty) {
            throw StateError('A student in this class has no verified UID.');
          }

          absentStudents.add({
            "studentUid": absentStudentUid,
            "attendanceId": "${studentId}_$sessionId",

            "sessionId": sessionId,

            "studentId": studentId,

            "studentName": studentName,

            // MAIN CLASS FIELD
            "className": studentClassName,

            // COMPATIBILITY FIELDS
            "department": studentDepartment,

            "year": studentYear,

            "section": studentSection,

            "subject": originalSubject,

            "teacher": teacherName,

            "date": originalDate,

            "time": originalTime,

            "status": "Absent",

            "createdAt": Timestamp.now(),
          });
        }
      }

      // ========================================================
      // WRITE ABSENT RECORDS
      //
      // Firestore batch limit = 500.
      // ========================================================

      for (final attendanceData in absentStudents) {
        final attendanceRef = firestore
            .collection("attendance")
            .doc(attendanceData["attendanceId"] as String);

        await firestore.runTransaction((transaction) async {
          final existing = await transaction.get(attendanceRef);

          if (!existing.exists) {
            transaction.set(attendanceRef, {...attendanceData, ...periodData});
          }
        });
      }

      final finalRecords = await firestore
          .collection("attendance")
          .where("sessionId", isEqualTo: sessionId)
          .get(const GetOptions(source: Source.server));

      final finalStatuses = validateRecords(finalRecords);
      if (finalStatuses.length != roster.length) {
        throw StateError(
          'Attendance is incomplete. Recover the session after checking the roster.',
        );
      }
      final actualPresentCount = finalStatuses.values
          .where((status) => status == 'Present')
          .length;
      final actualAbsentCount = finalStatuses.values
          .where((status) => status == 'Absent')
          .length;

      await firestore.runTransaction((transaction) async {
        final current = await transaction.get(sessionRef);
        final data = current.data();

        if (data == null ||
            data["teacherUid"] != FirebaseAuth.instance.currentUser?.uid) {
          throw StateError('Session authorization denied.');
        }

        if (data["finalized"] == true) return;

        if (data["active"] != false) {
          throw StateError('Close QR scanning first.');
        }

        transaction.update(sessionRef, {
          "finalized": true,
          "finalizedAt": FieldValue.serverTimestamp(),
          "presentCount": actualPresentCount,
          "absentCount": actualAbsentCount,
        });
      });

      sessionTimer?.cancel();
      sessionTimer = null;

      if (!mounted) return;

      setState(() {
        sessionActive = false;

        isProcessing = false;
      });

      // ========================================================
      // RESULT
      // ========================================================

      if (automatic) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              "Session expired. "
              "$actualAbsentCount student(s) "
              "marked Absent.",
            ),
            backgroundColor: Colors.orange,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              "Session closed. "
              "$actualAbsentCount student(s) "
              "marked Absent.",
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isProcessing = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Could not mark absent students: $e"),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // ============================================================
  // CONFIRM CLOSE SESSION
  // ============================================================

  Future<void> recoverSession() async {
    if (isProcessing || sessionActive) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final q = await FirebaseFirestore.instance
          .collection('attendance_sessions')
          .where('teacherUid', isEqualTo: uid)
          .get(const GetOptions(source: Source.server));
      final today = DateFormat(
        'yyyy-MM-dd',
      ).format(TimetableService().collegeTime());
      final pending = q.docs
          .where(
            (d) =>
                d.data()['timetableVerified'] == true &&
                d.data()['finalized'] != true &&
                d.data()['date'] == today,
          )
          .toList();
      if (!mounted) return;
      if (pending.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No unfinished verified sessions today. Older sessions require administrator review of the historical roster.',
            ),
          ),
        );
        return;
      }
      final selected =
          await showDialog<QueryDocumentSnapshot<Map<String, dynamic>>>(
            context: context,
            builder: (ctx) => SimpleDialog(
              title: const Text('Recover and finalize attendance'),
              children: [
                for (final d in pending)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(ctx, d),
                    child: Text(
                      "${d.data()['className']} • ${d.data()['subject']} • ${d.data()['date']} • Hour ${d.data()['periodNumber']}",
                    ),
                  ),
              ],
            ),
          );
      if (!mounted || selected == null || isProcessing || sessionActive) return;
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Close and finalize this session?'),
          content: const Text(
            'Scanning will close. Confirm the current class roster is correct before marking missing students absent. Existing attendance is preserved.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Finalize'),
            ),
          ],
        ),
      );
      if (!mounted || yes != true || isProcessing || sessionActive) return;
      setState(() {
        sessionId = selected.id;
        sessionActive = true;
        qrData = '';
      });
      await closeSessionAndMarkAbsent();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Recovery failed: $e')));
      }
    }
  }

  Future<void> confirmCloseSession() async {
    if (!sessionActive) {
      return;
    }

    final result = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text("Close Attendance Session?"),
          content: const Text(
            "Students who have not scanned the QR "
            "will automatically be marked Absent.",
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context, false);
              },
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context, true);
              },
              child: const Text("Close & Mark Absent"),
            ),
          ],
        );
      },
    );

    if (result == true) {
      await closeSessionAndMarkAbsent();
    }
  }

  // ============================================================
  // FILTER AVAILABLE CLASSES
  // ============================================================

  List<String> getFilteredClassNames() {
    return classNames.where((item) {
      final detectedDepartment = extractDepartmentFromClassName(item);

      final detectedSection = extractSectionFromClassName(item);

      final departmentMatches =
          department == null || detectedDepartment == department;

      final yearMatches = year == null || _classYearMatches(item, year!);

      if (detectedSection.isEmpty) {
        return false;
      }

      return departmentMatches && yearMatches;
    }).toList();
  }

  // ============================================================
  // CHECK CLASS YEAR
  // ============================================================

  bool _classYearMatches(String value, String selectedYear) {
    final normalized = value.trim().toUpperCase();

    final masterYear = _classYearMap[normalized];

    if (masterYear != null && masterYear.isNotEmpty) {
      return masterYear.toUpperCase() == selectedYear.toUpperCase();
    }

    // If the master document does not contain
    // year information, keep the class visible
    // instead of accidentally hiding it.
    return true;
  }

  // ============================================================
  // DROPDOWN
  // ============================================================

  Widget buildDropdown(
    String hint,
    String? value,
    List<String> items,
    Function(String?) onChanged,
  ) {
    final safeValue = value != null && items.contains(value) ? value : null;

    return DropdownButtonFormField<String>(
      initialValue: safeValue,
      decoration: InputDecoration(
        labelText: hint,
        border: const OutlineInputBorder(),
      ),
      items: items
          .map(
            (item) => DropdownMenuItem<String>(value: item, child: Text(item)),
          )
          .toList(),
      onChanged: sessionActive ? null : onChanged,
    );
  }

  // ============================================================
  // DISPOSE
  // ============================================================

  @override
  void dispose() {
    sessionTimer?.cancel();
    super.dispose();
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final detectedClassDepartment = className == null
        ? ""
        : extractDepartmentFromClassName(className!);

    final detectedSection = className == null
        ? ""
        : extractSectionFromClassName(className!);

    final filteredClasses = getFilteredClassNames();

    return Scaffold(
      appBar: AppBar(
        title: const Text("Generate Attendance QR"),
        backgroundColor: Colors.blue,
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // ==================================================
            // DEPARTMENT
            // ==================================================

            OutlinedButton.icon(
              onPressed: isProcessing || sessionActive ? null : recoverSession,
              icon: const Icon(Icons.history),
              label: const Text('Recover unfinished attendance'),
            ),
            if (sessionActive && qrData.isEmpty)
              OutlinedButton(
                onPressed: isProcessing ? null : confirmCloseSession,
                child: const Text('Retry finalization'),
              ),
            const SizedBox(height: 12),
            buildDropdown("Department", department, departments, (value) {
              setState(() {
                department = value;

                if (className != null &&
                    value != null &&
                    extractDepartmentFromClassName(className!) != value) {
                  className = null;
                  section = null;
                }
                _syncSubjects();
              });
            }),

            const SizedBox(height: 15),

            // ==================================================
            // YEAR
            // ==================================================
            buildDropdown("Year", year, years, (value) {
              setState(() {
                year = value;

                if (className != null &&
                    value != null &&
                    !_classYearMatches(className!, value)) {
                  className = null;
                  section = null;
                }
                _syncSubjects();
              });
            }),

            const SizedBox(height: 15),

            // ==================================================
            // CLASS NAME
            // ==================================================
            if (isLoadingClasses)
              const Padding(
                padding: EdgeInsets.all(10),
                child: CircularProgressIndicator(),
              )
            else if (classNames.isEmpty)
              Card(
                color: Colors.orange.shade50,
                child: const Padding(
                  padding: EdgeInsets.all(15),
                  child: Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, color: Colors.orange),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          "No classes found in the classes collection. "
                          "Run the student Excel importer after adding "
                          "your class information.",
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else if (filteredClasses.isEmpty)
              Card(
                color: Colors.orange.shade50,
                child: const Padding(
                  padding: EdgeInsets.all(15),
                  child: Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, color: Colors.orange),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          "No class is available for the selected "
                          "Department and Year.",
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              buildDropdown("Class Name", className, filteredClasses, (value) {
                setState(() {
                  className = value;

                  if (value != null) {
                    department = extractDepartmentFromClassName(value);

                    section = extractSectionFromClassName(value);
                    year = _classYearMap[value];
                  }
                  _syncSubjects();
                });
              }),

            const SizedBox(height: 15),

            // ==================================================
            // SELECTED CLASS INFORMATION
            // ==================================================
            if (className != null)
              Card(
                color: Colors.blue.shade50,
                child: Padding(
                  padding: const EdgeInsets.all(15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.school_outlined, color: Colors.blue),
                          SizedBox(width: 10),
                          Text(
                            "Selected Class",
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text("Class Name: $className"),
                      Text(
                        "Department: "
                        "$detectedClassDepartment",
                      ),
                      Text(
                        "Section: "
                        "$detectedSection",
                      ),
                      Text(
                        "Year: "
                        "${year ?? "Not selected"}",
                      ),
                    ],
                  ),
                ),
              ),

            const SizedBox(height: 15),

            // ==================================================
            // SUBJECT
            // ==================================================
            if (isLoadingSubjects)
              const Padding(
                padding: EdgeInsets.all(10),
                child: CircularProgressIndicator(),
              )
            else if (subjects.isEmpty)
              Card(
                color: Colors.orange.shade50,
                child: const Padding(
                  padding: EdgeInsets.all(15),
                  child: Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, color: Colors.orange),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          "No subjects found. "
                          "Please add a subject from "
                          "Mentor ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬ÃƒÂ¢Ã¢â‚¬Å¾Ã‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€šÃ‚Â ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¾Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¾ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬ÃƒÂ¢Ã¢â‚¬Å¾Ã‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â¦ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Â¦Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬ÃƒÂ¢Ã¢â‚¬Å¾Ã‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€šÃ‚Â ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¾Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Â¦Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬ÃƒÂ¢Ã¢â‚¬Å¾Ã‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Â¦Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€šÃ‚Â¦ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Â¦Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬ÃƒÂ¢Ã¢â‚¬Å¾Ã‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â¦ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Â¦Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬ÃƒÂ¢Ã¢â‚¬Å¾Ã‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€šÃ‚Â ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¾Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Â¦Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬ÃƒÂ¢Ã¢â‚¬Å¾Ã‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Â¦Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€šÃ‚Â¦ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Â¦Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬ÃƒÂ¢Ã¢â‚¬Å¾Ã‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Â¦Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€šÃ‚Â¦ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¾ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Â¦Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ Subject Management.",
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              buildDropdown("Subject", subject, subjects, (value) {
                setState(() {
                  subject = value;
                });
              }),

            const SizedBox(height: 25),

            // ==================================================
            // GENERATE BUTTON
            // ==================================================
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton.icon(
                onPressed:
                    isProcessing ||
                        sessionActive ||
                        isLoadingSubjects ||
                        isLoadingClasses ||
                        subjects.isEmpty ||
                        classNames.isEmpty
                    ? null
                    : generateQR,
                icon: const Icon(Icons.qr_code),
                label: Text(
                  isProcessing ? "Processing..." : "Generate QR",
                  style: const TextStyle(fontSize: 18),
                ),
              ),
            ),

            const SizedBox(height: 30),

            // ==================================================
            // QR CODE
            // ==================================================
            if (qrData.isNotEmpty)
              Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(15),
                    color: Colors.white,
                    child: QrImageView(
                      data: qrData,
                      version: QrVersions.auto,
                      size: 280,
                    ),
                  ),

                  const SizedBox(height: 20),

                  // ==================================================
                  // SESSION STATUS
                  // ==================================================
                  Card(
                    color: sessionActive
                        ? Colors.green.shade50
                        : Colors.grey.shade200,
                    child: Padding(
                      padding: const EdgeInsets.all(15),
                      child: Column(
                        children: [
                          Icon(
                            sessionActive ? Icons.check_circle : Icons.cancel,
                            color: sessionActive ? Colors.green : Colors.grey,
                            size: 45,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            sessionActive
                                ? "Attendance Session Active"
                                : "Attendance Session Closed",
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            "Students can scan this QR "
                            "to mark Present.",
                            textAlign: TextAlign.center,
                          ),
                          if (sessionActive) ...[
                            const SizedBox(height: 8),
                            const Text(
                              "Session automatically closes "
                              "after 10 minutes.",
                              style: TextStyle(color: Colors.grey),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // ==================================================
                  // SESSION DETAILS
                  // ==================================================
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(15),
                      child: Column(
                        children: [
                          const Text(
                            "Attendance Session",
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text("Class Name : $className"),
                          Text("Department : $department"),
                          Text("Year : $year"),
                          Text("Section : $section"),
                          Text("Subject : $subject"),
                          const SizedBox(height: 10),
                          Text(
                            "Generated : "
                            "${DateFormat("dd MMM yyyy ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬ÃƒÂ¢Ã¢â‚¬Å¾Ã‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€šÃ‚Â ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¾Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¾ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬ÃƒÂ¢Ã¢â‚¬Å¾Ã‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â¦ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Â¦Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬ÃƒÂ¢Ã¢â‚¬Å¾Ã‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€šÃ‚Â ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¾Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Â¦Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬ÃƒÂ¢Ã¢â‚¬Å¾Ã‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â¦ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¦ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬ÃƒÂ¢Ã¢â‚¬Å¾Ã‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â¦ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Â¦Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬ÃƒÂ¢Ã¢â‚¬Å¾Ã‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€šÃ‚Â ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¾Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Â¦Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€šÃ‚Â¦ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬ÃƒÂ¢Ã¢â‚¬Å¾Ã‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã‚Â¦ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã¢â‚¬Â ÃƒÂ¢Ã¢â€šÂ¬Ã¢â€žÂ¢ÃƒÆ’Ã†â€™Ãƒâ€šÃ‚Â¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡Ãƒâ€šÃ‚Â¬ÃƒÆ’Ã¢â‚¬Â¦Ãƒâ€šÃ‚Â¡ÃƒÆ’Ã†â€™Ãƒâ€ Ã¢â‚¬â„¢ÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬Ãƒâ€¦Ã‚Â¡ÃƒÆ’Ã†â€™ÃƒÂ¢Ã¢â€šÂ¬Ã…Â¡ÃƒÆ’Ã¢â‚¬Å¡Ãƒâ€šÃ‚Â¢ hh:mm a").format(DateTime.now())}",
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // ==================================================
                  // CLOSE SESSION
                  // ==================================================
                  if (sessionActive)
                    SizedBox(
                      width: double.infinity,
                      height: 55,
                      child: ElevatedButton.icon(
                        onPressed: isProcessing ? null : confirmCloseSession,
                        icon: const Icon(Icons.stop_circle),
                        label: Text(
                          isProcessing
                              ? "Marking Attendance..."
                              : "Close Session & Mark Absent",
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),

                  const SizedBox(height: 15),

                  // ==================================================
                  // INFORMATION
                  // ==================================================
                  if (sessionActive)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(15),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline, color: Colors.blue),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                "When the session is closed, "
                                "every student in this Class Name "
                                "who did not scan the QR will "
                                "automatically receive an "
                                "Absent record.",
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
