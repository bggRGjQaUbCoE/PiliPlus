import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:PiliPlus/pages/webdav/webdav.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory directory;
  late HttpServer server;
  int getStatus = 200;
  int optionsStatus = 200;
  String remoteData = '';
  final uploads = <String>[];
  Completer<void>? firstPutStarted;
  Completer<void>? releaseFirstPut;

  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('webdav_auto_sync_test');
    Hive.init(directory.path);
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      switch (request.method) {
        case 'OPTIONS':
          request.response.statusCode = optionsStatus;
        case 'MKCOL':
          request.response.statusCode = 405;
        case 'GET':
          request.response.statusCode = getStatus;
          if (getStatus == 200) request.response.write(remoteData);
        case 'PUT':
          uploads.add(await utf8.decoder.bind(request).join());
          if (uploads.length == 1 && releaseFirstPut != null) {
            firstPutStarted!.complete();
            await releaseFirstPut!.future;
          }
          request.response.statusCode = 201;
        default:
          request.response.statusCode = 405;
      }
      await request.response.close();
    });
  });

  setUp(() async {
    await GStorage.setting.clear();
    await GStorage.video.clear();
    await GStorage.setting.putAll({
      SettingBoxKey.webdavUri: 'http://127.0.0.1:${server.port}',
      SettingBoxKey.webdavUsername: 'local-user',
      SettingBoxKey.webdavPassword: 'local-password',
      SettingBoxKey.webdavDirectory: '/',
      SettingBoxKey.webdavAutoSync: true,
      'localSetting': 1,
    });
    getStatus = 200;
    optionsStatus = 200;
    remoteData = jsonEncode({
      'setting': {
        'remoteSetting': 2,
        SettingBoxKey.webdavUri: 'http://other-server',
        SettingBoxKey.webdavAutoSync: false,
      },
      'video': {'quality': 3},
    });
    uploads.clear();
    firstPutStarted = null;
    releaseFirstPut = null;
  });

  tearDownAll(() async {
    await server.close(force: true);
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test(
    'restores settings while retaining local WebDAV configuration',
    () async {
      expect(await WebDav().initAutoSync(), isNull);
      expect(GStorage.setting.get('remoteSetting'), 2);
      expect(GStorage.setting.containsKey('localSetting'), isFalse);
      expect(GStorage.video.get('quality'), 3);
      expect(
        GStorage.setting.get(SettingBoxKey.webdavUri),
        'http://127.0.0.1:${server.port}',
      );
      expect(GStorage.setting.get(SettingBoxKey.webdavUsername), 'local-user');
      expect(
        GStorage.setting.get(SettingBoxKey.webdavPassword),
        'local-password',
      );
      expect(GStorage.setting.get(SettingBoxKey.webdavAutoSync), isTrue);

      await GStorage.setting.put('changed', 4);
      await WebDav().autoBackup();
      expect(uploads, hasLength(1));
      expect(jsonDecode(uploads.single)['setting']['changed'], 4);
    },
  );

  test('missing backup allows creating one on exit', () async {
    getStatus = 404;
    expect(await WebDav().initAutoSync(), isNull);
    expect(GStorage.setting.get('localSetting'), 1);
    await WebDav().autoBackup();
    expect(uploads, hasLength(1));
  });

  test('failed or malformed restore never overwrites the backup', () async {
    getStatus = 500;
    expect(await WebDav().initAutoSync(), isNotNull);
    await WebDav().autoBackup();
    expect(uploads, isEmpty);

    getStatus = 200;
    remoteData = '{"setting": {}}';
    expect(await WebDav().initAutoSync(), isNotNull);
    await WebDav().autoBackup();
    expect(uploads, isEmpty);
    expect(GStorage.setting.get('localSetting'), 1);
  });

  test('disabling or changing the configuration prevents uploading', () async {
    expect(await WebDav().initAutoSync(), isNull);
    await GStorage.setting.put(SettingBoxKey.webdavAutoSync, false);
    await WebDav().autoBackup();
    await GStorage.setting.put(SettingBoxKey.webdavAutoSync, true);
    await GStorage.setting.put(SettingBoxKey.webdavDirectory, '/other');
    await WebDav().autoBackup();
    expect(uploads, isEmpty);
  });

  test('turning synchronization off invalidates the current session', () async {
    expect(await WebDav().initAutoSync(), isNull);
    WebDav().disableAutoSync();
    await WebDav().autoBackup();
    expect(uploads, isEmpty);
  });

  test('a failed OPTIONS request is not treated as a missing backup', () async {
    optionsStatus = 404;
    expect(await WebDav().initAutoSync(), isNotNull);
    await WebDav().autoBackup();
    expect(uploads, isEmpty);
  });

  test('overlapping uploads run in order with the latest settings last', () async {
    expect(await WebDav().initAutoSync(), isNull);
    firstPutStarted = Completer<void>();
    releaseFirstPut = Completer<void>();
    await GStorage.setting.put('revision', 1);
    final first = WebDav().autoBackup();
    await firstPutStarted!.future;

    await GStorage.setting.put('revision', 2);
    final second = WebDav().autoBackup();
    releaseFirstPut!.complete();
    await Future.wait([first, second]);

    expect(uploads, hasLength(2));
    expect(jsonDecode(uploads[0])['setting']['revision'], 1);
    expect(jsonDecode(uploads[1])['setting']['revision'], 2);
  });
}
