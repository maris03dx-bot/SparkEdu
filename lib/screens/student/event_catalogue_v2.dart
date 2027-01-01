import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'event_request_screen.dart';

const _paper = Color(0xFFF8F5EF);
const _ink = Color(0xFF252B32);
const _accent = Color(0xFF755326);
String _str(Object? v) => v?.toString().trim() ?? '';
DateTime? _date(Object? v) => v is Timestamp ? v.toDate() : null;
DateTime _ist(DateTime date) =>
    date.toUtc().add(const Duration(hours: 5, minutes: 30));
String _eventTime(DateTime date) =>
    '${DateFormat('d MMM yyyy, h:mm a').format(_ist(date))} IST';
String _status(Map<String, dynamic> d) {
  final s = _str(d['status']);
  if (s == 'Approved') {
    return 'Approved';
  }
  if (s == 'Rejected' || s.startsWith('Rejected by')) {
    return 'Rejected';
  }
  if (s == 'Pending Mentor Approval' || s == 'Pending Dean Approval') {
    return 'Pending';
  }
  return 'Unknown';
}

class EventCatalogueV2 extends StatelessWidget {
  const EventCatalogueV2({super.key, required this.own});
  final bool own;
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: FirebaseAuth.instance.authStateChanges(),
    builder: (context, auth) {
      final user = auth.data;
      if (user == null) {
        return Scaffold(
          appBar: AppBar(title: const Text('Events')),
          body: Center(
            child: Text(
              auth.connectionState == ConnectionState.waiting
                  ? 'Loading account...'
                  : 'Sign in to view events.',
            ),
          ),
        );
      }
      return _Catalogue(
        key: ValueKey('${user.uid}-$own'),
        uid: user.uid,
        own: own,
      );
    },
  );
}

class _Catalogue extends StatefulWidget {
  const _Catalogue({super.key, required this.uid, required this.own});
  final String uid;
  final bool own;
  @override
  State<_Catalogue> createState() => _CatalogueState();
}

class _CatalogueState extends State<_Catalogue> {
  late Stream<QuerySnapshot<Map<String, dynamic>>> _stream;
  String _search = '';
  String _filter = 'All';
  @override
  void initState() {
    super.initState();
    _connect();
  }

  void _connect() {
    final ref = FirebaseFirestore.instance.collection('event_requests');
    _stream =
        (widget.own
                ? ref.where('studentUid', isEqualTo: widget.uid)
                : ref.where('status', isEqualTo: 'Approved'))
            .snapshots(includeMetadataChanges: true);
  }

  Color _color(String s) => s == 'Approved'
      ? const Color(0xFF2B6B42)
      : s == 'Rejected'
      ? const Color(0xFF9B3D32)
      : _accent;
  Widget _entry(Map<String, dynamic> d) {
    final date = _date(d['eventDate']);
    final title = _str(d['title']);
    final category = _str(d['category']);
    final status = _status(d);
    final venue = _str(d['venue']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _details(d),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 64,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFE6A4),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    children: [
                      Text(
                        date == null
                            ? '--'
                            : DateFormat('dd').format(_ist(date)),
                        style: const TextStyle(
                          color: _ink,
                          fontWeight: FontWeight.bold,
                          fontSize: 25,
                        ),
                      ),
                      Text(
                        date == null
                            ? 'TBD'
                            : DateFormat(
                                'MMM',
                              ).format(_ist(date)).toUpperCase(),
                        style: const TextStyle(
                          color: _accent,
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        category.isEmpty ? 'Event' : category,
                        style: const TextStyle(color: _accent, fontSize: 12),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        title.isEmpty ? 'Untitled event' : title,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        venue.isEmpty ? 'Venue not specified' : venue,
                        style: const TextStyle(color: _ink),
                      ),
                      Text(
                        date == null ? 'Date unavailable' : _eventTime(date),
                        style: const TextStyle(color: _ink, fontSize: 12),
                      ),
                      if (widget.own)
                        Text(
                          status,
                          style: TextStyle(
                            color: _color(status),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: _ink),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _details(Map<String, dynamic> d) {
    final date = _date(d['eventDate']);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _str(d['title']).isEmpty ? 'Untitled event' : _str(d['title']),
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 15),
              Text('Category: ${_str(d['category'])}'),
              Text('Date: ${date == null ? 'Unavailable' : _eventTime(date)}'),
              Text('Venue: ${_str(d['venue'])}'),
              Text('Expected participants: ${_str(d['expectedParticipants'])}'),
              const Divider(),
              Text(
                _str(d['description']).isEmpty
                    ? 'No description provided.'
                    : _str(d['description']),
              ),
              if (widget.own) ...[
                const Divider(),
                const Text(
                  'Approval journey',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 19),
                ),
                const SizedBox(height: 10),
                Text(
                  'Mentor: ${_str(d['mentorStatus']).isEmpty ? 'Not recorded' : _str(d['mentorStatus'])}',
                ),
                Text(
                  'Associate Dean: ${_str(d['deanStatus']).isEmpty ? 'Not recorded' : _str(d['deanStatus'])}',
                ),
                Text('Overall: ${_str(d['status'])}'),
              ],
              const SizedBox(height: 16),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: ThemeData.light().copyWith(
      colorScheme: ColorScheme.fromSeed(seedColor: _accent),
    ),
    child: Scaffold(
      backgroundColor: _paper,
      appBar: AppBar(
        backgroundColor: _paper,
        foregroundColor: _ink,
        title: Text(widget.own ? 'My proposals' : 'Campus events'),
        actions: [
          IconButton(
            tooltip: 'Reload',
            onPressed: () => setState(_connect),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _stream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Events could not be loaded. Check your connection or access permissions.',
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
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snapshot.data!.docs
              .map((doc) => doc.data())
              .where((d) => !widget.own || d['studentUid'] == widget.uid)
              .toList();
          docs.sort((a, b) {
            final x = _date(a[widget.own ? 'createdAt' : 'eventDate']);
            final y = _date(b[widget.own ? 'createdAt' : 'eventDate']);
            if (x == null) {
              return y == null ? 0 : 1;
            }
            if (y == null) {
              return -1;
            }
            return widget.own ? y.compareTo(x) : x.compareTo(y);
          });
          final now = DateTime.now();
          final visible = docs.where((d) {
            final hay = [
              'title',
              'category',
              'venue',
            ].map((k) => _str(d[k]).toLowerCase()).join(' ');
            if (!hay.contains(_search.toLowerCase())) {
              return false;
            }
            if (_filter == 'All') {
              return true;
            }
            if (widget.own) {
              return _status(d) == _filter;
            }
            final date = _date(d['eventDate']);
            return date != null &&
                (_filter == 'Upcoming'
                    ? !date.isBefore(now)
                    : date.isBefore(now));
          }).toList();
          return ListView(
            padding: const EdgeInsets.all(18),
            children: [
              Text(
                widget.own ? 'Your ideas, in motion' : 'What is happening?',
                style: const TextStyle(
                  color: _ink,
                  fontSize: 29,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${docs.length} ${widget.own ? 'proposals' : 'approved events'}${snapshot.data!.metadata.isFromCache ? ' - cached data' : ''}',
                style: const TextStyle(color: _accent),
              ),
              const SizedBox(height: 18),
              TextField(
                onChanged: (s) => setState(() => _search = s.trim()),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search events',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children:
                    (widget.own
                            ? [
                                'All',
                                'Pending',
                                'Approved',
                                'Rejected',
                                'Unknown',
                              ]
                            : ['All', 'Upcoming', 'Past'])
                        .map(
                          (s) => ChoiceChip(
                            label: Text(s),
                            selected: _filter == s,
                            onSelected: (_) => setState(() => _filter = s),
                          ),
                        )
                        .toList(),
              ),
              const SizedBox(height: 18),
              if (visible.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Text(
                    'No matching events.',
                    textAlign: TextAlign.center,
                  ),
                ),
              ...visible.map(_entry),
              if (widget.own)
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const EventRequestScreen(),
                    ),
                  ),
                  icon: const Icon(Icons.add),
                  label: const Text('New proposal'),
                ),
            ],
          );
        },
      ),
    ),
  );
}
