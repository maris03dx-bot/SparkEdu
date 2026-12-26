import 'package:material_ui/material_ui.dart';

import '../../services/career_ai_service.dart';
import 'widgets/career_workspace.dart';

class PlacementReadinessScreen extends StatefulWidget {
  const PlacementReadinessScreen({super.key});

  @override
  State<PlacementReadinessScreen> createState() =>
      _PlacementReadinessScreenState();
}

class _PlacementReadinessScreenState
    extends CareerWorkspaceState<PlacementReadinessScreen> {
  @override
  Color get accent => CareerTheme.green;

  final _role = TextEditingController();

  String _days = '14';
  String _planRole = '';

  final Set<int> _checked = {};

  Map<String, dynamic>? _plan;

  static const _items = [
    (
      title: 'Resume prepared',
      detail: 'Accurate, relevant resume ready to review.',
      icon: Icons.description_outlined,
    ),
    (
      title: 'Technical fundamentals',
      detail: 'Revised core concepts for the target role.',
      icon: Icons.code,
    ),
    (
      title: 'Aptitude preparation',
      detail: 'Practiced reasoning and quantitative skills.',
      icon: Icons.calculate_outlined,
    ),
    (
      title: 'Problem solving',
      detail: 'Completed role-relevant practice exercises.',
      icon: Icons.psychology_outlined,
    ),
    (
      title: 'Project portfolio',
      detail: 'Prepared projects and explanations.',
      icon: Icons.folder_special_outlined,
    ),
    (
      title: 'Communication skills',
      detail: 'Practiced introducing yourself clearly.',
      icon: Icons.record_voice_over_outlined,
    ),
    (
      title: 'Mock interviews',
      detail: 'Completed technical or HR interview practice.',
      icon: Icons.groups_outlined,
    ),
    (
      title: 'Application preparation',
      detail: 'Reviewed official eligibility and documents.',
      icon: Icons.fact_check_outlined,
    ),
  ];

  @override
  void dispose() {
    _role.dispose();
    super.dispose();
  }

  Future<void> _generatePlan() async {
    if (!requireText(_role.text, 'your target job role')) {
      return;
    }

    final role = _role.text.trim();

    final completed = <String>[];
    final pending = <String>[];

    for (int i = 0; i < _items.length; i++) {
      if (_checked.contains(i)) {
        completed.add(_items[i].title);
      } else {
        pending.add(_items[i].title);
      }
    }

    await request(
      feature: 'Placement Preparation Plan',
      instructions: '''
Create a realistic placement preparation plan.

Use the student's self-reported checklist.

Prioritize unfinished tasks without assuming
that completed tasks demonstrate mastery.

Create exactly three sequential preparation stages.

Each stage must include:
- title
- schedule
- activities
- completionCriteria

Keep the plan within the available days.

Provide practical resume, portfolio,
interview and application advice.

Do not request sensitive personal data.
Do not invent actual company eligibility rules.
Do not guarantee placement or hiring success.
''',
      inputs: {
        'targetRole': role,
        'availableDays': _days,
        'selfReportedCompleted': completed.join(', '),
        'pendingActivities': pending.join(', '),
      },
      schema: {
        'summary': '',
        'stages': [
          {
            'title': '',
            'schedule': '',
            'activities': '',
            'completionCriteria': '',
          },
        ],
        'resumeAdvice': '',
        'applicationAdvice': '',
      },
      validate: (data) {
        CareerAIService.requireCount(data, 'stages', 3);
      },
      onSuccess: (data) {
        _plan = data;
        _planRole = role;
      },
    );
  }

  Widget _readiness() {
    final progress = _checked.length / _items.length;

    return panel(
      'Your preparation checklist',
      Icons.analytics_outlined,
      Column(
        children: [
          SizedBox(
            width: 135,
            height: 135,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 11,
                    color: accent,
                    backgroundColor: const Color(0xFFE4F3EA),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${(progress * 100).round()}%',
                      style: TextStyle(
                        color: accent,
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Text('Completed'),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            '${_checked.length}/${_items.length} '
            'activities completed',
          ),
          const SizedBox(height: 8),
          const Text(
            'Self-reported preparation progress. '
            'Not a hiring probability or verified '
            'placement readiness score.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey, fontSize: 12, height: 1.5),
          ),
          const Divider(height: 30),
          ...List.generate(_items.length, (index) {
            final item = _items[index];

            return CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              secondary: Icon(item.icon, color: accent),
              title: Text(item.title),
              subtitle: Text(item.detail),
              value: _checked.contains(index),
              onChanged: busy
                  ? null
                  : (checked) {
                      setState(() {
                        if (checked == true) {
                          _checked.add(index);
                        } else {
                          _checked.remove(index);
                        }

                        _plan = null;
                      });
                    },
            );
          }),
        ],
      ),
    );
  }

  Widget _results() {
    final stages = (_plan!['stages'] as List).cast<Map<String, dynamic>>();

    return Column(
      children: [
        panel(
          'Preparation plan: $_planRole',
          Icons.event_note,
          SelectableText(_plan!['summary'] as String),
        ),
        ...List.generate(stages.length, (index) {
          final stage = stages[index];

          return panel(
            'Stage ${index + 1}: ${stage['title']}',
            Icons.flag_outlined,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                section('Schedule', stage['schedule'] as String),
                section('Activities', stage['activities'] as String),
                section(
                  'Completion criteria',
                  stage['completionCriteria'] as String,
                ),
              ],
            ),
          );
        }),
        panel(
          'Resume preparation',
          Icons.description_outlined,
          SelectableText(_plan!['resumeAdvice'] as String),
        ),
        panel(
          'Application preparation',
          Icons.work_outline,
          SelectableText(_plan!['applicationAdvice'] as String),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return page(
      'Placement Readiness',
      'Organize your placement preparation '
          'and identify your next actions.',
      Icons.work_outline,
      [
        _readiness(),
        panel(
          'Personalized action plan',
          Icons.calendar_month_outlined,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              field(
                _role,
                'Target job role',
                'Example: Graduate Software Engineer',
              ),
              choices(
                'Available preparation days',
                ['7', '14', '30', '60'],
                _days,
                (v) => _days = v,
              ),
              action(
                'Generate placement plan',
                Icons.auto_awesome,
                _generatePlan,
              ),
            ],
          ),
        ),
        if (_plan != null) _results(),
      ],
    );
  }
}
