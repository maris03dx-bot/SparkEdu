import 'package:material_ui/material_ui.dart';

import '../../services/career_ai_service.dart';
import 'widgets/career_workspace.dart';

class CareerRoadmapScreen extends StatefulWidget {
  const CareerRoadmapScreen({super.key});

  @override
  State<CareerRoadmapScreen> createState() => _CareerRoadmapScreenState();
}

class _CareerRoadmapScreenState
    extends CareerWorkspaceState<CareerRoadmapScreen> {
  @override
  Color get accent => CareerTheme.blue;

  final _goal = TextEditingController();
  final _background = TextEditingController();

  String _level = 'Beginner';
  String _weeks = '8';
  String _hours = '5';

  int _planWeeks = 8;
  int _planHours = 5;

  String _planGoal = '';

  Map<String, dynamic>? _plan;

  final Set<int> _completed = {};

  static const _examples = [
    'Software Developer',
    'AI and ML Engineer',
    'Data Analyst',
    'Flutter Developer',
    'Web Developer',
    'UI/UX Designer',
    'Cybersecurity Analyst',
    'Cloud Engineer',
  ];

  @override
  void dispose() {
    _goal.dispose();
    _background.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    if (!requireText(_goal.text, 'your target career')) {
      return;
    }

    final goal = _goal.text.trim();
    final weeks = int.parse(_weeks);
    final hours = int.parse(_hours);

    await request(
      feature: 'Career Roadmap',
      instructions: '''
Create a realistic learning roadmap with exactly
four sequential phases of equal duration.

Distribute activities over the available weeks
and weekly study hours.

Each phase must contain:
- title
- learningGoals
- activities
- project
- completionCriteria

Use free or accessible learning methods.
Include practical portfolio activities.

Do not guarantee professional mastery or
employment at the end of this roadmap.

Explain what remains to learn afterward.
''',
      inputs: {
        'targetCareer': goal,
        'currentLevel': _level,
        'background': _background.text.trim(),
        'totalWeeks': '$weeks',
        'weeksPerPhase': '${weeks ~/ 4}',
        'hoursPerWeek': '$hours',
      },
      schema: {
        'overview': '',
        'phases': [
          {
            'title': '',
            'learningGoals': '',
            'activities': '',
            'project': '',
            'completionCriteria': '',
          },
        ],
        'portfolioAdvice': '',
        'nextSteps': '',
      },
      validate: (data) {
        CareerAIService.requireCount(data, 'phases', 4);
      },
      onSuccess: (data) {
        _plan = data;
        _planGoal = goal;
        _planWeeks = weeks;
        _planHours = hours;
        _completed.clear();
      },
    );
  }

  Widget _phase(Map<String, dynamic> phase, int index) {
    final duration = _planWeeks ~/ 4;
    final start = index * duration + 1;
    final end = (index + 1) * duration;
    final completed = _completed.contains(index);

    return panel(
      'Phase ${index + 1}: ${phase['title']}',
      completed ? Icons.check_circle_outline : Icons.flag_outlined,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Chip(label: Text('Weeks $start - $end')),
          const SizedBox(height: 14),
          section('Learning goals', phase['learningGoals'] as String),
          section('Learning activities', phase['activities'] as String),
          section('Practical project', phase['project'] as String),
          section('Completion criteria', phase['completionCriteria'] as String),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Mark phase completed'),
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

  Widget _roadmap() {
    final phases = (_plan!['phases'] as List).cast<Map<String, dynamic>>();

    return Column(
      children: [
        panel(
          _planGoal,
          Icons.timeline,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$_planWeeks weeks | '
                '$_planHours hours per week',
              ),
              const SizedBox(height: 12),
              SelectableText(_plan!['overview'] as String),
              const SizedBox(height: 18),
              Text(
                '${_completed.length}/4 phases completed',
                style: TextStyle(color: accent, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: _completed.length / 4,
                color: accent,
              ),
              const SizedBox(height: 10),
              const Text(
                'Progress is self-reported and '
                'stored for this session.',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
        ...List.generate(
          phases.length,
          (index) => _phase(phases[index], index),
        ),
        panel(
          'Build your portfolio',
          Icons.folder_special_outlined,
          SelectableText(_plan!['portfolioAdvice'] as String),
        ),
        panel(
          'Beyond this roadmap',
          Icons.trending_up,
          SelectableText(_plan!['nextSteps'] as String),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return page(
      'Career Roadmap',
      'Turn a career goal into a structured, '
          'step-by-step learning journey.',
      Icons.timeline_rounded,
      [
        panel(
          'Popular career goals',
          Icons.explore_outlined,
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _examples.map((item) {
              return ActionChip(
                label: Text(item),
                onPressed: busy
                    ? null
                    : () {
                        _goal.text = item;
                      },
              );
            }).toList(),
          ),
        ),
        panel(
          'Personalize your roadmap',
          Icons.tune,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              field(_goal, 'Target career', 'Example: Full Stack Developer'),
              field(
                _background,
                'Current knowledge (optional)',
                'What have you already learned?',
              ),
              choices(
                'Current level',
                ['Beginner', 'Intermediate', 'Advanced'],
                _level,
                (v) => _level = v,
              ),
              choices(
                'Duration in weeks',
                ['4', '8', '12', '24'],
                _weeks,
                (v) => _weeks = v,
              ),
              choices(
                'Study hours per week',
                ['3', '5', '7', '10', '15'],
                _hours,
                (v) => _hours = v,
              ),
              action('Create my roadmap', Icons.auto_awesome, _generate),
            ],
          ),
        ),
        if (_plan != null) _roadmap(),
      ],
    );
  }
}
