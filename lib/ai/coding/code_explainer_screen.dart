import 'package:material_ui/material_ui.dart';

import '../../services/spark_ai_service.dart';
import 'widgets/coding_workspace.dart';
import 'widgets/language_selector.dart';
import 'widgets/code_editor.dart';
import 'widgets/code_viewer.dart';
import 'widgets/coding_result_panel.dart';

class CodeExplainerScreen extends StatefulWidget {
  const CodeExplainerScreen({super.key});

  @override
  State<CodeExplainerScreen> createState() => _CodeExplainerScreenState();
}

class _CodeExplainerScreenState
    extends CodingWorkspaceState<CodeExplainerScreen> {
  @override
  Color get accent => const Color(0xFF2476D2);

  final _source = TextEditingController();
  final _focus = TextEditingController();

  String _language = 'Auto Detect';
  String _level = 'Beginner';
  String _submittedSource = '';

  int? _selectedStep;

  @override
  void dispose() {
    _source.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _explain() async {
    if (loading || !checkSource(_source.text)) return;

    final source = _source.text;
    final lineCount = source.split('\n').length;

    _submittedSource = source;
    _selectedStep = null;

    await request(
      feature: 'Code Explorer',
      instructions: '''
Explain the supplied program for the selected learning level.

Identify its purpose and detected programming language.

Create up to ten logical explanation steps.
Each step must include:
- startLine: first original line number, starting at 1
- endLine: last original line number
- title: short description
- explanation: detailed explanation

Use actual original source line numbers.
Do not invent lines.
Group related statements when necessary.

Explain important variables, functions and control flow.
Provide a small worked dry run where applicable.
Discuss complexity and common misunderstandings.

Answer the student's focus question when supplied.
Do not rewrite the program unnecessarily.
Do not claim that the code was executed.
''',
      inputs: {
        'sourceCode': source,
        'language': _language,
        'level': _level,
        'focusQuestion': _focus.text.trim(),
        'lineCount': '$lineCount',
      },
      schema: {
        'language': '',
        'overview': '',
        'steps': [
          {'startLine': 1, 'endLine': 1, 'title': '', 'explanation': ''},
        ],
        'variables': '',
        'functions': '',
        'dryRun': '',
        'complexity': '',
        'focusAnswer': '',
        'learningPoints': '',
      },
      validate: (data) {
        final steps = data['steps'] as List;

        if (steps.isEmpty || steps.length > 10) {
          throw const SparkAIException(
            'Invalid explanation steps. Try a shorter program.',
          );
        }

        for (final step in steps) {
          if (step is! Map<String, dynamic> ||
              step['startLine'] is! int ||
              step['endLine'] is! int ||
              step['title'] is! String ||
              step['explanation'] is! String) {
            throw const SparkAIException('Invalid source explanation.');
          }

          final start = step['startLine'] as int;
          final end = step['endLine'] as int;

          if (start < 1 || end < start || end > lineCount) {
            throw const SparkAIException(
              'SparkAI returned incorrect line references.',
            );
          }
        }
      },
    );
  }

  Widget _lineExplorer() {
    final lines = _submittedSource.split('\n');

    final steps = (result!['steps'] as List).cast<Map<String, dynamic>>();

    int? start;
    int? end;

    if (_selectedStep != null) {
      final selected = steps[_selectedStep!];

      start = selected['startLine'] as int;
      end = selected['endLine'] as int;
    }

    return CodingResultPanel(
      title: 'Interactive source explorer',
      icon: Icons.code,
      accent: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Select an explanation step to highlight '
            'its corresponding source lines.',
          ),
          const SizedBox(height: 12),
          Container(
            height: 300,
            decoration: BoxDecoration(
              color: const Color(0xFF171B2A),
              borderRadius: BorderRadius.circular(12),
            ),
            child: ListView.builder(
              padding: const EdgeInsets.all(10),
              itemCount: lines.length,
              itemBuilder: (context, index) {
                final number = index + 1;

                final highlighted =
                    start != null &&
                    end != null &&
                    number >= start &&
                    number <= end;

                return Container(
                  color: highlighted
                      ? accent.withValues(alpha: 0.45)
                      : Colors.transparent,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 40,
                        child: Text(
                          '$number',
                          style: const TextStyle(
                            color: Colors.white54,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                      Expanded(
                        child: SelectableText(
                          lines[index],
                          style: const TextStyle(
                            color: Colors.white,
                            fontFamily: 'monospace',
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          if (start != null && end != null)
            Text(
              'Selected lines: $start - $end',
              style: TextStyle(color: accent, fontWeight: FontWeight.bold),
            ),
          const SizedBox(height: 12),
          ...List.generate(steps.length, (index) {
            final step = steps[index];
            final selected = _selectedStep == index;

            return Card(
              elevation: 0,
              color: selected
                  ? const Color(0xFFE7F0FF)
                  : const Color(0xFFF7F8FB),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  setState(() {
                    _selectedStep = selected ? null : index;
                  });
                },
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Lines ${step['startLine']} - "
                        "${step['endLine']}",
                        style: TextStyle(
                          color: accent,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        step['title'] as String,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      if (selected) ...[
                        const SizedBox(height: 10),
                        SelectableText(
                          step['explanation'] as String,
                          style: const TextStyle(height: 1.6),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _results() {
    return Column(
      children: [
        textPanel('Program overview', value('overview'), Icons.info_outline),
        _lineExplorer(),
        textPanel(
          'Variables and data',
          value('variables'),
          Icons.storage_outlined,
        ),
        textPanel(
          'Functions and methods',
          value('functions'),
          Icons.account_tree_outlined,
        ),
        textPanel('Step-by-step dry run', value('dryRun'), Icons.timeline),
        textPanel(
          'Complexity analysis',
          value('complexity'),
          Icons.analytics_outlined,
        ),
        textPanel(
          'Your question explained',
          value('focusAnswer'),
          Icons.question_answer_outlined,
        ),
        textPanel(
          'Key learning points',
          value('learningPoints'),
          Icons.school_outlined,
        ),
        CodeViewer(
          code: _submittedSource,
          title: 'Submitted source code',
          language: value('language'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return workspace('Code Explorer', [
      hero(
        'Code Explorer',
        'Understand every statement, variable and '
            'function in your program.',
        Icons.menu_book_rounded,
      ),
      const SizedBox(height: 18),
      CodingResultPanel(
        title: 'Learning preferences',
        icon: Icons.school_outlined,
        accent: accent,
        child: Column(
          children: [
            LanguageSelector(
              value: _language,
              onChanged: loading
                  ? null
                  : (v) {
                      setState(() => _language = v);
                    },
            ),
            const SizedBox(height: 18),
            choices(
              'Explanation level',
              ['Beginner', 'Intermediate', 'Advanced'],
              _level,
              (v) => _level = v,
            ),
          ],
        ),
      ),
      CodeEditor(
        controller: _source,
        language: _language,
        title: 'Code to explore',
        enabled: !loading,
      ),
      const SizedBox(height: 16),
      CodingResultPanel(
        title: 'Ask about your code',
        icon: Icons.question_answer_outlined,
        accent: accent,
        child: Column(
          children: [
            field(
              _focus,
              'Focus question (optional)',
              'Example: Why is recursion used here?',
            ),
            action('Explore this code', Icons.auto_awesome, _explain),
            status(),
          ],
        ),
      ),
      if (result != null) _results(),
    ]);
  }
}
