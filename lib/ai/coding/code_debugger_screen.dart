import 'package:material_ui/material_ui.dart';

import '../../services/coding_ai_service.dart';
import '../../services/spark_ai_service.dart';

import 'widgets/coding_theme.dart';
import 'widgets/language_selector.dart';
import 'widgets/code_editor.dart';
import 'widgets/code_viewer.dart';
import 'widgets/coding_result_panel.dart';

class CodeDebuggerScreen extends StatefulWidget {
  const CodeDebuggerScreen({super.key});

  @override
  State<CodeDebuggerScreen> createState() => _CodeDebuggerScreenState();
}

class _CodeDebuggerScreenState extends State<CodeDebuggerScreen> {
  static const accent = Color(0xFFB94040);

  final _source = TextEditingController();
  final _errors = TextEditingController();
  final _expectedBehavior = TextEditingController();

  String _language = 'Auto Detect';
  String _errorType = 'Automatic';

  String _originalCode = '';
  String? _error;

  bool _loading = false;
  bool _showOriginal = false;

  Map<String, dynamic>? _result;

  @override
  void dispose() {
    _source.dispose();
    _errors.dispose();
    _expectedBehavior.dispose();
    super.dispose();
  }

  Future<void> _debug() async {
    if (_loading) return;

    final source = _source.text;

    if (source.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter the code you want to debug.')),
      );
      return;
    }

    if (source.length > 16000) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please limit the source code to 16000 characters.'),
        ),
      );
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _loading = true;
      _error = null;
      _result = null;
      _originalCode = source;
      _showOriginal = false;
    });

    try {
      final result = await CodingAIService.generate(
        feature: 'Debug Studio',
        instructions: '''
Perform a careful static analysis of the source code.

Identify syntax errors, logic errors,
possible runtime errors and other relevant issues.

Use the supplied error messages and expected
behavior to understand the intended program.

Provide a complete corrected version.
Preserve intended functionality.
Avoid unrelated modifications.

Return issues as a JSON array.
Each issue must contain:
- title: short issue name
- severity: Error, Warning or Suggestion
- line: original source line number, or 0 if uncertain
- explanation: reason for the issue
- fix: suggested correction

If no issue is identified, return an empty issues array
and preserve the original code.

Do not invent compiler messages.
Distinguish confirmed findings from assumptions.
Never claim to have executed the program.
''',
        inputs: {
          'language': _language,
          'errorType': _errorType,
          'sourceCode': source,
          'reportedErrors': _errors.text.trim(),
          'expectedBehavior': _expectedBehavior.text.trim(),
        },
        schema: {
          'language': '',
          'summary': '',
          'correctedCode': '',
          'issues': [
            {
              'title': '',
              'severity': '',
              'line': 0,
              'explanation': '',
              'fix': '',
            },
          ],
          'testingAdvice': '',
        },
      );

      final corrected = result['correctedCode'] as String;

      if (corrected.trim().isEmpty) {
        throw const SparkAIException('No corrected code was returned.');
      }

      for (final issue in result['issues'] as List) {
        if (issue is! Map<String, dynamic> ||
            issue['title'] is! String ||
            issue['severity'] is! String ||
            issue['line'] is! int ||
            issue['explanation'] is! String ||
            issue['fix'] is! String) {
          throw const SparkAIException(
            'Invalid issue analysis. Please try again.',
          );
        }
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
        _error = 'Unable to analyze the source code.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Color _severityColor(String severity) {
    switch (severity.toLowerCase()) {
      case 'error':
        return CodingTheme.red;
      case 'warning':
        return CodingTheme.orange;
      default:
        return CodingTheme.blue;
    }
  }

  Widget _hero() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF9E3535), Color(0xFFD75C5C)],
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.bug_report_outlined, color: Colors.white, size: 44),
          SizedBox(height: 12),
          Text(
            'Debug Studio',
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          SizedBox(height: 8),
          Text(
            'Discover problems, understand their causes '
            'and learn how to fix them.',
            style: TextStyle(color: Colors.white, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _diagnostics() {
    return CodingResultPanel(
      title: 'Diagnostic settings',
      icon: Icons.manage_search,
      accent: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LanguageSelector(
            value: _language,
            onChanged: _loading
                ? null
                : (value) {
                    setState(() {
                      _language = value;
                    });
                  },
          ),
          const SizedBox(height: 16),
          const Text(
            'Problem type',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: ['Automatic', 'Syntax', 'Runtime', 'Logic', 'Compilation']
                .map((type) {
                  return ChoiceChip(
                    label: Text(type),
                    selected: _errorType == type,
                    selectedColor: const Color(0xFFFFDDDD),
                    onSelected: _loading
                        ? null
                        : (_) {
                            setState(() {
                              _errorType = type;
                            });
                          },
                  );
                })
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _errorDetails() {
    return CodingResultPanel(
      title: 'Problem details',
      icon: Icons.error_outline,
      accent: accent,
      child: Column(
        children: [
          TextField(
            controller: _errors,
            enabled: !_loading,
            maxLines: 4,
            maxLength: 4000,
            decoration: InputDecoration(
              labelText: 'Compiler or runtime errors',
              hintText: 'Paste the error message...',
              alignLabelWithHint: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _expectedBehavior,
            enabled: !_loading,
            maxLines: 3,
            maxLength: 2000,
            decoration: InputDecoration(
              labelText: 'Expected behavior (optional)',
              hintText: 'What should the program do?',
              alignLabelWithHint: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _loading ? null : _debug,
              icon: const Icon(Icons.bug_report),
              label: Text(
                _loading ? 'Analyzing source code...' : 'Analyze and fix',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.all(16),
              ),
            ),
          ),
          if (_loading) ...[
            const SizedBox(height: 16),
            const LinearProgressIndicator(color: accent),
          ],
          if (_error != null) ...[
            const SizedBox(height: 14),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
        ],
      ),
    );
  }

  Widget _issueCard(Map<String, dynamic> issue) {
    final severity = issue['severity'] as String;
    final color = _severityColor(severity);
    final line = issue['line'] as int;

    return CodingResultPanel(
      title: issue['title'] as String,
      icon: Icons.warning_amber_rounded,
      accent: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Chip(
                label: Text(severity),
                backgroundColor: color.withValues(alpha: 0.12),
              ),
              if (line > 0) Chip(label: Text('Line $line')),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Root cause',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          SelectableText(
            issue['explanation'] as String,
            style: const TextStyle(height: 1.5),
          ),
          const SizedBox(height: 14),
          const Text(
            'Suggested correction',
            style: TextStyle(
              color: CodingTheme.green,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          SelectableText(
            issue['fix'] as String,
            style: const TextStyle(height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _metric(String label, int value, Color color) {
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
              '$value',
              style: TextStyle(
                fontSize: 26,
                color: color,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              label,
              style: const TextStyle(fontSize: 11),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _results() {
    final result = _result!;
    final issues = (result['issues'] as List).cast<Map<String, dynamic>>();

    final errors = issues
        .where((item) => (item['severity'] as String).toLowerCase() == 'error')
        .length;

    final warnings = issues
        .where(
          (item) => (item['severity'] as String).toLowerCase() == 'warning',
        )
        .length;

    final suggestions = issues.length - errors - warnings;

    final corrected = result['correctedCode'] as String;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        CodingResultPanel(
          title: 'Diagnostic report',
          icon: Icons.analytics_outlined,
          accent: accent,
          child: Column(
            children: [
              Row(
                children: [
                  _metric('Errors', errors, CodingTheme.red),
                  const SizedBox(width: 8),
                  _metric('Warnings', warnings, CodingTheme.orange),
                  const SizedBox(width: 8),
                  _metric('Suggestions', suggestions, CodingTheme.blue),
                ],
              ),
              const SizedBox(height: 16),
              SelectableText(
                result['summary'] as String,
                style: const TextStyle(height: 1.5),
              ),
            ],
          ),
        ),
        if (issues.isEmpty)
          const CodingResultPanel(
            title: 'No issues identified',
            icon: Icons.info_outline,
            accent: CodingTheme.green,
            child: Text(
              'SparkAI did not identify a problem during '
              'static analysis. This does not guarantee '
              'that the program is error-free.',
            ),
          ),
        ...issues.map(_issueCard),
        CodingResultPanel(
          title: 'Code comparison',
          icon: Icons.compare_arrows,
          accent: accent,
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: const Text('Original'),
                      selected: _showOriginal,
                      onSelected: (_) {
                        setState(() {
                          _showOriginal = true;
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: const Text('Corrected'),
                      selected: !_showOriginal,
                      selectedColor: const Color(0xFFDDF5E5),
                      onSelected: (_) {
                        setState(() {
                          _showOriginal = false;
                        });
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              CodeViewer(
                code: _showOriginal ? _originalCode : corrected,
                title: _showOriginal ? 'Original code' : 'Corrected code',
                language: result['language'] as String,
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.edit_note),
                  label: const Text('Load corrected code into editor'),
                  onPressed: () {
                    _source.text = corrected;

                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Corrected code loaded.')),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        CodingResultPanel(
          title: 'Recommended verification',
          icon: Icons.checklist,
          accent: CodingTheme.green,
          child: SelectableText(
            result['testingAdvice'] as String,
            style: const TextStyle(height: 1.5),
          ),
        ),
        const Text(
          'This report is based on AI static analysis. '
          'Compile and test the corrected program before use.',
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
        title: const Text('Debug Studio'),
        backgroundColor: accent,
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
                  _diagnostics(),
                  CodeEditor(
                    controller: _source,
                    title: 'Original source code',
                    language: _language,
                    enabled: !_loading,
                  ),
                  const SizedBox(height: 16),
                  _errorDetails(),
                  if (_result != null) _results(),
                  const SizedBox(height: 16),
                  const Text(
                    'Do not paste passwords, API keys '
                    'or private information.',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
