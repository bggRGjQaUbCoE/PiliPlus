import 'dart:math';

import 'package:PiliPlus/models/model_owner.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/models/model_video.dart';
import 'package:PiliPlus/utils/id_utils.dart';

class ClawCard extends BaseRcmdVideoItemModel {
  ClawCard._(this.recommendationId, this.reason, this.origin);

  final int recommendationId;
  final String reason;
  // Only return feedback to the connection that delivered this card.
  final Object origin;

  static ClawCard? parse(Map row, Object origin, {bool badge = true}) {
    final bv = row['bvid'];
    final name = row['title'];
    final id = row['id'];
    if ((row['source_platform'] ?? 'bilibili') != 'bilibili' ||
        (row['content_type'] ?? 'video') != 'video' ||
        (row['feedback_type'] ?? '') != '' ||
        name is! String ||
        name.trim().isEmpty ||
        bv is! String ||
        !RegExp(r'^BV1[A-Za-z0-9]{9}$').hasMatch(bv) ||
        id is! int ||
        id <= 0) {
      return null;
    }
    final int aid;
    try {
      aid = IdUtils.bv2av(bv);
      if (aid <= 0 || IdUtils.av2bv(aid) != bv) return null;
    } catch (_) {
      return null;
    }
    int number(String field) =>
        max(0, int.tryParse(row[field].toString()) ?? 0);
    String text(String key) => row[key] is String ? row[key] : '';
    final url = Uri.tryParse(text('cover_url'));
    if (url == null ||
        !url.host.endsWith('.hdslb.com') ||
        url.userInfo.isNotEmpty ||
        url.hasPort ||
        !{'https', 'http', ''}.contains(url.scheme)) {
      return null;
    }
    return ClawCard._(id, text('expression'), origin)
      ..aid = aid
      ..bvid = bv
      ..goto = 'av'
      ..title = name
      ..cover = url.replace(scheme: 'https').toString()
      ..owner = Owner(mid: number('up_mid'), name: text('up_name'))
      ..duration = number('duration')
      ..stat = Stat.fromJson({
        'view': number('view_count'),
        'like': number('like_count'),
        'danmaku': number('danmaku_count'),
      })
      ..rcmdReason = badge ? 'Claw' : null;
  }
}

class ClawPool {
  ClawPool({Random? random}) : _random = random ?? Random();
  final Random _random;
  final List<ClawCard> _pool = [];
  final Set<String> _seen = {};
  int get available => _pool.length;

  void add(Iterable<ClawCard> cards) {
    final known = {..._seen, ..._pool.map((c) => c.bvid)};
    for (final card in cards) {
      if (_pool.length >= 40) break;
      if (known.add(card.bvid)) _pool.add(card);
    }
  }

  // Only replace ordinary videos. Preserve feed size, special cards and
  // the index of the "last refresh" marker.
  void mix(
    List<BaseRcmdVideoItemModel> feed,
    int percent,
    Iterable<BaseRcmdVideoItemModel> history,
    bool Function(ClawCard) excluded,
  ) {
    if (feed.isEmpty || percent <= 0 || _pool.isEmpty) return;
    final blocked = {
      ..._seen,
      for (final item in [...history, ...feed]) item.bvid,
    };
    _pool.removeWhere((c) => blocked.contains(c.bvid) || excluded(c));
    final slots = [
      for (var i = 2; i < feed.length; i++)
        if (feed[i].goto == 'av') i,
    ];
    final count = min(
      _pool.length,
      min(slots.length, (feed.length * percent.clamp(0, 20) / 100).round()),
    );
    if (count == 0) return;
    int last = -2;
    for (var i = 0; i < count; i++) {
      final start = slots.length * i ~/ count;
      final end = slots.length * (i + 1) ~/ count;
      final choices = slots
          .sublist(start, end)
          .where((s) => s > last + 1)
          .toList();
      if (choices.isEmpty) continue;
      last = choices[_random.nextInt(choices.length)];
      final card = _pool.removeAt(0);
      feed[last] = card;
      _seen.add(card.bvid!);
      if (_seen.length > 300) _seen.remove(_seen.first);
    }
  }
}
