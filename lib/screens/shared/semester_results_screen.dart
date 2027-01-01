import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:http/http.dart' as result_http;
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
// XML is already resolved by SparkEdu's existing dependencies.
// ignore: depend_on_referenced_packages
import 'package:xml/xml.dart';
import '../../services/ocr_service.dart';

const _paper = Color(0xFFF5F6F8);
const _blue = Color(0xFF245D91);
const _ink = Color(0xFF263645);
const _columns = [
  'registerNo',
  'semester',
  'examSession',
  'program',
  'subjectCode',
  'credit',
  'grade',
  'gradePoint',
  'result',
  'creditRegistered',
  'creditCompleted',
  'sgpa',
  'cgpa',
];
String _s(Object? x) => x?.toString().trim() ?? '';
String _session(String s) {
  if (!RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(s)) {
    throw const FormatException('Exam session must be YYYY-MM.');
  }
  return s;
}

String _label(String s) {
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  if (!RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(s)) {
    return s;
  }
  return '${months[int.parse(s.substring(5)) - 1]} ${s.substring(0, 4)}';
}

String _number(Object? n, {bool gpa = false}) =>
    n is num ? (gpa ? n.toStringAsFixed(3) : n.toString()) : 'â€”';
String _text(String s, int max, String field) {
  if (s.isEmpty || s.length > max) {
    throw FormatException('Invalid $field.');
  }
  return s;
}

num? _num(String s, num max, String field, {bool optional = false}) {
  if (s.isEmpty && optional) {
    return null;
  }
  final n = num.tryParse(s);
  if (n == null || !n.isFinite || n < 0 || n > max) {
    throw FormatException('Invalid $field.');
  }
  return n;
}

String _status(String s) {
  const values = ['Pass', 'Fail', 'Arrear', 'Absent', 'Withheld'];
  for (final v in values) {
    if (v.toLowerCase() == s.toLowerCase()) {
      return v;
    }
  }
  throw const FormatException(
    'Result must be Pass, Fail, Arrear, Absent or Withheld.',
  );
}

List<List<String>> _parseTable(String text) {
  final source = text.replaceFirst('\uFEFF', '');
  final delimiter = source.split('\n').first.contains('\t') ? '\t' : ',';
  final rows = <List<String>>[];
  var row = <String>[];
  var value = StringBuffer();
  var quoted = false;
  for (var i = 0; i < source.length; i++) {
    final ch = source[i];
    if (ch == '"') {
      if (quoted && i + 1 < source.length && source[i + 1] == '"') {
        value.write('"');
        i++;
      } else {
        quoted = !quoted;
      }
    } else if (!quoted && (ch == delimiter || ch == '\n' || ch == '\r')) {
      row.add(value.toString().trim());
      value = StringBuffer();
      if (ch != delimiter) {
        if (row.any((v) => v.isNotEmpty)) {
          rows.add(row);
        }
        row = <String>[];
        if (ch == '\r' && i + 1 < source.length && source[i + 1] == '\n') {
          i++;
        }
      }
    } else {
      value.write(ch);
    }
  }
  if (quoted) {
    throw const FormatException('Unclosed CSV quote.');
  }
  row.add(value.toString().trim());
  if (row.any((v) => v.isNotEmpty)) {
    rows.add(row);
  }
  return rows;
}

String _csv(List<List<String>> rows) => rows
    .map((r) => r.map((s) => '"${s.replaceAll('"', '""')}"').join(','))
    .join('\n');
Iterable<XmlElement> _elements(XmlNode node, String name) =>
    node.descendants.whereType<XmlElement>().where((e) => e.name.local == name);
List<List<String>> _xlsx(List<int> bytes) {
  final zip = ZipDecoder().decodeBytes(bytes);
  if (zip.length > 2000) {
    throw const FormatException('Workbook has too many entries.');
  }
  XmlDocument? xml(String name) {
    for (final f in zip) {
      if (f.name != name) {
        continue;
      }
      if (f.size > 8 * 1024 * 1024) {
        throw const FormatException('Workbook XML is too large.');
      }
      final content = f.readBytes();
      if (content == null) {
        throw const FormatException('Workbook entry is unreadable.');
      }
      return XmlDocument.parse(utf8.decode(content));
    }
    return null;
  }

  final book = xml('xl/workbook.xml');
  final rel = xml('xl/_rels/workbook.xml.rels');
  if (book == null || rel == null) {
    throw const FormatException('Invalid Excel workbook.');
  }
  final sheets = _elements(book, 'sheet').toList();
  if (sheets.length != 1) {
    throw const FormatException(
      'Use a workbook with one results worksheet, or export the desired sheet as CSV.',
    );
  }
  final id = sheets.single.attributes
      .where((a) => a.name.local == 'id')
      .firstOrNull
      ?.value;
  final target = _elements(rel, 'Relationship')
      .where((e) => e.getAttribute('Id') == id)
      .firstOrNull
      ?.getAttribute('Target');
  if (target == null) {
    throw const FormatException('Worksheet not found.');
  }
  final sheet = xml(
    target.startsWith('/') ? target.substring(1) : 'xl/$target',
  );
  if (sheet == null) {
    throw const FormatException('Worksheet not found.');
  }
  final strings = xml('xl/sharedStrings.xml');
  final shared = strings == null
      ? <String>[]
      : _elements(
          strings,
          'si',
        ).map((e) => _elements(e, 't').map((t) => t.innerText).join()).toList();
  final rows = <List<String>>[];
  for (final r in _elements(sheet, 'row')) {
    final cells = List<String>.filled(_columns.length, '');
    for (final c in r.childElements.where((e) => e.name.local == 'c')) {
      final ref = c.getAttribute('r') ?? '';
      final letters = RegExp(r'^[A-Z]+').stringMatch(ref) ?? '';
      if (letters.isEmpty) {
        throw const FormatException('Invalid cell reference.');
      }
      var idx = 0;
      for (final x in letters.codeUnits) {
        idx = idx * 26 + x - 64;
      }
      final type = c.getAttribute('t');
      final raw = _elements(c, 'v').firstOrNull?.innerText ?? '';
      if (_elements(c, 'f').isNotEmpty) {
        throw const FormatException(
          'Use values-only Excel cells (no formulas).',
        );
      }
      if (type == 'e') {
        throw const FormatException('Workbook contains an Excel error.');
      }
      var value = raw;
      if (type == 's') {
        value = shared[int.parse(raw)];
      }
      if (type == 'inlineStr') {
        value = _elements(c, 't').map((e) => e.innerText).join();
      }
      if (idx > cells.length) {
        if (value.trim().isNotEmpty) {
          throw const FormatException('Unexpected extra worksheet column.');
        }
      } else {
        cells[idx - 1] = value.trim();
      }
    }
    if (cells.any((v) => v.isNotEmpty)) {
      rows.add(cells);
    }
    if (rows.length > 2001) {
      throw const FormatException('Import at most 2000 subject rows at once.');
    }
  }
  return rows;
}

class _Record {
  final String register, session, program;
  final int semester;
  final num registered, completed;
  final num? sgpa, cgpa;
  final List<Map<String, dynamic>> subjects = [];
  String uid = '', name = '';
  _Record(
    this.register,
    this.semester,
    this.session,
    this.program,
    this.registered,
    this.completed,
    this.sgpa,
    this.cgpa,
  );
  String get id => 'sem${semester}_$session';
  Map<String, dynamic> payload() => {
    'studentUid': uid,
    'registerNo': register,
    'semester': semester,
    'examSession': session,
    'program': program,
    'creditRegistered': registered,
    'creditCompleted': completed,
    'sgpa': sgpa,
    'cgpa': cgpa,
    'subjects': subjects,
  };
}

List<_Record> _records(String text) {
  final rows = _parseTable(text);
  if (rows.length < 2 ||
      rows.length > 2001 ||
      rows.first.join('|') != _columns.join('|')) {
    throw const FormatException(
      'Use the exact template header and 1â€“2000 subject rows.',
    );
  }
  final out = <String, _Record>{};
  for (var i = 1; i < rows.length; i++) {
    final r = rows[i];
    try {
      if (r.length != _columns.length) {
        throw const FormatException('Wrong number of columns.');
      }
      final reg = r[0];
      if (!RegExp(r'^[A-Za-z0-9-]{3,40}$').hasMatch(reg)) {
        throw const FormatException(
          'Invalid register number; keep it as text in Excel.',
        );
      }
      final sem = int.tryParse(r[1]);
      if (sem == null || sem < 1 || sem > 12) {
        throw const FormatException('Invalid semester.');
      }
      final session = _session(r[2]);
      final program = _text(r[3], 150, 'program');
      final registered = _num(r[9], 100, 'registered credits')!;
      final completed = _num(r[10], 100, 'completed credits')!;
      final sgpa = _num(r[11], 10, 'SGPA', optional: true),
          cgpa = _num(r[12], 10, 'CGPA', optional: true);
      if (completed > registered) {
        throw const FormatException(
          'Completed credits exceed registered credits.',
        );
      }
      final key = '$reg|$sem|$session';
      final record = out.putIfAbsent(
        key,
        () => _Record(
          reg,
          sem,
          session,
          program,
          registered,
          completed,
          sgpa,
          cgpa,
        ),
      );
      if (record.program != program ||
          record.registered != registered ||
          record.completed != completed ||
          record.sgpa != sgpa ||
          record.cgpa != cgpa) {
        throw const FormatException(
          'Summary values disagree for this student and examination.',
        );
      }
      final code = _text(r[4], 40, 'subject code');
      if (record.subjects.length >= 20 ||
          record.subjects.any((x) => x['subjectCode'] == code)) {
        throw const FormatException(
          'Duplicate subject code or more than 20 courses.',
        );
      }
      record.subjects.add({
        'subjectCode': code,
        'credit': _num(r[5], 30, 'credit', optional: true),
        'grade': _text(r[6], 12, 'grade'),
        'gradePoint': _num(r[7], 10, 'grade point', optional: true),
        'result': _status(r[8]),
      });
    } on FormatException catch (e) {
      throw FormatException('Row ${i + 1}: ${e.message}');
    }
  }
  if (out.length > 100) {
    throw const FormatException(
      'Import at most 100 student examination records at a time.',
    );
  }
  return out.values.toList();
}

CollectionReference<Map<String, dynamic>> _results(String uid) =>
    FirebaseFirestore.instance
        .collection('semester_results')
        .doc(uid)
        .collection('records');

class StudentResultsScreen extends StatelessWidget {
  const StudentResultsScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _paper,
    appBar: AppBar(title: const Text('Semester results')),
    body: StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, auth) {
        final uid = auth.data?.uid;
        if (uid == null) {
          return const Center(child: Text('Sign in to view your results.'));
        }
        return _StudentResults(key: ValueKey(uid), uid: uid);
      },
    ),
  );
}

class _StudentResults extends StatefulWidget {
  final String uid;
  const _StudentResults({super.key, required this.uid});
  @override
  State<_StudentResults> createState() => _StudentResultsState();
}

class _StudentResultsState extends State<_StudentResults> {
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _stream = _results(
    widget.uid,
  ).snapshots(includeMetadataChanges: true);
  late final Future<DocumentSnapshot<Map<String, dynamic>>> _profile =
      FirebaseFirestore.instance
          .collection('security_profiles')
          .doc(widget.uid)
          .get(const GetOptions(source: Source.server));
  String? _selection;
  @override
  Widget build(
    BuildContext context,
  ) => FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
    future: _profile,
    builder: (context, p) {
      if (p.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      final profile = p.data?.data();
      if (profile == null ||
          profile['role'] != 'Student' ||
          profile['uid'] != widget.uid ||
          FirebaseAuth.instance.currentUser?.uid != widget.uid) {
        return const Center(child: Text('Verified student account required.'));
      }
      return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _stream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text(
                'Results unavailable. Contact academic administration.',
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snapshot.data!.docs.toList()
            ..sort((a, b) {
              final session = _s(
                b.data()['examSession'],
              ).compareTo(_s(a.data()['examSession']));
              return session != 0
                  ? session
                  : (b.data()['semester'] as int).compareTo(
                      a.data()['semester'] as int,
                    );
            });
          if (docs.isEmpty) {
            return const Center(
              child: Text('No semester results have been published yet.'),
            );
          }
          final selected =
              docs.where((d) => d.id == _selection).firstOrNull ?? docs.first;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'EXAMINATION RECORD',
                style: TextStyle(
                  color: _blue,
                  letterSpacing: 2,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey(selected.id),
                initialValue: selected.id,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Semester / exam session',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final d in docs)
                    DropdownMenuItem(
                      value: d.id,
                      child: Text(
                        'Semester ${d.data()['semester']} â€” ${_label(_s(d.data()['examSession']))}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _selection = v),
              ),
              if (snapshot.data!.metadata.isFromCache)
                const Text('Cached result â€” reconnect for latest records.'),
              const SizedBox(height: 18),
              _GradeSheet(
                data: selected.data(),
                name: _s(profile['studentName']),
              ),
              const SizedBox(height: 12),
              const Text(
                'Reproduced from authorized management-issued results. Consult the official university record for certification.',
                style: TextStyle(color: _ink, fontSize: 12),
              ),
            ],
          );
        },
      );
    },
  );
}

class _GradeSheet extends StatelessWidget {
  final Map<String, dynamic> data;
  final String name;
  const _GradeSheet({required this.data, required this.name});
  @override
  Widget build(BuildContext context) {
    final subjects = (data['subjects'] as List? ?? [])
        .whereType<Map>()
        .toList();
    final passed =
        subjects.isNotEmpty && subjects.every((s) => s['result'] == 'Pass');
    return Card(
      color: Colors.white,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: Color(0xFFDDE1E5)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              color: _blue,
              padding: const EdgeInsets.all(12),
              child: Text(
                'END SEMESTER EXAMINATION RESULT â€” ${_label(_s(data['examSession'])).toUpperCase()}',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              name,
              style: const TextStyle(fontWeight: FontWeight.bold, color: _ink),
            ),
            Text('Reg. No.: ${data['registerNo']}'),
            Text('Program: ${data['program']}'),
            Text('Semester: ${data['semester']}'),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                horizontalMargin: 8,
                columnSpacing: 14,
                columns: const [
                  DataColumn(label: Text('Sem.')),
                  DataColumn(label: Text('Subject code')),
                  DataColumn(label: Text('Credit')),
                  DataColumn(label: Text('Grade')),
                  DataColumn(label: Text('Grade point')),
                  DataColumn(label: Text('Result')),
                ],
                rows: [
                  for (final s in subjects)
                    DataRow(
                      cells: [
                        DataCell(Text(_s(data['semester']))),
                        DataCell(Text(_s(s['subjectCode']))),
                        DataCell(Text(_number(s['credit']))),
                        DataCell(Text(_s(s['grade']))),
                        DataCell(Text(_number(s['gradePoint']))),
                        DataCell(
                          Text(
                            _s(s['result']),
                            style: TextStyle(
                              color: s['result'] == 'Pass'
                                  ? const Color(0xFF21734E)
                                  : _ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              color: const Color(0xFFFAF0CF),
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 20,
                runSpacing: 12,
                children: [
                  for (final entry in {
                    'Credit registered': _number(data['creditRegistered']),
                    'Credit completed': _number(data['creditCompleted']),
                    'SGPA': _number(data['sgpa'], gpa: true),
                    'CGPA': _number(data['cgpa'], gpa: true),
                  }.entries)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          entry.key,
                          style: const TextStyle(fontSize: 12, color: _ink),
                        ),
                        Text(
                          entry.value,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: _ink,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            if (passed)
              Container(
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(10),
                color: const Color(0xFFE0F1E8),
                child: const Text(
                  'Congratulations! You have passed all listed subjects.',
                  style: TextStyle(color: Color(0xFF21734E)),
                ),
              ),
            const SizedBox(height: 8),
            Text(
              'Published by: ${_s(data['source'])}',
              style: const TextStyle(fontSize: 12, color: _ink),
            ),
          ],
        ),
      ),
    );
  }
}

class DeanResultsScreen extends StatefulWidget {
  const DeanResultsScreen({super.key});
  @override
  State<DeanResultsScreen> createState() => _DeanResultsState();
}

class _DeanResultsState extends State<DeanResultsScreen> {
  final _editor = TextEditingController(text: '${_columns.join(',')}\n');
  final _db = FirebaseFirestore.instance;
  List<_Record> _preview = [];
  String _reference = '', _message = '';
  bool _busy = false, _reviewed = false;
  int _published = 0;
  @override
  void dispose() {
    _editor.dispose();
    super.dispose();
  }

  void _reset() {
    setState(() {
      _preview = [];
      _reviewed = false;
      _published = 0;
      _message = '';
    });
  }

  Future<String> _role() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      throw StateError('Sign in again.');
    }
    final p =
        (await _db
                .collection('security_profiles')
                .doc(uid)
                .get(const GetOptions(source: Source.server)))
            .data();
    if (p == null || p['uid'] != uid || p['role'] != 'Associate Dean') {
      throw StateError('Authorized Associate Dean required.');
    }
    return uid;
  }

  Future<void> _pick() async {
    setState(() {
      _busy = true;
      _preview = [];
      _reviewed = false;
      _reference = '';
      _message = '';
    });
    try {
      await _role();
      final file = await FilePicker.pickFile(
        type: FileType.any,
        dialogTitle: 'Select management-issued results',
      );
      if (file == null || !mounted) {
        return;
      }
      if (await file.length() > 10 * 1024 * 1024) {
        throw const FormatException('Use files up to 10 MB.');
      }
      final ext = file.name.toLowerCase().split('.').last;
      String? reference;
      String? table;
      if (['csv', 'tsv', 'txt'].contains(ext)) {
        final content = utf8.decode(await file.readAsBytes());
        if (content
            .replaceFirst('\uFEFF', '')
            .trimLeft()
            .startsWith('registerNo')) {
          table = content;
        } else {
          reference = content;
        }
      } else if (ext == 'xlsx') {
        table = _csv(_xlsx(await file.readAsBytes()));
      } else if (ext == 'pdf') {
        final doc = PdfDocument(inputBytes: await file.readAsBytes());
        try {
          reference = PdfTextExtractor(doc).extractText();
        } finally {
          doc.dispose();
        }
      } else if (['jpg', 'jpeg', 'png', 'webp'].contains(ext)) {
        final imagePath = file.path;
        if (imagePath == null || imagePath.isEmpty) {
          throw const FormatException('Cannot access selected image.');
        }
        reference = await OCRService.readText(File(imagePath));
      } else {
        throw const FormatException(
          'Use XLSX, CSV, TSV, TXT, PDF or JPG/PNG/WebP. Convert other files first.',
        );
      }
      if (!mounted) {
        return;
      }
      if (table != null) {
        _editor.text = table;
      }
      setState(() {
        _reference = reference ?? '';
        _message = table != null
            ? 'Imported structured rows. Validate and review before publishing.'
            : _reference.trim().isEmpty
            ? 'No text recognized. Use a clearer image or management CSV.'
            : 'Extracted locally. Transfer the verified rows to the structured table below. No grades were inferred.';
      });
    } catch (e) {
      if (mounted) {
        setState(() => _message = 'Import failed: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _validate() async {
    setState(() {
      _busy = true;
      _preview = [];
      _reviewed = false;
      _published = 0;
      _message = '';
    });
    try {
      final uid = await _role();
      final records = _records(_editor.text);
      final seen = <String>{};
      for (final r in records) {
        final q = await _db
            .collection('users')
            .where('registerNo', isEqualTo: r.register)
            .get(const GetOptions(source: Source.server));
        final students = q.docs
            .where((d) => d.data()['role'] == 'Student')
            .toList();
        if (students.length != 1) {
          throw StateError(
            'Register ${r.register}: expected exactly one student profile.',
          );
        }
        final p = students.single.data();
        r.uid = _s(p['uid']);
        r.name = _s(p['name']);
        if (r.uid.isEmpty ||
            r.uid.contains('/') ||
            r.name.isEmpty ||
            !seen.add('${r.uid}/${r.id}')) {
          throw StateError(
            'Register ${r.register}: invalid or duplicate student mapping.',
          );
        }
        if ((await _results(
          r.uid,
        ).doc(r.id).get(const GetOptions(source: Source.server))).exists) {
          throw StateError(
            'Register ${r.register}: result already published for ${r.id}. Existing records are not overwritten.',
          );
        }
        if (!mounted || FirebaseAuth.instance.currentUser?.uid != uid) {
          return;
        }
      }
      if (mounted) {
        setState(() {
          _preview = records;
          _message =
              '${records.length} result records ready for review. Trusted identity is checked again by Firestore on publish.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _message = 'Validation failed: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _publish() async {
    if (_busy || !_reviewed || _preview.isEmpty) {
      return;
    }
    setState(() {
      _busy = true;
      _published = 0;
      _message = 'Publishing verified records...';
    });
    try {
      final uid = await _role();
      // Secure backend transactions prevent accidental overwrites. Bulk imports may partially succeed.
      for (final r in _preview) {
        if (FirebaseAuth.instance.currentUser?.uid != uid) {
          throw StateError('Account changed.');
        }
        final user = FirebaseAuth.instance.currentUser;

        if (user == null || user.uid != uid) {
          throw StateError('Account changed.');
        }

        final idToken = await user.getIdToken();
        final appToken = await FirebaseAppCheck.instance.getToken();

        if (idToken == null ||
            idToken.isEmpty ||
            appToken == null ||
            appToken.isEmpty) {
          throw StateError('Secure authentication unavailable.');
        }

        if (FirebaseAuth.instance.currentUser?.uid != uid) {
          throw StateError('Account changed.');
        }

        final response = await result_http
            .post(
              Uri.parse(
                'https://sparkedu-academic-auth.netlify.app/api/publish-results',
              ),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $idToken',
                'X-Firebase-AppCheck': appToken,
              },
              body: jsonEncode(r.payload()),
            )
            .timeout(const Duration(seconds: 45));

        switch (response.statusCode) {
          case 201:
            final body = jsonDecode(response.body);

            if (body is! Map ||
                body['success'] != true ||
                body['resultId'] != r.id) {
              throw StateError('Invalid publishing confirmation.');
            }
            break;
          case 400:
            throw StateError('Result validation failed.');
          case 401:
            throw StateError('Authentication expired or unavailable.');
          case 403:
            throw StateError('Publishing permission denied.');
          case 409:
            throw StateError('Result already published.');
          case 413:
            throw StateError('Result exceeds request size limit.');
          default:
            throw StateError('Publishing service unavailable.');
        }
        if (!mounted) {
          return;
        }
        setState(() => _published++);
      }
      if (mounted) {
        setState(() {
          _message = '$_published results published successfully.';
          _preview = [];
          _reviewed = false;
          _editor.text = '${_columns.join(',')}\n';
          _reference = '';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _message =
              'Stopped after $_published confirmed records. $e. Reconcile published records before retrying.';
          _reviewed = false;
          _preview = [];
        });
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _paper,
    appBar: AppBar(title: const Text('Publish semester results')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'OFFICIAL EXAMINATION RECORDS',
          style: TextStyle(
            color: _blue,
            letterSpacing: 1.5,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Import management-issued grades',
          style: TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.bold,
            color: _ink,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Use approved official records only. Excel and CSV use one row per subject and the template below. PDF and photos are extracted locally for manual transcription and review. Do not upload a whole class result sheet to students.',
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _busy ? null : _pick,
          icon: const Icon(Icons.upload_file),
          label: const Text('Import management file'),
        ),
        OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () async {
                  try {
                    final saved = await FilePicker.saveFile(
                      fileName: 'SparkEdu_Result_Template.csv',
                      bytes: utf8.encode('${_columns.join(',')}\n'),
                      mimeType: 'text/csv',
                      dialogTitle: 'Save result template',
                    );
                    if (mounted) {
                      setState(
                        () => _message = saved == null
                            ? 'Template save cancelled.'
                            : 'Template saved. Format register numbers and exam session as text.',
                      );
                    }
                  } catch (e) {
                    if (mounted) {
                      setState(() => _message = 'Unable to save template: $e');
                    }
                  }
                },
          icon: const Icon(Icons.download),
          label: const Text('Save blank CSV template'),
        ),
        if (_reference.isNotEmpty)
          ExpansionTile(
            title: const Text('Local extracted text â€” reference only'),
            children: [
              SizedBox(
                height: 220,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: SelectableText(_reference),
                ),
              ),
            ],
          ),
        const SizedBox(height: 12),
        const Text(
          'Review / edit structured rows',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        const Text(
          'Exam session: YYYY-MM. Repeat official totals and GPA on each subject row. Blank credit or GPA stays blank. Use a single worksheet, values only.',
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _editor,
          enabled: !_busy,
          minLines: 6,
          maxLines: 12,
          onChanged: (_) => _reset(),
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            labelText: 'CSV or tab-separated rows',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: _busy ? null : _validate,
          child: const Text('Validate and preview'),
        ),
        if (_busy) const LinearProgressIndicator(),
        if (_message.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(_message, style: const TextStyle(color: _ink)),
          ),
        for (final r in _preview)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: _GradeSheet(name: r.name, data: r.payload()),
          ),
        if (_preview.isNotEmpty) ...[
          CheckboxListTile(
            value: _reviewed,
            onChanged: _busy
                ? null
                : (v) => setState(() => _reviewed = v ?? false),
            title: const Text(
              'I verified every result against the official Management record and am authorized to publish.',
            ),
            controlAffinity: ListTileControlAffinity.leading,
          ),
          FilledButton(
            onPressed: _busy || !_reviewed ? null : _publish,
            child: Text('Publish ${_preview.length} result records'),
          ),
        ],
        const SizedBox(height: 20),
        const Text(
          'Results are published as individual student records. Existing published records are protected against overwrite. For corrections, contact the authorized management administrator.',
          style: TextStyle(fontSize: 12, color: _ink),
        ),
      ],
    ),
  );
}
