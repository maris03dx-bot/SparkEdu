import 'package:material_ui/material_ui.dart';

import '../../services/career_ai_service.dart';
import 'widgets/career_workspace.dart';

class CareerExplorerScreen extends StatefulWidget {
  const CareerExplorerScreen({super.key});

  @override
  State<CareerExplorerScreen> createState() => _CareerExplorerScreenState();
}

class _CareerExplorerScreenState
    extends CareerWorkspaceState<CareerExplorerScreen> {
  @override
  Color get accent => CareerTheme.purple;

  final _education = TextEditingController();
  final _interests = TextEditingController();
  final _skills = TextEditingController();

  String _preference = 'Not sure yet';

  Map<String, dynamic>? _result;

  @override
  void dispose() {
    _education.dispose();
    _interests.dispose();
    _skills.dispose();
    super.dispose();
  }

  Future<void> _explore() async {
    if (!requireText(_education.text, 'your course or education') ||
        !requireText(_interests.text, 'your interests')) {
      return;
    }

    await request(
      feature: 'Career Explorer',
      instructions: '''
Suggest exactly three distinct career paths.

Explain why each may suit the supplied interests,
education, skills and preferred work environment.

Describe typical responsibilities, relevant skills,
possible entry routes and realistic challenges.

Avoid unsupported claims about job availability,
salary, hiring demand or guaranteed suitability.

Provide a practical first step for each career.

Encourage exploration of alternatives.
Do not assign fabricated career matching percentages.
''',
      inputs: {
        'education': _education.text.trim(),
        'interests': _interests.text.trim(),
        'existingSkills': _skills.text.trim(),
        'workPreference': _preference,
      },
      schema: {
        'summary': '',
        'careers': [
          {
            'title': '',
            'suitability': '',
            'responsibilities': '',
            'skills': '',
            'entryRoute': '',
            'challenges': '',
            'firstStep': '',
          },
        ],
        'nextActions': '',
      },
      validate: (data) {
        CareerAIService.requireCount(data, 'careers', 3);
      },
      onSuccess: (data) {
        _result = data;
      },
    );
  }

  Widget _careerCard(Map<String, dynamic> career, int index) {
    return panel(
      career['title'] as String,
      Icons.work_outline,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Career option ${index + 1}',
            style: TextStyle(color: accent, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 14),
          section('Why it may suit you', career['suitability'] as String),
          section(
            'Typical responsibilities',
            career['responsibilities'] as String,
          ),
          section('Skills to develop', career['skills'] as String),
          section('Entry route', career['entryRoute'] as String),
          section('Challenges and trade-offs', career['challenges'] as String),
          section('Your first step', career['firstStep'] as String),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final careers = _result == null
        ? <Map<String, dynamic>>[]
        : (_result!['careers'] as List).cast<Map<String, dynamic>>();

    return page(
      'Career Explorer',
      'Discover different career paths based on '
          'what you enjoy and want to learn.',
      Icons.explore_outlined,
      [
        panel(
          'About your interests',
          Icons.person_outline,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              field(
                _education,
                'Course or education',
                'Example: B.E. Computer Science, Year 2',
              ),
              field(
                _interests,
                'Your interests',
                'Example: Programming, AI, designing apps',
                lines: 3,
              ),
              field(
                _skills,
                'Existing skills (optional)',
                'Example: Python, Java, Flutter',
              ),
              choices(
                'Preferred work',
                [
                  'Not sure yet',
                  'Technical',
                  'Creative',
                  'Research',
                  'Business',
                  'People-focused',
                ],
                _preference,
                (v) => _preference = v,
              ),
              action('Discover career options', Icons.explore, _explore),
            ],
          ),
        ),
        if (_result != null) ...[
          panel(
            'Your career exploration',
            Icons.insights,
            SelectableText(_result!['summary'] as String),
          ),
          ...List.generate(
            careers.length,
            (index) => _careerCard(careers[index], index),
          ),
          panel(
            'What to do next',
            Icons.flag_outlined,
            SelectableText(_result!['nextActions'] as String),
          ),
        ],
      ],
    );
  }
}
