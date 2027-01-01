import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart' as pc;

/// 归档内容口令加密（PBKDF2-HMAC-SHA256 + AES-256-GCM）
abstract final class ArchiveCipher {
  static const int _version = 1;
  static const String _kdf = 'pbkdf2-sha256';
  static const int _saltLength = 16;
  static const int _nonceLength = 12;
  static const int _keyLength = 32;
  static const int _macBits = 128;
  static const int _iterations = 120000;
  static const int _minIterations = 100000;
  static const int _maxIterations = 10000000;

  /// 在独立 Isolate 中加密单条数据
  static Future<String> encrypt(String plaintext, String password) =>
      Isolate.run(() => _encryptSync(plaintext, password));

  /// 在独立 Isolate 中解密单条数据
  static Future<String> decrypt(String envelope, String password) =>
      Isolate.run(() => _decryptSync(envelope, password));

  /// 在独立 Isolate 中批量加密（共享一次 PBKDF2 派生，各条目使用独立随机 nonce）
  static Future<Map<K, String>> encryptBatch<K>(
    Map<K, String> plaintexts,
    String password,
  ) {
    if (plaintexts.isEmpty) return Future.value(const {});
    return Isolate.run(() => _encryptBatchSync(plaintexts, password));
  }

  /// 在独立 Isolate 中批量解密（按 salt 与迭代次数复用派生密钥）
  static Future<Map<K, String>> decryptBatch<K>(
    Map<K, String> envelopes,
    String password,
  ) {
    if (envelopes.isEmpty) return Future.value(const {});
    return Isolate.run(() => _decryptBatchSync(envelopes, password));
  }

  static String _encryptSync(String plaintext, String password) {
    final salt = _randomBytes(_saltLength);
    final key = _deriveKey(password, salt, _iterations);
    return _encryptWithKey(plaintext, key, base64Encode(salt));
  }

  static Map<K, String> _encryptBatchSync<K>(
    Map<K, String> plaintexts,
    String password,
  ) {
    final salt = _randomBytes(_saltLength);
    final saltB64 = base64Encode(salt);
    final derivedKey = _deriveKey(password, salt, _iterations);
    return {
      for (final entry in plaintexts.entries)
        entry.key: _encryptWithKey(entry.value, derivedKey, saltB64),
    };
  }

  static String _encryptWithKey(
    String plaintext,
    Uint8List key,
    String saltB64,
  ) {
    final nonce = _randomBytes(_nonceLength);
    final cipher = pc.GCMBlockCipher(pc.AESEngine())
      ..init(
        true,
        pc.AEADParameters(
          pc.KeyParameter(key),
          _macBits,
          nonce,
          Uint8List(0),
        ),
      );
    final encrypted = cipher.process(
      Uint8List.fromList(utf8.encode(plaintext)),
    );
    return jsonEncode({
      'v': _version,
      'kdf': _kdf,
      'iter': _iterations,
      'salt': saltB64,
      'nonce': base64Encode(nonce),
      'data': base64Encode(encrypted),
    });
  }

  static String _decryptSync(String envelope, String password) =>
      _decryptEnvelope(envelope, password, <String, Uint8List>{});

  static Map<K, String> _decryptBatchSync<K>(
    Map<K, String> envelopes,
    String password,
  ) {
    final keyCache = <String, Uint8List>{};
    return {
      for (final MapEntry(:key, :value) in envelopes.entries)
        key: _decryptEnvelope(value, password, keyCache),
    };
  }

  static String _decryptEnvelope(
    String envelope,
    String password,
    Map<String, Uint8List> keyCache,
  ) {
    final Object? parsed;
    try {
      parsed = jsonDecode(envelope);
    } catch (_) {
      throw const FormatException('加密数据格式不正确');
    }
    if (parsed is! Map) {
      throw const FormatException('加密数据格式不正确');
    }

    final iterations = parsed['iter'];
    final saltRaw = parsed['salt'];
    if (parsed['v'] != _version ||
        parsed['kdf'] != _kdf ||
        saltRaw is! String ||
        iterations is! int ||
        iterations < _minIterations ||
        iterations > _maxIterations) {
      throw const FormatException('不支持的加密格式');
    }

    final salt = _decodeBase64(saltRaw);
    final nonce = _decodeBase64(parsed['nonce']);
    final data = _decodeBase64(parsed['data']);
    if (salt.length != _saltLength ||
        nonce.length != _nonceLength ||
        data.length < _macBits ~/ 8) {
      throw const FormatException('不支持的加密格式');
    }

    try {
      final cacheKey = '$saltRaw:$iterations';
      final key = keyCache.putIfAbsent(
        cacheKey,
        () => _deriveKey(password, salt, iterations),
      );
      final cipher = pc.GCMBlockCipher(pc.AESEngine())
        ..init(
          false,
          pc.AEADParameters(
            pc.KeyParameter(key),
            _macBits,
            nonce,
            Uint8List(0),
          ),
        );
      final clear = cipher.process(data);
      return utf8.decode(clear);
    } catch (_) {
      throw const FormatException('密码错误或数据已损坏');
    }
  }

  static Uint8List _decodeBase64(Object? value) {
    if (value is! String) {
      throw const FormatException('加密数据格式不正确');
    }
    try {
      return base64Decode(value);
    } catch (_) {
      throw const FormatException('加密数据格式不正确');
    }
  }

  static Uint8List _randomBytes(int length) {
    final random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => random.nextInt(256)),
    );
  }

  static Uint8List _deriveKey(
    String password,
    Uint8List salt,
    int iterations,
  ) {
    final derivator = pc.PBKDF2KeyDerivator(
      pc.HMac(pc.SHA256Digest(), 64),
    )..init(pc.Pbkdf2Parameters(salt, iterations, _keyLength));
    return derivator.process(Uint8List.fromList(utf8.encode(password)));
  }
}
