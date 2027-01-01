import 'dart:typed_data';
import '../../services/teaching_assignment_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

const _canvas = Color(0xFFFFFBF5);
const _ink = Color(0xFF362A24);
const _accent = Color(0xFFB45309);
const _line = Color(0xFFEADBCB);
const _maxPdfBytes = 750 * 1024;
bool _isPdf(Uint8List b) =>
    b.length >= 5 &&
    b[0] == 37 &&
    b[1] == 80 &&
    b[2] == 68 &&
    b[3] == 70 &&
    b[4] == 45;
String _pdfName(String name) {
  final clean = name.replaceAll(RegExp(r'[^a-zA-Z0-9._ -]'), '_').trim();
  final base = clean.toLowerCase().endsWith('.pdf')
      ? clean.substring(0, clean.length - 4)
      : clean;
  final short = base.length > 140 ? base.substring(0, 140) : base;
  return '${short.isEmpty ? 'study_material' : short}.pdf';
}

String _str(dynamic v) => v?.toString().trim() ?? '';
String _date(dynamic v) => v is Timestamp
    ? '${v.toDate().day}/${v.toDate().month}/${v.toDate().year}'
    : 'Date unavailable';
Uri? _https(String value) {
  final u = Uri.tryParse(value);
  return u != null &&
          u.scheme == 'https' &&
          u.host.isNotEmpty &&
          u.userInfo.isEmpty
      ? u
      : null;
}

class StudyMaterialsScreen extends StatelessWidget {
  final String? subjectId;
  final bool teacher, publishOnOpen;
  const StudyMaterialsScreen({
    super.key,
    this.subjectId,
    this.teacher = false,
    this.publishOnOpen = false,
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _canvas,
    appBar: AppBar(
      backgroundColor: _canvas,
      foregroundColor: _ink,
      title: Text(teacher ? 'Teaching resources' : 'Study materials'),
    ),
    body: StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, auth) {
        if (auth.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final uid = auth.data?.uid;
        if (auth.hasError || uid == null) {
          return const Center(child: Text('Please sign in.'));
        }
        return _Library(
          key: ValueKey(uid),
          uid: uid,
          teacher: teacher,
          subjectId: subjectId,
          publishOnOpen: publishOnOpen,
        );
      },
    ),
  );
}

class _Library extends StatefulWidget {
  final String uid;
  final String? subjectId;
  final bool teacher, publishOnOpen;
  const _Library({
    super.key,
    required this.uid,
    required this.teacher,
    required this.subjectId,
    required this.publishOnOpen,
  });
  @override
  State<_Library> createState() => _LibraryState();
}

class _LibraryState extends State<_Library> {
  final _db = FirebaseFirestore.instance;
  final _search = TextEditingController();
  late Future<String> _scope;
  bool _opened = false;
  String? _filter;
  @override
  void initState() {
    super.initState();
    _scope = _verify();
    _filter = widget.subjectId;
  }

  Future<String> _verify() async {
    final p =
        (await _db
                .collection('security_profiles')
                .doc(widget.uid)
                .get(const GetOptions(source: Source.server)))
            .data();
    if (p == null ||
        p['uid'] != widget.uid ||
        p['role'] != (widget.teacher ? 'Subject Teacher' : 'Student')) {
      throw StateError('Verified academic role required.');
    }
    final c = _str(p['className']);
    if (!widget.teacher && c.isEmpty) {
      throw StateError('No class assigned.');
    }
    return widget.teacher ? widget.uid : c;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _openingPublisher = false;
  Future<void> _publish() async {
    if (_openingPublisher) {
      return;
    }
    _openingPublisher = true;
    try {
      final published = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => _PublishMaterial(uid: widget.uid),
        ),
      );
      if (mounted && published == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Material published to class.')),
        );
      }
    } finally {
      _openingPublisher = false;
    }
  }

  Future<void> _delete(QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove resource?'),
        content: Text(_str(doc.data()['title'])),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) {
      return;
    }
    try {
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
        throw StateError('Account changed.');
      }
      final batch = _db.batch();
      if (_str(doc.data()['pdfName']).isNotEmpty) {
        batch.delete(doc.reference.collection('attachments').doc('pdf'));
      }
      batch.delete(doc.reference);
      await batch.commit();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Resource removed.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not remove resource.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: _scope,
    builder: (context, scope) {
      if (scope.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (scope.hasError || !scope.hasData) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not verify your academic access.'),
              TextButton(
                onPressed: () => setState(() {
                  _scope = _verify();
                }),
                child: const Text('Retry'),
              ),
            ],
          ),
        );
      }
      if (widget.teacher && widget.publishOnOpen && !_opened) {
        _opened = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _publish();
          }
        });
      }
      return _ResourceList(
        key: ValueKey(scope.data),
        scope: scope.data!,
        teacher: widget.teacher,
        search: _search,
        filter: _filter,
        onFilter: (v) => setState(() => _filter = v),
        onSearch: () => setState(() {}),
        onPublish: _publish,
        onDelete: _delete,
      );
    },
  );
}

class _ResourceList extends StatefulWidget {
  final String scope;
  final bool teacher;
  final TextEditingController search;
  final String? filter;
  final ValueChanged<String?> onFilter;
  final VoidCallback onSearch, onPublish;
  final Future<void> Function(QueryDocumentSnapshot<Map<String, dynamic>>)
  onDelete;
  const _ResourceList({
    super.key,
    required this.scope,
    required this.teacher,
    required this.search,
    required this.filter,
    required this.onFilter,
    required this.onSearch,
    required this.onPublish,
    required this.onDelete,
  });
  @override
  State<_ResourceList> createState() => _ResourceListState();
}

class _ResourceListState extends State<_ResourceList> {
  late Stream<QuerySnapshot<Map<String, dynamic>>> _stream;
  @override
  void initState() {
    super.initState();
    _connect();
  }

  void _connect() {
    _stream = FirebaseFirestore.instance
        .collection('study_materials')
        .where(
          widget.teacher ? 'teacherUid' : 'className',
          isEqualTo: widget.scope,
        )
        .snapshots(includeMetadataChanges: true);
  }

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _stream,
    builder: (context, snap) {
      final docs = snap.hasError
          ? <QueryDocumentSnapshot<Map<String, dynamic>>>[]
          : <QueryDocumentSnapshot<Map<String, dynamic>>>[...?snap.data?.docs];
      docs.sort(
        (a, b) =>
            (b.data()['createdAt'] is Timestamp
                    ? (b.data()['createdAt'] as Timestamp)
                          .millisecondsSinceEpoch
                    : 0)
                .compareTo(
                  a.data()['createdAt'] is Timestamp
                      ? (a.data()['createdAt'] as Timestamp)
                            .millisecondsSinceEpoch
                      : 0,
                ),
      );
      if (widget.teacher) {
        return _teacherMaterials(context, snap, docs);
      }
      final subjects = <String, String>{
        for (final doc in docs)
          _str(doc.data()['subjectId']): _str(doc.data()['subjectName']),
      };
      if (widget.filter != null) {
        subjects.putIfAbsent(widget.filter!, () => 'Selected course');
      }
      final query = widget.search.text.trim().toLowerCase();
      final visible = docs.where((doc) {
        final d = doc.data();
        return (widget.filter == null || d['subjectId'] == widget.filter) &&
            '${d['title']} ${d['subjectName']} ${d['notes']}'
                .toLowerCase()
                .contains(query);
      }).toList();
      return RefreshIndicator(
        onRefresh: () async {
          setState(_connect);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'RESOURCE INDEX',
              style: TextStyle(
                fontSize: 11,
                letterSpacing: 2,
                color: _accent,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'The reading room',
              style: TextStyle(
                fontSize: 34,
                height: 1.1,
                fontWeight: FontWeight.w600,
                color: _ink,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              widget.teacher
                  ? 'Publish course notes, PDFs and resource links.'
                  : '${widget.scope} / Teacher-shared learning resources',
              style: const TextStyle(color: _ink),
            ),
            const Divider(height: 32, color: _line),
            if (widget.teacher) ...[
              FilledButton.icon(
                onPressed: widget.onPublish,
                icon: const Icon(Icons.add),
                label: const Text('Publish resource'),
                style: FilledButton.styleFrom(
                  backgroundColor: _accent,
                  foregroundColor: Colors.white,
                ),
              ),
              const SizedBox(height: 16),
            ],
            TextField(
              controller: widget.search,
              onChanged: (_) => widget.onSearch(),
              decoration: const InputDecoration(
                hintText: 'Search notes, titles or subjects',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  label: const Text('All subjects'),
                  selected: widget.filter == null,
                  onSelected: (_) => widget.onFilter(null),
                ),
                for (final s in subjects.entries)
                  ChoiceChip(
                    label: Text(s.value),
                    selected: widget.filter == s.key,
                    onSelected: (_) => widget.onFilter(s.key),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            if (snap.data?.metadata.isFromCache == true)
              const Text(
                'Cached resources; connection may be offline.',
                style: TextStyle(color: _accent),
              ),
            if (snap.hasError)
              const Text(
                'Resources unavailable. Check connection and class permissions.',
              )
            else if (!snap.hasData)
              const Center(child: CircularProgressIndicator())
            else ...[
              Text(
                '${visible.length} resources',
                style: const TextStyle(
                  color: _accent,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              if (visible.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 30),
                  child: Text('No matching resources have been published.'),
                ),
              for (final doc in visible) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(
                    width: 44,
                    height: 54,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF4E4D0),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Icon(
                      _str(doc.data()['pdfName']).isNotEmpty
                          ? Icons.picture_as_pdf
                          : (_str(doc.data()['url']).isEmpty
                                ? Icons.description_outlined
                                : Icons.link),
                      color: _accent,
                    ),
                  ),
                  title: Text(
                    _str(doc.data()['title']),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: _ink,
                    ),
                  ),
                  subtitle: Text(
                    '${_str(doc.data()['subjectName'])} Â· ${_date(doc.data()['createdAt'])}${widget.teacher ? ' Â· ${_str(doc.data()['className'])}' : ''}',
                  ),
                  trailing: widget.teacher
                      ? IconButton(
                          tooltip: 'Remove resource',
                          onPressed: () => widget.onDelete(doc),
                          icon: const Icon(Icons.delete_outline),
                        )
                      : const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => _ReadMaterial(
                        data: doc.data(),
                        reference: doc.reference,
                      ),
                    ),
                  ),
                ),
                const Divider(color: _line),
              ],
            ],
          ],
        ),
      );
    },
  );

  // SparkEdu Teacher Materials V2.
  String? _materialClass;
  String _materialType = 'All';

  bool _hasPdf(Map<String, dynamic> d) => _str(d['pdfName']).isNotEmpty;
  bool _hasNotes(Map<String, dynamic> d) => _str(d['notes']).isNotEmpty;
  bool _hasLink(Map<String, dynamic> d) => _str(d['url']).isNotEmpty;

  Widget _teacherMaterials(
    BuildContext context,
    AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snap,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    const plum = Color(0xFF463867);
    const paper = Color(0xFFF6F2FA);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final cache = snap.data?.metadata.isFromCache == true;
    final pending = snap.data?.metadata.hasPendingWrites == true;
    final classes = <String>{
      for (final doc in docs)
        if (_str(doc.data()['className']).isNotEmpty)
          _str(doc.data()['className']),
    }.toList()..sort();
    final selectedClass = classes.contains(_materialClass)
        ? _materialClass
        : null;
    final inClass = docs
        .where(
          (doc) =>
              selectedClass == null || doc.data()['className'] == selectedClass,
        )
        .toList();
    final subjects = <String, String>{
      for (final doc in inClass)
        if (_str(doc.data()['subjectId']).isNotEmpty)
          _str(doc.data()['subjectId']): _str(doc.data()['subjectName']),
    };
    if (widget.filter != null) {
      subjects.putIfAbsent(widget.filter!, () => 'Selected course');
    }
    final query = widget.search.text.trim().toLowerCase();
    final visible = inClass.where((doc) {
      final d = doc.data();
      final typeMatches = switch (_materialType) {
        'PDF' => _hasPdf(d),
        'Notes' => _hasNotes(d),
        'Links' => _hasLink(d),
        _ => true,
      };
      return (widget.filter == null || d['subjectId'] == widget.filter) &&
          typeMatches &&
          '${_str(d['title'])} ${_str(d['subjectName'])} ${_str(d['className'])} ${_str(d['notes'])} ${_str(d['pdfName'])}'
              .toLowerCase()
              .contains(query);
    }).toList();
    Widget metric(String label, int count) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$count',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            label,
            style: const TextStyle(color: Color(0xFFE7DDF6), fontSize: 12),
          ),
        ],
      ),
    );
    return ColoredBox(
      color: dark ? Theme.of(context).scaffoldBackgroundColor : paper,
      child: RefreshIndicator(
        onRefresh: () async {
          setState(_connect);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: plum,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'RESOURCE STUDIO',
                    style: TextStyle(
                      color: Color(0xFFE7DDF6),
                      letterSpacing: 1.5,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Your teaching library',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (snap.hasData && !snap.hasError) ...[
                    Row(
                      children: [
                        metric('Resources', docs.length),
                        metric(
                          'PDFs',
                          docs.where((d) => _hasPdf(d.data())).length,
                        ),
                        metric('Classes', classes.length),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],
                  FilledButton.icon(
                    onPressed: widget.onPublish,
                    icon: const Icon(Icons.add),
                    label: const Text('Publish resource'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFE7DDF6),
                      foregroundColor: plum,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: widget.search,
              onChanged: (_) => widget.onSearch(),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search your resources',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            const Text('Class', style: TextStyle(fontWeight: FontWeight.w700)),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  label: const Text('All classes'),
                  selected: selectedClass == null,
                  onSelected: (_) {
                    setState(() => _materialClass = null);
                    widget.onFilter(null);
                  },
                ),
                for (final c in classes)
                  ChoiceChip(
                    label: Text(c),
                    selected: selectedClass == c,
                    onSelected: (_) {
                      setState(() => _materialClass = c);
                      widget.onFilter(null);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Subject',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  label: const Text('All subjects'),
                  selected: widget.filter == null,
                  onSelected: (_) => widget.onFilter(null),
                ),
                for (final s in subjects.entries)
                  ChoiceChip(
                    label: Text(s.value.isEmpty ? s.key : s.value),
                    selected: widget.filter == s.key,
                    onSelected: (_) => widget.onFilter(s.key),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final kind in ['All', 'PDF', 'Notes', 'Links'])
                  ChoiceChip(
                    label: Text(kind),
                    selected: _materialType == kind,
                    onSelected: (_) => setState(() => _materialType = kind),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (cache || pending)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Text(
                  'Showing cached or pending resources. Connect to manage published files.',
                ),
              ),
            if (snap.hasError) ...[
              const Text(
                'Resources unavailable. Check your connection and permissions.',
              ),
              TextButton(
                onPressed: () => setState(_connect),
                child: const Text('Retry'),
              ),
            ] else if (!snap.hasData)
              const Center(child: CircularProgressIndicator())
            else ...[
              Text(
                '${visible.length} of ${docs.length} resources',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              if (visible.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'No matching resources. Change filters or publish to an assigned course.',
                  ),
                ),
              for (final doc in visible)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            _hasPdf(doc.data())
                                ? Icons.picture_as_pdf
                                : _hasNotes(doc.data())
                                ? Icons.description_outlined
                                : Icons.link,
                          ),
                          title: Text(
                            _str(doc.data()['title']),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${_str(doc.data()['className'])} / ${_str(doc.data()['subjectName'])}\n${_date(doc.data()['createdAt'])}',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => _ReadMaterial(
                                data: doc.data(),
                                reference: doc.reference,
                              ),
                            ),
                          ),
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            if (_hasPdf(doc.data()))
                              const Chip(label: Text('PDF')),
                            if (_hasNotes(doc.data()))
                              const Chip(label: Text('Notes')),
                            if (_hasLink(doc.data()))
                              const Chip(label: Text('Link')),
                          ],
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed:
                                cache ||
                                    pending ||
                                    doc.metadata.hasPendingWrites
                                ? null
                                : () {
                                    widget.onDelete(doc);
                                  },
                            icon: const Icon(Icons.delete_outline),
                            label: const Text('Remove'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              const Text(
                'Only resources you published are shown. Publication requires a current verified course assignment. PDFs remain limited to 750 KB.',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReadMaterial extends StatelessWidget {
  final Map<String, dynamic> data;
  final DocumentReference<Map<String, dynamic>> reference;
  const _ReadMaterial({required this.data, required this.reference});
  @override
  Widget build(BuildContext context) {
    final link = _https(_str(data['url']));
    return Scaffold(
      backgroundColor: _canvas,
      appBar: AppBar(
        backgroundColor: _canvas,
        title: const Text('Read resource'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            _str(data['subjectName']),
            style: const TextStyle(color: _accent, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Text(
            _str(data['title']),
            style: const TextStyle(
              fontSize: 30,
              color: _ink,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(_date(data['createdAt'])),
          const Divider(height: 40, color: _line),
          if (_str(data['notes']).isNotEmpty)
            SelectableText(
              _str(data['notes']),
              style: const TextStyle(fontSize: 16, height: 1.6, color: _ink),
            ),
          if (_str(data['pdfName']).isNotEmpty) ...[
            const SizedBox(height: 20),
            _PdfDownload(
              reference: reference,
              fileName: _str(data['pdfName']),
              expectedSize: data['pdfSize'],
            ),
          ],
          if (link != null) ...[
            const SizedBox(height: 20),
            SelectableText(link.toString()),
            OutlinedButton.icon(
              icon: const Icon(Icons.open_in_new),
              label: const Text('Open external resource'),
              onPressed: () async {
                try {
                  final ok = await launchUrl(
                    link,
                    mode: LaunchMode.externalApplication,
                  );
                  if (!ok && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Unable to open link.')),
                    );
                  }
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Unable to open link.')),
                    );
                  }
                }
              },
            ),
            const Text(
              'External access and download permissions are managed by the link owner.',
            ),
          ],
        ],
      ),
    );
  }
}

class _PdfDownload extends StatefulWidget {
  final DocumentReference<Map<String, dynamic>> reference;
  final String fileName;
  final dynamic expectedSize;
  const _PdfDownload({
    required this.reference,
    required this.fileName,
    required this.expectedSize,
  });
  @override
  State<_PdfDownload> createState() => _PdfDownloadState();
}

class _PdfDownloadState extends State<_PdfDownload> {
  bool _saving = false;
  Future<void> _download() async {
    if (_saving) {
      return;
    }
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      return;
    }
    setState(() => _saving = true);
    try {
      final snapshot = await widget.reference
          .collection('attachments')
          .doc('pdf')
          .get(const GetOptions(source: Source.server));
      final blob = snapshot.data()?['bytes'];
      if (blob is! Blob ||
          blob.bytes.length != widget.expectedSize ||
          blob.bytes.length > _maxPdfBytes ||
          !_isPdf(blob.bytes)) {
        throw StateError('PDF unavailable or invalid.');
      }
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != uid) {
        return;
      }
      final saved = await FilePicker.saveFile(
        fileName: _pdfName(widget.fileName),
        bytes: blob.bytes,
        mimeType: 'application/pdf',
        dialogTitle: 'Save study material',
      );
      if (mounted && saved != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('PDF saved. Open it from your Files app.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not save PDF: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        widget.fileName,
        style: const TextStyle(fontWeight: FontWeight.bold, color: _ink),
      ),
      OutlinedButton.icon(
        onPressed: _saving ? null : _download,
        icon: const Icon(Icons.download),
        label: Text(_saving ? 'Downloading...' : 'Download PDF'),
      ),
    ],
  );
}

class _Assignment {
  final String className, subjectId, subjectName;
  const _Assignment(this.className, this.subjectId, this.subjectName);
}

class _PublishMaterial extends StatefulWidget {
  final String uid;
  const _PublishMaterial({required this.uid});
  @override
  State<_PublishMaterial> createState() => _PublishMaterialState();
}

class _PublishMaterialState extends State<_PublishMaterial> {
  final _title = TextEditingController(),
      _notes = TextEditingController(),
      _url = TextEditingController();
  late Future<List<_Assignment>> _assignments;
  _Assignment? _selected;
  bool _busy = false;
  bool _picking = false;
  Uint8List? _pdf;
  String _fileName = '';
  String? _error;
  Future<void> _pickPdf({bool browseAll = false}) async {
    if (_busy || _picking) {
      return;
    }
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: 'Select PDF',
        type: browseAll ? FileType.any : FileType.custom,
        allowedExtensions: browseAll ? null : ['pdf'],
      );
      if (file == null || !mounted) {
        return;
      }
      if (!file.name.toLowerCase().endsWith('.pdf')) {
        throw StateError('Choose a PDF file.');
      }
      if (await file.length() > _maxPdfBytes) {
        throw StateError(
          'PDF exceeds 750 KB. Compress it or use an HTTPS link.',
        );
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > _maxPdfBytes || !_isPdf(bytes)) {
        throw StateError('Invalid PDF or file exceeds 750 KB.');
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _pdf = bytes;
        _fileName = _pdfName(file.name);
        if (_title.text.trim().isEmpty) {
          _title.text = _fileName.substring(0, _fileName.length - 4);
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'PDF selection failed: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _picking = false);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _assignments = _load();
  }

  Future<List<_Assignment>> _load() async {
    final courses = await TeachingAssignmentService.load(widget.uid);
    return courses
        .map((a) => _Assignment(a.className, a.subjectId, a.subjectName))
        .toList();
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final a = _selected;
    final title = _title.text.trim(),
        notes = _notes.text.trim(),
        url = _url.text.trim();
    if (_busy || _picking) {
      return;
    }
    final pdf = _pdf;
    final fileName = _fileName;
    if (a == null ||
        title.isEmpty ||
        (notes.isEmpty && url.isEmpty && pdf == null) ||
        title.length > 150 ||
        notes.length > 20000 ||
        url.length > 2048 ||
        (url.isNotEmpty && _https(url) == null)) {
      setState(
        () => _error =
            'Select a course, enter a title and attach a PDF, notes or a valid HTTPS link.',
      );
      return;
    }
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Publish resource?'),
        content: Text(
          'Share "$title" with ${a.className} for ${a.subjectName}? Only share materials you are authorized to distribute.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Publish'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted || _busy || _picking) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (FirebaseAuth.instance.currentUser?.uid != widget.uid) {
        throw StateError('Account changed.');
      }
      final db = FirebaseFirestore.instance;
      final ref = db.collection('study_materials').doc();
      final batch = db.batch();
      batch.set(ref, {
        'className': a.className,
        'subjectId': a.subjectId,
        'subjectName': a.subjectName,
        'teacherUid': widget.uid,
        'title': title,
        'notes': notes,
        'url': url,
        'createdAt': FieldValue.serverTimestamp(),
        if (pdf != null) ...{'pdfName': fileName, 'pdfSize': pdf.length},
      });
      if (pdf != null) {
        batch.set(ref.collection('attachments').doc('pdf'), {
          'bytes': Blob(pdf),
        });
      }
      await batch.commit();
      if (mounted) {
        Navigator.pop(context, true);
      }
    } on FirebaseException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.code == 'permission-denied'
              ? 'Publication denied. Reload courses and ask your Mentor to verify the current class and subject assignment.'
              : 'Publication failed (${e.code}). Your inputs are retained; check your connection and try again.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error =
              'Publication failed. Your inputs are retained. Check your connection and try again.';
        });
      }
    }
  }

  void _reloadCourses() {
    if (_busy || _picking) {
      return;
    }
    setState(() {
      _selected = null;
      _error = null;
      _assignments = _load();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _canvas,
    appBar: AppBar(
      backgroundColor: _canvas,
      foregroundColor: _ink,
      title: const Text('Publish material'),
    ),
    body: FutureBuilder<List<_Assignment>>(
      future: _assignments,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError || !snap.hasData) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline, size: 36, color: _accent),
                  const SizedBox(height: 12),
                  const Text(
                    'Could not load your teaching assignments. Check your connection and verified teacher access.',
                    textAlign: TextAlign.center,
                  ),
                  TextButton(
                    onPressed: _reloadCourses,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          );
        }
        final assignments = snap.data!;
        if (assignments.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.calendar_today, size: 36, color: _accent),
                  const SizedBox(height: 12),
                  const Text(
                    'No verified class-subject assignments. Ask your Mentor to edit and save your assigned subjects.',
                    style: TextStyle(fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Ask Class Mentor to assign you to a subject and publish the class timetable, then reload.',
                    textAlign: TextAlign.center,
                  ),
                  TextButton(
                    onPressed: _reloadCourses,
                    child: const Text('Reload assigned courses'),
                  ),
                ],
              ),
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Share a learning resource',
              style: TextStyle(
                fontSize: 28,
                color: _ink,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Choose your class and subject, add a PDF, notes or link, then publish.',
              style: TextStyle(color: _ink),
            ),
            const SizedBox(height: 20),
            DropdownButtonFormField<_Assignment>(
              key: ObjectKey(assignments),
              initialValue: _selected,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Class and subject',
                border: OutlineInputBorder(),
              ),
              items: assignments
                  .map(
                    (a) => DropdownMenuItem(
                      value: a,
                      child: Text(
                        '${a.className} / ${a.subjectName}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: _busy || _picking
                  ? null
                  : (v) => setState(() => _selected = v),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _busy || _picking ? null : _reloadCourses,
                icon: const Icon(Icons.refresh),
                label: const Text('Reload courses'),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _title,
              enabled: !_busy && !_picking,
              maxLength: 150,
              decoration: const InputDecoration(
                labelText: 'Material title',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                border: Border.all(color: _line),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.picture_as_pdf, color: _accent, size: 32),
                  const SizedBox(height: 8),
                  const Text(
                    'PDF attachment (optional)',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.bold, color: _ink),
                  ),
                  const Text('Maximum 750 KB', textAlign: TextAlign.center),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _busy || _picking ? null : () => _pickPdf(),
                    icon: const Icon(Icons.attach_file),
                    label: Text(
                      _picking
                          ? 'Selecting PDF...'
                          : (_pdf == null ? 'Choose PDF' : 'Replace PDF'),
                    ),
                  ),
                  TextButton(
                    onPressed: _busy || _picking
                        ? null
                        : () => _pickPdf(browseAll: true),
                    child: const Text('PDF not visible? Browse all files'),
                  ),
                  if (_pdf != null)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.picture_as_pdf, color: _accent),
                      title: Text(_fileName),
                      subtitle: Text(
                        '${(_pdf!.length / 1024).toStringAsFixed(1)} KB',
                      ),
                      trailing: IconButton(
                        tooltip: 'Remove attachment',
                        onPressed: _busy || _picking
                            ? null
                            : () => setState(() {
                                _pdf = null;
                                _fileName = '';
                                _error = null;
                              }),
                        icon: const Icon(Icons.close),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _notes,
              enabled: !_busy && !_picking,
              minLines: 3,
              maxLines: 12,
              maxLength: 20000,
              decoration: const InputDecoration(
                labelText: 'Notes or instructions (optional)',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _url,
              enabled: !_busy && !_picking,
              maxLength: 2048,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'HTTPS resource link (optional)',
                hintText: 'https://...',
                border: OutlineInputBorder(),
              ),
            ),
            const Text(
              'For larger files, use a shared HTTPS link. Only share resources you are authorized to distribute.',
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(_error!, style: const TextStyle(color: Colors.red)),
              ),
            const SizedBox(height: 16),
            if (_busy)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: LinearProgressIndicator(),
              ),
            FilledButton(
              onPressed: _busy || _picking ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: Colors.white,
              ),
              child: Text(_busy ? 'Publishing...' : 'Publish to class'),
            ),
          ],
        );
      },
    ),
  );
}
