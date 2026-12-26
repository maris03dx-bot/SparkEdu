import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'coding_theme.dart';

class CodeViewer extends StatelessWidget {
  final String code;
  final String title;
  final String language;

  const CodeViewer({
    super.key,
    required this.code,
    this.title = 'Generated code',
    this.language = '',
  });

  static final _tokens = RegExp(
    r'''(//[^\n]*|/\*[\s\S]*?\*/|#[^\n]*|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|\b(?:class|public|private|static|void|int|float|double|char|bool|boolean|String|return|if|else|elif|for|while|break|continue|import|from|def|function|var|let|const|final|new|async|await|try|catch|except|throw|true|false|null|None|True|False|print|printf|struct|enum|extends|implements|SELECT|FROM|WHERE|JOIN)\b|\b\d+(?:\.\d+)?\b)''',
  );

  List<TextSpan> _highlight() {
    final spans = <TextSpan>[];
    int position = 0;

    for (final match in _tokens.allMatches(code)) {
      if (match.start > position) {
        spans.add(TextSpan(text: code.substring(position, match.start)));
      }

      final token = match.group(0)!;
      Color color = const Color(0xFFC5A3FF);

      if (token.startsWith('//') ||
          token.startsWith('/*') ||
          token.startsWith('#')) {
        color = const Color(0xFF8492A6);
      } else if (token.startsWith('"') || token.startsWith("'")) {
        color = const Color(0xFF9EE6A8);
      } else if (RegExp(r'^\d').hasMatch(token)) {
        color = const Color(0xFFF6C177);
      }

      spans.add(
        TextSpan(
          text: token,
          style: TextStyle(color: color),
        ),
      );

      position = match.end;
    }

    if (position < code.length) {
      spans.add(TextSpan(text: code.substring(position)));
    }

    return spans;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: CodingTheme.editor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            color: CodingTheme.editorHeader,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    language.isEmpty ? title : '$title - $language',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Copy code',
                  onPressed: () async {
                    try {
                      await Clipboard.setData(ClipboardData(text: code));

                      if (!context.mounted) return;

                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Code copied.')),
                      );
                    } catch (_) {
                      if (!context.mounted) return;

                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Unable to copy code.')),
                      );
                    }
                  },
                  icon: const Icon(Icons.copy, color: Colors.white70),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SelectableText.rich(
                TextSpan(
                  style: const TextStyle(
                    color: Color(0xFFE2E8F0),
                    fontFamily: 'monospace',
                    fontSize: 13,
                    height: 1.6,
                  ),
                  children: _highlight(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
