import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:PiliPlus/build_config.dart';
import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show ReplyInfo;
import 'package:PiliPlus/pages/my_reply/view.dart';
import 'package:PiliPlus/pages/search/controller.dart';
import 'package:PiliPlus/utils/archive_cipher.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/font_utils.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/parse_int.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:get/get.dart';

/// 归档导入/导出过程中的用户可读异常
class ArchiveException implements Exception {
  const ArchiveException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 归档格式主版本过高，携带结构化元信息供阻断页展示
final class IncompatibleArchiveException extends ArchiveException {
  const IncompatibleArchiveException({
    required this.formatVersion,
    required this.details,
  }) : super('数据包格式过新（$formatVersion），请升级应用后再导入');

  final String formatVersion;
  final List<ArchiveWarning> details;
}

/// 可导入/导出的数据模块
enum ArchiveModule {
  setting('设置', 'setting.json', 'setting.enc'),
  account('登录凭证', 'account.json', 'account.enc'),
  blacklist('黑名单', 'blacklist.json', 'blacklist.enc'),
  search('搜索记录', 'search.json', 'search.enc'),
  reply('评论', 'reply.json', 'reply.enc'),
  font('自定义字体', FontUtils.kFontName, null);

  const ArchiveModule(this.label, this.fileName, this.encryptedFileName);

  final String label;
  final String fileName;
  final String? encryptedFileName;

  bool get encryptable => encryptedFileName != null;
}

/// 分模块进度：当前处理的模块、已完成数、总数
typedef ArchiveProgress = void Function(
  ArchiveModule module,
  int done,
  int total,
);

/// 归档兼容性警告
sealed class ArchiveWarning {
  const ArchiveWarning();
}

final class FormatVersionWarning extends ArchiveWarning {
  const FormatVersionWarning(this.version);

  final String version;
}

final class SourceAppWarning extends ArchiveWarning {
  const SourceAppWarning(this.sourceApp);

  final String sourceApp;
}

final class AppVersionWarning extends ArchiveWarning {
  const AppVersionWarning({
    required this.versionName,
    required this.versionCode,
  });

  final String? versionName;
  final int versionCode;
}

/// 已解析的数据包句柄，避免在检查、验密、导入之间重复解压与解密
final class ParsedArchive {
  ParsedArchive._(
    this._archive,
    this._meta, {
    required this.available,
    required this.warnings,
    required this.encryptedModules,
  });

  final Archive _archive;
  final Map<String, dynamic> _meta;
  final Set<ArchiveModule> available;
  final List<ArchiveWarning> warnings;
  final Set<ArchiveModule> encryptedModules;

  final Map<ArchiveModule, Object> _decrypted = {};
  bool _closed = false;

  ArchiveFile? _findEncryptedFile(ArchiveModule module) {
    final encName = module.encryptedFileName;
    return encName == null ? null : _archive.find(encName);
  }

  ArchiveFile? _findModuleFile(ArchiveModule module) {
    if (encryptedModules.contains(module)) {
      return _findEncryptedFile(module);
    }
    return _archive.find(module.fileName);
  }

  /// 校验并缓存选中加密模块的解密结果
  Future<void> unlockModules(
    Set<ArchiveModule> modules,
    String password,
  ) async {
    final targets = <ArchiveModule>[
      for (final module in ArchiveModule.values)
        if (modules.contains(module) &&
            encryptedModules.contains(module) &&
            !_decrypted.containsKey(module))
          module,
    ];
    if (targets.isEmpty) return;
    if (password.isEmpty) {
      throw const ArchiveException('请输入解密密码');
    }

    final envelopes = <ArchiveModule, String>{};
    var totalBytes = 0;
    for (final module in targets) {
      final file = _findEncryptedFile(module);
      if (file == null) {
        throw ArchiveException('压缩包内缺少${module.label}');
      }
      totalBytes += file.size;
      if (totalBytes > ConfigArchive._maxTotalBytes) {
        throw const ArchiveException('数据包过大');
      }
      try {
        envelopes[module] = utf8.decode(file.content);
      } catch (_) {
        throw ArchiveException('${module.label}已损坏');
      }
    }

    final Map<ArchiveModule, String> plaintexts;
    try {
      plaintexts = await ArchiveCipher.decryptBatch(envelopes, password);
    } on FormatException catch (e) {
      throw ArchiveException(e.message);
    }

    for (final entry in plaintexts.entries) {
      final module = entry.key;
      final Object? decoded;
      try {
        decoded = jsonDecode(entry.value);
      } catch (_) {
        throw ArchiveException('${module.label}格式不正确');
      }
      final valid = switch (module) {
        ArchiveModule.setting ||
        ArchiveModule.account => decoded is Map<String, dynamic>,
        ArchiveModule.blacklist ||
        ArchiveModule.search ||
        ArchiveModule.reply => decoded is List<dynamic>,
        ArchiveModule.font => false,
      };
      if (!valid || decoded == null) {
        throw ArchiveException('${module.label}格式不正确');
      }
      _decrypted[module] = decoded;
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    for (final file in _archive.files) {
      file.closeSync();
    }
    _decrypted.clear();
  }
}

abstract final class ConfigArchive {
  static const String metaFileName = 'meta.json';

  static const String _type = 'data_archive';

  /// 归档格式版本（2.0：支持按模块加密 JSON 数据与 fontFamily 元数据）
  static const int _majorVersion = 0x0002;
  static const int _minorVersion = 0x0000;

  static String get formatVersionString => const VersionCode.fromMajorMinor(
    _majorVersion,
    _minorVersion,
  ).toVersionString();

  /// 搜索历史的存储 key
  static const String _searchCacheKey = 'cacheList';

  /// 解压后总大小上限
  static const int _maxTotalBytes = 64 * 1024 * 1024;

  /// 当前可导出的模块
  static Set<ArchiveModule> exportableModules() => {
    ArchiveModule.setting,
    ArchiveModule.account,
    ArchiveModule.blacklist,
    ArchiveModule.search,
    if (GStorage.reply != null) ArchiveModule.reply,
    if (FontUtils.fontFile.existsSync()) ArchiveModule.font,
  };

  static Future<void> export(
    OutputStream stream, {
    Set<ArchiveModule>? selected,
    Set<ArchiveModule>? encrypted,
    ArchiveProgress? onProgress,
    String? password,
  }) async {
    final available = exportableModules();
    final planned = <ArchiveModule>[
      for (final module in ArchiveModule.values)
        if ((selected ?? available).contains(module) &&
            available.contains(module))
          module,
    ];
    if (planned.isEmpty) {
      throw const ArchiveException('未选择任何可导出的数据');
    }

    if (encrypted != null && encrypted.any((m) => !m.encryptable)) {
      throw const ArchiveException('自定义字体不支持加密');
    }

    final encSet = encrypted == null
        ? const <ArchiveModule>{}
        : encrypted.intersection(planned.toSet());
    if (encSet.isNotEmpty && (password == null || password.isEmpty)) {
      throw const ArchiveException('请输入加密密码');
    }

    final plainJsonToEncrypt = <ArchiveModule, String>{};
    for (final module in planned) {
      if (!encSet.contains(module)) continue;
      final raw = _serializeModule(module);
      if (raw != null) {
        plainJsonToEncrypt[module] = raw;
      }
    }

    final encryptedPayloads = plainJsonToEncrypt.isEmpty
        ? const <ArchiveModule, String>{}
        : await ArchiveCipher.encryptBatch(plainJsonToEncrypt, password!);

    final zip = ZipEncoder()..startEncode(stream);
    final files = <String>[];
    final writtenEncrypted = <ArchiveModule>[];
    String? exportedFontFamily;
    final total = planned.length;
    var done = 0;

    for (final module in planned) {
      onProgress?.call(module, done, total);
      await Future<void>.delayed(Duration.zero);

      if (module == ArchiveModule.font) {
        final family = GStorage.setting.get(SettingBoxKey.appFont);
        if (family is String && family.contains('/')) {
          exportedFontFamily = family;
        }
        zip.add(
          ArchiveFile.stream(
            module.fileName,
            InputFileStream(FontUtils.fontFile.path),
          ),
        );
        files.add(module.fileName);
      } else if (encryptedPayloads.containsKey(module)) {
        final encFileName = module.encryptedFileName!;
        zip.add(ArchiveFile.string(encFileName, encryptedPayloads[module]!));
        files.add(encFileName);
        writtenEncrypted.add(module);
      } else if (!encSet.contains(module)) {
        final raw = _serializeModule(module);
        if (raw != null) {
          zip.add(ArchiveFile.string(module.fileName, raw));
          files.add(module.fileName);
        }
      }

      done++;
      onProgress?.call(module, done, total);
    }

    zip
      ..add(
        ArchiveFile.string(
          metaFileName,
          _buildMeta(
            files,
            encryptedModules: writtenEncrypted,
            fontFamily: exportedFontFamily,
          ),
        ),
      )
      ..endEncode();
  }

  static String? _serializeModule(ArchiveModule module) => switch (module) {
    ArchiveModule.setting => GStorage.exportAllSettings(),
    ArchiveModule.account => _exportAccount(),
    ArchiveModule.blacklist => _exportBlacklist(),
    ArchiveModule.search => _exportSearch(),
    ArchiveModule.reply => _exportReply(),
    ArchiveModule.font => null,
  };

  /// 解析数据包并返回句柄，不写库
  static ParsedArchive inspect(Uint8List bytes) {
    if (bytes.length > _maxTotalBytes) {
      throw const ArchiveException('数据包过大');
    }
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const ArchiveException('无法解析压缩包，文件可能已损坏');
    }

    try {
      final meta = _readMeta(archive);
      final available = <ArchiveModule>{};
      final encryptedModules = <ArchiveModule>{};

      for (final file in archive.files) {
        if (file.name == metaFileName) continue;
        final encModule = _encryptedModuleOf(file.name);
        if (encModule != null) {
          available.add(encModule);
          encryptedModules.add(encModule);
          continue;
        }
        final module = _moduleOf(file.name);
        if (module != null) available.add(module);
      }

      if (available.isEmpty) {
        throw const ArchiveException('数据包内没有可导入的数据');
      }

      return ParsedArchive._(
        archive,
        meta,
        available: available,
        warnings: _warningsOf(meta),
        encryptedModules: encryptedModules,
      );
    } catch (_) {
      for (final file in archive.files) {
        file.closeSync();
      }
      rethrow;
    }
  }

  /// 基于已解析的数据包执行导入；若选中加密模块需先解锁或传入密码
  static Future<String> import(
    ParsedArchive parsed, {
    Set<ArchiveModule>? selected,
    ArchiveProgress? onProgress,
    String? password,
  }) async {
    final sel = (selected ?? parsed.available).intersection(parsed.available);
    if (sel.isEmpty) {
      throw const ArchiveException('未选择任何可导入的数据');
    }

    // 保证 setting 在 font 之前执行，确保 appFont 键优先就位
    final planned = <ArchiveModule>[
      for (final module in ArchiveModule.values)
        if (sel.contains(module)) module,
    ];

    // 循环前预检所有选中模块（含加密文件）的总大小，超限直接失败
    var totalBytes = 0;
    for (final module in planned) {
      final file = parsed._findModuleFile(module);
      if (file == null) continue;
      totalBytes += file.size;
      if (totalBytes > _maxTotalBytes) {
        throw const ArchiveException('数据包过大');
      }
    }

    final needUnlock = <ArchiveModule>{
      for (final module in planned)
        if (parsed.encryptedModules.contains(module) &&
            !parsed._decrypted.containsKey(module))
          module,
    };
    if (needUnlock.isNotEmpty) {
      if (password == null || password.isEmpty) {
        throw const ArchiveException('缺少解密密码');
      }
      await parsed.unlockModules(needUnlock, password);
    }

    final total = planned.length;
    var done = 0;
    final sb = StringBuffer();

    for (final module in planned) {
      onProgress?.call(module, done, total);
      await Future<void>.delayed(Duration.zero);

      try {
        switch (module) {
          case ArchiveModule.setting:
            final data = _moduleData<Map<String, dynamic>>(parsed, module);
            if (data != null) await _importSettings(data);

          case ArchiveModule.account:
            final data = _moduleData<Map<String, dynamic>>(parsed, module);
            if (data != null) await Accounts.importJsonAccount(data);

          case ArchiveModule.blacklist:
            final list = _moduleData<List<dynamic>>(parsed, module);
            if (list != null) _importBlacklist(list);

          case ArchiveModule.reply:
            final list = _moduleData<List<dynamic>>(parsed, module);
            if (list != null) _importReply(list);

          case ArchiveModule.search:
            final list = _moduleData<List<dynamic>>(parsed, module);
            if (list != null) _importSearch(list);

          case ArchiveModule.font:
            await _importFont(parsed);
        }
      } on ArchiveException catch (e) {
        sb.writeln('${module.label}：${e.message}');
      } catch (e) {
        debugPrint('import ${module.name} failed: ${e.runtimeType}');
        sb.writeln('${module.label}：数据导入失败');
      }

      done++;
      onProgress?.call(module, done, total);
    }

    return sb.toString().trimRight();
  }

  static T? _moduleData<T>(ParsedArchive parsed, ArchiveModule module) {
    if (parsed.encryptedModules.contains(module)) {
      final cached = parsed._decrypted[module];
      if (cached == null) return null;
      if (cached is! T) {
        throw const ArchiveException('数据格式不正确');
      }
      return cached as T;
    }
    return _readJson<T>(parsed._archive, module.fileName);
  }

  static T? _readJson<T>(Archive archive, String fileName) {
    final file = archive.find(fileName);
    if (file == null) return null;
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(file.content));
    } catch (_) {
      throw const ArchiveException('数据格式不正确');
    }
    if (decoded is! T) {
      throw const ArchiveException('数据格式不正确');
    }
    return decoded;
  }

  static Future<void> _importFont(ParsedArchive parsed) async {
    final file = parsed._archive.find(ArchiveModule.font.fileName);
    if (file == null) return;

    String? family;
    final settingFont = GStorage.setting.get(SettingBoxKey.appFont);
    if (settingFont is String && settingFont.contains('/')) {
      family = settingFont;
    } else {
      final metaFont = parsed._meta['fontFamily'];
      if (metaFont is String && metaFont.contains('/')) {
        family = metaFont;
        await GStorage.setting.put(SettingBoxKey.appFont, family);
      }
    }

    if (family == null) {
      throw const ArchiveException('无法获取字体名');
    }

    final bytes = file.content;
    await ui.loadFontFromList(bytes, fontFamily: family);
    await FontUtils.fontFile.writeAsBytes(bytes);
    FontUtils.appFont = (fontFamily: family, isCustom: true);
  }

  static Map<String, dynamic> _readMeta(Archive archive) {
    final metaFile = archive.find(metaFileName);
    if (metaFile == null) {
      throw const ArchiveException('不是有效的数据包（缺少 $metaFileName）');
    }
    if (metaFile.size > _maxTotalBytes) {
      throw const ArchiveException('数据包过大');
    }

    final Object? meta;
    try {
      meta = jsonDecode(utf8.decode(metaFile.content));
    } catch (_) {
      throw const ArchiveException('不是有效的数据包（元数据损坏）');
    }
    if (meta is! Map<String, dynamic> || meta['type'] != _type) {
      throw const ArchiveException('不是有效的数据包');
    }

    final format = _parseFormat(meta['formatVersion']);
    if (format == null) {
      throw const ArchiveException('不是有效的数据包（缺少合法的 formatVersion）');
    }
    if (format.major > _majorVersion) {
      throw IncompatibleArchiveException(
        formatVersion: format.toVersionString(),
        details: _warningsOf(meta),
      );
    }
    return meta;
  }

  static ArchiveModule? _moduleOf(String name) {
    for (final module in ArchiveModule.values) {
      if (module.fileName == name) return module;
    }
    return null;
  }

  static ArchiveModule? _encryptedModuleOf(String name) {
    for (final module in ArchiveModule.values) {
      if (module.encryptedFileName == name) return module;
    }
    return null;
  }

  /// 生成兼容性警告列表
  static List<ArchiveWarning> _warningsOf(Map<String, dynamic> meta) {
    final warnings = <ArchiveWarning>[];

    final format = _parseFormat(meta['formatVersion']);
    if (format != null &&
        (format.major > _majorVersion ||
            (format.major == _majorVersion && format.minor > _minorVersion))) {
      warnings.add(FormatVersionWarning(format.toVersionString()));
    }

    final sourceApp = meta['appName'];
    if (sourceApp is String &&
        sourceApp.isNotEmpty &&
        sourceApp != Constants.appName) {
      warnings.add(SourceAppWarning(sourceApp));
    }

    final packageCode = safeToInt(meta['versionCode']);
    if (packageCode != null && packageCode > BuildConfig.versionCode) {
      final versionName = meta['versionName'];
      warnings.add(
        AppVersionWarning(
          versionName: versionName is String && versionName.isNotEmpty
              ? versionName
              : null,
          versionCode: packageCode,
        ),
      );
    }

    return warnings;
  }

  /// 解析 [主, 次] 格式版本
  static VersionCode? _parseFormat(Object? value) =>
      value is int ? VersionCode(value) : null;

  static String _exportAccount() => jsonEncode(Accounts.account.toMap());

  static String _exportBlacklist() => jsonEncode(Pref.blackMids.toList());

  static String? _exportReply() {
    final box = GStorage.reply;
    if (box == null) return null;
    return jsonEncode(
      box.values.map((e) => ReplyInfo.fromBuffer(e).toProto3Json()).toList(),
    );
  }

  static String _exportSearch() {
    final list = GStorage.historyWord.get(_searchCacheKey);
    return jsonEncode(list ?? const <String>[]);
  }

  static String _buildMeta(
    List<String> files, {
    required List<ArchiveModule> encryptedModules,
    String? fontFamily,
  }) => jsonEncode({
    'type': _type,
    'formatVersion': const VersionCode.fromMajorMinor(
      _majorVersion,
      _minorVersion,
    ),
    'appName': Constants.appName,
    'versionCode': BuildConfig.versionCode,
    'versionName': BuildConfig.versionName,
    'commitHash': BuildConfig.commitHash,
    'buildTime': BuildConfig.buildTime,
    'platform': DeviceUtils.platformName,
    'exportTime': DateTime.now().toIso8601String(),
    'files': files,
    'encryptedModules': [for (final m in encryptedModules) m.name],
    'fontFamily': ?fontFamily,
  });

  static Future<void> _importSettings(Map<String, dynamic> data) async {
    // 先校验结构，避免清空后失败
    if (data[GStorage.setting.name] is! Map ||
        data[GStorage.video.name] is! Map) {
      throw const ArchiveException('设置数据格式不正确');
    }
    await GStorage.importAllJsonSettings(data);
  }

  static void _importBlacklist(List<dynamic> list) {
    // 就地覆盖，保持已有引用
    final set = GlobalData().blackMids
      ..clear()
      ..addAll(Set<int>.from(list));
    Pref.blackMids = set;
  }

  static void _importReply(List<dynamic> list) {
    final box = GStorage.reply;
    if (box == null) return;
    box.putAll(MyReply.json2ReplyProto(list));
  }

  static void _importSearch(List<dynamic> list) {
    final history = List<String>.from(list);
    GStorage.historyWord.put(_searchCacheKey, history);
    // 同步刷新内存单例
    if (Get.isRegistered<BaseSearchController>()) {
      Get.find<BaseSearchController>().historyList.assignAll(history);
    }
  }
}

extension type VersionCode(int _version) {
  int get major => _version >>> 16;
  int get minor => _version & 0xFFFF;

  const VersionCode.fromMajorMinor(int major, int minor)
    : _version = (major << 16) | minor;

  String toVersionString() => '$major.$minor';
}
