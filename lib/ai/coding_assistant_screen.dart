import 'package:material_ui/material_ui.dart';

import 'coding/code_generator_screen.dart';
import 'coding/code_debugger_screen.dart';
import 'coding/code_explainer_screen.dart';
import 'coding/code_optimizer_screen.dart';
import 'coding/code_converter_screen.dart';
import 'coding/output_predictor_screen.dart';
import 'coding/algorithm_assistant_screen.dart';
import 'coding/coding_practice_screen.dart';
import 'coding/widgets/coding_theme.dart';

class CodingAssistantScreen extends StatelessWidget {
  const CodingAssistantScreen({super.key});

  static const _creationTools = [
    (
      title: 'Generate Code',
      name: 'Generator Studio',
      description: 'Transform ideas into complete programs.',
      icon: Icons.code_rounded,
      color: CodingTheme.purple,
      screen: CodeGeneratorScreen(),
    ),
    (
      title: 'Fix Errors',
      name: 'Debug Studio',
      description: 'Identify bugs and understand corrections.',
      icon: Icons.bug_report_outlined,
      color: CodingTheme.red,
      screen: CodeDebuggerScreen(),
    ),
    (
      title: 'Optimize Code',
      name: 'Code Optimizer',
      description: 'Improve efficiency and code quality.',
      icon: Icons.speed_rounded,
      color: CodingTheme.orange,
      screen: CodeOptimizerScreen(),
    ),
    (
      title: 'Convert Code',
      name: 'Code Translator',
      description: 'Translate between programming languages.',
      icon: Icons.swap_horiz_rounded,
      color: CodingTheme.teal,
      screen: CodeConverterScreen(),
    ),
  ];

  static const _learningTools = [
    (
      title: 'Explain Code',
      name: 'Code Explorer',
      description: 'Understand code line by line.',
      icon: Icons.menu_book_rounded,
      color: CodingTheme.blue,
      screen: CodeExplainerScreen(),
    ),
    (
      title: 'Predict Output',
      name: 'Output Simulator',
      description: 'Explore predicted output and variable traces.',
      icon: Icons.terminal_rounded,
      color: CodingTheme.green,
      screen: OutputPredictorScreen(),
    ),
    (
      title: 'Algorithm Assistant',
      name: 'Algorithm Lab',
      description: 'Explore algorithms and visual flowcharts.',
      icon: Icons.account_tree_outlined,
      color: CodingTheme.purple,
      screen: AlgorithmAssistantScreen(),
    ),
    (
      title: 'Coding Practice',
      name: 'Practice Arena',
      description: 'Solve challenges and review your solutions.',
      icon: Icons.emoji_events_outlined,
      color: CodingTheme.pink,
      screen: CodingPracticeScreen(),
    ),
  ];

  void _openScreen(BuildContext context, Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  Widget _hero() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF5535B0), Color(0xFF9276E8)],
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.code_rounded, color: Colors.white, size: 48),
          SizedBox(height: 16),
          Text(
            'Your AI coding workspace',
            style: TextStyle(
              color: Colors.white,
              fontSize: 25,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 10),
          Text(
            'Create programs, solve problems and '
            'develop real programming knowledge.',
            style: TextStyle(color: Colors.white, fontSize: 14, height: 1.6),
          ),
          SizedBox(height: 18),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Chip(label: Text('8 Coding tools')),
              Chip(label: Text('Multiple languages')),
              Chip(label: Text('AI-assisted learning')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Color(0xFF29252F),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: const TextStyle(color: Colors.grey, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _toolCard(
    BuildContext context, {
    required String title,
    required String name,
    required String description,
    required IconData icon,
    required Color color,
    required Widget screen,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _openScreen(context, screen),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: color.withValues(alpha: 0.15)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(icon, color: color, size: 27),
                  ),
                  const Spacer(),
                  Icon(Icons.arrow_outward_rounded, color: color, size: 18),
                ],
              ),
              const Spacer(),
              Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                description,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.grey,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _toolGrid(BuildContext context, List<Widget> cards) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 850
            ? 4
            : constraints.maxWidth < 320
            ? 1
            : 2;

        return GridView.count(
          crossAxisCount: columns,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          mainAxisExtent: 210,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: cards,
        );
      },
    );
  }

  Widget _practiceBanner(BuildContext context) {
    return Material(
      color: const Color(0xFFFFF0F8),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          _openScreen(context, const CodingPracticeScreen());
        },
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              const Icon(
                Icons.emoji_events_rounded,
                size: 46,
                color: CodingTheme.pink,
              ),
              const SizedBox(width: 16),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ready for a challenge?',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Practice coding with hints '
                      'and AI solution reviews.',
                      style: TextStyle(fontSize: 13, height: 1.4),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_ios,
                size: 18,
                color: CodingTheme.pink,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CodingTheme.background,
      appBar: AppBar(
        title: const Text('SparkAI Coding Assistant'),
        backgroundColor: CodingTheme.purple,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _hero(),
                  _sectionTitle(
                    'Build and improve',
                    'Create, repair and transform your code.',
                  ),
                  _toolGrid(
                    context,
                    _creationTools.map((tool) {
                      return _toolCard(
                        context,
                        title: tool.title,
                        name: tool.name,
                        description: tool.description,
                        icon: tool.icon,
                        color: tool.color,
                        screen: tool.screen,
                      );
                    }).toList(),
                  ),
                  _sectionTitle(
                    'Learn and practice',
                    'Understand programming through '
                        'interactive learning tools.',
                  ),
                  _toolGrid(
                    context,
                    _learningTools.map((tool) {
                      return _toolCard(
                        context,
                        title: tool.title,
                        name: tool.name,
                        description: tool.description,
                        icon: tool.icon,
                        color: tool.color,
                        screen: tool.screen,
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 22),
                  _practiceBanner(context),
                  const SizedBox(height: 20),
                  const Text(
                    'SparkAI provides educational coding '
                    'assistance. Programs are not compiled '
                    'or executed inside these tools.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey,
                      height: 1.5,
                    ),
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
