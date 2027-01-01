import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../services/document_ai_service.dart';
import '../services/file_service.dart';
import '../services/ocr_service.dart';
import '../services/pdf_service.dart';
import '../services/spark_ai_service.dart';

const _purple = Color(0xFF6B4FD3);
const _background = Color(0xFFF7F5FA);
const _green = Color(0xFF15966B);
const _red = Color(0xFFB94040);

class DocumentChatScreen extends StatefulWidget {
  const DocumentChatScreen({super.key});

  @override
  State<DocumentChatScreen> createState() => _DocumentChatScreenState();
}

class _DocumentChatScreenState extends State<DocumentChatScreen> {
  final _document = TextEditingController();
  final _question = TextEditingController();
  final _scroll = ScrollController();

  final List<DocumentChatTurn> _history = [];

  String _source = 'Manual text';
  String? _error;
  String? _pendingQuestion;

  bool _importing = false;
  bool _asking = false;
  bool _showDocument = true;

  bool get _busy => _importing || _asking;

  bool get _documentReady {
    final text = _document.text.trim();

    return text.isNotEmpty &&
        text.length <= DocumentAIService.maxDocumentCharacters;
  }

  int get _wordCount {
    final text = _document.text.trim();

    return text.isEmpty ? 0 : text.split(RegExp(r'\s+')).length;
  }

  @override
  void dispose() {
    _document.dispose();
    _question.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // ========================================
  // SCROLL TO CONVERSATION
  // ========================================

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) {
        return;
      }

      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  // ========================================
  // CONFIRM DOCUMENT REPLACEMENT
  // ========================================

  Future<bool> _confirm({
    required String title,
    required String message,
    required String action,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext, false);
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(dialogContext, true);
            },
            child: Text(action),
          ),
        ],
      ),
    );

    return result == true;
  }

  // ========================================
  // IMPORT PDF OR PHOTO
  // ========================================

  Future<void> _import(bool photo) async {
    if (_busy) {
      return;
    }

    if (_document.text.trim().isNotEmpty) {
      final confirmed = await _confirm(
        title: 'Replace document?',
        message:
            'A successful import will replace '
            'your current document and clear its '
            'conversation.',
        action: 'Import',
      );

      if (!mounted || !confirmed || _busy) {
        return;
      }
    }

    setState(() {
      _importing = true;
      _error = null;
    });

    try {
      final file = photo
          ? await FileService.pickImage()
          : await FileService.pickFile();

      if (!mounted || file == null) {
        return;
      }

      final name = file.path.split(RegExp(r'[/\\]')).last;

      if (!photo && !name.toLowerCase().endsWith('.pdf')) {
        throw const FormatException('Please select a PDF document.');
      }

      if (await file.length() > 15 * 1024 * 1024) {
        throw const FormatException('Please select a file smaller than 15 MB.');
      }

      final text =
          (photo
                  ? await OCRService.readText(file)
                  : await PdfService.extractText(file))
              .trim();

      if (!mounted) {
        return;
      }

      if (text.isEmpty || text.startsWith('Error:')) {
        throw FormatException(
          photo
              ? 'No readable text was found. '
                    'Try a clearer photo.'
              : 'Unable to extract readable PDF text. '
                    'Scanned PDFs may require '
                    'individual page images.',
        );
      }

      setState(() {
        _document.text = text;
        _source = name;
        _history.clear();
        _question.clear();
        _pendingQuestion = null;
        _showDocument = true;
      });
    } on FormatException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error =
              'Unable to import this document. '
              'Please try another file.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _importing = false;
        });
      }
    }
  }

  // ========================================
  // RESET CONVERSATION
  // ========================================

  Future<void> _resetChat() async {
    if (_busy || _history.isEmpty) {
      return;
    }

    final confirmed = await _confirm(
      title: 'Reset conversation?',
      message:
          'All current messages will be cleared. '
          'Your document will remain available.',
      action: 'Reset',
    );

    if (!mounted || !confirmed || _busy) {
      return;
    }

    setState(() {
      _history.clear();
      _question.clear();
      _error = null;
      _pendingQuestion = null;
    });
  }

  // ========================================
  // REMOVE DOCUMENT
  // ========================================

  Future<void> _clearDocument() async {
    if (_busy) {
      return;
    }

    final confirmed = await _confirm(
      title: 'Clear document?',
      message:
          'The document and its conversation '
          'will be removed from this session.',
      action: 'Clear',
    );

    if (!mounted || !confirmed || _busy) {
      return;
    }

    setState(() {
      _document.clear();
      _question.clear();
      _history.clear();
      _source = 'Manual text';
      _pendingQuestion = null;
      _error = null;
      _showDocument = true;
    });
  }

  // ========================================
  // EDIT DOCUMENT SAFELY
  // ========================================

  Future<void> _enableEditing() async {
    if (_busy) {
      return;
    }

    if (_history.isNotEmpty) {
      final confirmed = await _confirm(
        title: 'Edit document?',
        message:
            'Editing the source requires a '
            'fresh conversation. Existing chat '
            'messages will be cleared.',
        action: 'Edit',
      );

      if (!mounted || !confirmed || _busy) {
        return;
      }
    }

    setState(() {
      _history.clear();
      _question.clear();
      _pendingQuestion = null;
      _error = null;
      _showDocument = true;
    });
  }

  // ========================================
  // ASK SPARKAI
  // ========================================

  Future<void> _ask([String? quickQuestion]) async {
    if (_busy) {
      return;
    }

    final query = (quickQuestion ?? _question.text).trim();

    if (!_documentReady) {
      setState(() {
        _error =
            'Enter or import readable study '
            'material within 12,000 characters.';
        _showDocument = true;
      });
      return;
    }

    if (query.isEmpty ||
        query.length > DocumentAIService.maxQuestionCharacters) {
      setState(() {
        _error =
            'Enter a question within '
            '1,000 characters.';
      });
      return;
    }

    FocusScope.of(context).unfocus();

    final source = _document.text.trim();

    setState(() {
      _asking = true;
      _pendingQuestion = query;
      _error = null;
      _question.clear();
      _showDocument = false;
    });

    _scrollToBottom();

    try {
      final answer = await DocumentAIService.askWithContext(
        documentText: source,
        question: query,
        history: List.of(_history),
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _history.add(DocumentChatTurn(question: query, answer: answer));

        _pendingQuestion = null;
      });
    } on SparkAIException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _question.text = query;
        });
      }
    } on FormatException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _question.text = query;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error =
              'Unable to analyze the document. '
              'Check your connection and retry.';
          _question.text = query;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _asking = false;
          _pendingQuestion = null;
        });

        _scrollToBottom();
      }
    }
  }

  // ========================================
  // COPY AI ANSWER
  // ========================================

  Future<void> _copy(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Answer copied.')));
    } catch (_) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Unable to copy answer.')));
    }
  }

  // ========================================
  // SHARED PANEL
  // ========================================

  Widget _panel(Widget child) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 15),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE8E3F1)),
      ),
      child: child,
    );
  }

  // ========================================
  // HERO HEADER
  // ========================================

  Widget _header() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(23),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF5535B0), Color(0xFF9276E8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(23),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.description_outlined, color: Colors.white, size: 42),
          SizedBox(height: 12),
          Text(
            'Talk to your documents',
            style: TextStyle(
              color: Colors.white,
              fontSize: 25,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 8),
          Text(
            'Upload study materials, ask questions '
            'and explore concepts with SparkAI.',
            style: TextStyle(color: Colors.white, height: 1.5),
          ),
        ],
      ),
    );
  }

  // ========================================
  // DOCUMENT INPUT AND PREVIEW
  // ========================================

  Widget _documentPanel() {
    final length = _document.text.length;

    final tooLong = length > DocumentAIService.maxDocumentCharacters;

    return _panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Study material',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _import(false),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('Upload PDF'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _import(true),
                icon: const Icon(Icons.image_outlined),
                label: const Text('Upload Photo'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _enableEditing,
                icon: const Icon(Icons.edit_outlined),
                label: Text(_history.isEmpty ? 'Paste Text' : 'Edit Source'),
              ),
            ],
          ),
          if (_importing) ...[
            const SizedBox(height: 14),
            const LinearProgressIndicator(color: _purple),
            const SizedBox(height: 8),
            const Text('Extracting document text...'),
          ],
          const Divider(height: 28),
          Row(
            children: [
              Icon(
                _documentReady
                    ? Icons.check_circle_outline
                    : Icons.description_outlined,
                color: _documentReady ? _green : _purple,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _source,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                tooltip: _showDocument ? 'Hide document' : 'View document',
                onPressed: _busy
                    ? null
                    : () {
                        setState(() {
                          _showDocument = !_showDocument;
                        });
                      },
                icon: Icon(
                  _showDocument ? Icons.expand_less : Icons.expand_more,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              Text('$_wordCount words'),
              Text(
                '$length / '
                '${DocumentAIService.maxDocumentCharacters} '
                'characters',
                style: TextStyle(
                  color: tooLong ? _red : Colors.grey,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          if (_showDocument) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _document,
              enabled: !_busy,
              readOnly: _history.isNotEmpty,
              minLines: 6,
              maxLines: 12,
              keyboardType: TextInputType.multiline,
              onChanged: (_) {
                setState(() {
                  _error = null;
                });
              },
              decoration: InputDecoration(
                hintText:
                    'Paste study material or '
                    'review extracted document text...',
                filled: true,
                fillColor: _background,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            if (_history.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text(
                'Source locked during conversation. '
                'Use Edit Source to make changes.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ],
          if (tooLong) ...[
            const SizedBox(height: 10),
            const Text(
              'This document is too long. Edit it '
              'into a smaller section before chatting.',
              style: TextStyle(color: _red),
            ),
          ],
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: _busy || length == 0 ? null : _clearDocument,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Clear document'),
          ),
          const Text(
            'Review extracted text before using AI. '
            'Maximum import size: 15 MB. '
            'Do not include confidential records, '
            'passwords or student identifiers. '
            'Reviewed document text and recent chat '
            'context are sent to SparkAI.',
            style: TextStyle(color: Colors.grey, fontSize: 12, height: 1.5),
          ),
        ],
      ),
    );
  }

  // ========================================
  // QUICK AI ACTIONS
  // ========================================

  Widget _quickAction(String title, IconData icon, String prompt) {
    return OutlinedButton.icon(
      onPressed: _busy || !_documentReady ? null : () => _ask(prompt),
      icon: Icon(icon, color: _purple),
      label: Text(title),
    );
  }

  Widget _quickActions() {
    return _panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Quick AI actions',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _quickAction(
                'Summarize',
                Icons.summarize_outlined,
                'Summarize the document using '
                    'clear headings and key points.',
              ),
              _quickAction(
                'Important Questions',
                Icons.quiz_outlined,
                'Identify important exam-oriented '
                    'questions from the document. '
                    'Group them by topic and provide '
                    'brief answer hints.',
              ),
              _quickAction(
                'Explain Concepts',
                Icons.lightbulb_outline,
                'Explain the main concepts in this '
                    'document in simple language. '
                    'Preserve technical accuracy.',
              ),
              _quickAction(
                'Revision Notes',
                Icons.menu_book_outlined,
                'Prepare concise revision notes '
                    'with key definitions, principles '
                    'and formulas found in the document.',
              ),
              _quickAction(
                'Suggested Questions',
                Icons.question_answer_outlined,
                'Suggest five useful questions '
                    'that I can ask to understand '
                    'this document better.',
              ),
              _quickAction(
                'Detailed Summary',
                Icons.article_outlined,
                'Create a detailed structured '
                    'summary covering the major '
                    'topics in this document.',
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ========================================
  // STUDENT MESSAGE
  // ========================================

  Widget _userBubble(String text) {
    return Align(
      alignment: Alignment.centerRight,
      child: FractionallySizedBox(
        widthFactor: 0.88,
        child: Container(
          margin: const EdgeInsets.only(left: 12, bottom: 12),
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: _purple,
            borderRadius: BorderRadius.circular(18),
          ),
          child: SelectableText(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              height: 1.5,
            ),
          ),
        ),
      ),
    );
  }

  // ========================================
  // SPARKAI MESSAGE
  // ========================================

  Widget _aiBubble(String answer) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(right: 12, bottom: 20),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE8E3F1)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: _purple,
                  child: Icon(
                    Icons.auto_awesome,
                    color: Colors.white,
                    size: 19,
                  ),
                ),
                SizedBox(width: 10),
                Text(
                  'SparkAI',
                  style: TextStyle(color: _purple, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SelectableText(
              answer,
              style: const TextStyle(fontSize: 15, height: 1.65),
            ),
            const Divider(height: 26),
            Wrap(
              spacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: () => _copy(answer),
                  icon: const Icon(Icons.copy, size: 17),
                  label: const Text('Copy'),
                ),
                const Text(
                  'Document-based AI response',
                  style: TextStyle(color: Colors.grey, fontSize: 11),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ========================================
  // CONVERSATION DISPLAY
  // ========================================

  Widget _conversation() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Document conversation',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
            ),
            IconButton(
              tooltip: 'Reset conversation',
              onPressed: _busy || _history.isEmpty ? null : _resetChat,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 8),

        if (_history.isEmpty && _pendingQuestion == null)
          _panel(
            const Column(
              children: [
                Icon(Icons.forum_outlined, size: 42, color: _purple),
                SizedBox(height: 12),
                Text(
                  'Start a conversation',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 8),
                Text(
                  'Import or paste study material, '
                  'then ask a question about it.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey, height: 1.5),
                ),
              ],
            ),
          ),

        for (final turn in _history) ...[
          _userBubble(turn.question),
          _aiBubble(turn.answer),
        ],

        if (_pendingQuestion != null) _userBubble(_pendingQuestion!),

        if (_asking)
          _panel(
            const Row(
              children: [
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: _purple,
                  ),
                ),
                SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'SparkAI is analyzing '
                    'your document...',
                  ),
                ),
              ],
            ),
          ),

        if (_error != null)
          _panel(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.error_outline, color: _red),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _error!,
                    style: const TextStyle(color: _red, height: 1.5),
                  ),
                ),
              ],
            ),
          ),

        const Text(
          'SparkAI uses recent conversation context. '
          'Verify important answers against your '
          'original document.',
          style: TextStyle(color: Colors.grey, fontSize: 12, height: 1.5),
        ),

        const SizedBox(height: 16),
      ],
    );
  }

  // ========================================
  // QUESTION COMPOSER
  // ========================================

  Widget _composer() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE8E3F1))),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _question,
                enabled: !_busy && _documentReady,
                minLines: 1,
                maxLines: 4,
                maxLength: DocumentAIService.maxQuestionCharacters,
                keyboardType: TextInputType.multiline,
                decoration: InputDecoration(
                  counterText: '',
                  hintText: _documentReady
                      ? 'Ask about your document...'
                      : 'Add valid study material first',
                  filled: true,
                  fillColor: _background,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 50,
              height: 50,
              child: ElevatedButton(
                onPressed: _busy || !_documentReady ? null : () => _ask(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _purple,
                  foregroundColor: Colors.white,
                  padding: EdgeInsets.zero,
                  shape: const CircleBorder(),
                ),
                child: const Icon(Icons.send_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ========================================
  // COMPLETE SCREEN
  // ========================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        title: const Text('AI Document Chat'),
        backgroundColor: _purple,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Reset conversation',
            onPressed: _busy || _history.isEmpty ? null : _resetChat,
            icon: const Icon(Icons.restart_alt),
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                controller: _scroll,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 850),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _header(),
                        const SizedBox(height: 18),
                        _documentPanel(),
                        _quickActions(),
                        _conversation(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            _composer(),
          ],
        ),
      ),
    );
  }
}
