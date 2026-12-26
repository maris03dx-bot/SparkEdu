import 'package:material_ui/material_ui.dart';

class AlgorithmFlowchart extends StatefulWidget {
  final List<Map<String, dynamic>> nodes;
  final List<Map<String, dynamic>> edges;

  const AlgorithmFlowchart({
    super.key,
    required this.nodes,
    required this.edges,
  });

  @override
  State<AlgorithmFlowchart> createState() => _AlgorithmFlowchartState();
}

class _AlgorithmFlowchartState extends State<AlgorithmFlowchart> {
  late int _selected;

  final List<int> _history = [];

  @override
  void initState() {
    super.initState();
    _reset();
  }

  @override
  void didUpdateWidget(covariant AlgorithmFlowchart oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.nodes != widget.nodes || oldWidget.edges != widget.edges) {
      _reset();
    }
  }

  void _reset() {
    _history.clear();

    _selected =
        widget.nodes.firstWhere((node) => node['kind'] == 'start')['id'] as int;
  }

  void _select(int id) {
    setState(() {
      if (_history.length >= 100) {
        _history.removeAt(0);
      }

      _history.add(_selected);
      _selected = id;
    });
  }

  Color _nodeColor(String kind) {
    switch (kind) {
      case 'start':
        return const Color(0xFF6B4FD3);
      case 'end':
        return const Color(0xFF15966B);
      case 'decision':
        return const Color(0xFFE58A24);
      case 'input':
      case 'output':
        return const Color(0xFF2476D2);
      default:
        return const Color(0xFF168E99);
    }
  }

  Widget _node(Map<String, dynamic> node) {
    final id = node['id'] as int;
    final kind = node['kind'] as String;
    final selected = id == _selected;
    final color = _nodeColor(kind);

    return Semantics(
      button: true,
      selected: selected,
      label: 'Node $id: ${node['label']}',
      child: GestureDetector(
        onTap: () => _select(id),
        child: CustomPaint(
          painter: _NodePainter(kind: kind, color: color, selected: selected),
          child: Center(
            child: SizedBox(
              width: kind == 'decision' ? 110 : 185,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$id',
                    style: TextStyle(
                      fontSize: 11,
                      color: color,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    node['label'] as String,
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF29252F),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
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

  @override
  Widget build(BuildContext context) {
    final selectedNode = widget.nodes.firstWhere(
      (node) => node['id'] == _selected,
    );

    final outgoing = widget.edges
        .where((edge) => edge['from'] == _selected)
        .toList();

    final graphHeight = widget.nodes.length * 124.0 + 16;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Tap a node to inspect it, or follow its '
          'outgoing branches using the controls below.',
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: const Color(0xFFF8F7FC),
            borderRadius: BorderRadius.circular(14),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: 400,
              height: graphHeight,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _EdgePainter(
                        nodes: widget.nodes,
                        edges: widget.edges,
                        selected: _selected,
                      ),
                    ),
                  ),
                  ...List.generate(widget.nodes.length, (index) {
                    return Positioned(
                      left: 90,
                      top: 20 + index * 124.0,
                      width: 220,
                      height: 88,
                      child: _node(widget.nodes[index]),
                    );
                  }),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFEDE7FF),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Node $_selected',
                style: const TextStyle(
                  color: Color(0xFF6B4FD3),
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                selectedNode['label'] as String,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              if (outgoing.isEmpty) const Text('End of this algorithm path.'),
              ...outgoing.map((edge) {
                final destination = edge['to'] as int;

                final target = widget.nodes.firstWhere(
                  (node) => node['id'] == destination,
                );

                final label = edge['label'] as String;

                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () {
                        _select(destination);
                      },
                      child: Text(
                        '${label.isEmpty ? "Next" : label}'
                        ' - Node $destination: '
                        '${target['label']}',
                      ),
                    ),
                  ),
                );
              }),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: _history.isEmpty
                        ? null
                        : () {
                            setState(() {
                              _selected = _history.removeLast();
                            });
                          },
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('Back'),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () {
                      setState(_reset);
                    },
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('Restart'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Branch traversal is manual. Conditions '
          'are not automatically evaluated.',
          style: TextStyle(color: Colors.grey, fontSize: 12),
        ),
      ],
    );
  }
}

class _NodePainter extends CustomPainter {
  final String kind;
  final Color color;
  final bool selected;

  _NodePainter({
    required this.kind,
    required this.color,
    required this.selected,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(1, 1, size.width - 2, size.height - 2);

    final path = Path();

    if (kind == 'decision') {
      path.moveTo(size.width / 2, 1);
      path.lineTo(size.width - 1, size.height / 2);
      path.lineTo(size.width / 2, size.height - 1);
      path.lineTo(1, size.height / 2);
      path.close();
    } else if (kind == 'input' || kind == 'output') {
      path.moveTo(22, 1);
      path.lineTo(size.width - 1, 1);
      path.lineTo(size.width - 22, size.height - 1);
      path.lineTo(1, size.height - 1);
      path.close();
    } else {
      path.addRRect(
        RRect.fromRectAndRadius(
          rect,
          Radius.circular(kind == 'start' || kind == 'end' ? 44 : 12),
        ),
      );
    }

    canvas.drawPath(
      path,
      Paint()..color = Color.lerp(Colors.white, color, selected ? 0.30 : 0.12)!,
    );

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = selected ? 3 : 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _NodePainter oldDelegate) {
    return oldDelegate.kind != kind ||
        oldDelegate.color != color ||
        oldDelegate.selected != selected;
  }
}

class _EdgePainter extends CustomPainter {
  final List<Map<String, dynamic>> nodes;
  final List<Map<String, dynamic>> edges;
  final int selected;

  _EdgePainter({
    required this.nodes,
    required this.edges,
    required this.selected,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final positions = <int, int>{};

    for (int i = 0; i < nodes.length; i++) {
      positions[nodes[i]['id'] as int] = i;
    }

    for (int i = 0; i < edges.length; i++) {
      final edge = edges[i];

      final from = edge['from'] as int;
      final to = edge['to'] as int;

      final fromIndex = positions[from]!;
      final toIndex = positions[to]!;

      final fromY = 64 + fromIndex * 124.0;
      final toY = 64 + toIndex * 124.0;

      final paint = Paint()
        ..color = from == selected
            ? const Color(0xFF6B4FD3)
            : const Color(0xFFB8B0CA)
        ..strokeWidth = from == selected ? 2.5 : 1.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;

      final outgoingCount = edges.where((item) => item['from'] == from).length;

      if (toIndex == fromIndex + 1 && outgoingCount == 1) {
        final start = Offset(200, fromY + 44);
        final end = Offset(200, toY - 44);

        canvas.drawLine(start, end, paint);
        canvas.drawLine(end, end + const Offset(-5, -7), paint);
        canvas.drawLine(end, end + const Offset(5, -7), paint);
      } else {
        final left = i.isEven;
        final side = left ? 90.0 : 310.0;
        final lane = left ? 12.0 + (i % 5) * 12 : 388.0 - (i % 5) * 12;

        final path = Path()
          ..moveTo(side, fromY)
          ..lineTo(lane, fromY)
          ..lineTo(lane, toY)
          ..lineTo(side, toY);

        canvas.drawPath(path, paint);

        final arrowX = left ? -7.0 : 7.0;

        canvas.drawLine(
          Offset(side, toY),
          Offset(side + arrowX, toY - 5),
          paint,
        );

        canvas.drawLine(
          Offset(side, toY),
          Offset(side + arrowX, toY + 5),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _EdgePainter oldDelegate) {
    return oldDelegate.nodes != nodes ||
        oldDelegate.edges != edges ||
        oldDelegate.selected != selected;
  }
}
