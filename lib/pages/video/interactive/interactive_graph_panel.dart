import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/pages/video/interactive/interactive_coordinator.dart';
import 'package:PiliPlus/pages/video/interactive/interactive_graph.dart';
import 'package:flutter/material.dart';

/// 已探索分支图面板（flowchart 风格）。
///
/// 节点按分支树横向展开：已走过的分支显示真实节点（可点击跳回）；
/// 未走但条件满足的分支显示虚线占位（可点击去探索）；
/// 条件不满足的分支灰显不可点；隐藏分支不展示。
class InteractiveGraphPanel extends StatelessWidget {
  const InteractiveGraphPanel({
    super.key,
    required this.coordinator,
    required this.onClose,
  });

  final InteractiveCoordinator coordinator;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final InteractiveGraph graph = coordinator.graph;
    final int? root = graph.rootEdgeId;
    final int? currentEdge = coordinator.currentNode?.edgeId;
    return Material(
      color: Colors.black.withValues(alpha: 0.92),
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
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    '点已探索节点跳回，点可探索分支去走未选的路',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ),
                IconButton(
                  onPressed: onClose,
                  tooltip: '关闭',
                  icon: const Icon(Icons.close, color: Colors.white, size: 20),
                ),
              ],
            ),
          ),
          Expanded(
            child: root == null || graph.nodes.isEmpty
                ? const Center(
                    child: Text(
                      '还没有探索记录',
                      style: TextStyle(color: Colors.white70),
                    ),
                  )
                : InteractiveViewer(
                    constrained: false,
                    minScale: 0.4,
                    maxScale: 2.4,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: _nodeTree(root, <int>{}, currentEdge),
                    ),
                  ),
          ),
        ],
      ),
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
          onClose();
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
              onClose();
              coordinator.jumpToNode(edgeId);
            },
      child: Container(
        width: 150,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: const BorderRadius.all(Radius.circular(8)),
          border: Border.all(
            color: isCurrent ? const Color(0xFF00AEEC) : Colors.white24,
            width: isCurrent ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (node.cover != null && node.cover!.trim().isNotEmpty)
              NetworkImgLayer(
                src: node.cover,
                width: 150,
                height: 84.375,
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
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        card,
        if (choices.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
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
            onClose();
            coordinator.jumpToChoice(parentEdgeId, c);
          });
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            c.taken ? '├─ ' : '├┄ ',
            style: const TextStyle(color: Colors.white38, fontSize: 12),
          ),
          if (c.taken && (c.option ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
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
            color: canJump ? Colors.white38 : Colors.white12,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              canJump ? Icons.subdirectory_arrow_right : Icons.lock_outline,
              size: 14,
              color: canJump ? Colors.white70 : Colors.white24,
            ),
            const SizedBox(width: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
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
            if (canJump) ...[
              const SizedBox(width: 4),
              const Text(
                '可探索',
                style: TextStyle(color: Color(0xFF00AEEC), fontSize: 11),
              ),
            ] else if (!c.taken) ...[
              const SizedBox(width: 4),
              const Text(
                '条件未满足',
                style: TextStyle(color: Colors.white30, fontSize: 11),
              ),
            ],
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
    child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 12)),
  );
}

class _CoverEmpty extends StatelessWidget {
  const _CoverEmpty();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 150,
      height: 84.375,
      child: Center(
        child: Icon(Icons.movie_outlined, size: 20, color: Colors.white24),
      ),
    );
  }
}