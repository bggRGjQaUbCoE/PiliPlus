/// 已探索分支图（Stein Gate 互动视频的 flowchart 数据）。
///
/// 数据全部来自已到达节点的 edgeinfo：节点按 edgeId 去重，记录到达时的
/// 变量快照；分支按「父节点 → choice」记录（含条件是否满足、是否走过）。
/// 未走过的分支只显示选项文案，不额外发请求（不剧透、无风控）。
class GraphChoice {
  const GraphChoice({
    required this.id,
    this.cid,
    this.option,
    this.condition,
    this.nativeAction,
    this.hidden = false,
    this.available = false,
    this.taken = false,
  });

  /// 目标节点 edgeId。
  final int id;
  final int? cid;

  /// 选项文案。
  final String? option;
  final String? condition;
  final String? nativeAction;

  /// 隐藏分支（默认不展示）。
  final bool hidden;

  /// 到达父节点时该选项的 condition 是否满足。
  final bool available;

  /// 是否已经走过。
  final bool taken;

  GraphChoice copyWith({bool? taken, bool? available}) => GraphChoice(
    id: id,
    cid: cid,
    option: option,
    condition: condition,
    nativeAction: nativeAction,
    hidden: hidden,
    available: available ?? this.available,
    taken: taken ?? this.taken,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'cid': cid,
    'option': option,
    'condition': condition,
    'native_action': nativeAction,
    'hidden': hidden,
    'available': available,
    'taken': taken,
  };

  factory GraphChoice.fromJson(dynamic json) {
    final Map<String, dynamic> m = _asMap(json);
    return GraphChoice(
      id: _asInt(m['id']) ?? 0,
      cid: _asInt(m['cid']),
      option: m['option'] is String ? m['option'] as String : null,
      condition: m['condition'] is String ? m['condition'] as String : null,
      nativeAction: m['native_action'] is String
          ? m['native_action'] as String
          : null,
      hidden: m['hidden'] == true,
      available: m['available'] == true,
      taken: m['taken'] == true,
    );
  }
}

/// 已访问节点：记录到达时的变量快照与展示信息。
class GraphNode {
  GraphNode({
    required this.edgeId,
    this.cid,
    this.title,
    this.cover,
    this.depth = 0,
    Map<String, double>? vars,
    this.leaf = false,
    this.visits = 1,
  }) : vars = <String, double>{...?vars};

  final int edgeId;
  int? cid;
  String? title;
  String? cover;
  int depth;
  Map<String, double> vars;
  bool leaf;
  int visits;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'edge_id': edgeId,
    'cid': cid,
    'title': title,
    'cover': cover,
    'depth': depth,
    'vars': vars,
    'leaf': leaf,
    'visits': visits,
  };

  factory GraphNode.fromJson(dynamic json) {
    final Map<String, dynamic> m = _asMap(json);
    final Map<String, double> vars = <String, double>{};
    final dynamic rawVars = m['vars'];
    if (rawVars is Map) {
      for (final MapEntry<dynamic, dynamic> e in rawVars.entries) {
        final dynamic v = e.value;
        if (v is num) {
          vars['${e.key}'] = v.toDouble();
        }
      }
    }
    return GraphNode(
      edgeId: _asInt(m['edge_id']) ?? 0,
      cid: _asInt(m['cid']),
      title: m['title'] is String ? m['title'] as String : null,
      cover: m['cover'] is String ? m['cover'] as String : null,
      depth: _asInt(m['depth']) ?? 0,
      vars: vars,
      leaf: m['leaf'] == true,
      visits: _asInt(m['visits']) ?? 1,
    );
  }
}

/// 已探索分支图（节点去重 + 分支状态）。
class InteractiveGraph {
  InteractiveGraph();

  int? rootEdgeId;
  final Map<int, GraphNode> nodes = <int, GraphNode>{};
  final Map<int, List<GraphChoice>> branches = <int, List<GraphChoice>>{};

  bool get isEmpty => nodes.isEmpty;

  void recordNode({
    required int edgeId,
    int? cid,
    String? title,
    String? cover,
    int depth = 0,
    Map<String, double>? vars,
    bool leaf = false,
  }) {
    final GraphNode? old = nodes[edgeId];
    if (old == null) {
      nodes[edgeId] = GraphNode(
        edgeId: edgeId,
        cid: cid,
        title: title,
        cover: cover,
        depth: depth,
        vars: vars,
        leaf: leaf,
      );
    } else {
      old.cid ??= cid;
      old.title ??= title;
      old.cover ??= cover;
      old.depth = depth;
      old.leaf = leaf;
      if (vars != null) {
        old.vars = <String, double>{...vars};
      }
      old.visits++;
    }
    rootEdgeId ??= edgeId;
  }

  /// 记录（或刷新）某节点的分支列表；已走过的分支标记保留。
  void recordBranches(int parentEdgeId, List<GraphChoice> choices) {
    final Set<int> takenIds = <int>{
      for (final GraphChoice c
          in branches[parentEdgeId] ?? const <GraphChoice>[])
        if (c.taken) c.id,
    };
    branches[parentEdgeId] = <GraphChoice>[
      for (final GraphChoice c in choices)
        c.copyWith(taken: c.taken || takenIds.contains(c.id)),
    ];
  }

  void markTaken(int parentEdgeId, int choiceId) {
    final List<GraphChoice>? list = branches[parentEdgeId];
    if (list == null) {
      return;
    }
    for (int i = 0; i < list.length; i++) {
      if (list[i].id == choiceId) {
        list[i] = list[i].copyWith(taken: true);
      }
    }
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'root': rootEdgeId,
    'nodes': <Map<String, dynamic>>[
      for (final GraphNode n in nodes.values) n.toJson(),
    ],
    'branches': <String, dynamic>{
      for (final MapEntry<int, List<GraphChoice>> e in branches.entries)
        '${e.key}': <Map<String, dynamic>>[
          for (final GraphChoice c in e.value) c.toJson(),
        ],
    },
  };

  factory InteractiveGraph.fromJson(dynamic json) {
    final InteractiveGraph graph = InteractiveGraph();
    final Map<String, dynamic> m = _asMap(json);
    graph.rootEdgeId = _asInt(m['root']);
    final dynamic rawNodes = m['nodes'];
    if (rawNodes is List) {
      for (final dynamic n in rawNodes) {
        final GraphNode node = GraphNode.fromJson(n);
        graph.nodes[node.edgeId] = node;
      }
    }
    final Map<String, dynamic> rawBranches = _asMap(m['branches']);
    for (final MapEntry<String, dynamic> e in rawBranches.entries) {
      final int? parent = int.tryParse(e.key);
      if (parent == null || e.value is! List) {
        continue;
      }
      graph.branches[parent] = <GraphChoice>[
        for (final dynamic c in e.value as List) GraphChoice.fromJson(c),
      ];
    }
    return graph;
  }
}

Map<String, dynamic> _asMap(dynamic v) {
  if (v is Map<String, dynamic>) {
    return v;
  }
  if (v is Map) {
    return v.cast<String, dynamic>();
  }
  return <String, dynamic>{};
}

int? _asInt(dynamic v) {
  if (v is int) {
    return v;
  }
  if (v is num) {
    return v.toInt();
  }
  if (v is String) {
    return int.tryParse(v);
  }
  return null;
}