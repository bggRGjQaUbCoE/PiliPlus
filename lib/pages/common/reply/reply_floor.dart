import 'dart:async';

import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/reply.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:flutter/widgets.dart';

/// 用 [builder] 显示一级评论的楼层号，查到之前为 null
///
/// gRPC 的评论数据没有楼层，只能逐条查询，所以限制频率，没轮到就滑走的移出队列
class ReplyFloorBuilder extends StatefulWidget {
  const ReplyFloorBuilder({
    super.key,
    required this.reply,
    required this.builder,
  });

  final ReplyInfo reply;
  final Widget Function(int? floor) builder;

  @visibleForTesting
  static Future<LoadingState<int?>> Function(ReplyInfo reply) query = (reply) =>
      ReplyHttp.replyFloor(
        oid: reply.oid.toInt(),
        type: reply.type.toInt(),
        rpid: reply.id.toInt(),
      );

  @override
  State<ReplyFloorBuilder> createState() => _ReplyFloorBuilderState();
}

class _ReplyFloorBuilderState extends State<ReplyFloorBuilder> {
  static final Map<Int64, int> _floors = {};
  static final Set<_ReplyFloorBuilderState> _queue = {};
  static Timer? _timer;

  static void _schedule([Duration delay = const Duration(milliseconds: 150)]) {
    _timer = Timer(delay, _next);
  }

  static void _next() {
    _timer = null;
    if (_queue.isEmpty) return;
    final state = _queue.first;
    _queue.remove(state);
    state._query();
    _schedule();
  }

  Future<void> _query() async {
    final id = widget.reply.id;
    final res = await ReplyFloorBuilder.query(widget.reply);
    if (res case Success(:final response)) {
      if (response != null) {
        _floors[id] = response;
        if (mounted) setState(() {});
      }
    } else if (res case Error(:final code) when code == null || code < 0) {
      // 被限流或断网，暂停一分钟。正数错误码只针对该评论（已删除等）
      _timer?.cancel();
      _schedule(const Duration(minutes: 1));
    }
  }

  void _load() {
    if (_floors.containsKey(widget.reply.id)) return;
    _queue.add(this);
    if (_timer == null) _schedule();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ReplyFloorBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reply.id != widget.reply.id) {
      _queue.remove(this);
      _load();
    }
  }

  @override
  void dispose() {
    _queue.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(_floors[widget.reply.id]);
}
