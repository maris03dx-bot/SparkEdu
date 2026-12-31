import 'package:material_ui/material_ui.dart';

import 'academic_dashboard_screen.dart';
import 'chat_screen.dart';
import 'career_guidance_screen.dart';
import 'performance_analysis_screen.dart';
import 'coding_assistant_screen.dart';
import 'study_assistant_screen.dart';
import 'notes_summarizer_screen.dart';
import 'quiz_generator_screen.dart';
import 'exam_prep_screen.dart';
import 'flashcard_screen.dart';
import 'document_chat_screen.dart';
import 'study_planner_screen.dart';

const _purple = Color(0xFF6B4FD3);
const _background = Color(0xFFF7F5FA);
const _ink = Color(0xFF252038);
const _muted = Color(0xFF746E80);
const _border = Color(0xFFE9E4F2);

enum _Category { all, academic, learning, exams, career }

extension _CategoryLabel on _Category {
  String get label {
    switch (this) {
      case _Category.all:
        return 'All Tools';
      case _Category.academic:
        return 'Academic';
      case _Category.learning:
        return 'Learning';
      case _Category.exams:
        return 'Exams';
      case _Category.career:
        return 'Career';
    }
  }

  String get heading {
    switch (this) {
      case _Category.all:
        return 'All Tools';
      case _Category.academic:
        return 'Academic Intelligence';
      case _Category.learning:
        return 'Learning Studio';
      case _Category.exams:
        return 'Exam & Preparation';
      case _Category.career:
        return 'Skills & Career';
    }
  }

  String get description {
    switch (this) {
      case _Category.all:
        return 'Explore your learning workspace';
      case _Category.academic:
        return 'Understand your academic activity';
      case _Category.learning:
        return 'Turn information into understanding';
      case _Category.exams:
        return 'Prepare, practice and revise';
      case _Category.career:
        return 'Develop skills for your future';
    }
  }
}

class _SparkTool {
  final String id;
  final String title;
  final String subtitle;
  final String keywords;
  final IconData icon;
  final Color color;
  final _Category category;
  final Widget screen;

  const _SparkTool({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.keywords,
    required this.icon,
    required this.color,
    required this.category,
    required this.screen,
  });
}

const _tools = <_SparkTool>[
  _SparkTool(
    id: 'chat',
    title: 'Ask SparkAI',
    subtitle: 'Ask questions and clear your doubts',
    keywords: 'chat doubt question answer explain ai tutor',
    icon: Icons.chat_rounded,
    color: Color(0xFF2879CF),
    category: _Category.learning,
    screen: ChatScreen(),
  ),
  _SparkTool(
    id: 'academic',
    title: 'Academic Dashboard',
    subtitle: 'Attendance, assignments and activity',
    keywords: 'attendance assignment leave events academic',
    icon: Icons.dashboard_customize_rounded,
    color: _purple,
    category: _Category.academic,
    screen: AcademicDashboardScreen(),
  ),
  _SparkTool(
    id: 'performance',
    title: 'Performance Analysis',
    subtitle: 'Understand your learning progress',
    keywords: 'progress analytics report attendance improvement',
    icon: Icons.analytics_rounded,
    color: Color(0xFF15966B),
    category: _Category.academic,
    screen: PerformanceAnalysisScreen(),
  ),
  _SparkTool(
    id: 'assistant',
    title: 'Study Assistant',
    subtitle: 'Explore six smart learning tools',
    keywords: 'summary explain mcq important questions revision',
    icon: Icons.menu_book_rounded,
    color: _purple,
    category: _Category.learning,
    screen: StudyAssistantScreen(),
  ),
  _SparkTool(
    id: 'summary',
    title: 'Notes Summarizer',
    subtitle: 'Simplify notes, photos and PDFs',
    keywords: 'summarize summary notes pdf image ocr',
    icon: Icons.summarize_rounded,
    color: Color(0xFF2879CF),
    category: _Category.learning,
    screen: NotesSummarizerScreen(),
  ),
  _SparkTool(
    id: 'document',
    title: 'Document Chat',
    subtitle: 'Ask questions about your documents',
    keywords: 'document pdf photo image notes chat',
    icon: Icons.description_rounded,
    color: Color(0xFF15966B),
    category: _Category.learning,
    screen: DocumentChatScreen(),
  ),
  _SparkTool(
    id: 'flashcards',
    title: 'Flashcards',
    subtitle: 'Remember concepts through practice',
    keywords: 'flash cards memory recall revision memorize',
    icon: Icons.style_rounded,
    color: Color(0xFFB77918),
    category: _Category.learning,
    screen: FlashcardScreen(),
  ),
  _SparkTool(
    id: 'exam',
    title: 'Exam Preparation',
    subtitle: 'Eight tools for smarter exam prep',
    keywords: 'exam important questions mock model paper revision',
    icon: Icons.school_rounded,
    color: _purple,
    category: _Category.exams,
    screen: ExamPrepScreen(),
  ),
  _SparkTool(
    id: 'quiz',
    title: 'Quiz Generator',
    subtitle: 'Create quizzes and test yourself',
    keywords: 'quiz mcq test practice exam questions',
    icon: Icons.quiz_rounded,
    color: Color(0xFFD47721),
    category: _Category.exams,
    screen: QuizGeneratorScreen(),
  ),
  _SparkTool(
    id: 'planner',
    title: 'Smart Study Planner',
    subtitle: 'Plan study sessions around exams',
    keywords: 'planner schedule calendar time date timetable',
    icon: Icons.calendar_month_rounded,
    color: Color(0xFF2879CF),
    category: _Category.exams,
    screen: StudyPlannerScreen(),
  ),
  _SparkTool(
    id: 'coding',
    title: 'Coding Assistant',
    subtitle: 'Write, debug and understand code',
    keywords: 'programming code debug algorithm practice output',
    icon: Icons.code_rounded,
    color: Color(0xFF4E58B8),
    category: _Category.career,
    screen: CodingAssistantScreen(),
  ),
  _SparkTool(
    id: 'career',
    title: 'Career Guidance',
    subtitle: 'Explore careers and placement skills',
    keywords: 'career job interview placement roadmap skills',
    icon: Icons.work_outline_rounded,
    color: Color(0xFFC34F76),
    category: _Category.career,
    screen: CareerGuidanceScreen(),
  ),
];

const _tips = <String>[
  'Practice active recall instead of only rereading your notes.',
  'Break difficult topics into smaller concepts and learn one at a time.',
  'Use flashcards regularly to strengthen long-term memory.',
  'Review incorrect quiz answers to understand your mistakes.',
  'Explain a concept in your own words to check your understanding.',
  'Plan focused study sessions with short breaks.',
  'Verify important AI-generated answers with your course materials.',
  'Avoid sharing passwords or private personal details with AI tools.',
];

class SparkAIScreen extends StatefulWidget {
  const SparkAIScreen({super.key});

  @override
  State<SparkAIScreen> createState() => _SparkAIScreenState();
}

class _SparkAIScreenState extends State<SparkAIScreen> {
  final TextEditingController _search = TextEditingController();
  final List<_SparkTool> _recent = [];

  _Category _category = _Category.all;
  String _query = '';
  bool _opening = false;
  int _tipIndex = DateTime.now().day % _tips.length;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _openTool(_SparkTool tool) async {
    if (_opening) return;

    FocusScope.of(context).unfocus();

    setState(() {
      _opening = true;
      _recent.removeWhere((item) => item.id == tool.id);
      _recent.insert(0, tool);

      if (_recent.length > 4) {
        _recent.removeLast();
      }
    });

    try {
      await Navigator.of(
        context,
      ).push<void>(MaterialPageRoute<void>(builder: (_) => tool.screen));
    } finally {
      if (mounted) {
        setState(() {
          _opening = false;
        });
      }
    }
  }

  List<_SparkTool> get _filteredTools {
    final words = _query
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();

    return _tools.where((tool) {
      final matchesCategory =
          _category == _Category.all || tool.category == _category;

      final searchable =
          ('${tool.title} ${tool.subtitle} '
                  '${tool.keywords} ${tool.category.label} '
                  '${tool.category.heading}')
              .toLowerCase();

      return matchesCategory && words.every(searchable.contains);
    }).toList();
  }

  void _resetFilters() {
    _search.clear();

    setState(() {
      _query = '';
      _category = _Category.all;
    });
  }

  Widget _hero() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF5940C2), Color(0xFF8B6DE3)],
        ),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: _purple.withValues(alpha: 0.20),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned(
            right: -30,
            top: -45,
            child: Container(
              width: 145,
              height: 145,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.07),
              ),
            ),
          ),
          Positioned(
            right: 25,
            bottom: -55,
            child: Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.auto_awesome,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'SparkAI',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const Text(
                'Your AI Learning Companion',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 9),
              const Text(
                'Learn smarter. Prepare better. Achieve more.',
                style: TextStyle(
                  color: Color(0xFFF0EAFF),
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 20),
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: _opening ? null : () => _openTool(_tools.first),
                  child: const Padding(
                    padding: EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(Icons.chat_bubble_outline, color: _purple),
                        SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Ask SparkAI',
                            style: TextStyle(
                              color: _purple,
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Icon(Icons.arrow_forward_rounded, color: _purple),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 15),
              Text(
                '${_tools.length} learning tools | One workspace',
                style: const TextStyle(color: Color(0xFFF0EAFF), fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _searchField() {
    return TextField(
      controller: _search,
      onChanged: (value) {
        setState(() {
          _query = value;
        });
      },
      textInputAction: TextInputAction.search,
      style: const TextStyle(color: _ink, fontSize: 14),
      decoration: InputDecoration(
        hintText: 'Find a learning tool...',
        hintStyle: const TextStyle(color: _muted),
        prefixIcon: const Icon(Icons.search_rounded, color: _purple),
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                icon: const Icon(Icons.close_rounded),
                onPressed: () {
                  _search.clear();
                  setState(() {
                    _query = '';
                  });
                },
              ),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 17,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: const BorderSide(color: _border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: const BorderSide(color: _purple, width: 1.5),
        ),
      ),
    );
  }

  Widget _categoryFilters() {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: _Category.values.map((category) {
        final selected = _category == category;

        return ChoiceChip(
          label: Text(category.label),
          selected: selected,
          showCheckmark: false,
          backgroundColor: Colors.white,
          selectedColor: _purple,
          labelStyle: TextStyle(
            color: selected ? Colors.white : _muted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
          side: BorderSide(color: selected ? _purple : _border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          onSelected: (_) {
            setState(() {
              _category = category;
            });
          },
        );
      }).toList(),
    );
  }

  Widget _sectionHeading(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: _ink,
            fontSize: 19,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: const TextStyle(color: _muted, fontSize: 12, height: 1.4),
        ),
      ],
    );
  }

  Widget _toolCard(_SparkTool tool) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: _border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _opening ? null : () => _openTool(tool),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 158),
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: tool.color.withValues(alpha: 0.11),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(tool.icon, color: tool.color, size: 25),
                    ),
                    const Spacer(),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      color: _muted,
                      size: 16,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  tool.title,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  tool.subtitle,
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _toolGrid(List<_SparkTool> tools) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;

        final columns = width >= 900
            ? 4
            : width >= 650
            ? 3
            : width >= 300
            ? 2
            : 1;

        const spacing = 12.0;

        final itemWidth = (width - spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: tools.map((tool) {
            return SizedBox(width: itemWidth, child: _toolCard(tool));
          }).toList(),
        );
      },
    );
  }

  Widget _recentTools() {
    if (_recent.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Recently Opened',
                style: TextStyle(
                  color: _ink,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            TextButton(
              onPressed: () {
                setState(() {
                  _recent.clear();
                });
              },
              child: const Text('Clear', style: TextStyle(color: _purple)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _recent.map((tool) {
              return Padding(
                padding: const EdgeInsets.only(right: 10),
                child: SizedBox(
                  width: 170,
                  child: Material(
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: const BorderSide(color: _border),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: _opening ? null : () => _openTool(tool),
                      child: Padding(
                        padding: const EdgeInsets.all(13),
                        child: Row(
                          children: [
                            Icon(tool.icon, color: tool.color, size: 25),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                tool.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: _ink,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _emptyResults() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
      ),
      child: Column(
        children: [
          const Icon(Icons.search_off_rounded, color: _purple, size: 44),
          const SizedBox(height: 12),
          const Text(
            'No matching tools',
            style: TextStyle(
              color: _ink,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Try another keyword or category.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _muted),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: _resetFilters,
            child: const Text('Show all tools'),
          ),
        ],
      ),
    );
  }

  Widget _learningTip() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: _purple.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.lightbulb_outline_rounded,
                  color: _purple,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Smart Learning Tip',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Next learning tip',
                onPressed: () {
                  setState(() {
                    _tipIndex = (_tipIndex + 1) % _tips.length;
                  });
                },
                icon: const Icon(Icons.refresh_rounded, color: _purple),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Text(
              _tips[_tipIndex],
              key: ValueKey(_tipIndex),
              style: const TextStyle(color: _muted, fontSize: 13, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildSections() {
    final filtered = _filteredTools;

    if (filtered.isEmpty) {
      return [_emptyResults()];
    }

    final searching = _query.trim().isNotEmpty;
    final filtering = _category != _Category.all;

    if (searching || filtering) {
      return [
        _sectionHeading(
          searching ? 'Search Results' : _category.heading,
          '${filtered.length} learning '
          '${filtered.length == 1 ? 'tool' : 'tools'} found',
        ),
        const SizedBox(height: 14),
        _toolGrid(filtered),
      ];
    }

    final widgets = <Widget>[];

    for (final category in _Category.values) {
      if (category == _Category.all) {
        continue;
      }

      final tools = filtered.where((tool) {
        return tool.category == category && tool.id != 'chat';
      }).toList();

      if (tools.isEmpty) {
        continue;
      }

      widgets.addAll([
        _sectionHeading(category.heading, category.description),
        const SizedBox(height: 14),
        _toolGrid(tools),
        const SizedBox(height: 26),
      ]);
    }

    return widgets;
  }

  @override
  Widget build(BuildContext context) {
    final browsingAll = _query.trim().isEmpty && _category == _Category.all;

    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPadding = constraints.maxWidth < 360 ? 12.0 : 16.0;

            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                14,
                horizontalPadding,
                28,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1100),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _hero(),
                      const SizedBox(height: 22),
                      _searchField(),
                      const SizedBox(height: 12),
                      _categoryFilters(),
                      const SizedBox(height: 24),
                      if (browsingAll) _recentTools(),
                      ..._buildSections(),
                      if (!browsingAll) const SizedBox(height: 24),
                      _learningTip(),
                      const SizedBox(height: 16),
                      const Center(
                        child: Text(
                          'AI can make mistakes. Verify important answers.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: _muted,
                            fontSize: 11,
                            height: 1.4,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Center(
                        child: Text(
                          'LEARN | GROW | INSPIRE',
                          style: TextStyle(
                            color: _purple,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
