import 'dart:convert';
import 'dart:io';

import 'package:PiliPlus/build_config.dart';
import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/sponsor_block_api.dart';
import 'package:PiliPlus/models/common/sponsor_block/post_segment_model.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/models_new/sponsor_block/segment_item.dart';
import 'package:PiliPlus/models_new/sponsor_block/user_info.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:path/path.dart' as path;

/// https://github.com/hanydd/BilibiliSponsorBlock/wiki/API
abstract final class SponsorBlock {
  static const String localJsonScheme = 'file://';
  static const String _localJsonFileName = 'sponsor_block_local.json';

  static String get blockServer => Pref.blockServer;
  static String get localJsonFilePath =>
      path.join(appSupportDirPath, _localJsonFileName);
  static String get localJsonUri => '$localJsonScheme$localJsonFilePath';
  static bool get isLocalJson => blockServer.startsWith(localJsonScheme);
  static String get _activeLocalJsonPath =>
      blockServer.substring(localJsonScheme.length);

  static dynamic _cachedLocalJson;
  static String? _cachedLocalJsonPath;

  static void clearLocalJsonCache() {
    _cachedLocalJson = null;
    _cachedLocalJsonPath = null;
  }

  /// Imports a local JSON file.
  ///
  /// Supports both:
  /// 1. Server URL config JSON (e.g. `{"blockServer": "https://..."}`, `{"server": "..."}`, `{"url": "..."}`)
  /// 2. Local SponsorBlock segment database JSON:
  ///    - List of segment objects (optionally filtered by `videoID`/`bvid`/`bvID` and `cid`)
  ///    - Map keyed by `bvid`, `bvid:cid`, or `bvid_cid` -> List of segments (or Map of `cid` -> List)
  ///    - Wrapper Map containing `segments` or `data`
  static Future<({String? serverUrl, int segmentCount})> importLocalJson(
    String rawContent,
  ) async {
    final decoded = jsonDecode(rawContent);
    if (decoded is! List && decoded is! Map<String, dynamic>) {
      throw const FormatException('JSON 根节点必须为对象或数组');
    }

    if (decoded is Map<String, dynamic>) {
      final candidateUrl =
          decoded['blockServer'] ?? decoded['server'] ?? decoded['url'];
      if (candidateUrl is String &&
          !decoded.containsKey('segments') &&
          !decoded.containsKey('data')) {
        final trimmed = candidateUrl.trim();
        if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
          clearLocalJsonCache();
          return (serverUrl: trimmed, segmentCount: 0);
        }
      }
    }

    final file = File(localJsonFilePath);
    if (!await file.parent.exists()) {
      await file.parent.create(recursive: true);
    }
    await file.writeAsString(rawContent);
    _cachedLocalJson = decoded;
    _cachedLocalJsonPath = localJsonFilePath;

    return (serverUrl: null, segmentCount: _countLocalSegments(decoded));
  }

  static Future<dynamic> _loadLocalJson() async {
    final filePath = _activeLocalJsonPath;
    if (_cachedLocalJson != null && _cachedLocalJsonPath == filePath) {
      return _cachedLocalJson;
    }
    final file = File(filePath);
    if (!await file.exists()) {
      return null;
    }
    final content = await file.readAsString();
    final decoded = jsonDecode(content);
    _cachedLocalJson = decoded;
    _cachedLocalJsonPath = filePath;
    return decoded;
  }

  static SegmentItemModel? _tryParseSegment(dynamic item) {
    if (item is! Map<String, dynamic>) return null;
    if (item['category'] is! String || item['segment'] is! List) return null;
    final seg = item['segment'] as List;
    if (seg.length < 2 || seg[0] is! num || seg[1] is! num) return null;
    try {
      return SegmentItemModel.fromJson(item);
    } catch (_) {
      return null;
    }
  }

  static int _countLocalSegments(dynamic data) {
    if (data is List) {
      int count = 0;
      for (final item in data) {
        if (_tryParseSegment(item) != null) {
          count++;
        }
      }
      return count;
    }
    if (data is Map<String, dynamic>) {
      if (data['segments'] case final segments?) {
        return _countLocalSegments(segments);
      }
      if (data['data'] case final innerData?) {
        return _countLocalSegments(innerData);
      }
      int count = 0;
      for (final value in data.values) {
        if (value is List || value is Map<String, dynamic>) {
          count += _countLocalSegments(value);
        }
      }
      return count;
    }
    return 0;
  }

  static List<SegmentItemModel> _extractSegmentsFromList(
    List list, {
    required String bvid,
    required int cid,
    required bool checkVideoId,
  }) {
    final cidStr = cid.toString();
    final result = <SegmentItemModel>[];
    for (final item in list) {
      if (item is! Map<String, dynamic>) continue;
      if (checkVideoId) {
        final itemVideoId =
            (item['videoID'] ?? item['bvid'] ?? item['bvID'])?.toString();
        if (itemVideoId != null &&
            itemVideoId.isNotEmpty &&
            itemVideoId != bvid) {
          continue;
        }
      }
      final itemCid = item['cid']?.toString();
      if (itemCid != null && itemCid.isNotEmpty && itemCid != cidStr) {
        continue;
      }
      final parsed = _tryParseSegment(item);
      if (parsed != null) {
        result.add(parsed);
      }
    }
    return result;
  }

  static List<SegmentItemModel> _extractSegmentsFromLocalJson(
    dynamic data, {
    required String bvid,
    required int cid,
  }) {
    if (data is List) {
      return _extractSegmentsFromList(
        data,
        bvid: bvid,
        cid: cid,
        checkVideoId: true,
      );
    }
    if (data is Map<String, dynamic>) {
      if (data['segments'] case final segments?) {
        return _extractSegmentsFromLocalJson(segments, bvid: bvid, cid: cid);
      }
      if (data['data'] case final innerData?) {
        return _extractSegmentsFromLocalJson(innerData, bvid: bvid, cid: cid);
      }
      final cidStr = cid.toString();
      final directKey =
          data['$bvid:$cidStr'] ?? data['${bvid}_$cidStr'] ?? data[bvid];
      if (directKey is List) {
        return _extractSegmentsFromList(
          directKey,
          bvid: bvid,
          cid: cid,
          checkVideoId: false,
        );
      }
      if (directKey is Map<String, dynamic>) {
        final byCid =
            directKey[cidStr] ?? directKey['*'] ?? directKey['default'];
        if (byCid is List) {
          return _extractSegmentsFromList(
            byCid,
            bvid: bvid,
            cid: cid,
            checkVideoId: false,
          );
        }
      }
    }
    return const [];
  }

  static final options = Options(
    followRedirects: true,
    // https://github.com/hanydd/BilibiliSponsorBlock/wiki/API#1-%E5%85%AC%E7%94%A8%E5%8F%82%E6%95%B0
    headers: kDebugMode
        ? null
        : {
            'origin': Constants.appName,
            'x-ext-version': BuildConfig.versionName,
          },
    validateStatus: (status) => true,
  );

  static Error getErrMsg(Response res) {
    String statusMessage = switch (res.statusCode) {
      200 => '意料之外的响应',
      400 => '参数错误',
      403 => '被自动审核机制拒绝',
      404 => '未找到数据',
      409 => '重复提交',
      429 => '提交太快（触发速率控制）',
      500 => '服务器无法获取信息',
      -1 => res.data['message'].toString(), // DioException
      _ => res.statusMessage ?? res.statusCode.toString(),
    };
    if (res.statusCode != null && res.statusCode != -1) {
      final data = res.data;
      if (res.statusCode == 200 ||
          (data is String && data.isNotEmpty && data.length < 200)) {
        statusMessage = '$statusMessage：$data';
      }
    }
    return Error(statusMessage, code: res.statusCode);
  }

  static String _api(String url) => '$blockServer/api/$url';

  static Future<LoadingState<List<SegmentItemModel>>> getSkipSegments({
    required String bvid,
    required int cid,
  }) async {
    if (isLocalJson) {
      try {
        final data = await _loadLocalJson();
        if (data == null) {
          return const Error('本地JSON文件不存在', code: 404);
        }
        final segments = _extractSegmentsFromLocalJson(
          data,
          bvid: bvid,
          cid: cid,
        );
        if (segments.isNotEmpty) {
          return Success(segments);
        }
        return const Error('未找到数据', code: 404);
      } catch (e) {
        return Error('解析本地JSON失败：$e');
      }
    }

    final res = await Request().get(
      _api(SponsorBlockApi.skipSegments),
      queryParameters: {
        'videoID': bvid,
        'cid': cid,
      },
      options: options,
    );

    if (res.statusCode == 200) {
      if (res.data case final List list) {
        return Success(list.map((i) => SegmentItemModel.fromJson(i)).toList());
      }
    }
    return getErrMsg(res);
  }

  static Future<LoadingState<void>> voteOnSponsorTime({
    required String uuid,
    int? type,
    SegmentType? category,
  }) async {
    assert((type == null) != (category == null));
    if (isLocalJson) {
      return const Error('本地JSON模式不支持投票');
    }
    final res = await Request().post(
      _api(SponsorBlockApi.voteOnSponsorTime),
      queryParameters: {
        'UUID': uuid,
        'type': ?type,
        'category': ?category?.name,
        'userID': Pref.blockUserID,
      },
      options: options,
    );
    return res.statusCode == 200 ? const Success(null) : getErrMsg(res);
  }

  static Future<LoadingState<void>> viewedVideoSponsorTime(String uuid) async {
    if (isLocalJson) {
      return const Success(null);
    }
    final res = await Request().post(
      _api(SponsorBlockApi.viewedVideoSponsorTime),
      data: {'UUID': uuid},
      options: options,
    );
    return res.statusCode == 200 ? const Success(null) : getErrMsg(res);
  }

  static Future<LoadingState<void>> uptimeStatus() async {
    if (isLocalJson) {
      try {
        final data = await _loadLocalJson();
        if (data != null) {
          return const Success(null);
        }
        return const Error('本地JSON文件不存在');
      } catch (e) {
        return Error('本地JSON解析失败：$e');
      }
    }
    final res = await Request().get(
      _api(SponsorBlockApi.uptimeStatus),
      options: options,
    );
    if (res.statusCode == 200 &&
        res.data is String &&
        Utils.isStringNumeric(res.data)) {
      return const Success(null);
    }
    return getErrMsg(res);
  }

  static Future<LoadingState<UserInfo>> userInfo(
    List<String> query, {
    String? userId,
  }) async {
    if (isLocalJson) {
      return const Error('本地JSON模式不支持查询用户信息');
    }
    final res = await Request().get(
      _api(SponsorBlockApi.userInfo),
      queryParameters: {
        'userID': userId ?? Pref.blockUserID,
        'values': jsonEncode(query),
      },
      options: options,
    );
    if (res.statusCode == 200) {
      return Success(UserInfo.fromJson(res.data));
    }
    return getErrMsg(res);
  }

  static Future<LoadingState<List<SegmentItemModel>>> postSkipSegments({
    required String bvid,
    required int cid,
    required double videoDuration,
    required List<PostSegmentModel> segments,
  }) async {
    if (isLocalJson) {
      return const Error('本地JSON模式不支持提交片段');
    }
    final res = await Request().post(
      _api(SponsorBlockApi.skipSegments),
      data: {
        'videoID': bvid,
        'cid': cid.toString(),
        'userID': Pref.blockUserID,
        'userAgent': kDebugMode
            ? Constants.userAgent
            : '${Constants.appName}/${BuildConfig.versionName}',
        'videoDuration': videoDuration,
        'segments': segments
            .map(
              (item) => {
                'segment': [item.segment.first, item.segment.second],
                'category': item.category.name,
                'actionType': item.actionType.name,
              },
            )
            .toList(),
      },
      options: options,
    );

    if (res.statusCode == 200) {
      if (res.data case final List list) {
        return Success(list.map((i) => SegmentItemModel.fromJson(i)).toList());
      }
    }
    return getErrMsg(res);
  }

  /// {
  ///   "bvID": string,     // B站视频BVID
  ///   "cid": string,      // 视频CID
  ///   "ytbID": string,    // YouTube视频ID
  ///   "UUID": string,     // 绑定记录的UUID（不是视频中片段的UUID，是绑定记录本身的UUID）
  ///   "votes": int,       // 绑定记录的投票数
  ///   "locked": int,      // 绑定记录是否锁定
  /// }
  /// TODO: show port video info dialog
  static Future<LoadingState<String>> getPortVideo({
    required String bvid,
    required int cid,
  }) async {
    if (isLocalJson) {
      return const Error('本地JSON模式不支持查询搬运视频', code: 404);
    }
    final res = await Request().get(
      _api(SponsorBlockApi.portVideo),
      queryParameters: {
        'videoID': bvid,
        'cid': cid.toString(),
      },
      options: options,
    );

    if (res.statusCode == 200) {
      if (res.data case final Map<String, dynamic> data) {
        if (data['ytbID'] case String ytbId) {
          return Success(ytbId);
        }
      }
    }
    return getErrMsg(res);
  }

  static Future<LoadingState<String>> postPortVideo({
    required String bvid,
    required int cid,
    required String ytbId,
    required int videoDuration,
  }) async {
    if (isLocalJson) {
      return const Error('本地JSON模式不支持提交搬运视频');
    }
    final res = await Request().post(
      _api(SponsorBlockApi.portVideo),
      data: {
        'bvID': bvid,
        'cid': cid.toString(),
        'ytbID': ytbId,
        'userID': Pref.blockUserID,
        'biliDuration': videoDuration,
      },
      options: options,
    );

    if (res.statusCode == 200) {
      if (res.data case final Map<String, dynamic> data) {
        if (data['UUID'] case String uuid) {
          return Success(uuid);
        }
      }
    }
    return getErrMsg(res);
  }
}
