import 'dart:math' as math;

import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart'
    show BiliDownloadEntryInfo;
import 'package:PiliPlus/pages/audio/base_controller.dart';
import 'package:PiliPlus/pages/download/download/controller.dart';
import 'package:PiliPlus/pages/sponsor_block/block_mixin.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:get/get.dart';

class OfflineAudioController extends GetxController
    with
        GetSingleTickerProviderStateMixin,
        BlockConfigMixin,
        BlockMixin,
        BaseAudioController<BiliDownloadEntryInfo> {
  @override
  bool get isUgc => true;

  @override
  bool get isFileSource => true;

  @override
  void onInit() {
    super.onInit();
    final args = Get.arguments;
    playlist = args['playlist'] ?? Get.find<DownloadController>().episodes;
    final int index;
    if (args['index'] case final int i) {
      index = i;
    } else {
      final cid = args['cid'] as int;
      index = math.max(0, playlist!.indexWhere((e) => e.cid == cid));
    }
    playIndex(index);
  }

  @override
  void updateCurrItem(BiliDownloadEntryInfo item) {
    super.updateCurrItem(item);
    videoPlayerServiceHandler?.onVideoDetailChange(
      item,
      item.cid,
      hashCode.toString(),
    );
  }

  @override
  bool playNext() {
    if (index != null && playlist != null && player != null) {
      final next = index! + 1;
      if (next < playlist!.length) {
        playIndex(next);
        return true;
      }
    }
    return false;
  }

  @override
  bool playPrev() {
    if (index != null && playlist != null && player != null) {
      final prev = index! - 1;
      if (prev >= 0) {
        playIndex(prev);
        return true;
      }
    }
    return false;
  }

  @override
  void playIndex(int index) {
    if (index == this.index) return;
    this.index = index;
    final entry = playlist![index];
    final fileSource = FileSource(
      dir: entry.entryDirPath,
      typeTag: entry.typeTag!,
      isMp4: entry.mediaType == 1,
      hasDashAudio: entry.hasDashAudio,
    );
    updateCurrItem(entry);
    onOpenMedia(fileSource.audioSource ?? fileSource.videoSource)
        .whenComplete(() => _initLocalSkipIfNeeded(entry));
  }

  void _initLocalSkipIfNeeded(BiliDownloadEntryInfo entry) {
    if (enableBlock) {
      resetBlock();
      if (entry.segments case final list? when list.isNotEmpty) {
        handleSBData(list);
      }
    }
  }
}
