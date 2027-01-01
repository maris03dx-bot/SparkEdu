import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

const _paper = Color(0xFFF7F2F8);
const _ink = Color(0xFF382D3E);
const _plum = Color(0xFF754566);
const _line = Color(0xFFDCCFDF);

class LeaveStatusScreen extends StatelessWidget {
  const LeaveStatusScreen({super.key});

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: FirebaseAuth.instance.authStateChanges(),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final user = snapshot.data;
      if (user == null) {
        return Scaffold(
          appBar: AppBar(title: const Text('Leave history')),
          body: const Center(child: Text('Sign in to continue.')),
        );
      }
      return _LeaveHistoryV2(key: ValueKey(user.uid), uid: user.uid);
    },
  );
}

class _LeaveHistoryV2 extends StatefulWidget {
  const _LeaveHistoryV2({super.key, required this.uid});
  final String uid;
  @override
  State<_LeaveHistoryV2> createState() => _LeaveHistoryV2State();
}

class _LeaveHistoryV2State extends State<_LeaveHistoryV2> {
  late Stream<QuerySnapshot<Map<String, dynamic>>> _current;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _legacy;
  String _filter = 'All';
  @override
  void initState() {
    super.initState();
    _connect();
  }

  void _connect() {
    final ref = FirebaseFirestore.instance.collection('leave_requests');
    _current = ref
        .where('studentUid', isEqualTo: widget.uid)
        .snapshots(includeMetadataChanges: true);
    _legacy = ref
        .where('studentId', isEqualTo: widget.uid)
        .snapshots(includeMetadataChanges: true);
  }

  String _s(Object? value) => value?.toString().trim() ?? '';
  String _status(Map<String, dynamic> d) {
    switch (_s(d['status']).toLowerCase()) {
      case 'approved':
        return 'Approved';
      case 'rejected':
        return 'Rejected';
      case 'pending':
        return 'Pending';
      default:
        return 'Unknown';
    }
  }

  int _time(Object? v) => v is Timestamp ? v.millisecondsSinceEpoch : 0;
  String _date(Object? v, {bool time = false}) => v is Timestamp
      ? DateFormat(
          time ? 'dd MMM yyyy, HH:mm' : 'dd MMM yyyy',
        ).format(v.toDate())
      : 'Not recorded';
  Color _color(String status) {
    switch (status) {
      case 'Approved':
        return const Color(0xFF21734E);
      case 'Rejected':
        return const Color(0xFFA33140);
      case 'Pending':
        return const Color(0xFF8A570C);
      default:
        return _plum;
    }
  }

  Widget _entry(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    final status = _status(d);
    final color = _color(status);
    final reason = _s(d['reason']);
    final submitted = doc.metadata.hasPendingWrites
        ? 'Waiting for sync'
        : _date(d['createdAt'], time: true);
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                child: Icon(
                  status == 'Approved'
                      ? Icons.check
                      : status == 'Rejected'
                      ? Icons.close
                      : Icons.schedule,
                  size: 20,
                  color: Colors.white,
                ),
              ),
              Container(width: 2, height: 80, color: _line),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  status.toUpperCase(),
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${_date(d['fromDate'])} - ${_date(d['toDate'])}',
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  reason.isEmpty ? 'No reason recorded' : reason,
                  style: const TextStyle(color: _ink, height: 1.4),
                ),
                const SizedBox(height: 12),
                Text(
                  'Submitted: $submitted',
                  style: const TextStyle(color: _ink, fontSize: 12),
                ),
                if (status == 'Approved' || status == 'Rejected')
                  Text(
                    'Decision: ${_date(d['updatedAt'], time: true)}',
                    style: const TextStyle(color: _ink, fontSize: 12),
                  ),
                if (status == 'Pending')
                  const Text(
                    'Awaiting Mentor decision',
                    style: TextStyle(color: _ink, fontSize: 12),
                  ),
                if (_s(d['letterImage']).isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Icon(Icons.attachment, color: _plum, size: 16),
                        SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            'Supporting letter attached',
                            style: TextStyle(fontSize: 12, color: _plum),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                const Divider(color: _line),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(
    AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> a,
    AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> b,
  ) {
    if (a.hasError || b.hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Unable to load all leave requests. Check your connection or permissions.',
                textAlign: TextAlign.center,
              ),
              TextButton(
                onPressed: () => setState(_connect),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    if (!a.hasData || !b.hasData) {
      return const Center(child: CircularProgressIndicator());
    }
    final map = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
    for (final doc in [...b.data!.docs, ...a.data!.docs]) {
      final d = doc.data();
      final owner = _s(d['studentUid']);
      if (owner == widget.uid ||
          (owner.isEmpty && d['studentId'] == widget.uid)) {
        map[doc.id] = doc;
      }
    }
    final docs = map.values.toList()
      ..sort(
        (x, y) => _time(
          y.data()['createdAt'],
        ).compareTo(_time(x.data()['createdAt'])),
      );
    final visible = docs
        .where((d) => _filter == 'All' || _status(d.data()) == _filter)
        .toList();
    final cached = a.data!.metadata.isFromCache || b.data!.metadata.isFromCache;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        const Text(
          'APPLICATION JOURNAL',
          style: TextStyle(
            color: _plum,
            fontSize: 11,
            letterSpacing: 2,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          'Your leave history',
          style: TextStyle(
            fontSize: 32,
            color: _ink,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${docs.length} request(s)${cached ? ' - cached data' : ''}',
          style: const TextStyle(color: _ink),
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: ['All', 'Pending', 'Approved', 'Rejected', 'Unknown']
              .map(
                (s) => ChoiceChip(
                  label: Text(s),
                  selected: _filter == s,
                  onSelected: (_) => setState(() => _filter = s),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 24),
        if (visible.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 36),
            child: Text(
              docs.isEmpty
                  ? 'No leave applications found.'
                  : 'No requests match this filter.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: _ink),
            ),
          ),
        ...visible.map(_entry),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: ThemeData.light().copyWith(
      colorScheme: ColorScheme.fromSeed(seedColor: _plum),
    ),
    child: Scaffold(
      backgroundColor: _paper,
      appBar: AppBar(
        backgroundColor: _paper,
        foregroundColor: _ink,
        title: const Text('Leave history'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _current,
        builder: (context, a) =>
            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _legacy,
              builder: (context, b) => _body(a, b),
            ),
      ),
    ),
  );
}
