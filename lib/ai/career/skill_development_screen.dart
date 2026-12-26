import 'package:material_ui/material_ui.dart';

import '../../services/career_ai_service.dart';
import 'widgets/career_workspace.dart';

class SkillDevelopmentScreen extends StatefulWidget {
  const SkillDevelopmentScreen({super.key});

  @override
  State<SkillDevelopmentScreen> createState() => _SkillDevelopmentScreenState();
}

class _SkillDevelopmentScreenState
    extends CareerWorkspaceState<SkillDevelopmentScreen> {
  @override
  Color get accent => CareerTheme.teal;

  final _career = TextEditingController();
  final _skills = TextEditingController();

  String _focus = 'Balanced';
  String _planCareer = '';

  Map<String, dynamic>? _plan;

  final Set<int> _completed = {};

  @override
  void dispose() {
    _career.dispose();
    _skills.dispose();
    super.dispose();
  }

  Future<void> _analyze() async {
    if (!requireText(_career.text, 'your target career')) {
      return;
    }

    final career = _career.text.trim();

    await request(
      feature: 'Skill Development',
      instructions: '''
Create exactly six distinct skill-development tasks
for the student's target career.

Use their stated existing skills.
Do not assume they have mastered any skill.

For each task include:
- skill
- category
- priority
- reason
- learningActivity
- practicalEvidence

Use High, Medium or Low for priority.

Practical evidence should be a demonstrable
learning outcome, exercise or small project.

Use free or accessible learning activities.

Describe how to verify progress.
Do not invent a professional competency score.
''',
      inputs: {
        'targetCareer': career,
        'existingSkills': _skills.text.trim(),
        'focus': _focus,
      },
      schema: {
        'summary': '',
        'tasks': [
          {
            'skill': '',
            'category': '',
            'priority': '',
            'reason': '',
            'learningActivity': '',
            'practicalEvidence': '',
          },
        ],
        'learningAdvice': '',
      },
      validate: (data) {
        CareerAIService.requireCount(data, 'tasks', 6);
      },
      onSuccess: (data) {
        _plan = data;
        _planCareer = career;
        _completed.clear();
      },
    );
  }

  Widget _task(Map<String, dynamic> task, int index) {
    final completed = _completed.contains(index);

    return panel(
      task['skill'] as String,
      completed ? Icons.check_circle : Icons.school_outlined,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Chip(label: Text(task['category'] as String)),
              Chip(label: Text("${task['priority']} priority")),
            ],
          ),
          const SizedBox(height: 14),
          section('Why this matters', task['reason'] as String),
          section('Learning activity', task['learningActivity'] as String),
          section('Evidence of learning', task['practicalEvidence'] as String),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Activity completed'),
            subtitle: const Text('Complete the suggested evidence first.'),
            value: completed,
            onChanged: busy
                ? null
                : (checked) {
                    setState(() {
                      if (checked == true) {
                        _completed.add(index);
                      } else {
                        _completed.remove(index);
                      }
                    });
                  },
          ),
        ],
      ),
    );
  }

  Widget _results() {
    final tasks = (_plan!['tasks'] as List).cast<Map<String, dynamic>>();

    final progress = _completed.length / tasks.length;

    return Column(
      children: [
        panel(
          'Skill development progress',
          Icons.track_changes,
          Column(
            children: [
              Text(_planCareer),
              const SizedBox(height: 18),
              SizedBox(
                width: 110,
                height: 110,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 9,
                        color: accent,
                        backgroundColor: const Color(0xFFE2F0EF),
                      ),
                    ),
                    Text(
                      '${(progress * 100).round()}%',
                      style: TextStyle(
                        color: accent,
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '${_completed.length}/${tasks.length} '
                'activities completed',
              ),
              const SizedBox(height: 12),
              const Text(
                'Activity completion, not verified '
                'professional skill mastery.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
              const SizedBox(height: 14),
              SelectableText(_plan!['summary'] as String),
            ],
          ),
        ),
        ...List.generate(tasks.length, (index) => _task(tasks[index], index)),
        panel(
          'Learning recommendations',
          Icons.lightbulb_outline,
          SelectableText(_plan!['learningAdvice'] as String),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return page(
      'Skill Development',
      'Develop career-related skills through '
          'practical learning activities.',
      Icons.track_changes_rounded,
      [
        panel(
          'Your current skill profile',
          Icons.school_outlined,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              field(_career, 'Target career', 'Example: Android Developer'),
              field(
                _skills,
                'Skills you already have (optional)',
                'Example: Basic Dart and Flutter',
                lines: 4,
              ),
              choices(
                'Development focus',
                [
                  'Balanced',
                  'Technical skills',
                  'Communication',
                  'Problem solving',
                  'Portfolio projects',
                ],
                _focus,
                (v) => _focus = v,
              ),
              action(
                'Build skill development plan',
                Icons.auto_awesome,
                _analyze,
              ),
            ],
          ),
        ),
        if (_plan != null) _results(),
      ],
    );
  }
}
