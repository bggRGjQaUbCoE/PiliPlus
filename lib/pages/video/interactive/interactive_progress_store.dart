import 'dart:convert';

import 'package:PiliPlus/utils/storage.dart';

/// 互动视频本地自动存档：当前节点、分P、播放位置、回溯栈与变量。
class InteractiveProgressData {
  final int? edgeId;
  final int? cid;
  final int positionMs;
  final List<Map<String, dynamic>> history;
  final Map<String, double> vars;

  const InteractiveProgressData({
    this.edgeId,
    this.cid,
    this.positionMs = 0,
    this.history = const <Map<String, dynamic>>[],
    this.vars = const <String, double>{},
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
    'edge_id': edgeId,
    'cid': cid,
    'position_ms': positionMs,
    'history': history,
    'vars': vars,
  };

  factory InteractiveProgressData.fromJson(dynamic json) {
    final Map<String, dynamic> m = json is Map
        ? <String, dynamic>{
            for (final MapEntry e in json.entries) e.key.toString(): e.value,
          }
        : <String, dynamic>{};
    final List<Map<String, dynamic>> history = <Map<String, dynamic>>[];
    final dynamic rawHistory = m['history'];
    if (rawHistory is List) {
      for (final dynamic raw in rawHistory) {
        if (raw is Map) {
          history.add(<String, dynamic>{
            for (final MapEntry e in raw.entries) e.key.toString(): e.value,
          });
        }
      }
    }
    final Map<String, double> vars = <String, double>{};
    final dynamic rawVars = m['vars'];
    if (rawVars is Map) {
      for (final MapEntry e in rawVars.entries) {
        final dynamic v = e.value;
        if (v is num) {
          vars[e.key.toString()] = v.toDouble();
        } else if (v is String) {
          final double? d = double.tryParse(v);
          if (d != null) vars[e.key.toString()] = d;
        }
      }
    }
    return InteractiveProgressData(
      edgeId: _asInt(m['edge_id']),
      cid: _asInt(m['cid']),
      positionMs: _asInt(m['position_ms']) ?? 0,
      history: history,
      vars: vars,
    );
  }

  static int? _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v);
    return null;
  }
}

/// 互动视频本地进度持久化（按 bvid + graph_version 存一份 JSON）。
abstract final class InteractiveProgressStore {
  static const String _prefix = 'stein_progress:';

  static String _key(String bvid, int graphVersion) =>
      '$_prefix$bvid:$graphVersion';

  static InteractiveProgressData? load(String bvid, int graphVersion) {
    try {
      final dynamic raw = GStorage.localCache.get(_key(bvid, graphVersion));
      if (raw is String && raw.isNotEmpty) {
        return InteractiveProgressData.fromJson(jsonDecode(raw));
      }
    } catch (_) {}
    return null;
  }

  static void save(
    String bvid,
    int graphVersion,
    InteractiveProgressData data,
  ) {
    try {
      GStorage.localCache.put(
        _key(bvid, graphVersion),
        jsonEncode(data.toJson()),
      );
    } catch (_) {}
  }

  static void clear(String bvid, int graphVersion) {
    try {
      GStorage.localCache.delete(_key(bvid, graphVersion));
    } catch (_) {}
  }
}
