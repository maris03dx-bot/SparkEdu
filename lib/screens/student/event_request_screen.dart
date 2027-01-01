import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

const _paper = Color(0xFFF8F5EF);
const _ink = Color(0xFF252B32);
const _green = Color(0xFF29482D);

class EventRequestScreen extends StatefulWidget {
  const EventRequestScreen({super.key});
  @override
  State<EventRequestScreen> createState() => _EventRequestScreenState();
}

class _EventRequestScreenState extends State<EventRequestScreen> {
  final _title = TextEditingController();
  final _venue = TextEditingController();
  final _people = TextEditingController();
  final _description = TextEditingController();
  final _form = GlobalKey<FormState>();
  String _category = 'Technical';
  DateTime? _day;
  TimeOfDay? _time;
  bool _busy = false;
  String? _error;
  String _s(Object? v) => v?.toString().trim() ?? '';
  DateTime get _collegeNow =>
      DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
  @override
  void dispose() {
    _title.dispose();
    _venue.dispose();
    _people.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final n = _collegeNow;
    final today = DateTime(n.year, n.month, n.day);
    final chosen = await showDatePicker(
      context: context,
      initialDate: _day != null && !_day!.isBefore(today) ? _day! : today,
      firstDate: today,
      lastDate: DateTime(today.year + 4, 12, 31),
    );
    if (mounted && chosen != null) {
      setState(() => _day = chosen);
    }
  }

  Future<void> _pickTime() async {
    final n = _collegeNow;
    final chosen = await showTimePicker(
      context: context,
      initialTime: _time ?? TimeOfDay(hour: n.hour, minute: n.minute),
    );
    if (mounted && chosen != null) {
      setState(() => _time = chosen);
    }
  }

  Future<void> _submit() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) {
      return;
    }
    final day = _day;
    final time = _time;
    if (day == null || time == null) {
      setState(() => _error = 'Choose an event date and time.');
      return;
    }
    final event = DateTime.utc(
      day.year,
      day.month,
      day.day,
      time.hour,
      time.minute,
    ).subtract(const Duration(hours: 5, minutes: 30));
    if (!event.isAfter(DateTime.now().toUtc())) {
      setState(() => _error = 'Choose a future event date and time.');
      return;
    }
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      setState(() => _error = 'Sign in as a student first.');
      return;
    }
    final title = _title.text.trim();
    final venue = _venue.text.trim();
    final people = int.parse(_people.text.trim());
    final description = _description.text.trim();
    final category = _category;
    setState(() {
      _busy = true;
      _error = null;
    });
    FocusScope.of(context).unfocus();
    try {
      final db = FirebaseFirestore.instance;
      final p =
          (await db
                  .collection('security_profiles')
                  .doc(uid)
                  .get(const GetOptions(source: Source.server)))
              .data();
      if (p == null || p['uid'] != uid || p['role'] != 'Student') {
        throw StateError('Verified student profile required.');
      }
      final name = _s(p['studentName']);
      final register = _s(p['registerNo']);
      final className = _s(p['className']);
      if ([name, register, className].any((s) => s.isEmpty)) {
        throw StateError('Student profile incomplete. Contact your Mentor.');
      }
      final c =
          (await db
                  .collection('classes')
                  .doc(className)
                  .get(const GetOptions(source: Source.server)))
              .data();
      if (c == null ||
          c['className'] != className ||
          ['department', 'year', 'section'].any((k) => _s(c[k]).isEmpty)) {
        throw StateError('Class information incomplete. Contact your Mentor.');
      }
      if (!mounted || FirebaseAuth.instance.currentUser?.uid != uid) {
        return;
      }
      await db.collection('event_requests').add({
        'title': title,
        'category': category,
        'eventDate': Timestamp.fromDate(event),
        'venue': venue,
        'expectedParticipants': people,
        'description': description,
        'studentUid': uid,
        'studentName': name,
        'registerNo': register,
        'studentId': register,
        'className': className,
        'department': _s(c['department']),
        'year': _s(c['year']),
        'section': _s(c['section']),
        'mentorStatus': 'Pending',
        'deanStatus': 'Pending',
        'status': 'Pending Mentor Approval',
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Proposal submitted to Mentor.')),
      );
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is StateError
              ? e.message.toString()
              : 'Could not submit proposal. Check connection and access, then retry.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Widget _field(
    TextEditingController controller,
    String label,
    int max, {
    int lines = 1,
    bool numeric = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 15),
    child: TextFormField(
      controller: controller,
      enabled: !_busy,
      maxLength: max,
      maxLines: lines,
      keyboardType: numeric ? TextInputType.number : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      validator: (value) {
        final v = value?.trim() ?? '';
        if (v.isEmpty) {
          return 'Required';
        }
        if (numeric && ((int.tryParse(v) ?? 0) <= 0)) {
          return 'Enter a positive whole number';
        }
        return null;
      },
    ),
  );
  @override
  Widget build(BuildContext context) => Theme(
    data: ThemeData.light().copyWith(
      colorScheme: ColorScheme.fromSeed(seedColor: _green),
    ),
    child: Scaffold(
      backgroundColor: _paper,
      appBar: AppBar(
        backgroundColor: _paper,
        foregroundColor: _ink,
        title: const Text('New event proposal'),
      ),
      body: PopScope(
        canPop: !_busy,
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text(
                'Make it happen',
                style: TextStyle(
                  color: _green,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Text(
                'Tell your Mentor about the event you want to organize.',
              ),
              const SizedBox(height: 22),
              _field(_title, 'Event title', 150),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(
                  labelText: 'Category',
                  border: OutlineInputBorder(),
                ),
                items:
                    [
                          'Technical',
                          'Cultural',
                          'Sports',
                          'Workshop',
                          'Seminar',
                          'Other',
                        ]
                        .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                        .toList(),
                onChanged: _busy
                    ? null
                    : (s) {
                        if (s != null) {
                          setState(() => _category = s);
                        }
                      },
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _busy ? null : _pickDate,
                icon: const Icon(Icons.calendar_today),
                label: Text(
                  _day == null
                      ? 'Choose event date'
                      : DateFormat('d MMM yyyy').format(_day!),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _pickTime,
                icon: const Icon(Icons.access_time),
                label: Text(
                  _time == null
                      ? 'Choose time (IST)'
                      : '${_time!.format(context)} IST',
                ),
              ),
              const SizedBox(height: 16),
              _field(_venue, 'Venue', 200),
              _field(_people, 'Expected participants', 9, numeric: true),
              _field(_description, 'Event description', 3000, lines: 5),
              const Text(
                'Approval: Mentor first, then Associate Dean. Event approval is separate from OD.',
              ),
              const SizedBox(height: 15),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: _busy
                      ? const Text('Submitting...')
                      : const Text('Submit proposal'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
