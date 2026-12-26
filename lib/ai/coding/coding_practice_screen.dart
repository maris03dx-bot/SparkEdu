import 'package:material_ui/material_ui.dart';

import '../../services/coding_ai_service.dart';
import '../../services/spark_ai_service.dart';

import 'widgets/coding_workspace.dart';
import 'widgets/coding_theme.dart';
import 'widgets/language_selector.dart';
import 'widgets/code_editor.dart';
import 'widgets/code_viewer.dart';
import 'widgets/coding_result_panel.dart';

class CodingPracticeScreen extends StatefulWidget {
  const CodingPracticeScreen({super.key});

  @override
  State<CodingPracticeScreen> createState() => _CodingPracticeScreenState();
}

class _CodingPracticeScreenState
    extends CodingWorkspaceState<CodingPracticeScreen> {
  @override
  Color get accent => const Color(0xFF9C3678);

  final _topic = TextEditingController();
  final _solution = TextEditingController();

  String _language = 'Python';
  String _difficulty = 'Easy';

  String _challengeLanguage = '';
  String _challengeDifficulty = '';

  int _hintsRevealed = 0;
  int _challengeId = 0;

  bool _showSolution = false;
  bool _solutionViewed = false;
  bool _reviewing = false;

  String? _reviewError;

  Map<String, dynamic>? _review;

  final Set<int> _attempted = {};

  final Map<int, Map<String, dynamic>> _history = {};

  final List<String> _recentTitles = [];

  static const _topics = [
    'Basic programming',
    'Arrays',
    'Strings',
    'Loops',
    'Functions',
    'Recursion',
    'Searching',
    'Sorting',
    'Stack',
    'Queue',
    'Linked List',
    'Trees',
    'Graphs',
    'Dynamic Programming',
    'Object-Oriented Programming',
    'SQL',
  ];

  @override
  void dispose() {
    _topic.dispose();
    _solution.dispose();
    super.dispose();
  }

  Future<bool> _confirmNewChallenge() async {
    if (result == null || _solution.text.trim().isEmpty) {
      return true;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Start a new challenge?'),
          content: const Text(
            'Your current solution and detailed review '
            'will be cleared. Session scores will remain.',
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
              child: const Text('New challenge'),
            ),
          ],
        );
      },
    );

    return confirmed == true;
  }

  Future<void> _generateChallenge() async {
    if (loading || _reviewing) return;

    if (_topic.text.trim().isEmpty) {
      message('Select or enter a programming topic.');
      return;
    }

    if (!await _confirmNewChallenge()) return;

    if (!mounted || loading || _reviewing) return;

    _hintsRevealed = 0;
    _showSolution = false;
    _solutionViewed = false;
    _review = null;
    _reviewError = null;

    _challengeLanguage = _language;
    _challengeDifficulty = _difficulty;

    _solution.clear();

    await request(
      feature: 'Coding Practice Arena',
      instructions: '''
Create one original educational programming challenge.

Match the requested topic, programming language
and difficulty.

Provide a clear, self-contained problem statement.
Specify the input format, output format and constraints.

Include exactly three sample test cases.
Each sample must contain:
- input: string
- output: string
- explanation: string

Include exactly three progressive hints:
1. A small conceptual hint.
2. A more specific algorithmic hint.
3. A detailed implementation hint.

Do not reveal the complete reference solution in the hints.

Provide optional starter code suitable for the language.
Starter code must not solve the problem.

Provide a complete reference solution separately.
Explain the solution and its complexity.

Avoid repeating recently generated challenge titles.

Keep the challenge solvable without paid APIs
or unnecessary external libraries.

Ensure sample outputs are consistent with the problem.
Do not claim that sample cases were executed.
''',
      inputs: {
        'topic': _topic.text.trim(),
        'language': _challengeLanguage,
        'difficulty': _challengeDifficulty,
        'recentChallenges': _recentTitles.join(' | '),
      },
      schema: {
        'title': '',
        'problem': '',
        'inputFormat': '',
        'outputFormat': '',
        'constraints': '',
        'samples': [
          {'input': '', 'output': '', 'explanation': ''},
        ],
        'hints': [''],
        'starterCode': '',
        'referenceCode': '',
        'solutionExplanation': '',
        'complexity': '',
      },
      validate: (data) {
        if ((data['title'] as String).trim().isEmpty ||
            (data['problem'] as String).trim().isEmpty ||
            (data['referenceCode'] as String).trim().isEmpty) {
          throw const SparkAIException(
            'The generated challenge is incomplete.',
          );
        }

        final samples = data['samples'] as List;
        final hints = data['hints'] as List;

        if (samples.length != 3 || hints.length != 3) {
          throw const SparkAIException('Invalid challenge structure.');
        }

        if (hints.any((item) => item is! String || item.trim().isEmpty)) {
          throw const SparkAIException('Invalid challenge hints.');
        }

        for (final sample in samples) {
          if (sample is! Map<String, dynamic> ||
              sample['input'] is! String ||
              sample['output'] is! String ||
              sample['explanation'] is! String) {
            throw const SparkAIException('Invalid sample test cases.');
          }
        }
      },
    );

    if (!mounted || result == null) return;

    setState(() {
      _challengeId++;

      _solution.text = value('starterCode');

      _recentTitles.add(value('title'));

      if (_recentTitles.length > 5) {
        _recentTitles.removeAt(0);
      }
    });
  }

  Future<void> _submitSolution() async {
    if (loading || _reviewing || result == null) {
      return;
    }

    final code = _solution.text;

    if (!checkSource(code)) return;

    if (code.trim() == value('starterCode').trim()) {
      message('Complete the starter code before submitting.');
      return;
    }

    FocusScope.of(context).unfocus();

    final challenge = result!;
    final challengeId = _challengeId;
    final hintsUsed = _hintsRevealed;
    final referenceViewed = _solutionViewed;

    setState(() {
      _reviewing = true;
      _reviewError = null;
      _review = null;
      _attempted.add(challengeId);
    });

    try {
      final evaluation = await CodingAIService.generate(
        feature: 'Coding Practice Solution Review',
        instructions: '''
Review the student's submitted solution against
the supplied programming challenge.

Evaluate through static reasoning only.
Do not compile, run or execute the program.
Do not claim that test cases actually passed.

Use this scoring rubric:

Logical correctness: 0 to 50
Input and output handling: 0 to 20
Efficiency: 0 to 15
Code readability: 0 to 15

Return each rubric score as an integer.
The app will calculate the total score.

For each of the three sample cases,
return an assessment containing:

- sampleNumber: integer from 1 to 3
- status: Likely correct, Likely incorrect, or Uncertain
- explanation: why you reached that assessment

Consider alternative valid solutions.
Do not require the student to match the reference code.

Distinguish confirmed findings from assumptions.

Identify strengths, mistakes and improvement suggestions.
Explain relevant time and auxiliary space complexity.
Encourage learning rather than merely giving answers.

Do not penalize the student for viewing hints
or the reference solution.

State that scores are AI estimates, not verified grades.
''',
        inputs: {
          'title': challenge['title'] as String,
          'problem': challenge['problem'] as String,
          'inputFormat': challenge['inputFormat'] as String,
          'outputFormat': challenge['outputFormat'] as String,
          'constraints': challenge['constraints'] as String,
          'language': _challengeLanguage,
          'difficulty': _challengeDifficulty,
          'sampleCases': challenge['samples'].toString(),
          'studentCode': code,
        },
        schema: {
          'correctness': 0,
          'inputOutput': 0,
          'efficiency': 0,
          'readability': 0,
          'summary': '',
          'strengths': '',
          'mistakes': '',
          'improvements': '',
          'complexity': '',
          'assessments': [
            {'sampleNumber': 1, 'status': '', 'explanation': ''},
          ],
        },
      );

      final limits = {
        'correctness': 50,
        'inputOutput': 20,
        'efficiency': 15,
        'readability': 15,
      };

      int score = 0;

      for (final entry in limits.entries) {
        final points = evaluation[entry.key];

        if (points is! int || points < 0 || points > entry.value) {
          throw const SparkAIException('Invalid evaluation score.');
        }

        score += points;
      }

      final assessments = evaluation['assessments'] as List;

      if (assessments.length != 3) {
        throw const SparkAIException('Incomplete sample case analysis.');
      }

      final seen = <int>{};

      for (final item in assessments) {
        if (item is! Map<String, dynamic> ||
            item['sampleNumber'] is! int ||
            item['status'] is! String ||
            item['explanation'] is! String) {
          throw const SparkAIException('Invalid sample assessment.');
        }

        final number = item['sampleNumber'] as int;

        if (number < 1 ||
            number > 3 ||
            !seen.add(number) ||
            ![
              'Likely correct',
              'Likely incorrect',
              'Uncertain',
            ].contains(item['status'])) {
          throw const SparkAIException('Invalid sample assessment result.');
        }
      }

      if (!mounted) return;

      setState(() {
        _review = {
          ...evaluation,
          'totalScore': score,
          'submittedCode': code,
          'hintsUsed': hintsUsed,
          'referenceViewed': referenceViewed,
        };

        _history[challengeId] = {
          'title': challenge['title'],
          'language': _challengeLanguage,
          'difficulty': _challengeDifficulty,
          'score': score,
          'hintsUsed': hintsUsed,
          'referenceViewed': referenceViewed,
        };
      });
    } on SparkAIException catch (e) {
      if (!mounted) return;

      setState(() {
        _reviewError = e.message;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _reviewError =
            'Unable to review your solution. '
            'Your source code has been preserved.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _reviewing = false;
        });
      }
    }
  }

  Future<void> _revealReference() async {
    if (_reviewing || loading) return;

    if (_solutionViewed) {
      setState(() {
        _showSolution = !_showSolution;
      });
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Reveal reference solution?'),
          content: const Text(
            'Try solving the challenge yourself first. '
            'You can still submit your solution afterward, '
            'but the review will record that you viewed '
            'the reference solution.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Keep practicing'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Reveal solution'),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmed != true) return;

    setState(() {
      _showSolution = true;
      _solutionViewed = true;
    });
  }

  Widget _stat(String label, String number, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              number,
              style: TextStyle(
                color: color,
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statistics() {
    int total = 0;

    for (final item in _history.values) {
      total += item['score'] as int;
    }

    final average = _history.isEmpty
        ? '-'
        : '${(total / _history.length).round()}%';

    return CodingResultPanel(
      title: 'Your practice session',
      icon: Icons.emoji_events_outlined,
      accent: accent,
      child: Column(
        children: [
          Row(
            children: [
              _stat('Attempted', '${_attempted.length}', CodingTheme.blue),
              const SizedBox(width: 8),
              _stat('Reviewed', '${_history.length}', CodingTheme.green),
              const SizedBox(width: 8),
              _stat('Avg. AI score', average, accent),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Current-session statistics. Each challenge '
            'uses its latest successful review.',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
          if (_history.isNotEmpty) ...[
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: _showHistory,
              icon: const Icon(Icons.history),
              label: const Text('View practice history'),
            ),
          ],
        ],
      ),
    );
  }

  void _showHistory() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(sheetContext).height * 0.65,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.all(18),
                  child: Text(
                    'Practice history',
                    style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
                  ),
                ),
                const Text('AI-estimated scores for this session.'),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(14),
                    children: _history.values.toList().reversed.map((item) {
                      return Card(
                        child: ListTile(
                          title: Text(item['title'] as String),
                          subtitle: Text(
                            "${item['language']} | "
                            "${item['difficulty']}\n"
                            "Hints: ${item['hintsUsed']} | "
                            "${item['referenceViewed'] == true ? 'Reference viewed' : 'Reference not viewed'}",
                          ),
                          trailing: Text(
                            "${item['score']}/100",
                            style: TextStyle(
                              color: accent,
                              fontWeight: FontWeight.bold,
                              fontSize: 17,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _configuration() {
    return CodingResultPanel(
      title: 'Choose your challenge',
      icon: Icons.sports_esports_outlined,
      accent: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LanguageSelector(
            value: _language,
            allowAuto: false,
            onChanged: loading || _reviewing
                ? null
                : (v) {
                    setState(() => _language = v);
                  },
          ),
          const SizedBox(height: 18),
          IgnorePointer(
            ignoring: _reviewing,
            child: choices(
              'Difficulty',
              ['Easy', 'Medium', 'Hard'],
              _difficulty,
              (v) => _difficulty = v,
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Popular programming topics',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _topics.map((topic) {
              return ActionChip(
                label: Text(topic),
                onPressed: loading || _reviewing
                    ? null
                    : () {
                        _topic.text = topic;
                      },
              );
            }).toList(),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _topic,
            enabled: !loading && !_reviewing,
            maxLength: 1500,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: 'Topic or custom challenge',
              hintText: 'Example: Binary search using recursion',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 12),
          IgnorePointer(
            ignoring: _reviewing,
            child: action(
              result == null ? 'Generate challenge' : 'Generate new challenge',
              Icons.auto_awesome,
              _generateChallenge,
            ),
          ),
          status(),
        ],
      ),
    );
  }

  Widget _sampleCases() {
    final samples = (result!['samples'] as List).cast<Map<String, dynamic>>();

    return CodingResultPanel(
      title: 'Sample test cases',
      icon: Icons.fact_check_outlined,
      accent: accent,
      child: Column(
        children: List.generate(samples.length, (index) {
          final sample = samples[index];

          return Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: CodingTheme.background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Sample ${index + 1}',
                  style: TextStyle(color: accent, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                const Text('Input'),
                const SizedBox(height: 6),
                SelectableText(
                  sample['input'] as String,
                  style: const TextStyle(fontFamily: 'monospace'),
                ),
                const Divider(height: 24),
                const Text('Expected output'),
                const SizedBox(height: 6),
                SelectableText(
                  sample['output'] as String,
                  style: const TextStyle(
                    color: CodingTheme.green,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  sample['explanation'] as String,
                  style: const TextStyle(height: 1.5),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _hints() {
    final hints = result!['hints'] as List;

    return CodingResultPanel(
      title: 'Progressive hints',
      icon: Icons.lightbulb_outline,
      accent: const Color(0xFFB86B18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$_hintsRevealed of ${hints.length} revealed'),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: _hintsRevealed / hints.length,
            color: CodingTheme.orange,
          ),
          const SizedBox(height: 12),
          ...List.generate(_hintsRevealed, (index) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Hint ${index + 1}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  SelectableText(
                    hints[index] as String,
                    style: const TextStyle(height: 1.5),
                  ),
                ],
              ),
            );
          }),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _hintsRevealed == hints.length || _reviewing
                  ? null
                  : () {
                      setState(() {
                        _hintsRevealed++;
                      });
                    },
              icon: const Icon(Icons.lightbulb_outline),
              label: Text(
                _hintsRevealed == hints.length
                    ? 'All hints revealed'
                    : 'Reveal hint ${_hintsRevealed + 1}',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rubric(String label, int points, int maximum) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: Text(label)),
              Text(
                '$points / $maximum',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(value: points / maximum, color: accent),
        ],
      ),
    );
  }

  Color _assessmentColor(String status) {
    switch (status) {
      case 'Likely correct':
        return CodingTheme.green;
      case 'Likely incorrect':
        return CodingTheme.red;
      default:
        return CodingTheme.orange;
    }
  }

  Widget _reviewSection() {
    final review = _review!;
    final score = review['totalScore'] as int;

    final assessments =
        (review['assessments'] as List).cast<Map<String, dynamic>>().toList()
          ..sort(
            (a, b) =>
                (a['sampleNumber'] as int).compareTo(b['sampleNumber'] as int),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CodingResultPanel(
          title: 'AI solution review',
          icon: Icons.analytics_outlined,
          accent: accent,
          child: Column(
            children: [
              SizedBox(
                width: 120,
                height: 120,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: score / 100,
                        color: accent,
                        strokeWidth: 10,
                        backgroundColor: const Color(0xFFF1E4EE),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$score',
                          style: TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.bold,
                            color: accent,
                          ),
                        ),
                        const Text('/ 100'),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Estimated rubric score',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              SelectableText(
                review['summary'] as String,
                style: const TextStyle(height: 1.5),
              ),
              const SizedBox(height: 20),
              _rubric('Logical correctness', review['correctness'] as int, 50),
              _rubric(
                'Input and output handling',
                review['inputOutput'] as int,
                20,
              ),
              _rubric('Efficiency', review['efficiency'] as int, 15),
              _rubric('Readability', review['readability'] as int, 15),
              Text("Hints used: ${review['hintsUsed']}/3"),
              const SizedBox(height: 6),
              Text(
                review['referenceViewed'] == true
                    ? 'Reference solution viewed before review'
                    : 'Reference solution not viewed before review',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              const Text(
                'AI estimate only. Not a verified '
                'grade or compiler result.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ],
          ),
        ),
        CodingResultPanel(
          title: 'Sample case assessment',
          icon: Icons.fact_check_outlined,
          accent: accent,
          child: Column(
            children: assessments.map((item) {
              final status = item['status'] as String;
              final color = _assessmentColor(status);

              return Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Sample ${item['sampleNumber']}",
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      status,
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SelectableText(item['explanation'] as String),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
        textPanel(
          'What you did well',
          review['strengths'] as String,
          Icons.thumb_up_outlined,
        ),
        textPanel(
          'Mistakes and possible issues',
          review['mistakes'] as String,
          Icons.warning_amber_outlined,
        ),
        textPanel(
          'How to improve',
          review['improvements'] as String,
          Icons.trending_up,
        ),
        textPanel(
          'Complexity analysis',
          review['complexity'] as String,
          Icons.analytics_outlined,
        ),
        CodeViewer(
          code: review['submittedCode'] as String,
          title: 'Reviewed student solution',
          language: _challengeLanguage,
        ),
        const SizedBox(height: 16),
        const Text(
          'This review applies to the submitted code shown '
          'above. Editing your code does not update the '
          'review until you submit again.',
          style: TextStyle(color: Colors.grey, fontSize: 12),
        ),
      ],
    );
  }

  Widget _referenceSolution() {
    return CodingResultPanel(
      title: 'Reference solution',
      icon: _showSolution ? Icons.lock_open : Icons.lock_outline,
      accent: accent,
      child: Column(
        children: [
          if (!_showSolution)
            const Text(
              'The reference answer is hidden. '
              'Try solving the problem independently.',
              textAlign: TextAlign.center,
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _reviewing ? null : _revealReference,
            icon: Icon(_showSolution ? Icons.visibility_off : Icons.visibility),
            label: Text(
              _showSolution
                  ? 'Hide reference solution'
                  : 'Reveal reference solution',
            ),
          ),
          if (_showSolution) ...[
            const SizedBox(height: 16),
            CodeViewer(
              code: value('referenceCode'),
              title: 'Reference answer',
              language: _challengeLanguage,
            ),
            const SizedBox(height: 16),
            SelectableText(
              value('solutionExplanation'),
              style: const TextStyle(height: 1.6),
            ),
            const Divider(height: 28),
            SelectableText(
              value('complexity'),
              style: const TextStyle(height: 1.5),
            ),
          ],
        ],
      ),
    );
  }

  Widget _challenge() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CodingResultPanel(
          title: 'Challenge #$_challengeId',
          icon: Icons.flag_outlined,
          accent: accent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Chip(label: Text(_challengeDifficulty)),
                  Chip(label: Text(_challengeLanguage)),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                value('title'),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 14),
              SelectableText(
                value('problem'),
                style: const TextStyle(fontSize: 15, height: 1.6),
              ),
            ],
          ),
        ),
        textPanel('Input format', value('inputFormat'), Icons.input),
        textPanel('Output format', value('outputFormat'), Icons.terminal),
        textPanel('Constraints', value('constraints'), Icons.rule),
        _sampleCases(),
        _hints(),
        CodeEditor(
          controller: _solution,
          language: _challengeLanguage,
          title: 'Your solution',
          enabled: !_reviewing && !loading,
        ),
        const SizedBox(height: 16),
        CodingResultPanel(
          title: 'Submit your solution',
          icon: Icons.assignment_turned_in_outlined,
          accent: accent,
          child: Column(
            children: [
              const Text(
                'SparkAI will review your logic, '
                'input/output handling, efficiency '
                'and code readability.',
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _reviewing ? null : _submitSolution,
                  icon: const Icon(Icons.fact_check),
                  label: Text(
                    _reviewing
                        ? 'Reviewing solution...'
                        : _review != null
                        ? 'Review solution again'
                        : 'Submit for AI review',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.all(16),
                  ),
                ),
              ),
              if (_reviewing) ...[
                const SizedBox(height: 14),
                LinearProgressIndicator(color: accent),
              ],
              if (_reviewError != null) ...[
                const SizedBox(height: 12),
                Text(_reviewError!, style: const TextStyle(color: Colors.red)),
              ],
            ],
          ),
        ),
        if (_review != null) ...[_reviewSection(), const SizedBox(height: 16)],
        _referenceSolution(),
        const SizedBox(height: 12),
        IgnorePointer(
          ignoring: _reviewing,
          child: action(
            'Next challenge',
            Icons.arrow_forward,
            _generateChallenge,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return workspace('Coding Practice Arena', [
      hero(
        'Coding Practice Arena',
        'Solve challenges, unlock hints and '
            'improve your programming skills.',
        Icons.emoji_events_rounded,
      ),
      const SizedBox(height: 18),
      _statistics(),
      _configuration(),
      if (result != null) _challenge(),
    ]);
  }
}
