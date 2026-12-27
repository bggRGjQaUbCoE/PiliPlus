// 评论「大肥鱼」识别混入：在评论分页加载后离线打分，命中则由视图层隐藏。
// 规则引擎移植自 liyupi/dafeiyu-cleaner（MIT License）。
// 输出为概率分数而非结论；白名单与「显示」操作完全本地，不触碰任何互动接口。

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:PiliPlus/pages/common/reply/reply_controller.dart';
import 'package:PiliPlus/services/dafeiyu/detector.dart';
import 'package:PiliPlus/services/dafeiyu/sponsor_regex.dart';
import 'package:PiliPlus/utils/fish_store.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart';

mixin DafeiyuFilterMixin<R> on ReplyController<R> {
  /// mid -> 判定结果（本会话内跨页缓存）
  final Map<int, DafeiyuJudgeResult> dafeiyuVerdicts = {};

  /// 推广关键词命中：评论 ID -> 明细
  final Map<int, List<SponsorRegexMatch>> dafeiyuPromo = {};
  int _analyseGeneration = 0;

  void _clearVerdicts() {
    _analyseGeneration++;
    dafeiyuVerdicts.clear();
    dafeiyuPromo.clear();
  }

  @override
  Future<void> onReload() {
    _clearVerdicts();
    upMid = null;
    hasUpTop = false;
    savedReplies.clear();
    return super.onReload();
  }

  @override
  void handleListResponse(List<ReplyInfo> dataList) {
    super.handleListResponse(dataList);
    _dafeiyuAnalyse(dataList);
  }

  void _dafeiyuAnalyse(List<ReplyInfo> list) {
    if (isClosed) return;
    if (page == 1) _clearVerdicts();
    if (!Pref.dafeiyuEnabled) return;
    // 收集本页全部条目（含内联楼中楼）用于点名分析
    final all = <DafeiyuCommentItem>[];
    final perMid = <int, List<DafeiyuCommentItem>>{};
    final topCounts = <int, int>{};
    void collect(ReplyInfo r, bool isReply) {
      final mid = r.mid.toInt();
      final item = DafeiyuCommentItem(
        mid: mid,
        uname: r.member.name,
        rpid: r.id.toInt(),
        root: r.root.toInt(),
        text: r.content.message,
        isReply: isReply,
      );
      all.add(item);
      (perMid[mid] ??= []).add(item);
      if (!isReply) {
        topCounts.update(mid, (count) => count + 1, ifAbsent: () => 1);
      }
      for (final sub in r.replies) {
        collect(sub, true);
      }
    }

    for (final r in list) {
      collect(r, false);
    }
    final calloutMap = callouts(all);

    final threshold = Pref.dafeiyuThreshold;
    // 推广关键词层（独立开关）
    if (Pref.dafeiyuPromoEnabled) {
      final minMatches = Pref.dafeiyuPromoMinMatches;
      for (final r in list) {
        final hits = matchSponsorRules(
          r.content.message,
          minMatches: minMatches,
        );
        if (hits.isNotEmpty) {
          dafeiyuPromo[r.id.toInt()] = hits;
        }
      }
    }
    String? oidKey;
    try {
      oidKey = oid.toString();
    } catch (_) {
      oidKey = null;
    }
    final upId = upMid?.toInt();

    final useAvatars = Pref.dafeiyuShowAvatar;
    final borderline = <_JudgeInput>[];
    for (final top in list) {
      final mid = top.mid.toInt();
      if (dafeiyuVerdicts.containsKey(mid)) continue;
      final input = _JudgeInput(
        account: DafeiyuAccount(
          mid: mid,
          uname: top.member.name,
          level: top.member.level.toInt(),
          officialVerifyType: top.member.officialVerifyType.toInt(),
          vipStatus: top.member.vipStatus.toInt(),
          face: top.member.face.isEmpty ? null : top.member.face,
        ),
        texts: perMid[mid] ?? const [],
        topCount: topCounts[mid] ?? 1,
        calledOut: calloutMap[mid],
        prior: priorPagesFor(mid, upId, currentOid: oidKey),
        upMid: upId,
      );
      final result = _judgeAndRemember(input, threshold, oidKey);
      if (useAvatars &&
          input.account.face != null &&
          result.score >= threshold - 30 &&
          result.score <= threshold + 8) {
        borderline.add(input);
      }
    }
    if (borderline.isNotEmpty) {
      unawaited(
        _enrichWithAvatars(borderline, threshold, _analyseGeneration, oidKey),
      );
    }
  }

  Future<void> _enrichWithAvatars(
    Iterable<_JudgeInput> inputs,
    double threshold,
    int generation,
    String? oidKey,
  ) async {
    for (final input in inputs) {
      final blue = await fetchAvatarBlue(input.account.face!);
      if (isClosed ||
          generation != _analyseGeneration ||
          (oidKey != null && oidKey != oid.toString()) ||
          threshold != Pref.dafeiyuThreshold ||
          !Pref.dafeiyuEnabled ||
          !Pref.dafeiyuShowAvatar) {
        return;
      }
      if (blue == null) continue;
      input.account = DafeiyuAccount(
        mid: input.account.mid,
        uname: input.account.uname,
        level: input.account.level,
        officialVerifyType: input.account.officialVerifyType,
        vipStatus: input.account.vipStatus,
        sign: input.account.sign,
        face: input.account.face,
        avatarBlue: blue,
      );
      _judgeAndRemember(input, threshold, oidKey);
      loadingState.refresh();
    }
  }

  DafeiyuJudgeResult _judgeAndRemember(
    _JudgeInput input,
    double threshold,
    String? oidKey,
  ) {
    final mid = input.account.mid;
    final result = dafeiyuVerdicts[mid] = input.run();
    // 只记原始分，避免历史权重强化自身。
    if (oidKey != null && mid != input.upMid && result.raw >= threshold) {
      dafeiyuPrior.putIfAbsent(mid, () => <String>{}).add(oidKey);
    }
    return result;
  }

  /// 「前科」：在其它页面被判定为大肥鱼的次数（排除当前页）
  int priorPagesFor(int mid, int? upId, {String? currentOid}) {
    if (mid == upId) return 0;
    final seen = dafeiyuPrior[mid];
    if (seen == null || seen.isEmpty) return 0;
    return seen.length - (seen.contains(currentOid) ? 1 : 0);
  }

  /// 是否隐藏该条评论（视图层在 itemBuilder 中调用）
  bool dafeiyuShouldHide(ReplyInfo item) {
    if (!Pref.dafeiyuEnabled) return false;
    final mid = item.mid.toInt();
    if (dafeiyuWhitelist().contains(mid.toString()) || mid == upMid?.toInt()) {
      return false;
    }
    return _isFish(mid) ||
        (Pref.dafeiyuPromoEnabled && dafeiyuPromo.containsKey(item.id.toInt()));
  }

  bool get dafeiyuShowPlaceholder => Pref.dafeiyuShowPlaceholder;

  bool _isFish(int mid) {
    final verdict = dafeiyuVerdicts[mid];
    return verdict != null && verdict.score >= Pref.dafeiyuThreshold;
  }

  bool dafeiyuHiddenByPromo(ReplyInfo item) => !_isFish(item.mid.toInt());

  @protected
  Future<double?> fetchAvatarBlue(String faceUrl) async {
    HttpClient? client;
    try {
      final src = faceUrl.split('@').first;
      final uri = Uri.parse(
        src.startsWith('//')
            ? 'https:$src'
            : src.replaceFirst('http:', 'https:'),
      );
      if (uri.scheme != 'https' || !uri.host.endsWith('.hdslb.com')) {
        return null;
      }
      client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
      final request = await client.getUrl(uri);
      request.followRedirects = false;
      final response = await request.close().timeout(
        const Duration(seconds: 5),
      );
      if (response.statusCode != 200) {
        return null;
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 5))) {
        if (builder.length + chunk.length > 2 * 1024 * 1024) return null;
        builder.add(chunk);
      }
      return await decodeAvatarBlue(builder.takeBytes());
    } catch (_) {
      return null;
    } finally {
      client?.close(force: true);
    }
  }
}

/// 解码头像为 32x32 RGBA 并计算鲸鱼蓝占比
Future<double?> decodeAvatarBlue(Uint8List bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: 32,
      targetHeight: 32,
    );
    try {
      final frame = await codec.getNextFrame();
      try {
        final data = await frame.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        if (data == null) return null;
        return blueRatioFromRgba(data.buffer.asUint8List());
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  } catch (e) {
    if (kDebugMode) debugPrint('dafeiyu decodeAvatarBlue: $e');
    return null;
  }
}

class _JudgeInput {
  DafeiyuAccount account;
  final List<DafeiyuCommentItem> texts;
  final int topCount;
  final int? calledOut;
  final int prior;
  final int? upMid;

  _JudgeInput({
    required this.account,
    required this.texts,
    required this.topCount,
    required this.calledOut,
    required this.prior,
    required this.upMid,
  });

  DafeiyuJudgeResult run() => judge(
    account,
    texts,
    topCount: topCount,
    calledOut: calledOut,
    priorPages: prior,
    upMid: upMid,
  );
}
