import 'package:material_ui/material_ui.dart';

import '../../services/career_ai_service.dart';
import 'widgets/career_workspace.dart';

class InterviewArenaScreen extends StatefulWidget {
  const InterviewArenaScreen({super.key});

  @override
  State<InterviewArenaScreen> createState() => _InterviewArenaScreenState();
}

class _InterviewArenaScreenState
    extends CareerWorkspaceState<InterviewArenaScreen> {
  @override
  Color get accent => CareerTheme.orange;

  final _role = TextEditingController();
  final _answer = TextEditingController();

  String _type = 'Mixed';
  String _level = 'Fresher';
  String _sessionRole = '';

  List<Map<String, dynamic>> _questions = [];

  int _index = 0;

  final Map<int, String> _answers = {};
  final Set<int> _revealed = {};

  final Map<int, Map<String, dynamic>> _reviews = {};

  @override
  void dispose() {
    _role.dispose();
    _answer.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (!requireText(_role.text, 'the target role')) {
      return;
    }

    if (_questions.isNotEmpty) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('Start a new interview?'),
            content: const Text(
              'Current questions, answers and '
              'feedback will be cleared.',
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogContext, false);
                },
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogContext, true);
                },
                child: const Text('Start new'),
              ),
            ],
          );
        },
      );

      if (!mounted || confirmed != true) return;
    }

    final role = _role.text.trim();

    await request(
      feature: 'Interview Arena',
      instructions: '''
Create exactly five distinct practice
interview questions.

Match the target role, experience level
and interview type.

Technical questions should test relevant concepts.
HR and behavioral questions should be professional.

For each question include:
- question
- category
- hint
- answerGuidance

Answer guidance should explain important points.
For behavioral answers, suggest a structure such
as Situation, Task, Action and Result.

Never invent personal experience for the student.
Do not claim these are actual company questions.
''',
      inputs: {'role': role, 'experienceLevel': _level, 'interviewType': _type},
      schema: {
        'questions': [
          {'question': '', 'category': '', 'hint': '', 'answerGuidance': ''},
        ],
      },
      validate: (data) {
        CareerAIService.requireCount(data, 'questions', 5);
      },
      onSuccess: (data) {
        _questions = (data['questions'] as List).cast<Map<String, dynamic>>();
        _sessionRole = role;
        _index = 0;
        _answers.clear();
        _reviews.clear();
        _revealed.clear();
        _answer.clear();
      },
    );
  }

  void _navigate(int index) {
    if (busy || index < 0 || index >= _questions.length) {
      return;
    }

    setState(() {
      _answers[_index] = _answer.text;
      _index = index;
      _answer.text = _answers[index] ?? '';
      error = null;
    });
  }

  Future<void> _reviewAnswer() async {
    if (busy || _questions.isEmpty) return;

    if (!requireText(_answer.text, 'your interview answer')) {
      return;
    }

    final index = _index;
    final answer = _answer.text.trim();

    await request(
      feature: 'Interview Answer Review',
      instructions: '''
Review the student's interview answer.

Evaluate relevance, clarity, technical accuracy
when applicable, structure and completeness.

Explain what the student did well.
Identify omissions and improvements.

Suggest a stronger answer structure.
Never invent work experience or qualifications.

Provide one useful follow-up question.

Do not promise interview success.
Do not provide an arbitrary hiring probability.
''',
      inputs: {
        'targetRole': _sessionRole,
        'question': _questions[index]['question'] as String,
        'category': _questions[index]['category'] as String,
        'studentAnswer': answer,
        'answerGuidanceViewed': '${_revealed.contains(index)}',
      },
      schema: {
        'summary': '',
        'strengths': '',
        'improvements': '',
        'suggestedStructure': '',
        'followUpQuestion': '',
      },
      onSuccess: (data) {
        _answers[index] = answer;
        _reviews[index] = {...data, 'reviewedAnswer': answer};
      },
    );
  }

  Widget _interview() {
    final question = _questions[_index];
    final review = _reviews[_index];

    return Column(
      children: [
        panel(
          'Interview session',
          Icons.record_voice_over_outlined,
          Column(
            children: [
              Text(_sessionRole),
              const SizedBox(height: 10),
              Text('${_reviews.length}/5 answers reviewed'),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: _reviews.length / 5,
                color: accent,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                children: List.generate(_questions.length, (index) {
                  return ChoiceChip(
                    label: Text('${index + 1}'),
                    selected: index == _index,
                    avatar: _reviews.containsKey(index)
                        ? const Icon(Icons.check_circle, size: 17)
                        : null,
                    onSelected: busy ? null : (_) => _navigate(index),
                  );
                }),
              ),
            ],
          ),
        ),
        panel(
          'Question ${_index + 1} of 5',
          Icons.question_answer_outlined,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Chip(label: Text(question['category'] as String)),
              const SizedBox(height: 14),
              SelectableText(
                question['question'] as String,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Need a hint?'),
                children: [SelectableText(question['hint'] as String)],
              ),
              const SizedBox(height: 14),
              field(
                _answer,
                'Your answer',
                'Answer as you would in an interview...',
                lines: 7,
                limit: 3000,
              ),
              action(
                'Review my answer',
                Icons.fact_check_outlined,
                _reviewAnswer,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: busy
                    ? null
                    : () {
                        setState(() {
                          _revealed.add(_index);
                        });
                      },
                icon: const Icon(Icons.lightbulb_outline),
                label: const Text('Reveal answer guidance'),
              ),
              if (_revealed.contains(_index)) ...[
                const SizedBox(height: 14),
                section(
                  'Answer guidance',
                  question['answerGuidance'] as String,
                ),
              ],
            ],
          ),
        ),
        if (review != null)
          panel(
            'Personalized AI feedback',
            Icons.analytics_outlined,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                section('Overall feedback', review['summary'] as String),
                section('Strengths', review['strengths'] as String),
                section('Areas to improve', review['improvements'] as String),
                section(
                  'Suggested answer structure',
                  review['suggestedStructure'] as String,
                ),
                section(
                  'Possible follow-up question',
                  review['followUpQuestion'] as String,
                ),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('View previously reviewed answer'),
                  children: [
                    SelectableText(review['reviewedAnswer'] as String),
                  ],
                ),
              ],
            ),
          ),
        Row(
          children: [
            TextButton.icon(
              onPressed: busy || _index == 0
                  ? null
                  : () => _navigate(_index - 1),
              icon: const Icon(Icons.chevron_left),
              label: const Text('Previous'),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: busy || _index == 4
                  ? null
                  : () => _navigate(_index + 1),
              icon: const Icon(Icons.chevron_right),
              label: const Text('Next question'),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return page(
      'Interview Arena',
      'Practice real-world interview skills '
          'with questions and personalized feedback.',
      Icons.record_voice_over_rounded,
      [
        panel(
          'Configure your interview',
          Icons.tune,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              field(
                _role,
                'Target job role',
                'Example: Junior Software Developer',
              ),
              choices(
                'Interview type',
                ['Technical', 'HR', 'Behavioral', 'Mixed'],
                _type,
                (v) => _type = v,
              ),
              choices(
                'Experience level',
                ['Student', 'Fresher', 'Intermediate'],
                _level,
                (v) => _level = v,
              ),
              action(
                _questions.isEmpty
                    ? 'Start practice interview'
                    : 'Start new interview',
                Icons.play_arrow,
                _start,
              ),
            ],
          ),
        ),
        if (_questions.isNotEmpty) _interview(),
      ],
    );
  }
}
