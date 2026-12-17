import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/tcp/live.dart';
import 'package:flutter_test/flutter_test.dart';

/// 本地假弹幕服务：记录连接次数、按需立刻断开或回认证失败包
class _FakeDanmakuServer {
  _FakeDanmakuServer({this.handshakeDelay, this.authFailCode});

  /// 延迟完成 WS 握手，用来制造“close() 时连接还在 in-flight”的时机
  final Duration? handshakeDelay;

  /// 非 null 时在收到认证包后回一个 `op=8, code=<该值>` 的失败包
  final int? authFailCode;

  late final HttpServer _server;
  final List<WebSocket> sockets = [];
  final Completer<void> _firstConnection = Completer();

  int connectionCount = 0;

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((request) async {
      connectionCount++;
      if (handshakeDelay case final delay?) {
        await Future<void>.delayed(delay);
      }
      final socket = await WebSocketTransformer.upgrade(request);
      sockets.add(socket);
      if (!_firstConnection.isCompleted) _firstConnection.complete();
      // 必须监听：dart:io 的 WebSocket 只有被监听时才会处理对端发来的 close 帧
      socket.listen((_) {
        if (authFailCode case final code?) socket.add(_authReply(code));
      });
    });
  }

  Future<void> get firstConnection => _firstConnection.future;

  String get url => 'ws://127.0.0.1:${_server.port}/sub';

  static Uint8List _authReply(int code) {
    final body = utf8.encode(jsonEncode({'code': code, 'message': 'token' }));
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

LiveMessageStream _stream(
  _FakeDanmakuServer server, {
  void Function(String)? toast,
}) => LiveMessageStream(
  streamToken: 'token',
  roomId: 1,
  uid: 2,
  servers: [server.url],
  toast: toast ?? (_) {},
);

void main() {
  test('close() 后不再发起连接', () async {
    // 握手被延后，close() 发生在“连接已发起、尚未 ready”的窗口内
    final server = _FakeDanmakuServer(
      handshakeDelay: const Duration(milliseconds: 300),
    );
    await server.start();
    addTearDown(server.stop);

    final stream = _stream(server);
    final initFuture = stream.init();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    stream.close();
    await initFuture;
    await Future<void>.delayed(const Duration(milliseconds: 300));

    // close() 之后才 ready 的连接必须被立刻关掉，不能继续订阅/发心跳
    expect(server.connectionCount, 1);
    expect(server.sockets.single.readyState, WebSocket.closed);
  });

  test('认证失败（op=8 且 code≠0）立即停止并提示，不进入静默重连', () async {
    final toasts = <String>[];
    final server = _FakeDanmakuServer(authFailCode: -101);
    await server.start();
    addTearDown(server.stop);

    final stream = _stream(server, toast: toasts.add);
    await stream.init();
    await server.firstConnection;
    await Future<void>.delayed(const Duration(milliseconds: 300));

    // 立刻告知用户，而不是等 watchdog（75s）× 5 次 ≈ 6 分钟后才提示
    expect(toasts, hasLength(1));
    expect(toasts.single, contains('认证失败'));
    // 认证失败后连接被关掉（旧行为会继续挂着一个无用的连接）
    expect(server.sockets.single.readyState, WebSocket.closed);

    // 且不消耗重连配额：不应出现第二次连接
    await Future<void>.delayed(const Duration(milliseconds: 1300));
    expect(server.connectionCount, 1);
  });

  test('全部 token 类 code（-101/-111/-400）都快速停连', () async {
    for (final code in const [-101, -111, -400]) {
      final toasts = <String>[];
      final server = _FakeDanmakuServer(authFailCode: code);
      await server.start();
      addTearDown(server.stop);
      final stream = _stream(server, toast: toasts.add);
      await stream.init();
      await server.firstConnection;
      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(toasts, hasLength(1), reason: 'code=$code');
      expect(toasts.single, contains('认证失败'), reason: 'code=$code');
      expect(server.sockets.single.readyState, WebSocket.closed);
      await Future<void>.delayed(const Duration(milliseconds: 1300));
      expect(server.connectionCount, 1, reason: 'code=$code');

      stream.close();
    }
  });

  test('非 token 类 op=8 失败码走重连预算，不永久停连', () async {
    final toasts = <String>[];
    // 风控/限流类 code：服务端可能下一条就放行，重连有意义
    final server = _FakeDanmakuServer(authFailCode: 60004);
    await server.start();
    addTearDown(server.stop);

    final stream = LiveMessageStream(
      streamToken: 'token',
      roomId: 1,
      uid: 2,
      servers: [server.url],
      maxReconnectAttempts: 2,
      toast: toasts.add,
    );
    await stream.init();
    await server.firstConnection;
    // 第一次重连退避 1s
    await Future<void>.delayed(const Duration(milliseconds: 1500));

    expect(
      server.connectionCount,
      greaterThanOrEqualTo(2),
      reason: '非 token 类失败码必须靠重连预算重试，而不是一次就永久停',
    );
    // 也不该看到 token 失效那句「请重新进入直播间」
    expect(toasts.where((t) => t.contains('认证失败')), isEmpty);

    stream.close();
  });
}
