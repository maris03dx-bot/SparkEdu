import 'package:material_ui/material_ui.dart';

import '../../services/spark_ai_service.dart';
import 'widgets/coding_workspace.dart';
import 'widgets/language_selector.dart';
import 'widgets/code_editor.dart';
import 'widgets/code_viewer.dart';
import 'widgets/coding_result_panel.dart';

class CodeConverterScreen extends StatefulWidget {
  const CodeConverterScreen({super.key});

  @override
  State<CodeConverterScreen> createState() => _CodeConverterScreenState();
}

class _CodeConverterScreenState
    extends CodingWorkspaceState<CodeConverterScreen> {
  @override
  Color get accent => const Color(0xFF168E99);

  final _source = TextEditingController();
  final _requirements = TextEditingController();

  String _sourceLanguage = 'Python';
  String _targetLanguage = 'Java';
  String _style = 'Natural target language';

  String _submittedSource = '';
  String _submittedFrom = '';
  String _submittedTo = '';

  bool _includeComments = true;

  @override
  void dispose() {
    _source.dispose();
    _requirements.dispose();
    super.dispose();
  }

  void _swapLanguages() {
    if (loading) return;

    setState(() {
      final previous = _sourceLanguage;

      _sourceLanguage = _targetLanguage;
      _targetLanguage = previous;

      result = null;
      error = null;
    });

    message('Languages swapped. Update the source code as needed.');
  }

  void _reverseTranslation() {
    if (loading || result == null) return;

    final translated = value('convertedCode');

    if (translated.length > 16000) {
      message('The translated code exceeds the input limit.');
      return;
    }

    setState(() {
      _sourceLanguage = _submittedTo;
      _targetLanguage = _submittedFrom;

      _source.text = translated;
      result = null;
      error = null;
    });

    message('Translated code loaded for reverse conversion.');
  }

  Future<void> _convert() async {
    if (loading || !checkSource(_source.text)) return;

    if (_sourceLanguage == _targetLanguage) {
      message('Select two different programming languages.');
      return;
    }

    _submittedSource = _source.text;
    _submittedFrom = _sourceLanguage;
    _submittedTo = _targetLanguage;

    await request(
      feature: 'Code Translator',
      instructions: '''
Translate the original source program into
the requested target programming language.

Preserve the intended algorithm, functionality,
inputs and outputs where possible.

Use the requested conversion style.

Provide complete converted code.
Include necessary imports and entry points.
Add explanatory code comments if requested.

Explain important syntax differences.
Identify required libraries or runtime dependencies.
Explain incompatibilities and behavior differences.
Do not invent equivalent APIs.

Provide example inputs and expected outputs
where applicable.

If conversion is not fully possible, clearly
identify unsupported portions and assumptions.

Never claim that either program was executed.
''',
      inputs: {
        'sourceCode': _submittedSource,
        'sourceLanguage': _submittedFrom,
        'targetLanguage': _submittedTo,
        'conversionStyle': _style,
        'includeComments': '$_includeComments',
        'requirements': _requirements.text.trim(),
      },
      schema: {
        'convertedCode': '',
        'summary': '',
        'syntaxDifferences': '',
        'dependencies': '',
        'compatibility': '',
        'exampleInput': '',
        'expectedOutput': '',
        'verification': '',
      },
      validate: (data) {
        if ((data['convertedCode'] as String).trim().isEmpty) {
          throw const SparkAIException('No converted code was returned.');
        }
      },
    );
  }

  Widget _languageControls() {
    return CodingResultPanel(
      title: 'Translation languages',
      icon: Icons.swap_horiz,
      accent: accent,
      child: Column(
        children: [
          LanguageSelector(
            value: _sourceLanguage,
            label: 'Translate from',
            allowAuto: false,
            onChanged: loading
                ? null
                : (v) {
                    setState(() => _sourceLanguage = v);
                  },
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: loading ? null : _swapLanguages,
            icon: const Icon(Icons.swap_vert),
            label: const Text('Swap languages'),
          ),
          const SizedBox(height: 8),
          LanguageSelector(
            value: _targetLanguage,
            label: 'Translate to',
            allowAuto: false,
            onChanged: loading
                ? null
                : (v) {
                    setState(() => _targetLanguage = v);
                  },
          ),
        ],
      ),
    );
  }

  Widget _translationWorkspace() {
    final editor = CodeEditor(
      controller: _source,
      language: _sourceLanguage,
      title: 'Source - $_sourceLanguage',
      enabled: !loading,
    );

    final output = result == null
        ? Container(
            width: double.infinity,
            height: 280,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF171B2A),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.code, size: 42, color: Colors.white38),
                const SizedBox(height: 14),
                Text(
                  '$_targetLanguage output',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Converted code will appear here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white54),
                ),
              ],
            ),
          )
        : CodeViewer(
            code: value('convertedCode'),
            title: 'Last translation',
            language: _submittedTo,
          );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 650) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: editor),
              const SizedBox(width: 14),
              Expanded(child: output),
            ],
          );
        }

        return Column(
          children: [
            editor,
            const SizedBox(height: 12),
            Icon(Icons.arrow_downward, size: 28, color: accent),
            const SizedBox(height: 12),
            output,
          ],
        );
      },
    );
  }

  Widget _results() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CodingResultPanel(
          title: 'Translation completed',
          icon: Icons.swap_horiz,
          accent: accent,
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      _submittedFrom,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  Icon(Icons.arrow_forward, color: accent),
                  Expanded(
                    child: Text(
                      _submittedTo,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SelectableText(
                value('summary'),
                style: const TextStyle(height: 1.5),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: _reverseTranslation,
                icon: const Icon(Icons.swap_horiz),
                label: const Text('Reverse translation'),
              ),
            ],
          ),
        ),
        textPanel(
          'Language syntax differences',
          value('syntaxDifferences'),
          Icons.code,
        ),
        textPanel(
          'Libraries and dependencies',
          value('dependencies'),
          Icons.extension_outlined,
        ),
        textPanel(
          'Compatibility and limitations',
          value('compatibility'),
          Icons.info_outline,
        ),
        textPanel('Example input', value('exampleInput'), Icons.input),
        textPanel('Expected output', value('expectedOutput'), Icons.terminal),
        textPanel(
          'Verification checklist',
          value('verification'),
          Icons.checklist,
        ),
        CodeViewer(
          code: _submittedSource,
          title: 'Original submitted code',
          language: _submittedFrom,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return workspace('Code Translator', [
      hero(
        'Code Translator',
        'Translate programs between languages '
            'and understand their differences.',
        Icons.swap_horiz_rounded,
      ),
      const SizedBox(height: 18),
      _languageControls(),
      _translationWorkspace(),
      const SizedBox(height: 16),
      CodingResultPanel(
        title: 'Conversion preferences',
        icon: Icons.tune,
        accent: accent,
        child: Column(
          children: [
            choices(
              'Translation style',
              [
                'Natural target language',
                'Close to original',
                'Beginner friendly',
              ],
              _style,
              (v) => _style = v,
            ),
            const SizedBox(height: 10),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Include explanatory comments'),
              value: _includeComments,
              onChanged: loading
                  ? null
                  : (v) {
                      setState(() {
                        _includeComments = v;
                      });
                    },
            ),
            const SizedBox(height: 12),
            field(
              _requirements,
              'Additional requirements (optional)',
              'Example: Use Java without external libraries.',
            ),
            action('Translate code', Icons.swap_horiz, _convert),
            status(),
          ],
        ),
      ),
      if (result != null) _results(),
    ]);
  }
}
