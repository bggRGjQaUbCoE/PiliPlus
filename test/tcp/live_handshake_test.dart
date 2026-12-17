import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/tcp/live.dart';
import 'package:flutter_test/flutter_test.dart';

/// 握手黑洞：接受 TCP 连接但永不回 HTTP 升级响应。
/// 对 `WebSocketChannel.ready` 来说等价于「注入一个永不 complete 的 ready」，
/// 也正是 B1-01 的触发场景（机房封端口 / 企业网 DPI / 机场节点黑洞）。
class _HandshakeBlackhole {
  late final ServerSocket _server;
  final List<Socket> _sockets = [];
  int accepted = 0;

  Future<void> start() async {
    _server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((socket) {
      accepted++;
      _sockets.add(socket);
    });
  }

  int get port => _server.port;

  String get url => 'ws://127.0.0.1:$port/sub';

  Future<void> stop() async {
    for (final socket in _sockets) {
      try {
        await socket.close();
      } catch (_) {}
    }
    await _server.close();
  }
}

/// 假弹幕服务：升级成功后，收到认证包就回 `op=8, code=<code>` 的认证回包
class _AuthReplyServer {
  _AuthReplyServer(this.code);

  final int code;
  late final HttpServer _server;
  final List<WebSocket> sockets = [];
  int connections = 0;

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((request) async {
      connections++;
      final socket = await WebSocketTransformer.upgrade(request);
      sockets.add(socket);
      // 必须监听：dart:io 的 WebSocket 只有被监听时才会处理对端发来的帧
      socket.listen((_) => socket.add(_authReply(code)));
    });
  }

  int get port => _server.port;

  String get url => 'ws://127.0.0.1:$port/sub';

  static Uint8List _authReply(int code) {
    final body = utf8.encode(jsonEncode({'code': code, 'message': 'token'}));
    return (BytesBuilder()
          ..add(
            const PackageHeader(
              protocolVer: 1,
              operationCode: 8,
              seq: 1,
            ).toBytes(body.length),
          )
          ..add(body))
        .toBytes();
  }

  Future<void> stop() async {
    for (final socket in sockets) {
      try {
        await socket.close();
      } catch (_) {}
    }
    await _server.close(force: true);
  }
}

void main() {
  test('握手超时默认 8s，且可按实例注入', () {
    final defaults = LiveMessageStream(
      streamToken: 'token',
      roomId: 1,
      uid: 2,
      servers: const [],
    );
    expect(defaults.handshakeTimeout, const Duration(seconds: 8));

    final injected = LiveMessageStream(
      streamToken: 'token',
      roomId: 1,
      uid: 2,
      servers: const [],
      handshakeTimeout: const Duration(milliseconds: 120),
    );
    expect(injected.handshakeTimeout, const Duration(milliseconds: 120));
  });

  test('握手黑洞：init() 在 per-host 超时后返回并进入重连，不再永久挂起', () async {
    final first = _HandshakeBlackhole();
    await first.start();
    addTearDown(first.stop);
    final second = _HandshakeBlackhole();
    await second.start();
    addTearDown(second.stop);

    final stream = LiveMessageStream(
      streamToken: 'token',
      roomId: 1,
      uid: 2,
      servers: [first.url, second.url],
      handshakeTimeout: const Duration(milliseconds: 120),
    );
    addTearDown(stream.close);

    // 旧实现里 channel.ready 无 timeout ⇒ 这里会挂到 OS 的 TCP 重传耗尽
    await stream.init().timeout(const Duration(seconds: 3));

    // 第 1 个 host 超时后必须继续下一个，而不是整轮卡在第一个 host 上
    expect(first.accepted, 1);
    expect(second.accepted, 1);
    // 失败要记下具体 host（旧实现 catch (_) {} 什么都不留）
    expect(stream.lastDisconnectReason, contains('${first.port}'));
    expect(stream.lastDisconnectReason, contains('${second.port}'));
    // 握手窗口内就走既有的退避预算，不再「静默到天荒地老」
    expect(stream.reconnectAttempt, 1);

    // 1s 退避后真的再发起一轮连接（说明重连确实被排上了）
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    expect(first.accepted, 2, reason: '退避后必须重新连接，而不是永久停在握手窗口');
    expect(second.accepted, 2);
  });

  test('第 1 个 host 握手超时后连上第 2 个，code=-111 触发失效回调且不再用旧 token', () async {
    final blackhole = _HandshakeBlackhole();
    await blackhole.start();
    addTearDown(blackhole.stop);
    final server = _AuthReplyServer(-111);
    await server.start();
    addTearDown(server.stop);

    final codes = <int>[];
    final toasts = <String>[];
    final stream = LiveMessageStream(
      streamToken: 'old-token',
      roomId: 1,
      uid: 2,
      servers: [blackhole.url, server.url],
      handshakeTimeout: const Duration(milliseconds: 120),
      toast: toasts.add,
    )..onAuthFailed = codes.add;
    addTearDown(stream.close);

    await stream.init();
    await Future<void>.delayed(const Duration(milliseconds: 400));

    expect(server.connections, 1, reason: '第 1 个 host 超时后必须尝试第 2 个 host');
    // token 失效必须有回调（页面据此作废缓存凭证），而不只是一句 toast
    expect(codes, [-111]);
    // 文案只说事实：「是否重取」由页面决定并各自提示（P2-1），
    // 流层不再宣称「正在重新获取」而实际不重取。
    expect(toasts, ['弹幕连接认证失败']);

    // 旧 token 不得再拿去做连接尝试：认证失败不消耗重连预算
    await Future<void>.delayed(const Duration(milliseconds: 1300));
    expect(server.connections, 1, reason: 'token 失效后不应继续用旧 token 重连');
  });
}
