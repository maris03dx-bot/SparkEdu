import 'package:material_ui/material_ui.dart';

import '../../services/spark_ai_service.dart';
import 'widgets/coding_workspace.dart';
import 'widgets/language_selector.dart';
import 'widgets/code_editor.dart';
import 'widgets/code_viewer.dart';
import 'widgets/coding_result_panel.dart';

class CodeOptimizerScreen extends StatefulWidget {
  const CodeOptimizerScreen({super.key});

  @override
  State<CodeOptimizerScreen> createState() => _CodeOptimizerScreenState();
}

class _CodeOptimizerScreenState
    extends CodingWorkspaceState<CodeOptimizerScreen> {
  @override
  Color get accent => const Color(0xFFB86B18);

  final _source = TextEditingController();
  final _constraints = TextEditingController();

  String _language = 'Auto Detect';
  String _goal = 'Balanced';
  String _original = '';

  bool _preserveBehavior = true;

  @override
  void dispose() {
    _source.dispose();
    _constraints.dispose();
    super.dispose();
  }

  Future<void> _optimize() async {
    if (loading || !checkSource(_source.text)) return;

    _original = _source.text;

    await request(
      feature: 'Code Optimizer',
      instructions: '''
Analyze the source program and suggest improvements.

Prioritize the selected optimization goal.

If preserveBehavior is true, preserve intended
functional behavior, input and output.

If false, alternative designs may be suggested,
but explicitly explain behavioral changes.

Return complete optimized code.

Estimate original and optimized time complexity.
Estimate original and optimized auxiliary space complexity.

Use appropriate Big O notation.
State assumptions about input size and operations.
If complexity cannot be determined, say so.

Do not invent runtime measurements, speed percentages,
memory measurements or benchmark results.

An unchanged asymptotic complexity is acceptable.
Do not make unnecessary changes.

For each improvement provide:
- title
- reason
- benefit
- tradeoff

Include verification suggestions and edge cases.
''',
      inputs: {
        'sourceCode': _original,
        'language': _language,
        'goal': _goal,
        'preserveBehavior': '$_preserveBehavior',
        'constraints': _constraints.text.trim(),
      },
      schema: {
        'language': '',
        'summary': '',
        'optimizedCode': '',
        'beforeTime': '',
        'afterTime': '',
        'beforeSpace': '',
        'afterSpace': '',
        'assumptions': '',
        'improvements': [
          {'title': '', 'reason': '', 'benefit': '', 'tradeoff': ''},
        ],
        'verification': '',
      },
      validate: (data) {
        if ((data['optimizedCode'] as String).trim().isEmpty) {
          throw const SparkAIException('No optimized code was returned.');
        }

        for (final item in data['improvements'] as List) {
          if (item is! Map<String, dynamic> ||
              item['title'] is! String ||
              item['reason'] is! String ||
              item['benefit'] is! String ||
              item['tradeoff'] is! String) {
            throw const SparkAIException('Invalid optimization report.');
          }
        }
      },
    );
  }

  Widget _complexityTile(String title, String before, String after) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F6F2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Original'),
                    const SizedBox(height: 6),
                    SelectableText(
                      before,
                      style: TextStyle(
                        color: accent,
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Icon(Icons.arrow_forward),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Optimized'),
                    const SizedBox(height: 6),
                    SelectableText(
                      after,
                      style: const TextStyle(
                        color: Color(0xFF246B99),
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _comparison() {
    final before = CodeViewer(
      code: _original,
      title: 'Original code',
      language: value('language'),
    );

    final after = CodeViewer(
      code: value('optimizedCode'),
      title: 'Optimized code',
      language: value('language'),
    );

    return CodingResultPanel(
      title: 'Before and after',
      icon: Icons.compare_arrows,
      accent: accent,
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 650) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: before),
                    const SizedBox(width: 12),
                    Expanded(child: after),
                  ],
                );
              }

              return Column(
                children: [before, const SizedBox(height: 12), after],
              );
            },
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            icon: const Icon(Icons.edit_note),
            label: const Text('Load optimized code into editor'),
            onPressed: () {
              _source.text = value('optimizedCode');
              message('Optimized code loaded.');
            },
          ),
        ],
      ),
    );
  }

  Widget _improvementCard(Map<String, dynamic> item) {
    return CodingResultPanel(
      title: item['title'] as String,
      icon: Icons.lightbulb_outline,
      accent: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Reason', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          SelectableText(item['reason'] as String),
          const SizedBox(height: 14),
          const Text(
            'Expected benefit',
            style: TextStyle(
              color: Color(0xFF15966B),
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          SelectableText(item['benefit'] as String),
          const SizedBox(height: 14),
          const Text(
            'Trade-off',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          SelectableText(item['tradeoff'] as String),
        ],
      ),
    );
  }

  Widget _results() {
    final improvements = (result!['improvements'] as List)
        .cast<Map<String, dynamic>>();

    return Column(
      children: [
        textPanel(
          'Optimization summary',
          value('summary'),
          Icons.analytics_outlined,
        ),
        CodingResultPanel(
          title: 'Complexity comparison',
          icon: Icons.speed,
          accent: accent,
          child: Column(
            children: [
              _complexityTile(
                'Time complexity',
                value('beforeTime'),
                value('afterTime'),
              ),
              const SizedBox(height: 12),
              _complexityTile(
                'Auxiliary space complexity',
                value('beforeSpace'),
                value('afterSpace'),
              ),
              const SizedBox(height: 14),
              const Text(
                'Theoretical AI estimates, not measured '
                'execution times or memory benchmarks.',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ],
          ),
        ),
        textPanel(
          'Analysis assumptions',
          value('assumptions'),
          Icons.info_outline,
        ),
        _comparison(),
        ...improvements.map(_improvementCard),
        textPanel(
          'Recommended verification',
          value('verification'),
          Icons.checklist,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return workspace('Code Optimizer', [
      hero(
        'Code Optimizer',
        'Improve efficiency, readability and '
            'resource usage while understanding trade-offs.',
        Icons.speed_rounded,
      ),
      const SizedBox(height: 18),
      CodingResultPanel(
        title: 'Optimization strategy',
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
              'Optimization goal',
              [
                'Balanced',
                'Faster execution',
                'Lower memory',
                'Readability',
                'Cleaner structure',
              ],
              _goal,
              (v) => _goal = v,
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Preserve intended behavior'),
              subtitle: const Text('Ask SparkAI to retain functionality.'),
              value: _preserveBehavior,
              onChanged: loading
                  ? null
                  : (v) {
                      setState(() {
                        _preserveBehavior = v;
                      });
                    },
            ),
          ],
        ),
      ),
      CodeEditor(
        controller: _source,
        language: _language,
        title: 'Code to optimize',
        enabled: !loading,
      ),
      const SizedBox(height: 16),
      CodingResultPanel(
        title: 'Optimization requirements',
        icon: Icons.settings_outlined,
        accent: accent,
        child: Column(
          children: [
            field(
              _constraints,
              'Constraints (optional)',
              'Example: Do not use external libraries.',
            ),
            action('Analyze and optimize', Icons.bolt, _optimize),
            status(),
          ],
        ),
      ),
      if (result != null) _results(),
    ]);
  }
}
