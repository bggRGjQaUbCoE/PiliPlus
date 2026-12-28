import 'dart:typed_data';

import 'package:PiliPlus/tcp/live.dart';
import 'package:flutter_test/flutter_test.dart';

/// 按调用方指定值造帧头（用来构造长度/字段非法的帧）。
Uint8List headerBytes({
  int totalSize = 0x10,
  int headerSize = 0x10,
  int protocolVer = 1,
  int operationCode = 5,
  int seq = 1,
  int length = 0x10,
}) {
  final bytes = ByteData(length);
  if (length >= 16) {
    bytes
      ..setUint32(0, totalSize, Endian.big)
      ..setUint16(4, headerSize, Endian.big)
      ..setUint16(6, protocolVer, Endian.big)
      ..setUint32(8, operationCode, Endian.big)
      ..setUint32(12, seq, Endian.big);
  }
  return bytes.buffer.asUint8List();
}

void main() {
  group('PackageHeaderRes.fromBytesData 边界守卫', () {
    test('16 字节完整帧头正常解析', () {
      final parsed = PackageHeaderRes.fromBytesData(
        headerBytes(totalSize: 0x20, headerSize: 0x10, operationCode: 5),
      );
      expect(parsed, isNotNull);
      expect(parsed!.totalSize, 0x20);
      expect(parsed.headerSize, 0x10);
      expect(parsed.operationCode, 5);
      expect(parsed.seq, 1);
    });

    test('少于 16 字节（原先 10–15 字节会 RangeError）返回 null 且不抛', () {
      for (var len = 0; len < 16; len++) {
        expect(
          () => PackageHeaderRes.fromBytesData(
            Uint8List.fromList(List<int>.filled(len, 0)),
          ),
          returnsNormally,
          reason: 'len=$len 不应抛异常',
        );
        expect(
          PackageHeaderRes.fromBytesData(Uint8List(len)),
          isNull,
          reason: 'len=$len 应被拒绝',
        );
      }
    });

    test('headerSize < 16 返回 null', () {
      expect(
        PackageHeaderRes.fromBytesData(headerBytes(headerSize: 15)),
        isNull,
      );
    });

    test('headerSize 超出实际字节数返回 null', () {
      expect(
        PackageHeaderRes.fromBytesData(
          headerBytes(headerSize: 0x20, length: 0x18),
        ),
        isNull,
      );
    });

    test('totalSize < headerSize 返回 null', () {
      expect(
        PackageHeaderRes.fromBytesData(
          headerBytes(totalSize: 0x0c, headerSize: 0x10),
        ),
        isNull,
      );
    });

    test('LiveMessageStream.onData 收到 10–15 字节坏帧不抛异常', () {
      final stream = LiveMessageStream(
        streamToken: 'token',
        roomId: 1,
        uid: 2,
        servers: const [],
      );
      for (var len = 10; len < 16; len++) {
        expect(
          () => stream.onData(Uint8List(len)),
          returnsNormally,
          reason: 'onData len=$len',
        );
      }
      stream.close();
    });
  });
}
