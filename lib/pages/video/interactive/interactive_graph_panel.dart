import 'dart:math' as math;

import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/pages/video/interactive/interactive_coordinator.dart';
import 'package:PiliPlus/pages/video/interactive/interactive_graph.dart';
import 'package:flutter/material.dart';

/// 已探索分支图面板（flowchart 风格）。
///
/// 节点按分支树横向展开：已走过的分支显示真实节点（可点击跳回）；
/// 未走但条件满足的分支显示虚线占位（可点击去探索）；
/// 条件不满足的分支灰显不可点；隐藏分支不展示。
class InteractiveGraphPanel extends StatefulWidget {
  const InteractiveGraphPanel({
    super.key,
    required this.coordinator,
    this.onClose,
    this.embedded = false,
  });

  final InteractiveCoordinator coordinator;
  final VoidCallback? onClose;

  /// true 时只渲染面板内容（外层 _StoryPanelHost 提供 Tab 标题栏）。
  final bool embedded;

  @override
  State<InteractiveGraphPanel> createState() => _InteractiveGraphPanelState();
}

class _InteractiveGraphPanelState extends State<InteractiveGraphPanel> {
  final TransformationController _transform = TransformationController();
  final GlobalKey _contentKey = GlobalKey();
  final GlobalKey _currentKey = GlobalKey();
  Size? _viewSize;
  bool _fitted = false;

  InteractiveCoordinator get coordinator => widget.coordinator;
  VoidCallback? get onClose => widget.onClose;
  bool get embedded => widget.embedded;

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  /// 首次布局后：按可用空间缩放整张图，并把当前节点放到视野中央。
  void _scheduleFit() {
    if (_fitted) return;
    _fitted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _fitToCurrent());
  }

  void _fitToCurrent() {
    if (!mounted) return;
    final Size? view = _viewSize;
    final RenderBox? content =
        _contentKey.currentContext?.findRenderObject() as RenderBox?;
    if (view == null || view.isEmpty || content == null || !content.hasSize) {
      return;
    }
    final Size contentSize = content.size;
    double scale = 1.0;
    if (contentSize.width > 0 && contentSize.height > 0) {
      scale = math.min(
        math.min(
          view.width / contentSize.width,
          view.height / contentSize.height,
        ),
        1.0,
      );
    }
    scale = scale.clamp(0.3, 1.0);
    double cx = contentSize.width / 2;
    double cy = contentSize.height / 2;
    final RenderBox? node =
        _currentKey.currentContext?.findRenderObject() as RenderBox?;
    if (node != null && node.hasSize) {
      final Offset origin = node.localToGlobal(Offset.zero, ancestor: content);
      cx = origin.dx + node.size.width / 2;
      cy = origin.dy + node.size.height / 2;
    }
    final double dx = view.width / 2 - cx * scale;
    final double dy = view.height / 2 - cy * scale;
    _transform.value = Matrix4.identity()
      ..translate(dx, dy)
      ..scale(scale);
  }

  @override
  Widget build(BuildContext context) {
    final InteractiveGraph graph = coordinator.graph;
    final int? root = graph.rootEdgeId;
    final int? currentEdge = coordinator.currentNode?.edgeId;
    final Widget body = root == null || graph.nodes.isEmpty
        ? const Center(
            child: Text(
              '还没有探索记录',
              style: TextStyle(color: Colors.white70),
            ),
          )
        : LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              _viewSize = Size(constraints.maxWidth, constraints.maxHeight);
              _scheduleFit();
              return InteractiveViewer(
                transformationController: _transform,
                constrained: false,
                minScale: 0.3,
                maxScale: 2.4,
                boundaryMargin: const EdgeInsets.all(120),
                child: Padding(
                  key: _contentKey,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _legend(),
                      const SizedBox(height: 10),
                      _nodeTree(root, <int>{}, currentEdge),
                    ],
                  ),
                ),
              );
            },
          );
    if (embedded) {
      return body;
    }
    return Material(
      color: Colors.black.withValues(alpha: 0.94),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
            child: Row(
              children: [
                const Text(
                  '分支图',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                if (onClose != null)
                  IconButton(
                    onPressed: onClose,
                    tooltip: '关闭',
                    icon: const Icon(
                      Icons.close,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }

  Widget _legend() {
    Widget item(Widget icon, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        icon,
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(color: Colors.white60, fontSize: 11)),
      ],
    );
    return Wrap(
      spacing: 14,
      runSpacing: 4,
      children: [
        item(
          const Icon(Icons.circle, size: 9, color: Colors.white70),
          '已探索',
        ),
        item(
          const Icon(Icons.subdirectory_arrow_right, size: 12, color: Color(0xFF00AEEC)),
          '可探索',
        ),
        item(
          const Icon(Icons.lock_outline, size: 12, color: Colors.white38),
          '条件未满足',
        ),
      ],
    );
  }

  Widget _nodeTree(int edgeId, Set<int> path, int? currentEdge) {
    final InteractiveGraph graph = coordinator.graph;
    final GraphNode? node = graph.nodes[edgeId];
    if (node == null) {
      return _chip('未知节点 ' + edgeId.toString());
    }
    if (path.contains(edgeId)) {
      return GestureDetector(
        onTap: () {
          onClose?.call();
          coordinator.jumpToNode(edgeId);
        },
        child: _chip('↪ ' + (node.title ?? ('节点 ' + edgeId.toString()))),
      );
    }
    final Set<int> nextPath = <int>{...path, edgeId};
    final List<GraphChoice> choices = <GraphChoice>[
      for (final GraphChoice c
          in graph.branches[edgeId] ?? const <GraphChoice>[])
        if (!c.hidden) c,
    ];
    final bool isCurrent = edgeId == currentEdge;
    final Widget card = GestureDetector(
      onTap: isCurrent
          ? null
          : () {
              onClose?.call();
              coordinator.jumpToNode(edgeId);
            },
      child: Container(
        key: isCurrent ? _currentKey : null,
        width: 136,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: const BorderRadius.all(Radius.circular(8)),
          border: Border.all(
            color: isCurrent ? const Color(0xFF00AEEC) : Colors.white24,
            width: isCurrent ? 2 : 1.4,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (node.cover != null && node.cover!.trim().isNotEmpty)
              NetworkImgLayer(
                src: node.cover,
                width: 136,
                height: 76.5,
                quality: 60,
                placeHolder: () => const _CoverEmpty(),
              )
            else
              const _CoverEmpty(),
            Padding(
              padding: const EdgeInsets.all(6),
              child: Text(
                node.title ?? ('节点 ' + edgeId.toString()),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        card,
        if (choices.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final GraphChoice c in choices)
                  _branchRow(c, edgeId, nextPath, currentEdge),
              ],
            ),
          ),
      ],
    );
  }

  Widget _branchRow(
    GraphChoice c,
    int parentEdgeId,
    Set<int> path,
    int? currentEdge,
  ) {
    final InteractiveGraph graph = coordinator.graph;
    final bool hasChild = c.taken && graph.nodes.containsKey(c.id);
    final bool canJump = !c.taken && c.available && c.cid != null;
    final Widget target = hasChild
        ? _nodeTree(c.id, path, currentEdge)
        : _placeholder(c, canJump, () {
            onClose?.call();
            coordinator.jumpToChoice(parentEdgeId, c);
          });
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _Connector(taken: c.taken),
          const SizedBox(width: 4),
          if (c.taken && (c.option ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: Text(
                  c.option ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
            ),
          target,
        ],
      ),
    );
  }

  Widget _placeholder(GraphChoice c, bool canJump, VoidCallback onTap) {
    final String label = c.option ?? ('选项 ' + c.id.toString());
    return GestureDetector(
      onTap: canJump ? onTap : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: canJump ? 0.06 : 0.03),
          borderRadius: const BorderRadius.all(Radius.circular(6)),
          border: Border.all(
            color: canJump ? const Color(0xFF00AEEC) : Colors.white12,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              canJump ? Icons.subdirectory_arrow_right : Icons.lock_outline,
              size: 14,
              color: canJump ? const Color(0xFF00AEEC) : Colors.white38,
            ),
            const SizedBox(width: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: canJump ? Colors.white : Colors.white38,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.08),
      borderRadius: const BorderRadius.all(Radius.circular(6)),
      border: Border.all(color: Colors.white24),
    ),
    child: Text(
      text,
      style: const TextStyle(color: Colors.white, fontSize: 12),
    ),
  );
}

/// 分支连线：已探索实线，未探索虚线（水平等宽槽位，便于对齐）。
class _Connector extends StatelessWidget {
  const _Connector({required this.taken});

  final bool taken;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(22, 20),
      painter: _ConnectorPainter(taken: taken),
    );
  }
}

class _ConnectorPainter extends CustomPainter {
  _ConnectorPainter({required this.taken});

  final bool taken;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint p = Paint()
      ..color = taken ? Colors.white54 : Colors.white30
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    final double midY = size.height / 2;
    if (taken) {
      final Path path = Path()
        ..moveTo(0, 2)
        ..lineTo(0, midY)
        ..lineTo(size.width, midY);
      canvas.drawPath(path, p);
    } else {
      // 虚线水平连接
      double x = 0;
      while (x < size.width) {
        canvas.drawLine(
          Offset(x, midY),
          Offset(x + 3 > size.width ? size.width : x + 3, midY),
          p,
        );
        x += 6;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ConnectorPainter oldDelegate) =>
      oldDelegate.taken != taken;
}

class _CoverEmpty extends StatelessWidget {
  const _CoverEmpty();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 136,
      height: 76.5,
      child: Center(
        child: Icon(Icons.movie_outlined, size: 20, color: Colors.white24),
      ),
    );
  }
}