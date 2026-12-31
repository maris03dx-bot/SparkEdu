import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../services/study_planner_service.dart';
import '../services/spark_ai_service.dart';

const _purple = Color(0xFF6B4FD3);
const _background = Color(0xFFF7F5FA);
const _green = Color(0xFF15966B);
const _red = Color(0xFFB94040);

class StudyPlannerScreen extends StatefulWidget {
  const StudyPlannerScreen({super.key});

  @override
  State<StudyPlannerScreen> createState() => _StudyPlannerScreenState();
}

class _StudyPlannerScreenState extends State<StudyPlannerScreen> {
  final _subjects = TextEditingController();
  final _weakTopics = TextEditingController();

  DateTime _now = DateTime.now();
  DateTime? _examDate;

  TimeOfDay _examTime = const TimeOfDay(hour: 9, minute: 0);

  TimeOfDay _studyStart = const TimeOfDay(hour: 18, minute: 0);

  double _hours = 3;

  String _priority = 'Difficult subjects first';

  Timer? _clock;

  SmartStudyPlan? _plan;

  final Set<String> _completed = {};

  bool _loading = false;
  bool _settingsChanged = false;

  String? _error;

  int _selectedDay = 0;

  @override
  void initState() {
    super.initState();

    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {
          _now = DateTime.now();
        });
      }
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    _subjects.dispose();
    _weakTopics.dispose();
    super.dispose();
  }

  DateTime? get _examAt {
    final date = _examDate;

    if (date == null) {
      return null;
    }

    return DateTime(
      date.year,
      date.month,
      date.day,
      _examTime.hour,
      _examTime.minute,
    );
  }

  String _date(DateTime value) {
    return DateFormat('EEE, dd MMM yyyy').format(value);
  }

  String _time(DateTime value) {
    return DateFormat('hh:mm a').format(value);
  }

  String _sessionKey(StudySession session) {
    return session.start.toIso8601String();
  }

  void _changed() {
    _error = null;

    if (_plan != null) {
      _settingsChanged = true;
    }
  }

  // ========================================
  // DATE AND TIME PICKERS
  // ========================================

  Future<void> _pickExamDate() async {
    final now = DateTime.now();

    final today = DateTime(now.year, now.month, now.day);

    final last = DateTime(now.year + 2, now.month, now.day);

    final existing = _examDate;

    final initial =
        existing != null && !existing.isBefore(today) && !existing.isAfter(last)
        ? existing
        : today;

    final selected = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: last,
    );

    if (!mounted || selected == null) {
      return;
    }

    setState(() {
      _examDate = selected;
      _changed();
    });
  }

  Future<void> _pickTime(bool exam) async {
    final selected = await showTimePicker(
      context: context,
      initialTime: exam ? _examTime : _studyStart,
    );

    if (!mounted || selected == null) {
      return;
    }

    setState(() {
      if (exam) {
        _examTime = selected;
      } else {
        _studyStart = selected;
      }

      _changed();
    });
  }

  // ========================================
  // GENERATE PLAN
  // ========================================

  Future<void> _generate() async {
    if (_loading) {
      return;
    }

    final exam = _examAt;

    if (exam == null || !exam.isAfter(DateTime.now())) {
      setState(() {
        _error =
            'Select a future examination '
            'date and time.';
      });
      return;
    }

    final subjects = _subjects.text
        .split(RegExp(r'[\n,]+'))
        .map((subject) => subject.trim())
        .where((subject) => subject.isNotEmpty)
        .toList();

    if (subjects.isEmpty) {
      setState(() {
        _error = 'Enter at least one subject.';
      });
      return;
    }

    if (_completed.isNotEmpty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Replace study plan?'),
          content: const Text(
            'Generating a new plan will reset '
            'the current completion checklist '
            'if generation succeeds.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Generate'),
            ),
          ],
        ),
      );

      if (!mounted || confirmed != true || _loading) {
        return;
      }
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final result = await StudyPlannerService.generateSmartPlan(
        subjects: subjects,
        weakTopics: _weakTopics.text.trim(),
        priority: _priority,
        examAt: exam,
        dailyMinutes: (_hours * 60).round(),
        startHour: _studyStart.hour,
        startMinute: _studyStart.minute,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _plan = result;
        _completed.clear();
        _selectedDay = 0;
        _settingsChanged = false;
      });
    } on SparkAIException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
        });
      }
    } on FormatException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error =
              'Unable to generate the study plan. '
              'Check your connection and try again.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  // ========================================
  // COPY PLAN
  // ========================================

  Future<void> _copyPlan() async {
    final plan = _plan;

    if (plan == null) {
      return;
    }

    final buffer = StringBuffer()
      ..writeln('SparkEdu AI Study Plan')
      ..writeln(
        'Exam: ${_date(plan.examAt)} '
        '${_time(plan.examAt)}',
      )
      ..writeln(
        'Created: ${_date(plan.createdAt)} '
        '${_time(plan.createdAt)}',
      );

    for (final day in plan.days) {
      buffer
        ..writeln()
        ..writeln(_date(day.date));

      for (final session in day.sessions) {
        final status = session.isBreak
            ? 'BREAK'
            : _completed.contains(_sessionKey(session))
            ? 'DONE'
            : 'TODO';

        buffer.writeln(
          '[$status] ${_time(session.start)} - '
          '${_time(session.end)}: '
          '${session.subject} - ${session.task}',
        );
      }
    }

    try {
      await Clipboard.setData(ClipboardData(text: buffer.toString()));

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Study plan copied.')));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to copy study plan.')),
        );
      }
    }
  }

  // ========================================
  // SHARED UI
  // ========================================

  Widget _panel(String title, Widget child) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE8E3F1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  InputDecoration _decoration(String hint) {
    return InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: _background,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    );
  }

  // ========================================
  // LIVE DATE AND TIME
  // ========================================

  Widget _header() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(23),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF5535B0), Color(0xFF9276E8)],
        ),
        borderRadius: BorderRadius.circular(23),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.calendar_month, color: Colors.white, size: 42),
          const SizedBox(height: 12),
          const Text(
            'Plan smarter. Study better.',
            style: TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            DateFormat('hh:mm:ss a').format(_now),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 30,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            DateFormat('EEEE, dd MMMM yyyy').format(_now),
            style: const TextStyle(color: Colors.white, fontSize: 16),
          ),
          const SizedBox(height: 5),
          Text(
            'Device local time: ${_now.timeZoneName}',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }

  // ========================================
  // LIVE EXAM COUNTDOWN
  // ========================================

  Widget _countdown() {
    final exam = _examAt;

    if (exam == null) {
      return const SizedBox.shrink();
    }

    final remaining = exam.difference(_now);

    if (remaining.inSeconds <= 0) {
      return _panel(
        'Exam countdown',
        const Text(
          'The selected exam time has passed.',
          style: TextStyle(color: _red),
        ),
      );
    }

    return _panel(
      'Exam countdown',
      Column(
        children: [
          Row(
            children: [
              Expanded(child: _counter('${remaining.inDays}', 'Days')),
              Expanded(child: _counter('${remaining.inHours % 24}', 'Hours')),
              Expanded(
                child: _counter('${remaining.inMinutes % 60}', 'Minutes'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text('${_date(exam)} at ${_time(exam)}', textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Widget _counter(String value, String label) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            color: _purple,
            fontSize: 29,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(label),
      ],
    );
  }

  // ========================================
  // PLANNER SETTINGS
  // ========================================

  Widget _settings() {
    return _panel(
      'Customize your study plan',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Subjects', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          TextField(
            controller: _subjects,
            enabled: !_loading,
            minLines: 3,
            maxLines: 6,
            maxLength: 800,
            onChanged: (_) {
              setState(_changed);
            },
            decoration: _decoration('Enter one subject per line...'),
          ),
          const SizedBox(height: 12),
          const Text(
            'Exam date and time',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.calendar_today, color: _purple),
            title: Text(
              _examDate == null ? 'Select examination date' : _date(_examDate!),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: _loading ? null : _pickExamDate,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.access_time, color: _purple),
            title: const Text('Examination time'),
            subtitle: Text(_examTime.format(context)),
            onTap: _loading ? null : () => _pickTime(true),
          ),
          const Divider(height: 28),
          Text(
            'Daily available time: '
            '${_hours.toStringAsFixed(1)} hours',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          Slider(
            min: 1,
            max: 8,
            divisions: 14,
            value: _hours,
            activeColor: _purple,
            label: '${_hours.toStringAsFixed(1)} hours',
            onChanged: _loading
                ? null
                : (value) {
                    setState(() {
                      _hours = value;
                      _changed();
                    });
                  },
          ),
          const Text(
            'Available time includes study breaks.',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.schedule, color: _purple),
            title: const Text('Daily study start time'),
            subtitle: Text(_studyStart.format(context)),
            onTap: _loading ? null : () => _pickTime(false),
          ),
          const Divider(height: 28),
          const Text(
            'Weak topics or syllabus (optional)',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _weakTopics,
            enabled: !_loading,
            minLines: 3,
            maxLines: 6,
            maxLength: 1500,
            onChanged: (_) {
              setState(_changed);
            },
            decoration: _decoration('Topics requiring additional practice...'),
          ),
          const SizedBox(height: 10),
          const Text(
            'Study priority',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children:
                [
                  'Difficult subjects first',
                  'Equal subject allocation',
                  'Revision focused',
                ].map((priority) {
                  return ChoiceChip(
                    label: Text(priority),
                    selected: _priority == priority,
                    onSelected: _loading
                        ? null
                        : (_) {
                            setState(() {
                              _priority = priority;
                              _changed();
                            });
                          },
                  );
                }).toList(),
          ),
          const SizedBox(height: 15),
          const Text(
            'The planner generates up to seven days '
            'at a time. Enter only academic information, '
            'not private student records.',
            style: TextStyle(color: Colors.grey, fontSize: 12, height: 1.5),
          ),
        ],
      ),
    );
  }

  // ========================================
  // PROGRESS TRACKING
  // ========================================

  Widget _progress(SmartStudyPlan plan) {
    final tasks = plan.days
        .expand((day) => day.sessions)
        .where((session) => !session.isBreak)
        .toList();

    final done = tasks.where((session) {
      return _completed.contains(_sessionKey(session));
    }).length;

    final progress = tasks.isEmpty ? 0.0 : done / tasks.length;

    return _panel(
      'Study progress',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${(progress * 100).round()}%',
            style: const TextStyle(
              color: _purple,
              fontSize: 32,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text('$done of ${tasks.length} tasks completed'),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: progress,
            minHeight: 9,
            color: _purple,
            backgroundColor: const Color(0xFFECE6FA),
          ),
        ],
      ),
    );
  }

  // ========================================
  // INDIVIDUAL STUDY SESSION
  // ========================================

  Widget _sessionCard(StudySession session) {
    final key = _sessionKey(session);
    final completed = _completed.contains(key);
    final expired = session.end.isBefore(_now);

    final color = session.isBreak || completed ? _green : _purple;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: session.isBreak ? const Color(0xFFEAF7F0) : _background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 4,
            height: 65,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_time(session.start)} - '
                  '${_time(session.end)}',
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  session.subject,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    decoration: completed ? TextDecoration.lineThrough : null,
                  ),
                ),
                const SizedBox(height: 5),
                Text(session.task),
                const SizedBox(height: 5),
                Text(
                  '${session.minutes} minutes'
                  '${expired && !completed && !session.isBreak ? ' - Time elapsed' : ''}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
          if (session.isBreak)
            const Icon(Icons.coffee_outlined, color: _green)
          else
            Checkbox(
              value: completed,
              activeColor: _green,
              onChanged: _loading
                  ? null
                  : (value) {
                      setState(() {
                        if (value == true) {
                          _completed.add(key);
                        } else {
                          _completed.remove(key);
                        }
                      });
                    },
            ),
        ],
      ),
    );
  }

  // ========================================
  // WEEKLY SCHEDULE
  // ========================================

  Widget _schedule(SmartStudyPlan plan) {
    final day = plan.days[_selectedDay];

    return _panel(
      'Your study timetable',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Exam: ${_date(plan.examAt)} '
            '${_time(plan.examAt)}',
          ),
          const SizedBox(height: 12),
          if (_settingsChanged)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'Settings have changed. Generate a new '
                'plan to apply them.',
                style: TextStyle(color: _red),
              ),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: List.generate(plan.days.length, (index) {
              return ChoiceChip(
                label: Text(
                  DateFormat('EEE dd MMM').format(plan.days[index].date),
                ),
                selected: _selectedDay == index,
                onSelected: (_) {
                  setState(() {
                    _selectedDay = index;
                  });
                },
              );
            }),
          ),
          const Divider(height: 28),
          Text(
            _date(day.date),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(
            '${day.studyMinutes} minutes of active study',
            style: const TextStyle(color: _purple),
          ),
          const SizedBox(height: 15),
          for (final session in day.sessions) _sessionCard(session),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _copyPlan,
            icon: const Icon(Icons.copy),
            label: const Text('Copy complete plan'),
          ),
          const SizedBox(height: 10),
          const Text(
            'Completion is tracked locally during '
            'this session. Suggested academic topics '
            'should be checked against your syllabus.',
            style: TextStyle(color: Colors.grey, fontSize: 12, height: 1.5),
          ),
        ],
      ),
    );
  }

  // ========================================
  // COMPLETE STUDY PLANNER SCREEN
  // ========================================

  @override
  Widget build(BuildContext context) {
    final plan = _plan;

    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        title: const Text('AI Study Planner'),
        backgroundColor: _purple,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 850),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _header(),
                  const SizedBox(height: 18),
                  _countdown(),
                  _settings(),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _loading ? null : _generate,
                      icon: const Icon(Icons.auto_awesome),
                      label: Text(
                        _loading
                            ? 'Preparing study plan...'
                            : plan == null
                            ? 'Generate AI Study Plan'
                            : 'Regenerate Study Plan',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _purple,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 56),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_loading)
                    _panel(
                      'Creating your timetable',
                      const Column(
                        children: [
                          LinearProgressIndicator(color: _purple),
                          SizedBox(height: 12),
                          Text(
                            'Calculating available time '
                            'and assigning study tasks...',
                          ),
                        ],
                      ),
                    ),
                  if (_error != null)
                    _panel(
                      'Please check your settings',
                      Text(
                        _error!,
                        style: const TextStyle(color: _red, height: 1.5),
                      ),
                    ),
                  if (plan != null) ...[_progress(plan), _schedule(plan)],
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
