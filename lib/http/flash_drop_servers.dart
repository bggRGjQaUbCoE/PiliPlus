import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';

class FlashDropNode {
  const FlashDropNode(this.url, this.stack, this.description);

  final String url;
  final String stack;
  final String description;

  static String? normalize(String input) {
    final raw = input.trim();
    if (raw.isEmpty || RegExp(r'[\s\\]').hasMatch(raw)) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        !['https', 'http'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.port < 1 ||
        uri.port > 65535) {
      return null;
    }
    return uri.toString().replaceFirst(RegExp(r'(/api)?/*$'), '');
  }

  static List<FlashDropNode> parse(String source) {
    final data = jsonDecode(source);
    if (data is! Map ||
        data['schemaVersion'] != 4 ||
        data['servers'] is! List) {
      throw const FormatException('无效节点列表');
    }
    final nodes = <String, FlashDropNode>{};
    for (final row in (data['servers'] as List).whereType<Map>()) {
      final url = normalize(row['url'].toString());
      final stack = row['ipStack'];
      if (url == null ||
          !url.startsWith('https://') ||
          !const ['All', 'IPv4', 'IPv6'].contains(stack)) {
        continue;
      }
      final provider = row['provider'];
      final description = [
        if (row['role'] == 'primary') '主站' else '镜像',
        if (row['region'] is String) row['region'],
        if (row['mode'] == 'read-write') '可读写',
        if (row['mode'] == 'read-only') '只读',
        if (row['mode'] == 'upstream-first') '上游优先',
        if (provider is Map && provider['name'] is String) provider['name'],
      ].join(' · ');
      nodes[url] = FlashDropNode(url, stack, description);
      if (nodes.length >= 100) break;
    }
    if (nodes.isEmpty) throw const FormatException('节点列表为空');
    return nodes.values.toList();
  }
}

typedef NodeLatency = ({int? ready, int? segments});

/// Mirrors the checks at https://nkbe.top/bilisponsorblock/speedtest.html
class FlashDropProbes {
  static const source = 'https://nkbe.top/bilisponsorblock/servers.v4.json';
  static const _timeout = Duration(seconds: 4);
  final _client = Dio(
    BaseOptions(
      connectTimeout: _timeout,
      receiveTimeout: _timeout,
      responseType: ResponseType.plain,
      headers: {'Cache-Control': 'no-cache'},
    ),
  );

  void dispose() => _client.close(force: true);

  Future<String> _get(String url, [Duration timeout = _timeout]) async {
    final token = CancelToken();
    final timer = Timer(timeout, token.cancel);
    try {
      final result = await _client.get<String>(url, cancelToken: token);
      return result.data ?? '';
    } finally {
      timer.cancel();
    }
  }

  Future<List<FlashDropNode>> load() async =>
      FlashDropNode.parse(await _get(source));

  Future<int?> _time(String url, {bool expectSegments = false}) async {
    final watch = Stopwatch()..start();
    try {
      final body = await _get(url);
      if (expectSegments && jsonDecode(body) is! List) return null;
      return watch.elapsedMilliseconds;
    } on Exception {
      return null;
    }
  }

  Future<NodeLatency> test(String url) async {
    final ready = await _time('$url/api/ready');
    final segments = ready == null
        ? null
        : await _time('$url/api/skipSegments/0000', expectSegments: true);
    return (ready: ready, segments: segments);
  }

  Future<int?> network({required bool ipv6}) {
    final urls = ipv6
        ? ['https://api6.ipify.org?format=json', 'https://v6.ident.me/json']
        : ['https://api.ipify.org?format=json', 'https://v4.ident.me/json'];
    final first = Completer<int?>();
    var pending = urls.length;
    for (final url in urls) {
      unawaited(() async {
        final watch = Stopwatch()..start();
        try {
          final response = jsonDecode(
            await _get(url, const Duration(milliseconds: 3500)),
          );
          if (response is! Map) return;
          final ip = InternetAddress.tryParse(
            '${response['ip'] ?? response['address']}',
          );
          if (ip?.type ==
                  (ipv6
                      ? InternetAddressType.IPv6
                      : InternetAddressType.IPv4) &&
              !first.isCompleted) {
            first.complete(watch.elapsedMilliseconds);
          }
        } on Exception {
          // Either probe can establish connectivity for this address family.
        } finally {
          if (--pending == 0 && !first.isCompleted) first.complete(null);
        }
      }());
    }
    return first.future;
  }
}
