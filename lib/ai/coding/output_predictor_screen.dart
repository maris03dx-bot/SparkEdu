import 'package:material_ui/material_ui.dart';

import '../../services/spark_ai_service.dart';
import 'widgets/coding_workspace.dart';
import 'widgets/language_selector.dart';
import 'widgets/code_editor.dart';
import 'widgets/coding_result_panel.dart';

class OutputPredictorScreen extends StatefulWidget {
  const OutputPredictorScreen({super.key});

  @override
  State<OutputPredictorScreen> createState() => _OutputPredictorScreenState();
}

class _OutputPredictorScreenState
    extends CodingWorkspaceState<OutputPredictorScreen> {
  @override
  Color get accent => const Color(0xFF15966B);

  final _source = TextEditingController();
  final _stdin = TextEditingController();

  String _language = 'Auto Detect';
  String _detail = 'Detailed';
  String _submittedSource = '';

  int _currentStep = 0;

  @override
  void dispose() {
    _source.dispose();
    _stdin.dispose();
    super.dispose();
  }

  Future<void> _predict() async {
    if (loading || !checkSource(_source.text)) return;

    _submittedSource = _source.text;
    _currentStep = 0;

    final lineCount = _submittedSource.split('\n').length;

    await request(
      feature: 'Output Simulator',
      instructions: '''
Analyze the supplied program through logical reasoning.

Do not execute the program or claim that it was executed.

Use the supplied standard input exactly as given.

Predict the program output where determinable.

If the program needs additional input, depends on
randomness, external files, network access, undefined
behavior or an unknown environment, explain this.

Identify likely syntax or runtime errors if applicable.

The status must be one of:
Predicted output
Needs input
Possible error
Indeterminate

Create up to eight representative execution trace steps.
For each step include:
- title
- line: original source line number, or 0 if uncertain
- explanation
- variables: array of name and value strings
- outputSoFar: accumulated predicted standard output

Use actual source line numbers.

If a trace cannot reasonably be produced,
return an empty steps array.

Do not invent variable values or environment details.
Use empty strings for inapplicable fields.

Clearly distinguish predicted behavior from verified
runtime results.
''',
      inputs: {
        'sourceCode': _submittedSource,
        'language': _language,
        'standardInput': _stdin.text,
        'traceDetail': _detail,
        'lineCount': '$lineCount',
      },
      schema: {
        'language': '',
        'status': '',
        'stdout': '',
        'stderr': '',
        'summary': '',
        'assumptions': '',
        'steps': [
          {
            'title': '',
            'line': 0,
            'explanation': '',
            'variables': [
              {'name': '', 'value': ''},
            ],
            'outputSoFar': '',
          },
        ],
      },
      validate: (data) {
        const statuses = [
          'Predicted output',
          'Needs input',
          'Possible error',
          'Indeterminate',
        ];

        if (!statuses.contains(data['status'])) {
          throw const SparkAIException('Invalid prediction status.');
        }

        final steps = data['steps'] as List;

        if (steps.length > 8) {
          throw const SparkAIException('Too many trace steps were returned.');
        }

        for (final step in steps) {
          if (step is! Map<String, dynamic> ||
              step['title'] is! String ||
              step['line'] is! int ||
              step['explanation'] is! String ||
              step['variables'] is! List ||
              step['outputSoFar'] is! String) {
            throw const SparkAIException('Invalid execution trace.');
          }

          final line = step['line'] as int;

          if (line < 0 || line > lineCount) {
            throw const SparkAIException('Invalid source line reference.');
          }

          for (final variable in step['variables'] as List) {
            if (variable is! Map<String, dynamic> ||
                variable['name'] is! String ||
                variable['value'] is! String) {
              throw const SparkAIException('Invalid variable trace.');
            }
          }
        }
      },
    );
  }

  Widget _terminal({
    required String title,
    required String output,
    String emptyMessage = 'No output predicted.',
    Color textColor = const Color(0xFF9EE6A8),
  }) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            color: const Color(0xFF252B3D),
            child: Row(
              children: [
                const Icon(Icons.terminal, color: Colors.white70),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 100),
            padding: const EdgeInsets.all(16),
            child: SelectableText(
              output.isEmpty ? emptyMessage : output,
              style: TextStyle(
                color: output.isEmpty ? Colors.white54 : textColor,
                fontFamily: 'monospace',
                fontSize: 14,
                height: 1.6,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _variables(List variables) {
    if (variables.isEmpty) {
      return const Text('No relevant variables at this step.');
    }

    return Column(
      children: [
        const Row(
          children: [
            Expanded(
              child: Text(
                'Variable',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            Expanded(
              child: Text(
                'Predicted value',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        const Divider(),
        ...variables.map((item) {
          final variable = item as Map<String, dynamic>;

          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: SelectableText(
                    variable['name'] as String,
                    style: TextStyle(
                      color: accent,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Expanded(
                  child: SelectableText(
                    variable['value'] as String,
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _trace() {
    final steps = (result!['steps'] as List).cast<Map<String, dynamic>>();

    if (steps.isEmpty) {
      return const SizedBox.shrink();
    }

    final step = steps[_currentStep];
    final line = step['line'] as int;
    final sourceLines = _submittedSource.split('\n');

    return CodingResultPanel(
      title: 'Interactive variable trace',
      icon: Icons.timeline,
      accent: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Step ${_currentStep + 1} of ${steps.length}',
            style: TextStyle(color: accent, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: (_currentStep + 1) / steps.length,
            color: accent,
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: List.generate(steps.length, (index) {
              return ChoiceChip(
                label: Text('${index + 1}'),
                selected: _currentStep == index,
                onSelected: (_) {
                  setState(() {
                    _currentStep = index;
                  });
                },
              );
            }),
          ),
          const SizedBox(height: 18),
          Text(
            step['title'] as String,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
          if (line > 0) ...[
            const SizedBox(height: 12),
            _terminal(
              title: 'Source line $line',
              output: sourceLines[line - 1],
              textColor: const Color(0xFFE2E8F0),
            ),
          ],
          const SizedBox(height: 14),
          SelectableText(
            step['explanation'] as String,
            style: const TextStyle(height: 1.6),
          ),
          const Divider(height: 28),
          _variables(step['variables'] as List),
          const SizedBox(height: 18),
          _terminal(
            title: 'Predicted output so far',
            output: step['outputSoFar'] as String,
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              IconButton(
                tooltip: 'Reset trace',
                onPressed: () {
                  setState(() {
                    _currentStep = 0;
                  });
                },
                icon: const Icon(Icons.restart_alt),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Previous step',
                onPressed: _currentStep == 0
                    ? null
                    : () {
                        setState(() {
                          _currentStep--;
                        });
                      },
                icon: const Icon(Icons.skip_previous),
              ),
              IconButton(
                tooltip: 'Next step',
                onPressed: _currentStep == steps.length - 1
                    ? null
                    : () {
                        setState(() {
                          _currentStep++;
                        });
                      },
                icon: const Icon(Icons.skip_next),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _results() {
    final predictionStatus = value('status');

    return Column(
      children: [
        CodingResultPanel(
          title: 'Prediction report',
          icon: Icons.analytics_outlined,
          accent: accent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Chip(label: Text(predictionStatus)),
              const SizedBox(height: 12),
              Text('Language: ${value('language')}'),
              const SizedBox(height: 10),
              SelectableText(value('summary')),
            ],
          ),
        ),
        _terminal(title: 'Predicted standard output', output: value('stdout')),
        if (value('stderr').isNotEmpty) ...[
          const SizedBox(height: 14),
          _terminal(
            title: 'Possible error output',
            output: value('stderr'),
            textColor: const Color(0xFFFF9292),
          ),
        ],
        const SizedBox(height: 16),
        _trace(),
        textPanel(
          'Assumptions and limitations',
          value('assumptions'),
          Icons.info_outline,
        ),
        const Text(
          'This is an AI-generated dry run, '
          'not actual program execution.',
          style: TextStyle(color: Colors.grey, fontSize: 12),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return workspace('Output Simulator', [
      hero(
        'Output Simulator',
        'Predict program behavior and explore '
            'variable changes step by step.',
        Icons.terminal_rounded,
      ),
      const SizedBox(height: 18),
      CodingResultPanel(
        title: 'Simulation settings',
        icon: Icons.tune,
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
              'Trace detail',
              ['Simple', 'Detailed'],
              _detail,
              (v) => _detail = v,
            ),
          ],
        ),
      ),
      CodeEditor(
        controller: _source,
        title: 'Program to analyze',
        language: _language,
        enabled: !loading,
      ),
      const SizedBox(height: 16),
      CodingResultPanel(
        title: 'Standard input (stdin)',
        icon: Icons.input,
        accent: accent,
        child: Column(
          children: [
            field(
              _stdin,
              'Input values (optional)',
              'Enter input exactly as the program expects.',
              lines: 4,
            ),
            action(
              'Predict program output',
              Icons.play_arrow_rounded,
              _predict,
            ),
            status(),
          ],
        ),
      ),
      if (result != null) _results(),
    ]);
  }
}
