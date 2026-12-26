import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:PiliPlus/pages/rcmd/claw/feed.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// This client has its own cookie scope and never follows redirects or shares
/// the Bilibili HTTP client, request interceptors or error reporter.
class ClawApi {
  ClawApi(this.base, {this._session});
  final Uri base;
  String? _session;
  bool _legacy = false;

  static Uri address(String input) {
    final uri = Uri.parse(input.trim());
    final a = InternetAddress.tryParse(uri.host)?.rawAddress;
    final local =
        a != null &&
        a.length == 4 &&
        (a[0] == 10 ||
            a[0] == 127 ||
            (a[0] == 192 && a[1] == 168) ||
            (a[0] == 172 && a[1] >= 16 && a[1] <= 31) ||
            (a[0] == 100 && a[1] >= 64 && a[1] <= 127));
    if (uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/') ||
        !(uri.scheme == 'https' || (uri.scheme == 'http' && local))) {
      throw const FormatException();
    }
    return Uri.parse(uri.origin);
  }

  Future<Map> call(String path, {Map? body}) async {
    final client = HttpClient()
      ..badCertificateCallback = null
      ..connectionTimeout = const Duration(seconds: 4);
    Future<Map> send() async {
      final req = await client.openUrl(
        body == null ? 'GET' : 'POST',
        base.resolve(path),
      );
      req.followRedirects = false;
      req.headers.set('X-OBC-Auth', '1');
      req.headers.set('Origin', base.origin);
      if (_session != null) req.cookies.add(Cookie('obc_session', _session!));
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode(body));
      }
      final res = await req.close();
      if (res.statusCode != 200) throw ClawFailure(res.statusCode);
      final bytes = <int>[];
      await for (final part in res) {
        if (bytes.length + part.length > 2097152) throw const FormatException();
        bytes.addAll(part);
      }
      final result = jsonDecode(utf8.decode(bytes)) as Map;
      if (path == '/api/auth/login') {
        final session = res.cookies
            .where((c) => c.name == 'obc_session')
            .firstOrNull
            ?.value;
        if (session == null || session.isEmpty || result['ok'] != true) {
          throw const ClawFailure(401);
        }
        _session = session;
      }
      return result;
    }

    try {
      return await send().timeout(const Duration(seconds: 8));
    } finally {
      client.close(force: true);
    }
  }

  Future<void> login(String password) async {
    await call('/api/auth/login', body: {'password': password});
  }

  Future<List<ClawCard>> read({required bool badge}) async {
    Map? result;
    if (!_legacy) {
      try {
        result = await call(
          '/api/recommendations/preview?source_platform=bilibili&limit=20',
        );
      } on ClawFailure catch (e) {
        if (e.status != 404 && e.status != 405) rethrow;
        _legacy = true;
      }
    }
    result ??= await call('/api/recommendations');
    return _parse(result, badge);
  }

  Future<List<ClawCard>> append({required bool badge}) async {
    final page = await call(
      '/api/recommendations/append',
      body: {'source_platform': 'bilibili'},
    );
    return _parse(page, badge);
  }

  List<ClawCard> _parse(Map result, bool badge) {
    return (result['items'] as List)
        .whereType<Map>()
        .map((r) => ClawCard.parse(r, this, badge: badge))
        .whereType<ClawCard>()
        .toList();
  }
}

class ClawFailure implements Exception {
  const ClawFailure(this.status);
  final int status;
  String get message => switch (status) {
    401 => '请重新登录，或检查密码',
    403 => '服务器拒绝请求，请检查服务地址和访问权限',
    429 => '请求过于频繁，请稍后再试',
    _ => '服务返回 HTTP $status',
  };
}

class Claw {
  static final instance = Claw();
  static const _storage = FlutterSecureStorage();
  static const _key = 'claw.connection.v1';
  ClawApi? _api;
  ClawPool pool = ClawPool();
  int percent = 10;
  bool refill = false;
  bool enabled = false, badge = true, clicks = false, progress = false;
  String status = '尚未连接';
  String get address => _api?.base.origin ?? '';
  DateTime? _next;
  Future<void>? _loading;
  Future<void>? _startup;
  Future<void> init() => _startup ??= _restore();

  Future<void> _restore() async {
    try {
      final data = await _storage.read(key: _key);
      if (data == null) return;
      final cfg = jsonDecode(data);
      _api = ClawApi(ClawApi.address(cfg['base']), session: cfg['session']);
      percent = cfg['percent'];
      enabled = cfg['enabled'];
      badge = cfg['badge'];
      clicks = cfg['clicks'];
      progress = cfg['progress'];
      refill = cfg['refill'] == true;
      unawaited(prefetch());
    } catch (_) {
      status = '本地连接信息不可用，请重新登录';
    }
  }

  Future<void> save(
    String url,
    String password,
    int ratio,
    bool active,
    bool label,
    bool feedback,
    bool watch,
    bool replenish,
  ) async {
    final base = ClawApi.address(url);
    final api = ClawApi(
      base,
      session: password.isEmpty && base.origin == address
          ? _api?._session
          : null,
    );
    if (password.isNotEmpty) await api.login(password);
    final cards = active ? await api.read(badge: label) : <ClawCard>[];
    await _storage.write(
      key: _key,
      value: jsonEncode({
        'base': base.origin,
        'session': api._session,
        'percent': ratio,
        'enabled': active,
        'badge': label,
        'clicks': feedback,
        'progress': watch && feedback,
        'refill': replenish,
      }),
    );
    _api = api;
    enabled = active;
    percent = ratio;
    badge = label;
    clicks = feedback;
    progress = watch && feedback;
    refill = replenish;
    _loading = null;
    pool = ClawPool()..add(cards);
    _next = DateTime.now().add(const Duration(seconds: 60));
    status = active ? '连接正常，${pool.available} 条可用候选' : '已停用';
  }

  Future<void> forget() async {
    await _storage.delete(key: _key);
    _api = null;
    pool = ClawPool();
    enabled = clicks = progress = refill = false;
    _next = null;
    _loading = null;
    status = '已移除本机连接';
  }

  Future<void> prefetch({bool interactive = false}) async {
    final api = _api;
    if (!enabled ||
        api == null ||
        pool.available >= 6 ||
        (_next?.isAfter(DateTime.now()) ?? false)) {
      return;
    }
    if (_loading != null) return _loading;
    _next = DateTime.now().add(const Duration(minutes: 1));
    try {
      await (_loading = api.read(badge: badge).then((cards) async {
        if (_api != api) return;
        final before = pool.available;
        pool.add(cards);
        // Only user-initiated refresh can request a batch. Never send the
        // native feed or watch history as exclusions.
        if (interactive && refill && before == pool.available && before < 3) {
          final fresh = await api.append(badge: badge);
          if (_api != api) return;
          pool.add(fresh);
        }
        status = '连接正常，${pool.available} 条可用候选';
      }));
    } catch (e) {
      if (_api == api) status = e is ClawFailure ? e.message : '连接失败，已保留原推荐';
    } finally {
      if (_api == api) _loading = null;
    }
  }

  Future<bool> feedback(
    ClawCard card, {
    int? seconds,
    bool dislike = false,
  }) async {
    final api = _api;
    if (!enabled ||
        api == null ||
        api != card.origin ||
        (!dislike && !clicks)) {
      return false;
    }
    try {
      final result = await api.call(
        dislike ? '/api/feedback' : '/api/recommendation-click',
        body: {
          'recommendation_id': card.recommendationId,
          'bvid': card.bvid,
          'request_id':
              'claw-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 30)}',
          if (dislike)
            'feedback_type': 'dislike'
          else
            'source_platform': 'bilibili',
          if (seconds != null && progress) ...{
            'watch_seconds': seconds,
            if (card.duration > 0) 'video_duration_seconds': card.duration,
          },
        },
      );
      return result['ok'] == true;
    } catch (_) {
      return false;
    }
  }
}
