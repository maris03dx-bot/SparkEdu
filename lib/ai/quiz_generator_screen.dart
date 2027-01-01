import 'package:material_ui/material_ui.dart';

import '../services/file_service.dart';
import '../services/ocr_service.dart';
import '../services/pdf_service.dart';
import '../services/quiz_v2_service.dart';
import '../services/spark_ai_service.dart';

import 'quiz_play_screen.dart';

const _purple = Color(0xFF6B4FD3);
const _background = Color(0xFFF7F5FA);
const _red = Color(0xFFB94040);

class QuizGeneratorScreen extends StatefulWidget {
  const QuizGeneratorScreen({super.key});

  @override
  State<QuizGeneratorScreen> createState() => _QuizGeneratorScreenState();
}

class _QuizGeneratorScreenState extends State<QuizGeneratorScreen> {
  final _notes = TextEditingController();

  int _questionTotal = 10;
  String _difficulty = 'Medium';
  String _source = 'Manual notes';

  bool _examMode = false;
  bool _importing = false;
  bool _generating = false;

  String? _error;

  bool get _busy => _importing || _generating;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  int get _wordTotal {
    final text = _notes.text.trim();

    return text.isEmpty ? 0 : text.split(RegExp(r'\s+')).length;
  }

  // ========================================
  // IMPORT PHOTO OR PDF
  // ========================================

  Future<void> _import(bool photo) async {
    if (_busy) {
      return;
    }

    if (_notes.text.trim().isNotEmpty) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Replace current notes?'),
          content: const Text(
            'Your existing notes will be replaced '
            'if the new import succeeds.',
          ),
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
              child: const Text('Import'),
            ),
          ],
        ),
      );

      if (!mounted || confirm != true || _busy) {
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

      if (file == null || !mounted) {
        return;
      }

      final name = file.path.split(RegExp(r'[/\\]')).last;

      if (!photo && !name.toLowerCase().endsWith('.pdf')) {
        throw const FormatException('Please select a PDF document.');
      }

      if (await file.length() > 15 * 1024 * 1024) {
        throw const FormatException('Choose a document smaller than 15 MB.');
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
        throw const FormatException(
          'No readable text was extracted. '
          'Try another document or a clearer photo.',
        );
      }

      setState(() {
        _notes.text = text;
        _source = name;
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
          _error = 'Unable to import this document.';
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
  // GENERATE AND OPEN QUIZ
  // ========================================

  Future<void> _generate() async {
    if (_busy) {
      return;
    }

    final source = _notes.text.trim();

    if (source.isEmpty || source.length > QuizV2Service.maxCharacters) {
      setState(() {
        _error =
            'Enter study material within '
            '12,000 characters.';
      });
      return;
    }

    FocusScope.of(context).unfocus();

    final examMode = _examMode;

    setState(() {
      _generating = true;
      _error = null;
    });

    try {
      final questions = await QuizV2Service.generate(
        notes: source,
        questionTotal: _questionTotal,
        difficulty: _difficulty,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _generating = false;
      });

      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) =>
              QuizPlayScreen(questions: questions, examMode: examMode),
        ),
      );
    } on SparkAIException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
        });
      }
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
              'Unable to generate the quiz. '
              'Check your connection and retry.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _generating = false;
        });
      }
    }
  }

  // ========================================
  // SHARED UI
  // ========================================

  Widget _panel(String title, Widget child) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE8E3F1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  Widget _header() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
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
          Icon(Icons.quiz_outlined, color: Colors.white, size: 44),
          SizedBox(height: 12),
          Text(
            'Test your knowledge',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 26,
            ),
          ),
          SizedBox(height: 8),
          Text(
            'Create personalized practice quizzes '
            'from your study material and learn '
            'from every answer.',
            style: TextStyle(color: Colors.white, height: 1.5),
          ),
        ],
      ),
    );
  }

  // ========================================
  // SOURCE INPUT
  // ========================================

  Widget _inputPanel() {
    final length = _notes.text.length;

    return _panel(
      'Your study material',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _import(true),
                icon: const Icon(Icons.photo_outlined),
                label: const Text('Upload Photo'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _import(false),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('Upload PDF'),
              ),
            ],
          ),
          if (_importing) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(color: _purple),
            const SizedBox(height: 8),
            const Text('Extracting document text...'),
          ],
          const SizedBox(height: 16),
          Text(
            'Source: $_source',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _purple, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _notes,
            enabled: !_busy,
            minLines: 7,
            maxLines: 12,
            keyboardType: TextInputType.multiline,
            onChanged: (_) {
              setState(() {
                _error = null;
              });
            },
            decoration: InputDecoration(
              hintText:
                  'Paste notes or review '
                  'the imported text...',
              filled: true,
              fillColor: _background,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 8,
            children: [
              Text('Words: $_wordTotal'),
              Text(
                '$length / '
                '${QuizV2Service.maxCharacters} characters',
                style: TextStyle(
                  color: length > QuizV2Service.maxCharacters
                      ? _red
                      : Colors.grey,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          TextButton.icon(
            onPressed: _busy || _notes.text.isEmpty
                ? null
                : () {
                    setState(() {
                      _notes.clear();
                      _source = 'Manual notes';
                      _error = null;
                    });
                  },
            icon: const Icon(Icons.delete_outline),
            label: const Text('Clear notes'),
          ),
          const Text(
            'Review imported text before generating. '
            'Only use academic material without private '
            'student information. Reviewed text is sent '
            'to SparkAI for processing.',
            style: TextStyle(color: Colors.grey, fontSize: 12, height: 1.5),
          ),
        ],
      ),
    );
  }

  // ========================================
  // QUIZ SETTINGS
  // ========================================

  Widget _settings() {
    return _panel(
      'Customize your quiz',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Number of questions',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 9),
          Wrap(
            spacing: 10,
            children: [5, 10].map((amount) {
              return ChoiceChip(
                label: Text('$amount questions'),
                selected: amount == _questionTotal,
                onSelected: _busy
                    ? null
                    : (_) {
                        setState(() {
                          _questionTotal = amount;
                        });
                      },
              );
            }).toList(),
          ),
          const Divider(height: 30),
          const Text(
            'Difficulty level',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 9),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            children: ['Easy', 'Medium', 'Hard'].map((level) {
              return ChoiceChip(
                label: Text(level),
                selected: _difficulty == level,
                onSelected: _busy
                    ? null
                    : (_) {
                        setState(() {
                          _difficulty = level;
                        });
                      },
              );
            }).toList(),
          ),
          const Divider(height: 30),
          const Text(
            'Quiz mode',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          _modeCard(
            exam: false,
            title: 'Practice Mode',
            description:
                'Immediate answer feedback '
                'and explanations.',
            icon: Icons.school_outlined,
          ),
          const SizedBox(height: 10),
          _modeCard(
            exam: true,
            title: 'Exam Mode',
            description:
                'Review your answers only '
                'after submitting the quiz.',
            icon: Icons.timer_outlined,
          ),
        ],
      ),
    );
  }

  Widget _modeCard({
    required bool exam,
    required String title,
    required String description,
    required IconData icon,
  }) {
    final selected = _examMode == exam;

    return Container(
      decoration: BoxDecoration(
        color: selected ? const Color(0xFFF0EBFF) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: selected ? _purple : const Color(0xFFE8E3F1)),
      ),
      child: ListTile(
        leading: Icon(icon, color: _purple),
        title: Text(title),
        subtitle: Text(description),
        trailing: Icon(
          selected ? Icons.check_circle : Icons.radio_button_unchecked,
          color: selected ? _purple : Colors.grey,
        ),
        onTap: _busy
            ? null
            : () {
                setState(() {
                  _examMode = exam;
                });
              },
      ),
    );
  }

  // ========================================
  // COMPLETE GENERATOR SCREEN
  // ========================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        title: const Text('SparkAI Quiz Generator'),
        backgroundColor: _purple,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 850),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _header(),
                  const SizedBox(height: 20),
                  _inputPanel(),
                  _settings(),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _busy ? null : _generate,
                      icon: const Icon(Icons.auto_awesome),
                      label: Text(
                        _generating ? 'Generating quiz...' : 'Generate AI Quiz',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _purple,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 56),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_generating)
                    _panel(
                      'Preparing your questions',
                      const Column(
                        children: [
                          LinearProgressIndicator(color: _purple),
                          SizedBox(height: 12),
                          Text(
                            'Generating and validating '
                            'your personalized quiz...',
                          ),
                        ],
                      ),
                    ),
                  if (_error != null)
                    _panel(
                      'Please check your input',
                      Text(
                        _error!,
                        style: const TextStyle(color: _red, height: 1.5),
                      ),
                    ),
                  const Center(
                    child: Text(
                      'Powered by SparkAI',
                      style: TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 25),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
