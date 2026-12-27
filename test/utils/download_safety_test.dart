import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/download/bili_download_media_file_info.dart';
import 'package:PiliPlus/services/download/download_manager.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Response {
  final listening = Completer<void>();
  final firstWritten = Completer<void>();
  final cancelled = Completer<void>();
  Completer<void>? drain;
  late final body = StreamController<Uint8List>(
    onListen: listening.complete,
    onResume: () {
      // StreamIterator requests another chunk only after the write completes.
      if (!firstWritten.isCompleted) firstWritten.complete();
    },
    onCancel: () {
      cancelled.complete();
      return drain?.future;
    },
  );
  late final DownloadManager manager;
  final results = <Object?>[];

  DownloadManager start({
    required String path,
    required String url,
    int? length = 4,
    String? representation,
    void Function(int, int)? onReceiveProgress,
    void Function([Object? error])? onDone,
  }) {
    final dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final headers = <String, List<String>>{
            if (length != null) 'content-length': ['$length'],
          };
          handler.resolve(
            Response<ResponseBody>(
              requestOptions: options,
              statusCode: 200,
              headers: Headers.fromMap(headers),
              data: ResponseBody(body.stream, 200, headers: headers),
            ),
          );
        },
      ),
    );
    return manager = DownloadManager(
      representation: representation,
      client: dio,
      path: path,
      url: url,
      onReceiveProgress: onReceiveProgress,
      onDone: ([error]) {
        results.add(error);
        onDone?.call(error);
      },
    );
  }

  void add(List<int> bytes) => body.add(Uint8List.fromList(bytes));

  Future<void> finish(List<int> bytes) async {
    add(bytes);
    await body.close();
    await manager.task;
  }
}

final class _Faults extends IOOverrides {
  _Faults(this.shortWrite, [this.stage]);
  final String? stage;
  final bool shortWrite;
  bool closed = false;

  @override
  File createFile(String path) {
    final file = super.createFile(path);
    return path.endsWith('.part') ? _FaultFile(file, this) : file;
  }
}

class _FaultFile extends Fake implements File {
  _FaultFile(this.file, this.faults);
  final File file;
  final _Faults faults;

  @override
  Future<File> create({bool recursive = false, bool exclusive = false}) async {
    await file.create(recursive: recursive, exclusive: exclusive);
    return this;
  }

  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) async =>
      _FaultHandle(await file.open(mode: mode), faults);

  @override
  Future<int> length() => file.length();

  @override
  File renameSync(String newPath) {
    if (faults.stage == 'rename') throw const FileSystemException('rename');
    return file.renameSync(newPath);
  }

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) {
    if (faults.stage == 'cleanup') throw const FileSystemException('cleanup');
    return file.delete();
  }
}

class _FaultHandle extends Fake implements RandomAccessFile {
  _FaultHandle(this.handle, this.faults);
  final RandomAccessFile handle;
  final _Faults faults;

  @override
  Future<RandomAccessFile> writeFrom(
    List<int> buffer, [
    int start = 0,
    int? end,
  ]) async {
    if (faults.stage != null && faults.stage != 'cleanup') {
      return handle.writeFrom(buffer, start, end);
    }
    await handle.writeFrom(buffer, 0, 1);
    if (!faults.shortWrite) throw const FileSystemException('disk full');
    return this;
  }

  @override
  Future<RandomAccessFile> flush() {
    if (faults.stage == 'flush') throw const FileSystemException('flush');
    return handle.flush();
  }

  @override
  Future<void> close() async {
    await handle.close();
    faults.closed = true;
    if (faults.stage == 'close') throw const FileSystemException('close');
  }
}

class _Service extends DownloadService {
  _Service() {
    cachePlayInfo = false;
  }

  int codec = 1;
  int audioId = 1;
  String signature = 'first';
  final starts = <int>[];
  final tracks = <_Response>[];
  final secondPair = Completer<void>();
  final firstPair = Completer<void>();
  final blocked = Completer<void>();
  final unblock = Completer<bool>();
  bool blockDanmaku = false;
  bool blockMedia = false;

  @override
  Future<bool> downloadDanmaku({
    required BiliDownloadEntryInfo entry,
    bool isUpdate = false,
  }) {
    if (blockDanmaku && !blocked.isCompleted) {
      blocked.complete();
      return unblock.future;
    }
    return super.downloadDanmaku(entry: entry, isUpdate: isUpdate);
  }

  BiliDownloadEntryInfo enqueue(int cid, {int page = 1}) {
    final entry =
        BiliDownloadEntryInfo(
            isCompleted: false,
            totalBytes: 4,
            downloadedBytes: 2,
            title: 'test',
            typeTag: '80',
            cover: '',
            preferedVideoQuality: 80,
            guessedTotalBytes: 4,
            totalTimeMilli: 1000,
            danmakuCount: 0,
            avid: page,
            bvid: '',
            source: SourceInfo(avId: page, cid: cid),
          )
          ..pageDirPath = '$downloadPath/$page'
          ..entryDirPath = '$downloadPath/$page/$cid';
    final dir = entry.entryDirPath;
    Directory('$dir/80').createSync(recursive: true);
    File('$dir/${PathUtils.coverName}').createSync();
    File('$dir/${PathUtils.danmakuName}').createSync();
    File('$dir/80/${PathUtils.videoNameType2}').writeAsBytesSync([1, 2]);
    File('$dir/80/${PathUtils.audioNameType2}').writeAsBytesSync([3, 4]);
    waitDownloadQueue.add(entry);
    return entry;
  }

  @override
  Future<BiliDownloadMediaInfo> resolveMedia(
    BiliDownloadEntryInfo entry,
  ) async {
    starts.add(entry.cid);
    if (blockMedia && !blocked.isCompleted) {
      blocked.complete();
      await unblock.future;
    }
    Type2File track(String name) => Type2File(
      id: name == 'audio' ? audioId : 1,
      baseUrl: 'https://example.invalid/${entry.cid}/$name?sig=$signature',
      bandwidth: 1,
      codecid: name == 'video' ? codec : 1,
      size: 4,
      md5: '',
      noRexcode: false,
    );
    if (entry.audioOnly) return Type2(video: [track('audio')]);
    return Type2(video: [track('video')], audio: [track('audio')]);
  }

  @override
  DownloadManager createManager({
    required String representation,
    required String url,
    required String path,
    required void Function(int, int)? onReceiveProgress,
    required void Function([Object? error]) onDone,
  }) {
    final response = _Response();
    tracks.add(response);
    if (tracks.length == 2) firstPair.complete();
    if (tracks.length == 4) secondPair.complete();
    return response.start(
      representation: representation,
      path: path,
      url: url,
      onReceiveProgress: onReceiveProgress,
      onDone: onDone,
    );
  }

  Future<void> writeFirstChunks(BiliDownloadEntryInfo entry) async {
    await queueDownload(entry);
    for (final track in tracks) {
      track.add([7, 8, 9]);
    }
    await Future.wait(tracks.map((track) => track.firstWritten.future));
  }
}

void main() {
  late Directory root;
  late File file;
  const url = 'https://example.invalid/video';

  setUp(() async {
    root = await Directory.systemTemp.createTemp('pili-safety-');
    downloadPath = root.path;
    file = await File('${root.path}/partial').writeAsBytes([1, 2]);
  });
  tearDown(() => root.delete(recursive: true));

  void check(
    _Response response,
    DownloadStatus status, {
    List<int> bytes = const [1, 2],
  }) {
    expect(response.manager.status, status);
    expect(response.results, hasLength(1));
    expect(file.readAsBytesSync(), bytes);
    expect(root.listSync().single.path, file.path);
  }

  test('audio-only queue skips danmaku and starts just one track', () async {
    final service = _Service()..blockDanmaku = true;
    final entry = service.enqueue(22)..audioOnly = true;
    await service.queueDownload(entry).timeout(const Duration(seconds: 3));
    expect(service.blocked.isCompleted, isFalse);
    expect(service.tracks, hasLength(1));
    expect(service.tracks.single.manager.url, contains('/22/audio'));
    await service.cancelDownload(isDelete: true, downloadNext: false);
  });

  test(
    'replacement remains private until EOF, then commits exact bytes',
    () async {
      final response = _Response()
        ..start(path: file.path, url: url)
        ..add([7, 8]);
      await response.firstWritten.future;
      expect(file.readAsBytesSync(), [1, 2]);
      await response.finish([9, 10]);
      check(response, DownloadStatus.completed, bytes: [7, 8, 9, 10]);
    },
  );

  test('stream error after first write preserves original', () async {
    final response = _Response()
      ..start(path: file.path, url: url)
      ..add([7, 8]);
    await response.firstWritten.future;
    response.body.addError(const SocketException('disconnected'));
    await response.manager.task;
    expect(response.results.single, isA<SocketException>());
    check(response, DownloadStatus.failDownload);
  });

  test('unknown length, early EOF and excess bytes cannot commit', () async {
    final unknown = _Response()..start(path: file.path, url: url, length: null);
    await unknown.manager.task;
    check(unknown, DownloadStatus.failDownload);
    for (final last in [
      [9],
      [9, 10, 11],
    ]) {
      final response = _Response()
        ..start(path: file.path, url: url)
        ..add([7, 8]);
      await response.firstWritten.future;
      await response.finish(last);
      check(response, DownloadStatus.failDownload);
    }
  });

  for (final stage in ['flush', 'close', 'rename', 'cleanup']) {
    test(
      'failed $stage preserves original bytes and reports primary failure',
      () async {
        final faults = _Faults(false, stage);
        final response = _Response();
        IOOverrides.runWithIOOverrides(
          () => response.start(path: file.path, url: url),
          faults,
        );
        await response.finish([7, 8, 9, 10]);
        expect(faults.closed, isTrue);
        expect(
          (response.results.single as FileSystemException).message,
          stage == 'cleanup' ? 'disk full' : stage,
        );
        expect(response.manager.status, DownloadStatus.failDownload);
        expect(file.readAsBytesSync(), [1, 2]);
        expect(
          root.listSync().where((f) => f.path.endsWith('.part')),
          hasLength(stage == 'cleanup' ? 1 : 0),
        );
      },
    );
  }

  for (final shortWrite in [false, true]) {
    test(
      'partial disk ${shortWrite ? 'short write' : 'exception'} closes and cleans up',
      () async {
        final faults = _Faults(shortWrite);
        final response = _Response();
        IOOverrides.runWithIOOverrides(
          () => response.start(path: file.path, url: url),
          faults,
        );
        await response.finish([7, 8, 9, 10]);
        expect(faults.closed, isTrue);
        expect(
          response.results.single,
          shortWrite ? isA<FormatException>() : isA<FileSystemException>(),
        );
        check(response, DownloadStatus.failDownload);
      },
    );
  }

  test(
    'cancel after all bytes but before EOF interrupts stalled stream',
    () async {
      final response = _Response()
        ..start(path: file.path, url: url)
        ..add([7, 8, 9, 10]);
      await response.firstWritten.future;
      await response.manager.cancel(isDelete: false);
      expect(response.cancelled.isCompleted, isTrue);
      check(response, DownloadStatus.pause);
    },
  );

  void noStaging() {
    expect(
      root.listSync(recursive: true).where((e) => e.path.endsWith('.part')),
      isEmpty,
    );
  }

  for (final delete in [false, true]) {
    test(
      'blocked danmaku: ${delete ? "delete" : "pause"} advances before late result',
      () async {
        final service = _Service()..blockDanmaku = true;
        final first = service.enqueue(1);
        final next = service.enqueue(2);
        final old = service.queueDownload(first);
        await service.blocked.future;
        await service
            .cancelDownload(isDelete: delete)
            .timeout(const Duration(seconds: 2));
        await service.firstPair.future.timeout(const Duration(seconds: 2));
        expect(service.curDownload.value, same(next));
        expect(service.unblock.isCompleted, isFalse);
        service.unblock.complete(true);
        await old;
        expect(service.starts, [2]);
        expect(service.tracks, hasLength(2));
        expect(service.curDownload.value, same(next));
        expect(Directory(first.entryDirPath).existsSync(), !delete);
        if (!delete) expect(first.status, DownloadStatus.pause);
        await service.cancelDownload(isDelete: true, downloadNext: false);
      },
    );
  }

  for (final fail in [false, true]) {
    test(
      'late media ${fail ? "error" : "success"} cannot touch same-entry retry',
      () async {
        final service = _Service()..blockMedia = true;
        final first = service.enqueue(1);
        final old = service.queueDownload(first);
        await service.blocked.future;
        await service
            .cancelDownload(isDelete: false, downloadNext: false)
            .timeout(const Duration(seconds: 2));
        expect(service.tracks, isEmpty);
        await service.queueDownload(first);
        await Future.wait(service.tracks.map((t) => t.listening.future));
        if (fail) {
          service.unblock.completeError(StateError('stale'));
        } else {
          service.unblock.complete(true);
        }
        await old;
        expect(service.tracks, hasLength(2));
        expect(service.tracks.every((t) => !t.cancelled.isCompleted), isTrue);
        expect(first.status, DownloadStatus.downloading);
        await service.cancelDownload(isDelete: true, downloadNext: false);
      },
    );
  }

  test(
    'delete page while resolving does not recreate directory on success',
    () async {
      final service = _Service()..blockMedia = true;
      final entry = service.enqueue(1);
      final old = service.queueDownload(entry);
      await service.blocked.future;
      await service
          .deletePage(pageDirPath: entry.pageDirPath)
          .timeout(const Duration(seconds: 2));
      service.unblock.complete(true);
      await old;
      expect(service.tracks, isEmpty);
      expect(service.curDownload.value, isNull);
      expect(Directory(entry.pageDirPath).existsSync(), isFalse);
    },
  );

  test('service keys track codec and audio separately, not CDN signatures; failed retries retain index', () async {
    final service = _Service();
    final entry = service.enqueue(1);
    final index = File('${entry.entryDirPath}/80/index.json')
      ..writeAsStringSync('previous');
    Future<(String?, String?)> attempt() async {
      await service.queueDownload(entry);
      final tracks = service.tracks.reversed.take(2).toList();
      await Future.wait(tracks.map((e) => e.listening.future));
      await service.cancelDownload(isDelete: false, downloadNext: false);
      expect(index.readAsStringSync(), 'previous');
      return (
        tracks.last.manager.representation,
        tracks.first.manager.representation,
      );
    }

    final original = await attempt();
    service.signature = 'renewed';
    expect(await attempt(), original);
    service.codec = 2;
    final codec = await attempt();
    expect(codec.$1, isNot(original.$1));
    expect(codec.$2, original.$2);
    service.audioId = 2;
    final audio = await attempt();
    expect(audio.$1, codec.$1);
    expect(audio.$2, isNot(codec.$2));
  });

  test('pause drains both tracks; callbacks from the same entry cannot affect retry', () async {
    final service = _Service();
    final entry = service.enqueue(1);
    await service.writeFirstChunks(entry);
    final video = service.tracks.first;
    final audio = service.tracks.last;
    await service.cancelDownload(isDelete: false, downloadNext: false);
    expect(entry.status, DownloadStatus.pause);
    expect(entry.downloadedBytes, 2);
    expect(File(video.manager.path).readAsBytesSync(), [1, 2]);
    expect(File(audio.manager.path).readAsBytesSync(), [3, 4]);
    noStaging();
    await service.queueDownload(entry);
    await Future.wait(service.tracks.skip(2).map((t) => t.listening.future));
    video.manager.onReceiveProgress!(99, 100);
    audio.manager.onDone(StateError('late error'));
    video.manager.onDone();
    await service.queueDownload(entry);
    expect(entry.downloadedBytes, 0);
    expect(entry.status, DownloadStatus.downloading);
    expect(service.starts, [1, 1]);
    await service.cancelDownload(isDelete: true);
    expect(Directory(entry.entryDirPath).existsSync(), isFalse);
  });

  test('delete during pause waits for both closes and advances once', () async {
    final service = _Service();
    final entry = service.enqueue(1);
    final next = service.enqueue(2);
    await service.writeFirstChunks(entry);
    final video = service.tracks.first..drain = Completer<void>();
    final audio = service.tracks.last..drain = Completer<void>();
    final pause = service.cancelDownload(isDelete: false, downloadNext: false);
    await Future.wait([video.cancelled.future, audio.cancelled.future]);
    final deletion = service.deleteDownload(entry: entry, removeQueue: true);
    video.drain!.complete();
    await video.manager.task;
    expect(service.starts, [1]);
    expect(Directory(entry.entryDirPath).existsSync(), isTrue);
    audio.drain!.complete();
    await Future.wait([pause, deletion, service.secondPair.future]);
    service
      ..nextDownload()
      ..nextDownload();
    await service.tracks.last.listening.future;
    video.manager.onReceiveProgress!(99, 100);
    audio.manager.onDone();
    await service.queueDownload(entry);
    await service.queueDownload(next);
    expect(service.starts, [1, 2]);
    expect(service.curDownload.value, same(next));
    expect(next.downloadedBytes, isNot(99));
    expect(service.waitDownloadQueue.single, same(next));
    expect(Directory(entry.entryDirPath).existsSync(), isFalse);
    expect(service.downloadList, isEmpty);
    noStaging();
    await service.cancelDownload(isDelete: true);
  });

  test(
    'concurrent deletions skip removed successor without restarting it',
    () async {
      final service = _Service();
      final entry = service.enqueue(1);
      final removed = service.enqueue(2);
      final next = service.enqueue(3);
      await service.writeFirstChunks(entry);
      await Future.wait([
        service.deleteDownload(entry: entry, removeQueue: true),
        service.deleteDownload(entry: removed, removeQueue: true),
        service.secondPair.future,
      ]);
      expect(service.starts, [1, 3]);
      expect(service.waitDownloadQueue.single, same(next));
      expect(Directory(entry.entryDirPath).existsSync(), isFalse);
      expect(Directory(removed.entryDirPath).existsSync(), isFalse);
      noStaging();
      await service.cancelDownload(isDelete: true);
    },
  );

  test(
    'simultaneous completion persists once and starts exactly one successor',
    () async {
      final service = _Service();
      final entry = service.enqueue(1);
      final next = service.enqueue(2);
      await service.writeFirstChunks(entry);
      final pair = service.tracks.toList();
      await Future.wait(pair.map((track) => track.finish([10])));
      await service.secondPair.future;
      for (final track in pair) {
        track.manager.onDone();
        expect(File(track.manager.path).readAsBytesSync(), [7, 8, 9, 10]);
      }
      await service.queueDownload(next);
      expect(service.downloadList.single, same(entry));
      expect(entry.isCompleted, isTrue);
      expect(service.starts, [1, 2]);
      expect(service.curDownload.value, same(next));
      noStaging();
      await service.cancelDownload(isDelete: true);
    },
  );

  test(
    'audio failure stops stalled video and skips failed item on advance',
    () async {
      final service = _Service();
      final entry = service.enqueue(1);
      final next = service.enqueue(2);
      await service.writeFirstChunks(entry);
      final video = service.tracks.first;
      service.tracks.last.body.addError(const SocketException('disconnect'));
      await service.secondPair.future;
      expect(video.manager.status, DownloadStatus.pause);
      expect(entry.status, DownloadStatus.failDownloadAudio);
      expect(service.curDownload.value, same(next));
      expect(service.starts, [1, 2]);
      noStaging();
      await service.cancelDownload(isDelete: true);
    },
  );

  test('page removal during audio drains it, removes siblings and never revives stale cid', () async {
    final service = _Service();
    final entry = service.enqueue(1);
    service.enqueue(2);
    final next = service.enqueue(3, page: 2);
    await service.writeFirstChunks(entry);
    await service.tracks.first.finish([10]);
    await service.queueDownload(entry);
    expect(entry.status, DownloadStatus.audioDownloading);
    await service.deletePage(pageDirPath: entry.pageDirPath);
    await service.secondPair.future;
    expect(service.waitDownloadQueue.single, same(next));
    expect(Directory(entry.pageDirPath).existsSync(), isFalse);
    final replacement = service.enqueue(1);
    await service.deleteDownload(entry: entry, removeQueue: true);
    await service.queueDownload(entry);
    expect(service.waitDownloadQueue.last, same(replacement));
    expect(Directory(replacement.entryDirPath).existsSync(), isTrue);
    expect(service.starts, [1, 3]);
    noStaging();
    await service.cancelDownload(isDelete: true, downloadNext: false);
  });
}
