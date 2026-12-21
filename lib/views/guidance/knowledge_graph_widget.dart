import 'dart:math';
import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

class KnowledgeGraphWidget extends StatefulWidget {
  final List<dynamic> nodes;
  final List<dynamic> edges;

  const KnowledgeGraphWidget({
    super.key,
    required this.nodes,
    required this.edges,
  });

  @override
  State<KnowledgeGraphWidget> createState() => _KnowledgeGraphWidgetState();
}

class _KnowledgeGraphWidgetState extends State<KnowledgeGraphWidget> {
  String? _selectedNodeLabel;
  String? _selectedNodeInfo;

  @override
  Widget build(BuildContext context) {
    if (widget.nodes.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE8E3DC)),
        ),
        child: const Center(child: Text('Loading NetworkX Knowledge Graph...')),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A), // Sleek Cyber Dark Theme for Network Graph
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF334155)),
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 10, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Row(
                  children: [
                    Icon(Icons.hub, color: Color(0xFF38BDF8), size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Interactive Career Knowledge Network',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.white),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF38BDF8).withOpacity(0.2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF38BDF8)),
                ),
                child: Text(
                  '${widget.nodes.length} Nodes • ${widget.edges.length} Edges',
                  style: const TextStyle(fontSize: 10, color: Color(0xFF38BDF8), fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Tap nodes to inspect skill dependencies, career role vectors, and prerequisite links.',
            style: TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
          ),
          const SizedBox(height: 14),

          // Custom Painted Interactive Network Canvas
          SizedBox(
            height: 240,
            child: Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: CustomPaint(
                    size: const Size(double.infinity, 240),
                    painter: NetworkGraphPainter(
                      nodes: widget.nodes,
                      edges: widget.edges,
                      selectedNodeLabel: _selectedNodeLabel,
                    ),
                  ),
                ),
                // Tap Overlay Layer for Interactive Nodes
                LayoutBuilder(
                  builder: (context, constraints) {
                    final positions = _calculateNodePositions(widget.nodes, constraints.maxWidth, 240);
                    return Stack(
                      children: positions.entries.map((entry) {
                        final node = entry.key;
                        final pos = entry.value;
                        final label = node['label'] ?? 'Node';
                        final type = node['type'] ?? 'SKILL';
                        final isSelected = _selectedNodeLabel == label;

                        return Positioned(
                          left: pos.dx - 18,
                          top: pos.dy - 18,
                          child: GestureDetector(
                            onTap: () {
                              setState(() {
                                _selectedNodeLabel = label;
                                _selectedNodeInfo = "Entity: $label • Type: $type • Degree: ${widget.edges.where((e) => e['source'] == label || e['target'] == label).length} Connections";
                              });
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isSelected
                                    ? Colors.amber
                                    : (type == 'CAREER'
                                        ? const Color(0xFF38BDF8)
                                        : (type == 'PREREQUISITE' ? const Color(0xFFF43F5E) : const Color(0xFF10B981))),
                                border: Border.all(
                                  color: Colors.white,
                                  width: isSelected ? 2.5 : 1.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: (type == 'CAREER' ? const Color(0xFF38BDF8) : const Color(0xFF10B981)).withOpacity(0.5),
                                    blurRadius: isSelected ? 10 : 4,
                                  ),
                                ],
                              ),
                              child: Center(
                                child: Icon(
                                  type == 'CAREER' ? Icons.work : (type == 'PREREQUISITE' ? Icons.account_tree : Icons.psychology),
                                  size: 16,
                                  color: isSelected ? Colors.black : Colors.white,
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // Selected Node Tooltip Card
          if (_selectedNodeInfo != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amber),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, color: Colors.amber, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _selectedNodeInfo!,
                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            )
          else
            const Center(
              child: Text(
                '💡 Tip: Tap any node on the graph to inspect relationship vectors',
                style: TextStyle(color: Color(0xFF64748B), fontSize: 10, fontStyle: FontStyle.italic),
              ),
            ),
        ],
      ),
    );
  }

  Map<dynamic, Offset> _calculateNodePositions(List<dynamic> nodes, double width, double height) {
    final Map<dynamic, Offset> positions = {};
    final displayNodes = nodes.take(12).toList();
    if (displayNodes.isEmpty) return positions;

    final center = Offset(width / 2, height / 2);
    final radius = min(width, height) / 2 - 35;
    final angleStep = (2 * pi) / displayNodes.length;

    for (int i = 0; i < displayNodes.length; i++) {
      final angle = i * angleStep;
      // Stagger radius slightly for organic feel
      final r = (i % 2 == 0) ? radius : radius * 0.75;
      final x = center.dx + r * cos(angle);
      final y = center.dy + r * sin(angle);
      positions[displayNodes[i]] = Offset(x, y);
    }
    return positions;
  }
}

class NetworkGraphPainter extends CustomPainter {
  final List<dynamic> nodes;
  final List<dynamic> edges;
  final String? selectedNodeLabel;

  NetworkGraphPainter({
    required this.nodes,
    required this.edges,
    this.selectedNodeLabel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final displayNodes = nodes.take(12).toList();
    if (displayNodes.isEmpty) return;

    final Map<String, Offset> labelPosMap = {};
    final center = Offset(size.width / 2, size.height / 2);
    final radius = min(size.width, size.height) / 2 - 35;
    final angleStep = (2 * pi) / displayNodes.length;

    for (int i = 0; i < displayNodes.length; i++) {
      final angle = i * angleStep;
      final r = (i % 2 == 0) ? radius : radius * 0.75;
      final x = center.dx + r * cos(angle);
      final y = center.dy + r * sin(angle);
      final label = displayNodes[i]['label'] ?? 'Node';
      labelPosMap[label] = Offset(x, y);
    }

    // Draw Edges
    final edgePaint = Paint()
      ..color = const Color(0xFF334155)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final highlightedEdgePaint = Paint()
      ..color = Colors.amber
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;

    for (final edge in edges) {
      final src = edge['source'];
      final tgt = edge['target'];
      if (labelPosMap.containsKey(src) && labelPosMap.containsKey(tgt)) {
        final p1 = labelPosMap[src]!;
        final p2 = labelPosMap[tgt]!;
        final isHighlighted = (src == selectedNodeLabel || tgt == selectedNodeLabel);
        canvas.drawLine(p1, p2, isHighlighted ? highlightedEdgePaint : edgePaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant NetworkGraphPainter oldDelegate) {
    return oldDelegate.selectedNodeLabel != selectedNodeLabel || oldDelegate.nodes != nodes;
  }
}
