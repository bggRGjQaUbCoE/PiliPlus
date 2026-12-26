import 'dart:convert';
import 'dart:io';

import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

/// 创作中心接口异常。
class CreatorException implements Exception {
  final String message;
  final int? code;

  CreatorException(this.message, {this.code});

  @override
  String toString() => message;
}

/// 创作中心 HTTP 封装。
///
/// 只读接口对应 bilibili skill 的 `creator-*` 只读命令；写接口对应合集增删改、
/// 删动态/专栏、封面上传、稿件投递/编辑与完整上传链路。
///
/// 安全约束：写接口默认被 [writeConfirmed] 本地拦截，UI 必须在用户二次确认后
/// 临时置 `true`，调用结束立即复位；未确认时直接抛 [CreatorException]，不会
/// 发起任何网络写请求。
abstract final class CreatorHttp {
  static const String member = 'https://member.bilibili.com';
  static const String _studioRating =
      'https://api.bilibili.com/studio/up-rating';

  /// 写操作总开关：仅允许在界面二次确认后的单次调用窗口内为 true。
  static bool writeConfirmed = false;

  static Map<String, String> get _headers => const {
    'referer': '$member/',
    'origin': member,
    'user-agent': BrowserUa.pc,
  };

  static Map<String, dynamic>? _clean(Map<String, dynamic>? params) {
    if (params == null) return null;
    return {
      for (final e in params.entries)
        if (e.value != null) e.key: e.value,
    };
  }

  static Map<String, dynamic> _asMap(Object? data) =>
      data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};

  static Map<String, dynamic> _unwrap(Response res) {
    final data = res.data;
    if (data is Map) {
      final code = data['code'];
      if (code == 0 || code == null) {
        final d = data['data'];
        if (d is Map) return Map<String, dynamic>.from(d);
        if (d == null) {
          final msg = data['message'];
          if (msg is String && msg.isNotEmpty) {
            throw CreatorException(msg, code: code is int ? code : null);
          }
          return <String, dynamic>{};
        }
        throw CreatorException('返回数据格式异常');
      }
      throw CreatorException(
        '${data['message'] ?? '接口错误'}',
        code: code is int ? code : null,
      );
    }
    throw CreatorException('响应格式异常');
  }

  static String _cookie(String name) {
    final cookies = Accounts.main.cookieJar.domainCookies['bilibili.com']?['/'];
    return cookies?[name]?.cookie.value ?? '';
  }

  static void _ensureWriteAllowed() {
    if (!writeConfirmed) {
      throw CreatorException('写操作未在界面二次确认，已在本地拦截，未发起网络请求');
    }
  }

  // ---------------------------------------------------------------- 只读

  static Future<Map<String, dynamic>> getMember(
    String path, [
    Map<String, dynamic>? params,
  ]) async {
    final res = await Request().get(
      '$member/$path',
      queryParameters: _clean(params),
      options: Options(headers: _headers),
    );
    return _unwrap(res);
  }

  /// 返回顶层为数组的 member 域只读接口（如 30 天趋势 `x/web/data/pandect`）。
  static Future<List<dynamic>> getMemberList(
    String path, [
    Map<String, dynamic>? params,
  ]) async {
    final res = await Request().get(
      '$member/$path',
      queryParameters: _clean(params),
      options: Options(headers: _headers),
    );
    final data = res.data;
    if (data is Map) {
      final code = data['code'];
      if (code == 0 || code == null) {
        final d = data['data'];
        if (d is List) return List<dynamic>.from(d);
        if (d == null) return <dynamic>[];
        throw CreatorException('返回数据格式异常');
      }
      throw CreatorException(
        '${data['message'] ?? '接口错误'}',
        code: code is int ? code : null,
      );
    }
    if (data is List) return data;
    throw CreatorException('响应格式异常');
  }

  /// 电磁力等级 / 分数 / 信用分（studio 域）。
  static Future<Map<String, dynamic>> getRating() async {
    final res = await Request().get(
      '$_studioRating/v3/rating/info',
      options: Options(headers: _headers),
    );
    return _unwrap(res);
  }

  // ---------------------------------------------------------------- 写：合集

  static Future<Map<String, dynamic>> seasonCreate({
    required String title,
    String? desc,
    String? cover,
  }) {
    _ensureWriteAllowed();
    return postMemberForm(
      'x2/creative/web/season/add',
      form: {
        'title': title,
        if (desc != null && desc.isNotEmpty) 'desc': desc,
        if (cover != null && cover.isNotEmpty) 'cover': cover,
      },
    );
  }

  static Future<Map<String, dynamic>> seasonEdit({
    required int seasonId,
    String? title,
    String? desc,
    String? cover,
  }) {
    _ensureWriteAllowed();
    return postMemberJson(
      'x2/creative/web/season/edit',
      body: {
        'season': {
          'id': seasonId,
          if (title != null && title.isNotEmpty) 'title': title,
          if (desc != null && desc.isNotEmpty) 'desc': desc,
          if (cover != null && cover.isNotEmpty) 'cover': cover,
        },
        'sorts': <dynamic>[],
      },
    );
  }

  static Future<Map<String, dynamic>> seasonDel({required int seasonId}) {
    _ensureWriteAllowed();
    return postMemberForm(
      'x2/creative/web/season/del',
      form: {'id': seasonId},
    );
  }

  static Future<Map<String, dynamic>> sectionEdit({
    required int sectionId,
    required int seasonId,
    required String title,
  }) {
    _ensureWriteAllowed();
    return postMemberJson(
      'x2/creative/web/season/section/edit',
      body: {
        'section': {
          'id': sectionId,
          'seasonId': seasonId,
          'title': title,
          'type': 1,
        },
        'sorts': <dynamic>[],
      },
    );
  }

  static Future<Map<String, dynamic>> episodesAdd({
    required int sectionId,
    required int aid,
    required int cid,
    required String title,
  }) {
    _ensureWriteAllowed();
    return postMemberJson(
      'x2/creative/web/season/section/episodes/add',
      body: {
        'sectionId': sectionId,
        'episodes': <Map<String, dynamic>>[
          {
            'title': title,
            'aid': aid,
            'cid': cid,
            'charging_pay': 0,
          },
        ],
      },
    );
  }

  static Future<Map<String, dynamic>> seasonSwitch({
    required int aid,
    int? seasonId,
    int? sectionId,
    String? title,
  }) {
    _ensureWriteAllowed();
    return postMemberJson(
      'x2/creative/web/season/switch',
      body: {
        'aid': aid,
        'season_id': seasonId,
        'section_id': sectionId,
        'title': title ?? '',
      },
    );
  }

  // ------------------------------------------------------- 写：删除稿件类

  static Future<Map<String, dynamic>> deleteDynamic({
    required String dynId,
  }) {
    _ensureWriteAllowed();
    return postAbsoluteJson(
      'https://api.bilibili.com/x/dynamic/feed/operate/remove',
      body: {'dyn_id_str': dynId},
    );
  }

  static Future<Map<String, dynamic>> deleteArticle({required int cvid}) {
    _ensureWriteAllowed();
    return postMemberForm(
      'x/web/article/delete',
      form: {'aid': cvid},
    );
  }

  // --------------------------------------------------------- 写：封面/投递

  /// 上传封面，返回可填进投稿 payload 的封面 URL。
  static Future<String> coverUpload({
    required List<int> bytes,
    String mime = 'image/jpeg',
  }) async {
    _ensureWriteAllowed();
    final coverVal = 'data:$mime;base64,${base64Encode(bytes)}';
    final res = await postMemberForm(
      'x/vu/web/cover/up',
      form: {'cover': coverVal},
    );
    final url = res['url'];
    if (url is! String || url.isEmpty) {
      throw CreatorException('封面上传未返回 url');
    }
    return url;
  }

  /// 按官方 JSON 直接投递稿件（add/v3）。
  static Future<Map<String, dynamic>> submitArchive(Map<String, dynamic> body) {
    _ensureWriteAllowed();
    return postMemberJson('x/vu/web/add/v3', body: body);
  }

  /// 按官方 JSON 编辑已有稿件（x/vu/web/edit）。
  static Future<Map<String, dynamic>> editArchive(Map<String, dynamic> body) {
    _ensureWriteAllowed();
    return postMemberJson('x/vu/web/edit', body: body);
  }

  /// 任意写接口透传（自动带 csrf）。
  static Future<Map<String, dynamic>> postPassthrough(
    String url, {
    Map<String, dynamic>? form,
    Map<String, dynamic>? jsonBody,
  }) {
    _ensureWriteAllowed();
    return jsonBody != null
        ? postAbsoluteJson(url, body: jsonBody)
        : postAbsoluteForm(url, form: form);
  }

  /// 完整投稿链路：预上传 → 元数据 → 分片 → 结束上传 → 可选投递。
  ///
  /// 实测要点（与 skill 脚本一致）：
  /// - 结束上传只认 POST，PUT 会 InvalidArgument；
  /// - 分片可能没有 ETag 头，退化为分片 MD5；
  /// - `videos[].filename` 必须是上传 key 去掉目录和 `.mp4` 的纯 key。
  static Future<Map<String, dynamic>> uploadArchive({
    required File file,
    required String title,
    required int tid,
    required String tag,
    String desc = '',
    String? coverUrl,
    bool noSubmit = false,
    void Function(int sent, int total)? onProgress,
  }) async {
    _ensureWriteAllowed();
    final size = await file.length();
    final name = file.uri.pathSegments.last;
    final buvid = _cookie('buvid3');

    final preRes = await Request().get(
      '$member/preupload',
      queryParameters: {
        'name': name,
        'r': 'upos',
        'profile': 'ugcfx/bup',
        'size': size,
        'ssl': 0,
        'version': '2.14.0.0',
        'build': '2140000',
        'webVersion': '2.13.0',
        if (buvid.isNotEmpty) 'buvid': buvid,
      },
      options: Options(headers: _headers),
    );
    final pre = _asMap(preRes.data['data'] ?? preRes.data);
    final auth = pre['auth']?.toString();
    final endpoint = pre['endpoint']?.toString();
    final uposUri = pre['upos_uri']?.toString();
    final bizId = pre['biz_id'];
    final chunkSize = pre['chunk_size'] is int
        ? pre['chunk_size'] as int
        : int.tryParse('${pre['chunk_size']}');
    if (auth == null ||
        auth.isEmpty ||
        endpoint == null ||
        endpoint.isEmpty ||
        uposUri == null ||
        uposUri.isEmpty ||
        bizId == null ||
        chunkSize == null ||
        chunkSize <= 0) {
      throw CreatorException('预上传返回参数不完整：$pre');
    }

    final base = 'https:$endpoint/${uposUri.replaceFirst('upos://', '')}';
    final uposHeaders = {'X-Upos-Auth': auth};

    // 2) 上传元数据，拿 upload_id
    final metaRes = await Request().post(
      base,
      queryParameters: {
        'uploads': '',
        'output': 'json',
        'profile': 'ugcfx/bup',
        'filesize': size,
        'partsize': chunkSize,
        'biz_id': bizId,
      },
      options: Options(headers: uposHeaders),
    );
    // 2) 上传元数据，拿 upload_id（UPOS 只认 X-Upos-Auth，不带 member 域 Referer/Origin）
    final meta = _asMap(metaRes.data);
    final uploadId = meta['upload_id']?.toString();
    if (uploadId == null || uploadId.isEmpty) {
      throw CreatorException('上传元数据失败：${metaRes.data}');
    }

    // 3) 分片 PUT：partNumber 从 1 开始、chunk 从 0 开始
    final bytes = await file.readAsBytes();
    final totalChunks = (size + chunkSize - 1) ~/ chunkSize;
    final parts = <Map<String, dynamic>>[];
    for (var i = 0; i < totalChunks; i++) {
      final start = i * chunkSize;
      final end = (start + chunkSize > size) ? size : start + chunkSize;
      final blob = bytes.sublist(start, end);
      final r = await Request.dio.request(
        base,
        queryParameters: {
          'partNumber': i + 1,
          'uploadId': uploadId,
          'chunk': i,
          'chunks': totalChunks,
          'size': blob.length,
          'start': start,
          'end': end,
          'total': size,
        },
        data: blob,
        options: Options(
          method: 'PUT',
          headers: {
            ...uposHeaders,
            Headers.contentTypeHeader: 'application/octet-stream',
          },
        ),
      );
      final etags = r.headers.map['ETag'];
      final etag = (etags == null || etags.isEmpty ? '' : etags.first)
          .replaceAll('"', '');
      parts.add({
        'partNumber': i + 1,
        'eTag': etag.isEmpty ? md5.convert(blob).toString() : etag,
      });
      onProgress?.call(end, size);
    }

    // 4) 结束上传：只认 POST
    final finRes = await Request().post(
      base,
      queryParameters: {
        'output': 'json',
        'name': name,
        'profile': 'ugcfx/bup',
        'uploadId': uploadId,
        'biz_id': bizId,
      },
      data: {'parts': parts},
      options: Options(
        headers: {
          ...uposHeaders,
          Headers.contentTypeHeader: Headers.jsonContentType,
        },
      ),
    );
    final fin = _asMap(finRes.data);
    if (fin['OK'] != 1) {
      throw CreatorException('结束上传失败：${finRes.data}');
    }

    final rawKey = (fin['key'] ?? '').toString();
    final leading = rawKey.startsWith('/') ? rawKey.substring(1) : rawKey;
    final dot = leading.lastIndexOf('.');
    final uploadKey = dot > 0 ? leading.substring(0, dot) : leading;

    if (noSubmit) {
      return {
        'uploaded': true,
        'biz_id': bizId,
        'size': size,
        'upload_key': uploadKey,
        'cover': coverUrl,
      };
    }

    // 5) 投递稿件
    final payload = <String, dynamic>{
      'videos': [
        {
          'filename': uploadKey,
          'title': title,
          'desc': '',
          'cid': int.tryParse('$bizId') ?? 0,
        },
      ],
      'cover': coverUrl ?? '',
      'cover43': '',
      'title': title,
      'copyright': 1,
      'tid': tid,
      'tag': tag,
      'desc_format_id': 9999,
      'desc': desc,
      'recreate': -1,
      'dynamic': '',
      'interactive': 0,
      'act_reserve_create': 0,
      'no_disturbance': 1,
      'no_reprint': 1,
      'subtitle': {'open': 0, 'lan': ''},
      'dolby': 0,
      'lossless_music': 0,
      'up_selection_reply': false,
      'up_close_reply': false,
      'up_close_danmu': false,
      'web_os': 3,
    };
    final res = await submitArchive(payload);
    return {
      'uploaded': true,
      'biz_id': bizId,
      'upload_key': uploadKey,
      'aid': res['aid'],
      'bvid': res['bvid'],
      'cover': coverUrl,
    };
  }

  // --------------------------------------------------------------- 内部

  static Future<Map<String, dynamic>> postMemberJson(
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? params,
  }) async {
    final res = await Request().post(
      '$member/$path',
      queryParameters: {
        ...?_clean(params),
        'csrf': Accounts.main.csrf,
        'ts': DateTime.now().millisecondsSinceEpoch,
      },
      data: {...?body, 'csrf': Accounts.main.csrf},
      options: Options(
        contentType: Headers.jsonContentType,
        headers: _headers,
      ),
    );
    return _unwrap(res);
  }

  static Future<Map<String, dynamic>> postMemberForm(
    String path, {
    Map<String, dynamic>? form,
    Map<String, dynamic>? params,
  }) async {
    final res = await Request().post(
      '$member/$path',
      queryParameters: {...?_clean(params), 'csrf': Accounts.main.csrf},
      data: {...?form, 'csrf': Accounts.main.csrf},
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        headers: _headers,
      ),
    );
    return _unwrap(res);
  }

  static Future<Map<String, dynamic>> postAbsoluteJson(
    String url, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? params,
  }) async {
    final res = await Request().post(
      url,
      queryParameters: {...?_clean(params), 'csrf': Accounts.main.csrf},
      data: {...?body, 'csrf': Accounts.main.csrf},
      options: Options(
        contentType: Headers.jsonContentType,
        headers: _headers,
      ),
    );
    return _unwrap(res);
  }

  static Future<Map<String, dynamic>> postAbsoluteForm(
    String url, {
    Map<String, dynamic>? form,
    Map<String, dynamic>? params,
  }) async {
    final res = await Request().post(
      url,
      queryParameters: {...?_clean(params), 'csrf': Accounts.main.csrf},
      data: {...?form, 'csrf': Accounts.main.csrf},
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        headers: _headers,
      ),
    );
    return _unwrap(res);
  }
}
