import 'package:material_ui/material_ui.dart';

import '../services/quiz_v2_service.dart';

const _purple = Color(0xFF6B4FD3);
const _background = Color(0xFFF7F5FA);
const _green = Color(0xFF15966B);
const _red = Color(0xFFB94040);

class QuizPlayScreen extends StatefulWidget {
  final List<Map<String, dynamic>> questions;
  final bool examMode;

  const QuizPlayScreen({
    super.key,
    required this.questions,
    this.examMode = false,
  });

  @override
  State<QuizPlayScreen> createState() => _QuizPlayScreenState();
}

class _QuizPlayScreenState extends State<QuizPlayScreen> {
  late List<QuizV2Question> _original;
  late List<QuizV2Question> _active;
  late List<int?> _answers;

  int _current = 0;

  bool _finished = false;
  bool _retryAttempt = false;

  String? _invalid;

  @override
  void initState() {
    super.initState();

    try {
      _original = QuizV2Service.validate(widget.questions);
    } on FormatException catch (e) {
      _original = [];
      _invalid = e.message;
    }

    _active = List.of(_original);

    _answers = List<int?>.filled(_active.length, null);
  }

  int get _answeredTotal => _answers.where((answer) => answer != null).length;

  int get _score {
    int total = 0;

    for (var i = 0; i < _active.length; i++) {
      if (_answers[i] == _active[i].correct) {
        total++;
      }
    }

    return total;
  }

  // ========================================
  // ANSWER SELECTION
  // ========================================

  void _select(int option) {
    if (_finished) {
      return;
    }

    if (!widget.examMode && _answers[_current] != null) {
      return;
    }

    setState(() {
      _answers[_current] = option;
    });
  }

  void _goTo(int index) {
    if (index < 0 || index >= _active.length) {
      return;
    }

    setState(() {
      _current = index;
    });
  }

  // ========================================
  // QUIZ SUBMISSION
  // ========================================

  void _finish() {
    final missing = _answers.indexOf(null);

    if (missing != -1) {
      _goTo(missing);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Answer the remaining '
            '${_active.length - _answeredTotal} '
            'questions before submitting.',
          ),
        ),
      );

      return;
    }

    setState(() {
      _finished = true;
    });
  }

  void _next() {
    if (_current < _active.length - 1) {
      _goTo(_current + 1);
    } else {
      _finish();
    }
  }

  // ========================================
  // LOCAL RETRY — NO NEW AI REQUEST
  // ========================================

  void _restart({required bool incorrectOnly}) {
    final questions = <QuizV2Question>[];

    if (incorrectOnly) {
      for (var i = 0; i < _active.length; i++) {
        if (_answers[i] != _active[i].correct) {
          questions.add(_active[i]);
        }
      }
    } else {
      questions.addAll(_original);
    }

    if (questions.isEmpty) {
      return;
    }

    setState(() {
      _active = questions;
      _answers = List<int?>.filled(questions.length, null);
      _current = 0;
      _finished = false;
      _retryAttempt = incorrectOnly;
    });
  }

  // ========================================
  // SHARED PANELS
  // ========================================

  Widget _panel(Widget child) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE8E3F1)),
      ),
      child: child,
    );
  }

  String _letter(int index) => String.fromCharCode(65 + index);

  // ========================================
  // QUIZ PROGRESS
  // ========================================

  Widget _progress() {
    return _panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.examMode ? 'Exam Mode' : 'Practice Mode',
            style: const TextStyle(color: _purple, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Text(
            'Question ${_current + 1} '
            'of ${_active.length}',
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Answered $_answeredTotal '
            '/ ${_active.length}',
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: _answeredTotal / _active.length,
              minHeight: 9,
              color: _purple,
              backgroundColor: const Color(0xFFECE6FA),
            ),
          ),
          if (_retryAttempt) ...[
            const SizedBox(height: 10),
            const Text('Retrying incorrect questions'),
          ],
        ],
      ),
    );
  }

  // ========================================
  // QUESTION NAVIGATOR
  // ========================================

  Widget _navigator() {
    return _panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Question navigator',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: List.generate(_active.length, (index) {
              final answered = _answers[index] != null;
              final selected = _current == index;

              return ChoiceChip(
                label: Text(
                  '${index + 1}',
                  style: TextStyle(
                    color: selected
                        ? Colors.white
                        : answered
                        ? _green
                        : Colors.black87,
                  ),
                ),
                selected: selected,
                selectedColor: _purple,
                backgroundColor: answered
                    ? const Color(0xFFE8F6EF)
                    : Colors.white,
                showCheckmark: false,
                onSelected: (_) => _goTo(index),
              );
            }),
          ),
          const SizedBox(height: 8),
          const Text(
            'Green: answered. Purple: current question.',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ],
      ),
    );
  }

  // ========================================
  // ANSWER OPTION CARDS
  // ========================================

  Widget _option(QuizV2Question question, int index) {
    final selected = _answers[_current] == index;

    final reveal = !widget.examMode && _answers[_current] != null;

    Color border = const Color(0xFFE0DCE8);
    Color fill = Colors.white;

    IconData? statusIcon;

    if (reveal && index == question.correct) {
      border = _green;
      fill = const Color(0xFFE8F6EF);
      statusIcon = Icons.check_circle;
    } else if (reveal && selected) {
      border = _red;
      fill = const Color(0xFFFFEEEE);
      statusIcon = Icons.cancel;
    } else if (selected) {
      border = _purple;
      fill = const Color(0xFFF0EBFF);
      statusIcon = Icons.radio_button_checked;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: fill,
        borderRadius: BorderRadius.circular(15),
        child: InkWell(
          borderRadius: BorderRadius.circular(15),
          onTap: reveal ? null : () => _select(index),
          child: Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: border.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    _letter(index),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      question.options[index],
                      style: const TextStyle(fontSize: 15, height: 1.5),
                    ),
                  ),
                ),
                if (statusIcon != null) ...[
                  const SizedBox(width: 8),
                  Icon(statusIcon, color: border),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ========================================
  // IMMEDIATE PRACTICE FEEDBACK
  // ========================================

  Widget _feedback(QuizV2Question question) {
    final correct = _answers[_current] == question.correct;

    return _panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                correct ? Icons.check_circle : Icons.cancel,
                color: correct ? _green : _red,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  correct ? 'Correct answer!' : 'Incorrect answer',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: correct ? _green : _red,
                    fontSize: 17,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Correct answer: '
            '${_letter(question.correct)}. '
            '${question.options[question.correct]}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          if (question.explanation.isNotEmpty) ...[
            const Divider(height: 26),
            const Text(
              'Explanation',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(question.explanation, style: const TextStyle(height: 1.5)),
          ],
        ],
      ),
    );
  }

  // ========================================
  // ACTIVE QUESTION SCREEN
  // ========================================

  Widget _quiz() {
    final question = _active[_current];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _progress(),
        _navigator(),
        _panel(
          Text(
            question.question,
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.bold,
              height: 1.4,
            ),
          ),
        ),
        ...List.generate(4, (index) => _option(question, index)),
        if (!widget.examMode && _answers[_current] != null) _feedback(question),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _current == 0 ? null : () => _goTo(_current - 1),
                child: const Text('Previous'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                onPressed: widget.examMode || _answers[_current] != null
                    ? _next
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _purple,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 48),
                ),
                child: Text(_current == _active.length - 1 ? 'Finish' : 'Next'),
              ),
            ),
          ],
        ),
        if (_answeredTotal == _active.length) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _finish,
              icon: const Icon(Icons.check),
              label: const Text('Submit Quiz'),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(
          widget.examMode
              ? 'You can change answers before submitting.'
              : 'Practice answers are locked once selected.',
          style: const TextStyle(fontSize: 12, color: Colors.grey),
        ),
      ],
    );
  }

  // ========================================
  // SCORE SUMMARY
  // ========================================

  Widget _resultHeader() {
    final percentage = _score / _active.length * 100;

    final message = percentage >= 80
        ? 'Excellent work!'
        : percentage >= 60
        ? 'Good progress!'
        : 'Keep practicing!';

    return _panel(
      Column(
        children: [
          const Icon(Icons.emoji_events_outlined, size: 54, color: _purple),
          const SizedBox(height: 12),
          Text(
            message,
            style: const TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 135,
            width: 135,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: percentage / 100,
                    strokeWidth: 10,
                    color: _purple,
                    backgroundColor: const Color(0xFFECE6FA),
                  ),
                ),
                Text(
                  '${percentage.toStringAsFixed(0)}%',
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: _purple,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            '$_score / ${_active.length}',
            style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
          ),
          const Text('Quiz score'),
          const Divider(height: 32),
          Row(
            children: [
              Expanded(child: _stat('Correct', _score, _green)),
              Expanded(
                child: _stat('Incorrect', _active.length - _score, _red),
              ),
              Expanded(child: _stat('Total', _active.length, _purple)),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Practice score only. '
            'Not an official academic grade.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _stat(String label, int value, Color color) {
    return Column(
      children: [
        Text(
          '$value',
          style: TextStyle(
            color: color,
            fontSize: 23,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 5),
        Text(label),
      ],
    );
  }

  // ========================================
  // DETAILED ANSWER REVIEW
  // ========================================

  Widget _review(int index) {
    final question = _active[index];
    final answer = _answers[index];

    final correct = answer == question.correct;

    return _panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                correct ? Icons.check_circle : Icons.cancel,
                color: correct ? _green : _red,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Question ${index + 1} - '
                  '${correct ? 'Correct' : 'Incorrect'}',
                  style: TextStyle(
                    color: correct ? _green : _red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            question.question,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 12),
          Text(
            answer == null
                ? 'Your answer: Unanswered'
                : 'Your answer: ${_letter(answer)}. '
                      '${question.options[answer]}',
            style: TextStyle(color: correct ? _green : _red),
          ),
          const SizedBox(height: 8),
          Text(
            'Correct answer: '
            '${_letter(question.correct)}. '
            '${question.options[question.correct]}',
            style: const TextStyle(color: _green, fontWeight: FontWeight.w600),
          ),
          if (question.explanation.isNotEmpty) ...[
            const Divider(height: 25),
            Text(question.explanation, style: const TextStyle(height: 1.5)),
          ],
        ],
      ),
    );
  }

  // ========================================
  // COMPLETE RESULT SCREEN
  // ========================================

  Widget _results() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _resultHeader(),
        if (_score < _active.length)
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () {
                _restart(incorrectOnly: true);
              },
              icon: const Icon(Icons.refresh),
              label: const Text('Retry Incorrect Questions'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _purple,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 50),
              ),
            ),
          ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () {
              _restart(incorrectOnly: false);
            },
            icon: const Icon(Icons.replay),
            label: const Text('Retry Full Quiz'),
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Detailed answer review',
          style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        ...List.generate(_active.length, _review),
        const Text(
          'AI-generated questions and answers may '
          'contain mistakes. Verify disputed answers '
          'against your original notes.',
          style: TextStyle(color: Colors.grey, fontSize: 12, height: 1.5),
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(context);
            },
            icon: const Icon(Icons.check),
            label: const Text('Done'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _purple,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 50),
            ),
          ),
        ),
      ],
    );
  }

  // ========================================
  // SCREEN ENTRY POINT
  // ========================================

  @override
  Widget build(BuildContext context) {
    if (_active.isEmpty || _invalid != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('SparkAI Quiz')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(25),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, color: _red, size: 44),
                const SizedBox(height: 12),
                Text(
                  _invalid ?? 'No quiz questions available.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                  },
                  child: const Text('Back to Generator'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        title: Text(_finished ? 'Quiz Results' : 'SparkAI Quiz'),
        backgroundColor: _purple,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          key: ValueKey('$_finished-$_current-$_retryAttempt'),
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 850),
              child: _finished ? _results() : _quiz(),
            ),
          ),
        ),
      ),
    );
  }
}
