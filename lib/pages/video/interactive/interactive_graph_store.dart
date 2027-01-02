import 'dart:convert';

import 'package:PiliPlus/pages/video/interactive/interactive_graph.dart';
import 'package:PiliPlus/utils/storage.dart';

/// 已探索分支图的持久化（按 bvid + graph_version 存一份 JSON）。
abstract final class InteractiveGraphStore {
  static const String _prefix = 'stein_graph:';

  static String _key(String bvid, int graphVersion) =>
      '$_prefix$bvid:$graphVersion';

  static InteractiveGraph load(String bvid, int graphVersion) {
    try {
      final dynamic raw = GStorage.localCache.get(_key(bvid, graphVersion));
      if (raw is String && raw.isNotEmpty) {
        return InteractiveGraph.fromJson(jsonDecode(raw));
      }
    } catch (_) {}
    return InteractiveGraph();
  }

  static void save(String bvid, int graphVersion, InteractiveGraph graph) {
    try {
      GStorage.localCache.put(
        _key(bvid, graphVersion),
        jsonEncode(graph.toJson()),
      );
    } catch (_) {}
  }
}