import 'package:material_ui/material_ui.dart';

import '../../services/spark_ai_service.dart';
import 'widgets/coding_workspace.dart';
import 'widgets/language_selector.dart';
import 'widgets/code_viewer.dart';
import 'widgets/coding_result_panel.dart';
import 'widgets/algorithm_flowchart.dart';

class AlgorithmAssistantScreen extends StatefulWidget {
  const AlgorithmAssistantScreen({super.key});

  @override
  State<AlgorithmAssistantScreen> createState() =>
      _AlgorithmAssistantScreenState();
}

class _AlgorithmAssistantScreenState
    extends CodingWorkspaceState<AlgorithmAssistantScreen> {
  @override
  Color get accent => const Color(0xFF6B4FD3);

  final _problem = TextEditingController();
  final _constraints = TextEditingController();

  String _language = 'Python';
  String _level = 'Beginner';
  String _category = 'Automatic';

  bool _includeCode = true;
  int _selectedTab = 0;

  static const _examples = [
    'Binary search',
    'Bubble sort',
    'Breadth-first search',
    'Depth-first search',
    'Factorial',
    'Even or odd',
    'Dijkstra algorithm',
    'Merge sort',
  ];

  @override
  void dispose() {
    _problem.dispose();
    _constraints.dispose();
    super.dispose();
  }

  void _validateGraph(Map<String, dynamic> data) {
    final nodes = data['nodes'] as List;
    final edges = data['edges'] as List;
    final steps = data['steps'] as List;

    if (nodes.length < 2 ||
        nodes.length > 10 ||
        edges.length > 18 ||
        steps.isEmpty ||
        steps.any((item) => item is! String)) {
      throw const SparkAIException('Invalid algorithm structure.');
    }

    final kinds = <int, String>{};

    const allowedKinds = [
      'start',
      'end',
      'process',
      'decision',
      'input',
      'output',
    ];

    int? start;

    for (final node in nodes) {
      if (node is! Map<String, dynamic> ||
          node['id'] is! int ||
          node['kind'] is! String ||
          node['label'] is! String) {
        throw const SparkAIException('Invalid flowchart node.');
      }

      final id = node['id'] as int;
      final kind = node['kind'] as String;
      final label = node['label'] as String;

      if (id < 1 ||
          kinds.containsKey(id) ||
          !allowedKinds.contains(kind) ||
          label.trim().isEmpty ||
          label.length > 80) {
        throw const SparkAIException('Invalid flowchart node data.');
      }

      if (kind == 'start') {
        if (start != null) {
          throw const SparkAIException('Multiple start nodes were returned.');
        }

        start = id;
      }

      kinds[id] = kind;
    }

    if (start == null || !kinds.containsValue('end')) {
      throw const SparkAIException(
        'The flowchart requires start and end nodes.',
      );
    }

    final adjacency = <int, List<int>>{};
    final branchLabels = <int, Set<String>>{};

    for (final id in kinds.keys) {
      adjacency[id] = [];
      branchLabels[id] = {};
    }

    for (final edge in edges) {
      if (edge is! Map<String, dynamic> ||
          edge['from'] is! int ||
          edge['to'] is! int ||
          edge['label'] is! String) {
        throw const SparkAIException('Invalid flowchart connection.');
      }

      final from = edge['from'] as int;
      final to = edge['to'] as int;
      final label = edge['label'] as String;

      if (!kinds.containsKey(from) ||
          !kinds.containsKey(to) ||
          from == to ||
          to == start ||
          kinds[from] == 'end') {
        throw const SparkAIException('Invalid flowchart direction.');
      }

      if (kinds[from] == 'decision' &&
          (label.trim().isEmpty ||
              !branchLabels[from]!.add(label.trim().toLowerCase()))) {
        throw const SparkAIException(
          'Decision branches require distinct labels.',
        );
      }

      adjacency[from]!.add(to);
    }

    for (final entry in kinds.entries) {
      final count = adjacency[entry.key]!.length;

      final expected = entry.value == 'end'
          ? 0
          : entry.value == 'decision'
          ? 2
          : 1;

      if (count != expected) {
        throw const SparkAIException('Incorrect flowchart branch count.');
      }
    }

    final visited = <int>{};
    final pending = <int>[start];

    while (pending.isNotEmpty) {
      final id = pending.removeLast();

      if (!visited.add(id)) continue;

      pending.addAll(adjacency[id]!);
    }

    if (visited.length != nodes.length) {
      throw const SparkAIException('The flowchart contains unreachable nodes.');
    }

    // Every node should have a possible path to an end.
    final canReachEnd = kinds.entries
        .where((entry) => entry.value == 'end')
        .map((entry) => entry.key)
        .toSet();

    bool changed = true;

    while (changed) {
      changed = false;

      for (final entry in adjacency.entries) {
        if (entry.value.any(canReachEnd.contains)) {
          if (canReachEnd.add(entry.key)) {
            changed = true;
          }
        }
      }
    }

    if (canReachEnd.length != nodes.length) {
      throw const SparkAIException(
        'A flowchart path cannot reach an end node.',
      );
    }
  }

  Future<void> _generate() async {
    if (loading) return;

    if (_problem.text.trim().isEmpty) {
      message('Enter an algorithm or problem statement.');
      return;
    }

    _selectedTab = 0;

    await request(
      feature: 'Algorithm Lab',
      instructions: '''
Design an educational algorithm for the given problem.

Follow the selected learning level and category.

Explain the algorithm purpose, input and output.
Provide numbered steps and pseudocode.
Include a worked example and relevant edge cases.

Include programming implementation only if requested.

Explain time complexity and auxiliary space complexity.
State assumptions.

Generate a compact, logically correct flowchart.

The flowchart must contain 2 to 10 nodes.
Use sequential integer IDs starting at 1.

Each node must contain:
- id: integer
- kind: start, end, process, decision, input or output
- label: short readable text, preferably under 40 characters

Each edge must contain:
- from: source node ID
- to: destination node ID
- label: branch label or an empty string

Rules:
- Exactly one start node.
- At least one end node.
- Start has no incoming connections.
- End nodes have no outgoing connections.
- Decision nodes have exactly two outgoing edges
  with distinct labels such as Yes and No.
- All other non-end nodes have one outgoing edge.
- All nodes must be reachable from the start.
- Every node must have a possible route to an end.
- Do not use self-loop edges.
- Backward connections are allowed for loops.
- Keep the graph within 18 edges.
- Return nodes in a logical display order.

Do not claim that the implementation was executed.
Do not invent test results.
''',
      inputs: {
        'problem': _problem.text.trim(),
        'language': _language,
        'level': _level,
        'category': _category,
        'constraints': _constraints.text.trim(),
        'includeImplementation': '$_includeCode',
      },
      schema: {
        'title': '',
        'overview': '',
        'inputOutput': '',
        'steps': [''],
        'pseudocode': '',
        'implementation': '',
        'language': '',
        'workedExample': '',
        'timeComplexity': '',
        'spaceComplexity': '',
        'assumptions': '',
        'edgeCases': '',
        'nodes': [
          {'id': 1, 'kind': 'start', 'label': 'Start'},
        ],
        'edges': [
          {'from': 1, 'to': 2, 'label': ''},
        ],
      },
      validate: _validateGraph,
    );
  }

  Widget _steps() {
    final steps = result!['steps'] as List;

    return CodingResultPanel(
      title: 'Algorithm steps',
      icon: Icons.format_list_numbered,
      accent: accent,
      child: Column(
        children: List.generate(steps.length, (index) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  child: Text('${index + 1}'),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SelectableText(
                    steps[index] as String,
                    style: const TextStyle(height: 1.6),
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _flowchart() {
    final nodes = (result!['nodes'] as List).cast<Map<String, dynamic>>();

    final edges = (result!['edges'] as List).cast<Map<String, dynamic>>();

    return CodingResultPanel(
      title: 'Interactive flowchart',
      icon: Icons.account_tree_outlined,
      accent: accent,
      child: AlgorithmFlowchart(nodes: nodes, edges: edges),
    );
  }

  Widget _complexity() {
    return CodingResultPanel(
      title: 'Complexity analysis',
      icon: Icons.analytics_outlined,
      accent: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Time complexity'),
          const SizedBox(height: 8),
          SelectableText(
            value('timeComplexity'),
            style: TextStyle(
              color: accent,
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),
          const Divider(height: 28),
          const Text('Auxiliary space complexity'),
          const SizedBox(height: 8),
          SelectableText(
            value('spaceComplexity'),
            style: const TextStyle(
              color: Color(0xFF15966B),
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Assumptions',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          SelectableText(value('assumptions')),
        ],
      ),
    );
  }

  Widget _resultContent() {
    switch (_selectedTab) {
      case 0:
        return Column(
          children: [
            textPanel(
              'Algorithm overview',
              value('overview'),
              Icons.info_outline,
            ),
            textPanel('Input and output', value('inputOutput'), Icons.input),
            _steps(),
          ],
        );

      case 1:
        return _flowchart();

      case 2:
        return CodeViewer(title: 'Pseudocode', code: value('pseudocode'));

      case 3:
        return value('implementation').trim().isEmpty
            ? const CodingResultPanel(
                title: 'Implementation',
                icon: Icons.code,
                child: Text(
                  'No programming implementation '
                  'was requested or returned.',
                ),
              )
            : CodeViewer(
                title: 'Algorithm implementation',
                language: value('language'),
                code: value('implementation'),
              );

      case 4:
        return Column(
          children: [
            textPanel(
              'Worked example',
              value('workedExample'),
              Icons.calculate_outlined,
            ),
            _complexity(),
            textPanel(
              'Edge cases',
              value('edgeCases'),
              Icons.warning_amber_outlined,
            ),
          ],
        );

      default:
        return const SizedBox.shrink();
    }
  }

  Widget _results() {
    const tabs = ['Algorithm', 'Flowchart', 'Pseudocode', 'Code', 'Analysis'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value('title'),
          style: const TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: List.generate(tabs.length, (index) {
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(tabs[index]),
                  selected: index == _selectedTab,
                  selectedColor: const Color(0xFFE4DBFF),
                  onSelected: (_) {
                    setState(() {
                      _selectedTab = index;
                    });
                  },
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 16),
        _resultContent(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return workspace('Algorithm Lab', [
      hero(
        'Algorithm Lab',
        'Design algorithms, explore visual logic '
            'and understand computational complexity.',
        Icons.account_tree_rounded,
      ),
      const SizedBox(height: 18),
      CodingResultPanel(
        title: 'Explore popular algorithms',
        icon: Icons.auto_stories_outlined,
        accent: accent,
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _examples.map((example) {
            return ActionChip(
              label: Text(example),
              onPressed: loading
                  ? null
                  : () {
                      _problem.text = example;
                    },
            );
          }).toList(),
        ),
      ),
      CodingResultPanel(
        title: 'Algorithm configuration',
        icon: Icons.tune,
        accent: accent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            field(
              _problem,
              'Algorithm or problem',
              'Example: Find an element in a sorted array.',
              lines: 4,
            ),
            const SizedBox(height: 12),
            choices(
              'Algorithm category',
              [
                'Automatic',
                'Searching',
                'Sorting',
                'Graph',
                'Recursion',
                'Dynamic programming',
                'Greedy',
                'Other',
              ],
              _category,
              (v) => _category = v,
            ),
            const SizedBox(height: 18),
            choices(
              'Learning level',
              ['Beginner', 'Intermediate', 'Advanced'],
              _level,
              (v) => _level = v,
            ),
            const SizedBox(height: 18),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Include programming implementation'),
              value: _includeCode,
              onChanged: loading
                  ? null
                  : (v) {
                      setState(() {
                        _includeCode = v;
                      });
                    },
            ),
            if (_includeCode) ...[
              const SizedBox(height: 10),
              LanguageSelector(
                value: _language,
                allowAuto: false,
                onChanged: loading
                    ? null
                    : (v) {
                        setState(() {
                          _language = v;
                        });
                      },
              ),
            ],
            const SizedBox(height: 18),
            field(
              _constraints,
              'Constraints (optional)',
              'Example: Use an iterative approach.',
            ),
            action('Generate algorithm', Icons.auto_awesome, _generate),
            status(),
          ],
        ),
      ),
      if (result != null) _results(),
    ]);
  }
}
