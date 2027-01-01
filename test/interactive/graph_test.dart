import 'package:PiliPlus/pages/video/interactive/interactive_graph.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('InteractiveGraph JSON 往返', () {
    final InteractiveGraph g = InteractiveGraph()
      ..recordNode(
        edgeId: 1,
        cid: 11,
        title: 'root',
        cover: 'https://example.invalid/c.jpg',
        depth: 0,
        vars: <String, double>{r'$a': 1},
      )
      ..recordBranches(1, const <GraphChoice>[
        GraphChoice(id: 2, cid: 22, option: 'A', available: true),
        GraphChoice(id: 3, cid: 33, option: 'B', condition: r'$a>0'),
      ]);
    g.markTaken(1, 2);

    final InteractiveGraph g2 = InteractiveGraph.fromJson(g.toJson());
    expect(g2.rootEdgeId, 1);
    expect(g2.nodes[1]!.title, 'root');
    expect(g2.nodes[1]!.vars[r'$a'], 1);
    expect(g2.branches[1]!.length, 2);
    expect(g2.branches[1]!.first.taken, isTrue);
    expect(g2.branches[1]!.last.available, isFalse);
  });

  test('recordBranches 保留已走过的 taken 标记', () {
    final InteractiveGraph g = InteractiveGraph();
    g.recordBranches(1, const <GraphChoice>[
      GraphChoice(id: 2, cid: 22, option: 'A', available: true),
      GraphChoice(id: 3, cid: 33, option: 'B', available: true),
    ]);
    g.markTaken(1, 2);
    g.recordBranches(1, const <GraphChoice>[
      GraphChoice(id: 2, cid: 22, option: 'A', available: true),
      GraphChoice(id: 3, cid: 33, option: 'B', available: true),
    ]);
    expect(g.branches[1]!.firstWhere((c) => c.id == 2).taken, isTrue);
    expect(g.branches[1]!.firstWhere((c) => c.id == 3).taken, isFalse);
  });
}