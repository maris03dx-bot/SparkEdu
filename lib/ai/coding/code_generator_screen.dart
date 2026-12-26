import 'package:material_ui/material_ui.dart';

import '../../services/coding_ai_service.dart';
import '../../services/spark_ai_service.dart';

import 'widgets/coding_theme.dart';
import 'widgets/language_selector.dart';
import 'widgets/code_viewer.dart';
import 'widgets/coding_result_panel.dart';

class CodeGeneratorScreen extends StatefulWidget {
  const CodeGeneratorScreen({super.key});

  @override
  State<CodeGeneratorScreen> createState() => _CodeGeneratorScreenState();
}

class _CodeGeneratorScreenState extends State<CodeGeneratorScreen> {
  final _requirements = TextEditingController();
  final _inputExample = TextEditingController();

  String _language = 'Python';
  String _level = 'Beginner';
  String _style = 'Commented';

  bool _loading = false;
  bool _includeTests = true;
  bool _includeExplanation = true;

  String? _error;
  Map<String, dynamic>? _result;

  @override
  void dispose() {
    _requirements.dispose();
    _inputExample.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    if (_loading) return;

    final requirements = _requirements.text.trim();

    if (requirements.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Describe the program you want to create.'),
        ),
      );
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _loading = true;
      _error = null;
      _result = null;
    });

    try {
      final result = await CodingAIService.generate(
        feature: 'Generator Studio',
        instructions: '''
Generate a complete educational program.

Follow the requested programming language,
learning level and code style.

Include necessary imports.
Preserve correct syntax and indentation.
Use clear variable names.
Avoid unnecessary dependencies.

Include sample input and expected output.
Provide test examples only when requested.
Provide an explanation only when requested.

Explain time and space complexity when relevant.
State setup requirements and assumptions.

Do not claim that the program has been executed.
Use empty strings for optional unused fields.
''',
        inputs: {
          'requirements': requirements,
          'language': _language,
          'learningLevel': _level,
          'codeStyle': _style,
          'sampleInput': _inputExample.text.trim(),
          'includeTests': '$_includeTests',
          'includeExplanation': '$_includeExplanation',
        },
        schema: {
          'title': '',
          'language': '',
          'code': '',
          'explanation': '',
          'sampleInput': '',
          'sampleOutput': '',
          'complexity': '',
          'setup': '',
          'tests': '',
        },
      );

      if ((result['code'] as String).trim().isEmpty) {
        throw const SparkAIException(
          'No program was generated. Please try again.',
        );
      }

      if (!mounted) return;

      setState(() {
        _result = result;
      });
    } on SparkAIException catch (error) {
      if (!mounted) return;

      setState(() {
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _error = 'Unable to generate the program.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Widget _choices(
    String title,
    List<String> options,
    String selected,
    ValueChanged<String> onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: options.map((option) {
            return ChoiceChip(
              label: Text(option),
              selected: selected == option,
              selectedColor: const Color(0xFFE4DBFF),
              onSelected: _loading
                  ? null
                  : (_) {
                      setState(() {
                        onChanged(option);
                      });
                    },
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _section(String title, String key, IconData icon) {
    final value = _result?[key] as String? ?? '';

    if (value.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    return CodingResultPanel(
      title: title,
      icon: icon,
      child: SelectableText(value, style: const TextStyle(height: 1.6)),
    );
  }

  Widget _hero() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [CodingTheme.purple, Color(0xFF9276E8)],
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.code_rounded, size: 42, color: Colors.white),
          SizedBox(height: 14),
          Text(
            'Generator Studio',
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          SizedBox(height: 8),
          Text(
            'Transform your ideas into complete programs.',
            style: TextStyle(color: Colors.white, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _configuration() {
    return CodingResultPanel(
      title: 'Program configuration',
      icon: Icons.tune_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LanguageSelector(
            value: _language,
            allowAuto: false,
            onChanged: _loading
                ? null
                : (value) {
                    setState(() {
                      _language = value;
                    });
                  },
          ),
          const SizedBox(height: 18),
          _choices(
            'Learning level',
            ['Beginner', 'Intermediate', 'Advanced'],
            _level,
            (value) => _level = value,
          ),
          const SizedBox(height: 18),
          _choices(
            'Code style',
            ['Simple', 'Commented', 'Modular', 'OOP'],
            _style,
            (value) => _style = value,
          ),
        ],
      ),
    );
  }

  Widget _requirementsPanel() {
    return CodingResultPanel(
      title: 'What do you want to build?',
      icon: Icons.lightbulb_outline,
      child: Column(
        children: [
          TextField(
            controller: _requirements,
            enabled: !_loading,
            maxLines: 6,
            maxLength: 6000,
            decoration: InputDecoration(
              hintText:
                  'Example: Create a Python program '
                  'that implements binary search...',
              filled: true,
              fillColor: CodingTheme.background,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _inputExample,
            enabled: !_loading,
            maxLines: 3,
            maxLength: 2000,
            decoration: InputDecoration(
              labelText: 'Example input (optional)',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Include explanation'),
            value: _includeExplanation,
            onChanged: _loading
                ? null
                : (value) {
                    setState(() {
                      _includeExplanation = value;
                    });
                  },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Include test examples'),
            value: _includeTests,
            onChanged: _loading
                ? null
                : (value) {
                    setState(() {
                      _includeTests = value;
                    });
                  },
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _loading ? null : _generate,
              icon: const Icon(Icons.auto_awesome),
              label: Text(
                _loading ? 'Generating program...' : 'Generate program',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: CodingTheme.purple,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.all(16),
              ),
            ),
          ),
          if (_loading) ...[
            const SizedBox(height: 16),
            const LinearProgressIndicator(),
          ],
          if (_error != null) ...[
            const SizedBox(height: 14),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
        ],
      ),
    );
  }

  Widget _results() {
    final result = _result!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(
          result['title'] as String,
          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 14),
        CodeViewer(
          code: result['code'] as String,
          language: result['language'] as String,
          title: 'Generated program',
        ),
        const SizedBox(height: 16),
        _section('Setup requirements', 'setup', Icons.settings_outlined),
        _section('Sample input', 'sampleInput', Icons.input),
        _section('Expected output', 'sampleOutput', Icons.terminal),
        _section('How it works', 'explanation', Icons.menu_book_outlined),
        _section('Complexity analysis', 'complexity', Icons.analytics_outlined),
        _section('Suggested test cases', 'tests', Icons.checklist),
        const Text(
          'Generated code and test examples have not '
          'been executed. Review them before use.',
          style: TextStyle(color: Colors.grey, fontSize: 12, height: 1.5),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CodingTheme.background,
      appBar: AppBar(
        title: const Text('Generator Studio'),
        backgroundColor: CodingTheme.purple,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                children: [
                  _hero(),
                  const SizedBox(height: 18),
                  _configuration(),
                  _requirementsPanel(),
                  if (_result != null) _results(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
