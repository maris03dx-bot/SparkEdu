import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'coding_theme.dart';

class CodeEditor extends StatefulWidget {
  final TextEditingController controller;
  final String title;
  final String language;
  final bool enabled;

  const CodeEditor({
    super.key,
    required this.controller,
    this.title = 'Source code',
    this.language = 'Auto Detect',
    this.enabled = true,
  });

  @override
  State<CodeEditor> createState() => _CodeEditorState();
}

class _CodeEditorState extends State<CodeEditor> {
  final ScrollController _editorScroll = ScrollController();
  final ScrollController _numberScroll = ScrollController();

  static const _lineHeight = 21.0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_refresh);
    _editorScroll.addListener(_syncScroll);
  }

  @override
  void didUpdateWidget(covariant CodeEditor oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_refresh);
      widget.controller.addListener(_refresh);
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _syncScroll() {
    if (!_numberScroll.hasClients) return;

    final offset = _editorScroll.offset.clamp(
      0.0,
      _numberScroll.position.maxScrollExtent,
    );

    _numberScroll.jumpTo(offset.toDouble());
  }

  @override
  void dispose() {
    widget.controller.removeListener(_refresh);
    _editorScroll.removeListener(_syncScroll);
    _editorScroll.dispose();
    _numberScroll.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);

    if (!mounted || !widget.enabled) return;

    if (data?.text != null) {
      widget.controller.text = data!.text!;
    }
  }

  @override
  Widget build(BuildContext context) {
    final lines = widget.controller.text.split('\n').length;

    return Container(
      decoration: BoxDecoration(
        color: CodingTheme.editor,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            color: CodingTheme.editorHeader,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                const Icon(Icons.code, color: Color(0xFFC5A3FF)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Paste code',
                  onPressed: widget.enabled ? _paste : null,
                  icon: const Icon(
                    Icons.content_paste,
                    color: Colors.white70,
                    size: 19,
                  ),
                ),
                IconButton(
                  tooltip: 'Clear code',
                  onPressed: widget.enabled ? widget.controller.clear : null,
                  icon: const Icon(
                    Icons.delete_outline,
                    color: Colors.white70,
                    size: 20,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 280,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  color: const Color(0xFF202536),
                  child: SingleChildScrollView(
                    controller: _numberScroll,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      children: List.generate(lines, (index) {
                        return SizedBox(
                          height: _lineHeight,
                          child: Center(
                            child: Text(
                              '${index + 1}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.white38,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                ),
                Expanded(
                  child: TextField(
                    controller: widget.controller,
                    scrollController: _editorScroll,
                    enabled: widget.enabled,
                    expands: true,
                    minLines: null,
                    maxLines: null,
                    autocorrect: false,
                    enableSuggestions: false,
                    smartDashesType: SmartDashesType.disabled,
                    smartQuotesType: SmartQuotesType.disabled,
                    textCapitalization: TextCapitalization.none,
                    keyboardType: TextInputType.multiline,
                    textAlignVertical: TextAlignVertical.top,
                    cursorColor: const Color(0xFFC5A3FF),
                    style: const TextStyle(
                      color: Color(0xFFE2E8F0),
                      fontFamily: 'monospace',
                      fontSize: 14,
                      height: 1.5,
                    ),
                    decoration: const InputDecoration(
                      hintText: 'Write or paste code here...',
                      hintStyle: TextStyle(color: Colors.white38),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.all(12),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            color: CodingTheme.editorHeader,
            padding: const EdgeInsets.all(10),
            child: Text(
              '${widget.language}  |  $lines lines',
              style: const TextStyle(color: Colors.white54, fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }
}
