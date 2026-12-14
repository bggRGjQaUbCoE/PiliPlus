import 'dart:convert';

import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/common/widgets/pair.dart';
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:webdav_client/webdav_client.dart' as webdav;

typedef _WebDavConfig = ({
  String uri,
  String username,
  String password,
  String directory,
});

class WebDav {
  _WebDavConfig? _clientConfig;
  webdav.Client? _client;
  _WebDavConfig? _autoSyncConfig;
  Future<void> _pendingAutoBackup = Future.value();

  WebDav._internal();
  static final WebDav _instance = WebDav._internal();
  factory WebDav() => _instance;

  _WebDavConfig _getConfig() {
    String directory = Pref.webdavDirectory;
    if (!directory.endsWith('/')) {
      directory += '/';
    }
    return (
      uri: Pref.webdavUri,
      username: Pref.webdavUsername,
      password: Pref.webdavPassword,
      directory: '$directory${Constants.appName}',
    );
  }

  Future<webdav.Client> _connect(
    _WebDavConfig config, {
    bool force = false,
  }) async {
    final cachedClient = _client;
    if (!force && cachedClient != null && _clientConfig == config) {
      return cachedClient;
    }

    final client =
        webdav.newClient(
            config.uri,
            user: config.username,
            password: config.password,
          )
          ..setHeaders({'accept-charset': 'utf-8'})
          ..setConnectTimeout(12000)
          ..setReceiveTimeout(12000)
          ..setSendTimeout(12000);

    await client.mkdirAll(config.directory);
    _clientConfig = config;
    _client = client;
    return client;
  }

  Future<Pair<bool, String?>> init() async {
    try {
      await _connect(_getConfig(), force: true);

      return Pair(first: true, second: null);
    } catch (e) {
      return Pair(first: false, second: e.toString());
    }
  }

  String _getFileName() {
    return 'piliplus_settings_${DeviceUtils.platformName}.json';
  }

  Future<String?> initAutoSync() async {
    _autoSyncConfig = null;
    if (!Pref.webdavAutoSync) return null;
    final config = _getConfig();
    try {
      final client = await _connect(config);
      final path = '${config.directory}/${_getFileName()}';
      try {
        final data = await client.read(path);
        final map = jsonDecode(utf8.decode(data)) as Map<String, dynamic>;
        final settings = Map<String, dynamic>.from(map[GStorage.setting.name]);
        final video = Map<String, dynamic>.from(map[GStorage.video.name]);
        for (final key in _localWebDavKeys) {
          if (GStorage.setting.containsKey(key)) {
            settings[key] = GStorage.setting.get(key);
          } else {
            settings.remove(key);
          }
        }
        await GStorage.importAllJsonSettings({
          GStorage.setting.name: settings,
          GStorage.video.name: video,
        });
      } on DioException catch (e) {
        if (e.response?.statusCode != 404 || e.requestOptions.method != 'GET') {
          rethrow;
        }
      }
      _autoSyncConfig = config;
      return null;
    } catch (e, stack) {
      debugPrint('WebDAV 自动拉取失败: $e\n$stack');
      return 'WebDAV 自动拉取失败，已暂停自动推送: $e';
    }
  }

  static const _localWebDavKeys = [
    SettingBoxKey.webdavUri,
    SettingBoxKey.webdavUsername,
    SettingBoxKey.webdavPassword,
    SettingBoxKey.webdavDirectory,
    SettingBoxKey.webdavAutoSync,
  ];

  void disableAutoSync() {
    _autoSyncConfig = null;
  }

  Future<void> autoBackup() {
    _pendingAutoBackup = _pendingAutoBackup.then((_) async {
      try {
        final config = _autoSyncConfig;
        if (!Pref.webdavAutoSync || config == null || config != _getConfig()) {
          return;
        }
        final data = GStorage.exportAllSettings();
        final client = await _connect(config);
        await client.write(
          '${config.directory}/${_getFileName()}',
          utf8.encode(data),
        );
      } catch (e, stack) {
        debugPrint('WebDAV 自动推送失败: $e\n$stack');
        SmartDialog.showToast('WebDAV 自动推送失败: $e');
      }
    });
    return _pendingAutoBackup;
  }

  Future<void> backup() async {
    // Keep the payload bound to the same settings snapshot as the connection.
    final config = _getConfig();
    final data = GStorage.exportAllSettings();
    final webdav.Client client;
    try {
      client = await _connect(config);
    } catch (e) {
      SmartDialog.showToast('备份失败，请检查配置: $e');
      return;
    }
    try {
      final path = '${config.directory}/${_getFileName()}';
      try {
        await client.remove(path);
      } catch (_) {}
      await client.write(path, utf8.encode(data));
      SmartDialog.showToast('备份成功');
    } catch (e) {
      SmartDialog.showToast('备份失败: $e');
    }
  }

  Future<void> restore() async {
    final config = _getConfig();
    final webdav.Client client;
    try {
      client = await _connect(config);
    } catch (e) {
      SmartDialog.showToast('恢复失败，请检查配置: $e');
      return;
    }
    try {
      final path = '${config.directory}/${_getFileName()}';
      final data = await client.read(path);
      await GStorage.importAllSettings(utf8.decode(data));
      SmartDialog.showToast('恢复成功');
    } catch (e) {
      SmartDialog.showToast('恢复失败: $e');
    }
  }
}
