import 'dart:async';
import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io'
    show Directory, File, FileSystemException, PathNotFoundException;

import 'package:PiliPlus/grpc/dm.dart';
import 'package:PiliPlus/http/download.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/sponsor_block.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/download/bili_download_media_file_info.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/episode.dart' as pgc;
import 'package:PiliPlus/models_new/pgc/pgc_info_model/result.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart' as ugc;
import 'package:PiliPlus/models_new/video/video_detail/page.dart';
import 'package:PiliPlus/models_new/video/video_play_info/subtitle.dart';
import 'package:PiliPlus/services/download/download_manager.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/cache_manager.dart';
import 'package:PiliPlus/utils/danmaku_utils.dart';
import 'package:PiliPlus/utils/extension/file_ext.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/subtitle_utils.dart';
import 'package:collection/collection.dart';
import 'package:dio/dio.dart' show Options, ResponseType;
import 'package:flutter/foundation.dart'
    show kDebugMode, debugPrint, protected, VoidCallback;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as path;
import 'package:synchronized/synchronized.dart';

// ref https://github.com/10miaomiao/bilimiao2/blob/master/bilimiao-download/src/main/java/cn/a10miaomiao/bilimiao/download/DownloadService.kt

class DownloadService extends GetxService {
  static const _entryFile = 'entry.json';
  static const _indexFile = 'index.json';
  static const _maxDanmakuConcurrency = 4;

  final _downloadLock = Lock();
  int _attempt = 0;

  bool _current(BiliDownloadEntryInfo entry, int attempt) =>
      attempt == _attempt &&
      identical(curDownload.value, entry) &&
      path.isWithin(downloadPath, entry.entryDirPath);

  // Manual updates belong to a completed entry, not the active queue slot.
  bool _valid(BiliDownloadEntryInfo entry, int? attempt) => attempt != null
      ? _current(entry, attempt)
      : downloadList.any((item) => identical(item, entry));

  Future<void> _commit(
    BiliDownloadEntryInfo entry,
    int? attempt,
    Future<void> Function() write,
  ) => _downloadLock.synchronized(() async {
    if (_valid(entry, attempt)) await write();
  });

  final flagNotifier = SetNotifier();
  final waitDownloadQueue = RxList<BiliDownloadEntryInfo>();
  final downloadList = <BiliDownloadEntryInfo>[];

  int? _curCid;
  int? get curCid => _curCid;
  final curDownload = Rxn<BiliDownloadEntryInfo>();
  void _updateCurStatus(DownloadStatus status) {
    if (curDownload.value != null) {
      curDownload
        ..value!.status = status
        ..refresh();
    }
  }

  DownloadManager? _downloadManager;
  DownloadManager? _audioDownloadManager;

  late Future<void> waitForInitialization;
  int _scanGeneration = 0;
  bool get isChangingDownloads =>
      _downloadLock.locked || curDownload.value?.status.isDownloading == true;

  late bool cachePlayInfo = Pref.cachePlayInfo;
  void toggleCachePlayInfo() {
    cachePlayInfo = !cachePlayInfo;
    GStorage.setting.put(SettingBoxKey.cachePlayInfo, cachePlayInfo);
  }

  @override
  void onInit() {
    super.onInit();
    initDownloadList();
  }

  void initDownloadList() {
    final generation = ++_scanGeneration;
    waitForInitialization = _readDownloadList(generation);
  }

  Future<void> _readDownloadList(int generation) async {
    final downloadDir = Directory(downloadPath);
    final oldCompleted = downloadList.toSet();
    final oldPending = waitDownloadQueue.toSet();
    final completed = <BiliDownloadEntryInfo>[];
    final pending = <BiliDownloadEntryInfo>[];
    try {
      await downloadDir.create(recursive: true);
      await for (final dir in downloadDir.list()) {
        if (generation != _scanGeneration) return;
        if (dir is! Directory) continue;
        final scanned = await _readDownloadDirectory(dir);
        completed.addAll(scanned.completed);
        pending.addAll(scanned.pending);
      }
    } on FileSystemException catch (error) {
      if (generation == _scanGeneration) {
        if (kDebugMode) debugPrint('Download directory scan failed: $error');
        SmartDialog.showToast('无法读取缓存目录');
      }
      return;
    }
    await _downloadLock.synchronized(() async {
      if (generation != _scanGeneration || downloadPath != downloadDir.path) {
        return;
      }
      final removed = {
        for (final entry in oldCompleted.difference(downloadList.toSet()))
          entry.entryDirPath,
        for (final entry in oldPending.difference(waitDownloadQueue.toSet()))
          entry.entryDirPath,
      };
      final entries = {
        for (final entry in completed)
          if (!removed.contains(entry.entryDirPath)) entry.entryDirPath: entry,
        for (final entry in downloadList)
          if (!oldCompleted.contains(entry) &&
              path.isWithin(downloadPath, entry.entryDirPath))
            entry.entryDirPath: entry,
      };
      downloadList
        ..clear()
        ..addAll(entries.values);
      final active = curDownload.value;
      if (active != null && !path.isWithin(downloadPath, active.entryDirPath)) {
        await _stopTracks(isDelete: false);
        curDownload.value = null;
        _curCid = null;
      }
      final existing = pending.map((e) => e.entryDirPath).toSet();
      final finished = entries.values.map((e) => e.cid).toSet();
      waitDownloadQueue.value = [
        ?curDownload.value,
        ...{
          for (final entry in pending)
            if (entry.cid != curDownload.value?.cid &&
                !removed.contains(entry.entryDirPath) &&
                !finished.contains(entry.cid))
              entry.cid: entry,
          for (final entry in waitDownloadQueue)
            if (!entry.isCompleted &&
                entry.cid != curDownload.value?.cid &&
                !finished.contains(entry.cid) &&
                (!oldPending.contains(entry) ||
                    existing.contains(entry.entryDirPath)) &&
                path.isWithin(downloadPath, entry.entryDirPath))
              entry.cid: entry,
        }.values,
      ];
      downloadList.sort(
        (a, b) => b.timeUpdateStamp.compareTo(a.timeUpdateStamp),
      );
    });
    if (generation == _scanGeneration) flagNotifier.refresh();
  }

  @pragma('vm:notify-debugger-on-exception')
  Future<
    ({
      List<BiliDownloadEntryInfo> completed,
      List<BiliDownloadEntryInfo> pending,
    })
  >
  _readDownloadDirectory(
    Directory pageDir,
  ) async {
    final completed = <BiliDownloadEntryInfo>[];
    final pending = <BiliDownloadEntryInfo>[];

    try {
      await for (final entryDir in pageDir.list()) {
        if (entryDir is! Directory) continue;
        try {
          final entryJson = await File(path.join(entryDir.path, _entryFile))
              .readAsString();
          final entry =
              BiliDownloadEntryInfo.fromJson(
                  jsonDecode(entryJson),
                  entryDir.path,
                )
                ..pageDirPath = pageDir.path
                ..entryDirPath = entryDir.path;
          if (entry.source == null && entry.pageData == null) continue;
          if (entry.isCompleted) {
            completed.add(entry);
          } else {
            pending.add(entry..status = DownloadStatus.wait);
          }
        } on FileSystemException {
          continue;
        } catch (_) {
          if (kDebugMode) rethrow;
        }
      }
    } on PathNotFoundException {
      // A download may be removed while the list is being refreshed.
    }

    return (completed: completed, pending: pending);
  }

  void downloadVideo({
    required Part page,
    VideoDetailData? videoDetail,
    ugc.EpisodeItem? videoArc,
    required VideoQuality videoQuality,
    required AudioQuality audioQuality,
    SeasonInfo? seasonInfo,
    required bool audioOnly,
  }) {
    final cid = page.cid!;
    if (downloadList.indexWhere((e) => e.cid == cid) != -1) {
      return;
    }
    if (waitDownloadQueue.indexWhere((e) => e.cid == cid) != -1) {
      return;
    }
    final pageData = PageInfo(
      cid: cid,
      page: page.page!,
      from: page.from,
      part: page.part,
      vid: page.vid,
      hasAlias: false,
      tid: 0,
      width: 0,
      height: 0,
      rotate: 0,
      downloadTitle: '视频已缓存完成',
      downloadSubtitle: videoDetail?.title ?? videoArc!.title,
    );
    final currentTime = DateTime.now().millisecondsSinceEpoch;
    final entry = BiliDownloadEntryInfo(
      mediaType: 2,
      hasDashAudio: false,
      audioOnly: audioOnly,
      isCompleted: false,
      totalBytes: 0,
      downloadedBytes: 0,
      title: videoDetail?.title ?? videoArc!.title!,
      typeTag: videoQuality.code.toString(),
      cover: (videoDetail?.pic ?? videoArc!.cover!).http2https,
      preferedVideoQuality: videoQuality.code,
      preferedAudioQuality: audioQuality.code,
      qualityPithyDescription: videoQuality.desc,
      audioQualityPithyDescription: audioQuality.desc,
      guessedTotalBytes: 0,
      totalTimeMilli: (page.duration ?? 0) * 1000,
      danmakuCount:
          videoDetail?.stat?.danmaku ?? videoArc?.arc?.stat?.danmaku ?? 0,
      timeUpdateStamp: currentTime,
      timeCreateStamp: currentTime,
      canPlayInAdvance: true,
      interruptTransformTempFile: false,
      avid: videoDetail?.aid ?? videoArc!.aid!,
      spid: 0,
      seasonId: null,
      ep: null,
      source: null,
      bvid: videoDetail?.bvid ?? videoArc!.bvid!,
      ownerId: videoDetail?.owner?.mid ?? videoArc?.arc?.author?.mid,
      ownerName: videoDetail?.owner?.name ?? videoArc?.arc?.author?.name,
      pageData: pageData,
      seasonInfo: seasonInfo,
    );
    _createDownload(entry);
  }

  void downloadBangumi({
    required int index,
    required PgcInfoModel pgcItem,
    required pgc.EpisodeItem episode,
    required VideoQuality quality,
    required AudioQuality audioQuality,
    required bool audioOnly,
  }) {
    final cid = episode.cid!;
    if (downloadList.indexWhere((e) => e.cid == cid) != -1) {
      return;
    }
    if (waitDownloadQueue.indexWhere((e) => e.cid == cid) != -1) {
      return;
    }
    final currentTime = DateTime.now().millisecondsSinceEpoch;
    final source = SourceInfo(
      avId: episode.aid!,
      cid: cid,
    );
    final ep = EpInfo(
      avId: source.avId,
      page: index,
      danmaku: source.cid,
      cover: episode.cover!,
      episodeId: episode.id!,
      index: episode.title!,
      indexTitle: episode.longTitle ?? '',
      showTitle: episode.showTitle,
      from: episode.from ?? 'bangumi',
      seasonType: pgcItem.type ?? (episode.from == 'pugv' ? -1 : 0),
      width: 0,
      height: 0,
      rotate: 0,
      link: episode.link ?? '',
      bvid: episode.bvid ?? IdUtils.av2bv(source.avId),
      sortIndex: index,
    );
    final entry = BiliDownloadEntryInfo(
      mediaType: 2,
      hasDashAudio: false,
      audioOnly: audioOnly,
      isCompleted: false,
      totalBytes: 0,
      downloadedBytes: 0,
      title: pgcItem.seasonTitle ?? pgcItem.title ?? '',
      typeTag: quality.code.toString(),
      cover: episode.cover!,
      preferedVideoQuality: quality.code,
      preferedAudioQuality: audioQuality.code,
      qualityPithyDescription: quality.desc,
      audioQualityPithyDescription: audioQuality.desc,
      guessedTotalBytes: 0,
      totalTimeMilli:
          (episode.duration ?? 0) *
          (episode.from == 'pugv' ? 1000 : 1), // pgc millisec,, pugv sec
      danmakuCount: pgcItem.stat?.danmaku ?? 0,
      timeUpdateStamp: currentTime,
      timeCreateStamp: currentTime,
      canPlayInAdvance: true,
      interruptTransformTempFile: false,
      spid: 0,
      seasonId: pgcItem.seasonId!.toString(),
      bvid: episode.bvid ?? IdUtils.av2bv(source.avId),
      avid: source.avId,
      ep: ep,
      source: source,
      ownerId: pgcItem.upInfo?.mid,
      ownerName: pgcItem.upInfo?.uname,
      pageData: null,
    );
    _createDownload(entry);
  }

  Future<void> _createDownload(BiliDownloadEntryInfo entry) async {
    final root = downloadPath;
    await waitForCurrentScan();
    final duplicate = await _downloadLock.synchronized(() async {
      if (root != downloadPath ||
          downloadList.any((item) => item.cid == entry.cid) ||
          waitDownloadQueue.any((item) => item.cid == entry.cid)) {
        return true;
      }
      await _writeNewEntry(entry, root);
      return false;
    });
    if (!duplicate && curDownload.value?.status.isDownloading != true) {
      unawaited(_queueDownload(entry, onlyIfIdle: true));
    }
  }

  Future<void> waitForCurrentScan() async {
    Future<void> scan;
    do {
      scan = waitForInitialization;
      await scan;
    } while (!identical(scan, waitForInitialization));
  }

  Future<void> _writeNewEntry(BiliDownloadEntryInfo entry, String root) async {
    final entryDir = await _getDownloadEntryDir(entry, root);
    final entryDirPath = entryDir.path;
    final entryJsonFile = File(path.join(entryDirPath, _entryFile));
    await entryJsonFile.writeAsString(jsonEncode(entry.toJson()));
    entry
      ..pageDirPath = entryDir.parent.path
      ..entryDirPath = entryDirPath
      ..status = DownloadStatus.wait;
    waitDownloadQueue.add(entry);
  }

  Future<Directory> _getDownloadEntryDir(
    BiliDownloadEntryInfo entry,
    String root,
  ) async {
    late final String dirName;
    late final String pageDirName;
    if (entry.ep case final ep?) {
      dirName = 's_${entry.seasonId}';
      pageDirName = ep.episodeId.toString();
    } else if (entry.pageData case final page?) {
      dirName = entry.avid.toString();
      pageDirName = 'c_${page.cid}';
    }
    final pageDir = Directory(
      path.join(root, dirName, pageDirName),
    );
    if (!pageDir.existsSync()) {
      await pageDir.create(recursive: true);
    }
    return pageDir;
  }

  Future<void> queueDownload(BiliDownloadEntryInfo entry) =>
      _queueDownload(entry);

  Future<void> _queueDownload(
    BiliDownloadEntryInfo? requested, {
    bool onlyIfIdle = false,
  }) async {
    final selected = await _downloadLock.synchronized(() async {
      // Resolve automatic advances after any already queued deletions.
      final entry =
          requested ??
          waitDownloadQueue.firstWhereOrNull(
            (item) => item.status == DownloadStatus.wait,
          );
      if (entry == null ||
          !path.isWithin(downloadPath, entry.entryDirPath) ||
          !waitDownloadQueue.any((item) => identical(item, entry)) ||
          entry.isCompleted ||
          (onlyIfIdle && entry.status != DownloadStatus.wait) ||
          (curDownload.value?.status.isDownloading == true &&
              (onlyIfIdle || identical(curDownload.value, entry)))) {
        return null;
      }
      await _prepareDownload(entry);
      return (entry, _attempt);
    });
    // Only selection, local commits and track handoff require exclusivity.
    if (selected != null) await _startDownload(selected.$1, selected.$2);
  }

  Future<void> _stopTracks({required bool isDelete}) async {
    _attempt++;
    // Revoke both callbacks before signalling either track, then drain both.
    final video = _downloadManager;
    final audio = _audioDownloadManager;
    _downloadManager = null;
    _audioDownloadManager = null;
    await Future.wait([
      if (video != null) video.cancel(isDelete: isDelete),
      if (audio != null) audio.cancel(isDelete: isDelete),
    ]);
    final bytes = video?.savedBytes;
    if (!isDelete && bytes != null) {
      curDownload.value?.downloadedBytes = bytes;
    }
  }

  Future<void> _prepareDownload(BiliDownloadEntryInfo entry) async {
    await _stopTracks(isDelete: false);
    if (curDownload.value case final curEntry?) {
      if (curEntry.status.isDownloading) {
        curEntry.status = .pause;
      }
    }

    _curCid = entry.cid;
    curDownload.value = entry;
    _updateCurStatus(
      entry.audioOnly ? DownloadStatus.getPlayUrl : DownloadStatus.getDanmaku,
    );
    waitDownloadQueue.refresh();
  }

  Future<bool> downloadDanmaku({
    required BiliDownloadEntryInfo entry,
    bool isUpdate = false,
  }) async {
    final attempt = isUpdate ? null : _attempt;
    final cid = entry.pageData?.cid ?? entry.source?.cid;
    if (cid == null) return false;
    final danmakuFile = File(
      path.join(entry.entryDirPath, PathUtils.danmakuName),
    );
    if (isUpdate || !danmakuFile.existsSync()) {
      try {
        if (!isUpdate) {
          _updateCurStatus(DownloadStatus.getDanmaku);
        }
        final seg = (entry.totalTimeMilli / DmUtils.segLength).ceil();
        if (seg <= 0) {
          throw StateError('Invalid danmaku segment count: $seg');
        }

        final danmaku = (await DmGrpc.dmSegMobile(
          cid: cid,
          segmentIndex: 1,
        )).data;
        for (var start = 2; start <= seg; start += _maxDanmakuConcurrency) {
          if (!_valid(entry, attempt)) return false;
          final end = start + _maxDanmakuConcurrency - 1;
          final responses = await Future.wait([
            for (var index = start; index <= seg && index <= end; index++)
              DmGrpc.dmSegMobile(cid: cid, segmentIndex: index),
          ]);
          for (final response in responses) {
            danmaku.elems.addAll(response.data.elems);
          }
          responses.clear();
        }
        await _commit(
          entry,
          attempt,
          () => danmakuFile.writeAsBytes(danmaku.writeToBuffer()),
        );

        return true;
      } catch (e) {
        if (!_valid(entry, attempt)) return false;
        if (!isUpdate) {
          _updateCurStatus(DownloadStatus.failDanmaku);
        }
        if (kDebugMode) SmartDialog.showToast(e.toString());
        return false;
      }
    }
    return true;
  }

  Future<bool> _downloadCover({
    required int attempt,
    required BiliDownloadEntryInfo entry,
  }) async {
    try {
      final filePath = path.join(entry.entryDirPath, PathUtils.coverName);
      if (File(filePath).existsSync()) {
        return true;
      }
      final file = (await CacheManager.manager.getFileFromCache(
        entry.cover,
      ))?.file;
      if (!_current(entry, attempt)) return false;
      if (file != null) {
        await _commit(entry, attempt, () => file.copy(filePath));
      } else {
        final response = await Request.dio.get<List<int>>(
          entry.cover,
          options: Options(responseType: ResponseType.bytes),
        );
        await _commit(
          entry,
          attempt,
          () => File(filePath).writeAsBytes(response.data!),
        );
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> updateSegments(BiliDownloadEntryInfo entry) {
    if (entry.pageData != null) {
      return updateUgcSegments(entry);
    } else {
      return updatePgcSegmentsAndVolume(entry);
    }
  }

  Future<bool> updateUgcSegments(
    BiliDownloadEntryInfo entry, {
    int? attempt,
  }) async {
    final res = await SponsorBlock.getSkipSegments(
      bvid: entry.bvid,
      cid: entry.pageData!.cid,
    );
    if (res case Success(:final response)) {
      if (response.isNotEmpty) {
        await _commit(entry, attempt, () {
          entry.segments = response;
          return _updateBiliDownloadEntryJson(entry);
        });
      }
      return true;
    }
    return false;
  }

  Future<bool> updatePgcSegmentsAndVolume(BiliDownloadEntryInfo entry) async {
    final ep = entry.ep;
    if (ep == null) return false;
    final res = await VideoHttp.videoUrl(
      avid: entry.avid,
      bvid: entry.bvid,
      cid: entry.cid,
      seasonId: entry.seasonId,
      epid: ep.episodeId,
      qn: entry.preferedVideoQuality,
      tryLook: false,
      videoType: switch (ep.from) {
        'pugv' => .pugv,
        _ => .pgc,
      },
      voiceBalance: true,
    );
    if (res case Success(:final response)) {
      bool needsUpdate = false;

      final clipInfoList = response.clipInfoList;
      if (clipInfoList != null && clipInfoList.isNotEmpty) {
        entry.segments = clipInfoList;
        needsUpdate = true;
      }

      final volume = response.volume;
      if (volume != null) {
        entry.volume = volume;
        needsUpdate = true;
      }

      if (needsUpdate) {
        await _updateBiliDownloadEntryJson(entry);
      }
      return true;
    }
    return false;
  }

  Future<bool> updatePlayInfo(
    BiliDownloadEntryInfo entry, {
    int? attempt,
  }) async {
    try {
      final pageData = entry.pageData;
      if (pageData == null) return true;
      final res = await VideoHttp.playInfo(
        bvid: entry.bvid,
        cid: pageData.cid,
      );
      if (res case Success(:final response)) {
        if (!_valid(entry, attempt)) return false;
        bool needsUpdate = false;

        final viewPoints = response.viewPoints;
        if (viewPoints != null && viewPoints.isNotEmpty) {
          entry.viewPoints = viewPoints;
          needsUpdate = true;
        }

        final subtitles =
            response.subtitle?.subtitles ??
            (!Accounts.main.isLogin
                ? DmGrpc.dmViewToSubtitle(
                    (await DmGrpc.dmView(
                      entry.avid,
                      pageData.cid,
                    )).dataOrNull,
                  )
                : null);

        if (!_valid(entry, attempt)) return false;
        if (subtitles != null && subtitles.isNotEmpty) {
          entry.subtitles = subtitles
              .map((e) => e.toLocal(entry.entryDirPath))
              .toList();
          needsUpdate = true;
          await Future.wait(
            subtitles.map((sub) => _downloadSubtitle(entry, sub, attempt)),
          );
        }

        if (needsUpdate) {
          await _commit(
            entry,
            attempt,
            () => _updateBiliDownloadEntryJson(entry),
          );
        }

        return true;
      }
      return false;
    } catch (e, s) {
      if (kDebugMode) debugPrint('$e\n\n$s');
      return false;
    }
  }

  Future<void> _downloadSubtitle(
    BiliDownloadEntryInfo entry,
    Subtitle sub,
    int? attempt,
  ) async {
    try {
      final bytes = await SubtitleUtils.getSubtitle(sub.subtitleUrl!);
      if (bytes == null) return;
      final file = File(sub.toPath(entry.entryDirPath));
      await _commit(entry, attempt, () async {
        if (!file.existsSync()) await file.create(recursive: true);
        await file.writeAsBytes(bytes);
      });
    } catch (e, s) {
      if (kDebugMode) debugPrint('$e\n\n$s');
    }
  }

  Future<bool> updateVolume(BiliDownloadEntryInfo entry) {
    if (entry.pageData != null) {
      return updateUgcVolume(entry);
    } else {
      return updatePgcSegmentsAndVolume(entry);
    }
  }

  Future<bool> updateUgcVolume(BiliDownloadEntryInfo entry) async {
    assert(entry.ep == null);
    final res = await VideoHttp.videoUrl(
      avid: entry.avid,
      bvid: entry.bvid,
      cid: entry.cid,
      qn: entry.preferedVideoQuality,
      tryLook: false,
      videoType: .ugc,
      voiceBalance: true,
    );
    if (res case Success(:final response)) {
      final volume = response.volume;
      if (volume != null) {
        entry.volume = volume;
        await _updateBiliDownloadEntryJson(entry);
      }
      return true;
    }
    return false;
  }

  Future<bool> updateSeasonInfo(
    BiliDownloadEntryInfo entry, {
    bool refresh = false,
  }) {
    if (entry.pageData != null) {
      return updateUgcSeasonInfo(entry, refresh: refresh);
    } else {
      return Future.syncValue(true);
    }
  }

  void refreshIfUpdated(bool isSuccess) {
    if (isSuccess) flagNotifier.refresh();
  }

  Future<bool> updateUgcSeasonInfo(
    BiliDownloadEntryInfo entry, {
    bool refresh = false,
  }) async {
    assert(entry.ep == null);
    try {
      final bvid = entry.bvid;
      final res = await VideoHttp.videoIntro(bvid: bvid);
      if (res case Success(:final response)) {
        if (response.hasSeason) {
          int indexInSeason = 0;
          for (final section in response.ugcSeason!.sections!) {
            for (final episode in section.episodes!) {
              if (episode.bvid == bvid) {
                entry.seasonInfo = response.seasonInfo(indexInSeason);
                await _updateBiliDownloadEntryJson(entry);
                if (refresh) flagNotifier.refresh();
                return true;
              }
              indexInSeason++;
            }
          }
        }
        return true;
      }
    } catch (_) {
      if (kDebugMode) rethrow;
    }
    return false;
  }

  @protected
  Future<BiliDownloadMediaInfo> resolveMedia(BiliDownloadEntryInfo entry) {
    final attempt = _attempt;
    return DownloadHttp.getVideoUrl(
      isCurrent: () => _current(entry, attempt),
      entry: entry,
      ep: entry.ep,
      source: entry.source,
      pageData: entry.pageData,
    );
  }

  Future<void> _startDownload(BiliDownloadEntryInfo entry, int attempt) async {
    if (!_current(entry, attempt)) return;
    try {
      final ready = entry.audioOnly || await downloadDanmaku(entry: entry);
      if (!_current(entry, attempt)) return;
      if (!ready) {
        _updateCurStatus(DownloadStatus.failDanmaku);
        nextDownload();
        return;
      }

      // ugc segments
      if (entry.pageData != null && Pref.enableSponsorBlock) {
        try {
          await updateUgcSegments(entry, attempt: attempt);
        } catch (error) {
          if (kDebugMode) debugPrint('Download segments unavailable: $error');
        }
      }

      if (!_current(entry, attempt)) return;
      _updateCurStatus(DownloadStatus.getPlayUrl);

      final noSegmentBefore = entry.segments == null;
      final noVolumeBefore = entry.volume == null;

      final qaBefore = entry.preferedVideoQuality;
      final mediaFileInfo = await resolveMedia(entry);
      if (!_current(entry, attempt)) return;
      if (qaBefore != entry.preferedVideoQuality) waitDownloadQueue.refresh();

      await Future.wait([
        _downloadCover(entry: entry, attempt: attempt),
        if (cachePlayInfo) updatePlayInfo(entry, attempt: attempt),
      ]);

      await _commit(entry, attempt, () async {
        // pgc segments, volume
        if ((noSegmentBefore && entry.segments != null) ||
            (noVolumeBefore && entry.volume != null)) {
          await _updateBiliDownloadEntryJson(entry);
        }
        final videoDir = Directory(
          path.join(entry.entryDirPath, entry.typeTag),
        );
        await videoDir.create(recursive: true);
        await _startTracks(entry, mediaFileInfo, videoDir);
      });
    } catch (e, s) {
      await _commit(entry, attempt, () async {
        await _stopTracks(isDelete: false);
        _updateCurStatus(e is DownloadStatus ? e : DownloadStatus.failPlayUrl);
        nextDownload();
        if (kDebugMode) debugPrint('get download url error: $e\n\n$s');
      });
    }
  }

  Future<void> _startTracks(
    BiliDownloadEntryInfo entry,
    BiliDownloadMediaInfo mediaFileInfo,
    Directory videoDir,
  ) async {
    final mediaJsonFile = File(path.join(videoDir.path, _indexFile));
    late final DownloadManager video;
    void done([Object? error]) {
      if (!identical(_downloadManager, video)) return;
      unawaited(
        _downloadLock.synchronized(() async {
          if (!identical(_downloadManager, video)) return;
          final audio = _audioDownloadManager;
          if (error != null) {
            final failed = video.status == DownloadStatus.failDownload
                ? DownloadStatus.failDownload
                : DownloadStatus.failDownloadAudio;
            await _stopTracks(isDelete: false);
            _updateCurStatus(failed);
            nextDownload();
          } else if (video.status == DownloadStatus.completed) {
            entry.downloadedBytes = entry.totalBytes = video.savedBytes!;
            if (audio == null || audio.status == DownloadStatus.completed) {
              await _completeDownload(mediaJsonFile, mediaFileInfo);
            } else if (audio.status == DownloadStatus.downloading) {
              _updateCurStatus(DownloadStatus.audioDownloading);
            }
          }
        }),
      );
    }

    void receive(int progress, int total) {
      if (!identical(_downloadManager, video) ||
          video.status != DownloadStatus.downloading) {
        return;
      }
      if (total > 0) entry.totalBytes = total;
      entry
        ..downloadedBytes = progress
        ..status = DownloadStatus.downloading;
      curDownload.refresh();
    }

    switch (mediaFileInfo) {
      case Type1 mediaFileInfo:
        final first = mediaFileInfo.segmentList.first;
        _downloadManager = video = createManager(
          representation: jsonEncode([
            entry.cid,
            mediaFileInfo.quality,
            mediaFileInfo.videoCodecId,
            first.bytes,
            first.md5,
            Uri.parse(first.url).path,
          ]),
          url: first.url,
          path: path.join(videoDir.path, PathUtils.videoNameType1),
          onReceiveProgress: receive,
          onDone: done,
        );
        break;
      case Type2 mediaFileInfo:
        final first = mediaFileInfo.video.first;
        entry.pageData
          ?..width = first.width
          ..height = first.height;
        entry.ep
          ?..width = first.width
          ..height = first.height;
        await _updateBiliDownloadEntryJson(entry);
        _downloadManager = video = createManager(
          representation: first.resumeKey(entry.cid),
          url: first.baseUrl,
          path: path.join(videoDir.path, PathUtils.videoNameType2),
          onReceiveProgress: receive,
          onDone: done,
        );
        final audio = mediaFileInfo.audio;
        if (audio != null && audio.isNotEmpty) {
          _audioDownloadManager = createManager(
            representation: audio.first.resumeKey(entry.cid),
            url: audio.first.baseUrl,
            path: path.join(videoDir.path, PathUtils.audioNameType2),
            onReceiveProgress: null,
            onDone: done,
          );
        }
        break;
      default:
        throw StateError('Missing download media');
    }
  }

  Future<void> _updateBiliDownloadEntryJson(BiliDownloadEntryInfo entry) {
    final entryJsonFile = File(path.join(entry.entryDirPath, _entryFile));
    return entryJsonFile.writeAsString(jsonEncode(entry.toJson()));
  }

  @protected
  DownloadManager createManager({
    required String representation,
    required String url,
    required String path,
    required void Function(int, int)? onReceiveProgress,
    required void Function([Object? error]) onDone,
  }) => DownloadManager(
    representation: representation,
    url: url,
    path: path,
    onReceiveProgress: onReceiveProgress,
    onDone: onDone,
  );

  Future<void> _completeDownload(
    File index,
    BiliDownloadMediaInfo media,
  ) async {
    final entry = curDownload.value;
    if (entry == null || entry.isCompleted) return;
    entry
      ..downloadedBytes = entry.totalBytes
      ..isCompleted = true;
    try {
      final pending = File('${index.path}.pending');
      await pending.writeAsString(jsonEncode(media.toJson()), flush: true);
      await pending.rename(index.path);
      await _updateBiliDownloadEntryJson(entry);
    } on FileSystemException {
      entry.isCompleted = false;
      if (identical(curDownload.value, entry)) {
        await _stopTracks(isDelete: false);
        _updateCurStatus(DownloadStatus.failDownload);
        nextDownload();
      }
      return;
    }
    if (!identical(curDownload.value, entry)) return;
    entry.status = DownloadStatus.completed;
    waitDownloadQueue.remove(entry);
    downloadList.insert(0, entry);
    flagNotifier.refresh();
    _curCid = null;
    curDownload.value = null;
    _downloadManager = null;
    _audioDownloadManager = null;
    nextDownload();
  }

  void nextDownload() {
    unawaited(_queueDownload(null, onlyIfIdle: true));
  }

  Future<void> _detachCurrent() async {
    await _stopTracks(isDelete: true);
    _curCid = null;
    curDownload.value = null;
  }

  Future<void> deleteDownload({
    required BiliDownloadEntryInfo entry,
    bool removeList = false,
    bool removeQueue = false,
    bool refresh = true,
    bool downloadNext = true,
  }) => _downloadLock.synchronized(() async {
    final current = identical(curDownload.value, entry);
    // Equality is by cid. A delayed delete must not remove a new incarnation.
    if (!current &&
        !downloadList.any((item) => identical(item, entry)) &&
        !waitDownloadQueue.any((item) => identical(item, entry))) {
      return;
    }
    if (current) await _detachCurrent();
    await Directory(entry.entryDirPath).tryDel(recursive: true);
    // Non-recursive: never remove a sibling created during deletion.
    await Directory(entry.pageDirPath).tryDel();
    if (removeList || entry.isCompleted) downloadList.remove(entry);
    if (removeQueue || !entry.isCompleted) waitDownloadQueue.remove(entry);
    if (refresh) flagNotifier.refresh();
    if (current && downloadNext) nextDownload();
  });

  Future<void> deletePage({
    required String pageDirPath,
    bool refresh = true,
  }) => _downloadLock.synchronized(() async {
    final current = curDownload.value;
    final active = current?.pageDirPath == pageDirPath;
    final advance = active && current!.status.isDownloading;
    if (active) await _detachCurrent();
    await Directory(pageDirPath).tryDel(recursive: true);
    downloadList.removeWhere((e) => e.pageDirPath == pageDirPath);
    waitDownloadQueue.removeWhere((e) => e.pageDirPath == pageDirPath);
    if (refresh) flagNotifier.refresh();
    if (advance) nextDownload();
  });

  Future<void> cancelDownload({
    required bool isDelete,
    bool downloadNext = true,
  }) async {
    final entry = curDownload.value;
    if (entry == null) return;
    if (isDelete) {
      return deleteDownload(
        entry: entry,
        removeQueue: true,
        downloadNext: downloadNext,
      );
    }
    final attempt = _attempt;
    await _downloadLock.synchronized(() async {
      if (!_current(entry, attempt)) {
        return;
      }
      await _stopTracks(isDelete: false);
      _updateCurStatus(DownloadStatus.pause);
      try {
        await _updateBiliDownloadEntryJson(entry);
      } on FileSystemException {
        _updateCurStatus(DownloadStatus.failDownload);
      }
      if (downloadNext) nextDownload();
    });
  }
}

typedef SetNotifier = Set<VoidCallback>;

extension SetNotifierExt on SetNotifier {
  void refresh() {
    for (final i in this) {
      i();
    }
  }
}

extension on Type2File {
  String resumeKey(int cid) => jsonEncode([
    cid,
    id,
    codecid,
    bandwidth,
    frameRate,
    width,
    height,
    size,
    md5,
    Uri.parse(baseUrl).path,
  ]);
}
