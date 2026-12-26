import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart';
import 'package:PiliPlus/models_new/video/video_detail/page.dart';
import 'package:PiliPlus/models_new/video/video_detail/section.dart';
import 'package:PiliPlus/models_new/video/video_detail/ugc_season.dart';
import 'package:PiliPlus/pages/video/introduction/local/controller.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';

class _Settings extends Fake implements Box<dynamic> {
  @override
  dynamic get(dynamic key, {dynamic defaultValue}) => defaultValue;
}

class _UgcController extends UgcIntroController {
  @override
  final cid = 1.obs;

  @override
  Future<bool> onChangeEpisode(
    BaseEpisodeItem episode, {
    bool isStein = false,
  }) async {
    cid.value = episode.cid!;
    return true;
  }
}

class _LocalController extends LocalIntroController {
  @override
  void playIndex(int index, {BiliDownloadEntryInfo? entry}) {
    this.index.value = index;
  }
}

class _Download extends Fake implements BiliDownloadEntryInfo {
  @override
  final int avid;
  @override
  final PageInfo? pageData;

  _Download(this.avid, int? page)
    : pageData = page == null
          ? null
          : PageInfo(cid: page, page: page, hasAlias: false, tid: 1);
}

void main() {
  setUpAll(() => GStorage.setting = _Settings());

  test('preserves saved playback mode indices', () {
    expect(PlayRepeat.values.take(5), [
      PlayRepeat.pause,
      PlayRepeat.listOrder,
      PlayRepeat.singleCycle,
      PlayRepeat.listCycle,
      PlayRepeat.autoPlayRelated,
    ]);
    expect(PlayRepeat.partsOnly.label, '传统连播模式');
  });

  test(
    'advances through parts and stops before the next video in a season',
    () {
      final controller = _UgcController();
      controller.videoDetail.value
        ..pages = [Part(cid: 1), Part(cid: 2), Part(cid: 3)]
        ..ugcSeason = UgcSeason(
          sections: [
            SectionItem(episodes: [EpisodeItem(cid: 1), EpisodeItem(cid: 4)]),
          ],
        );

      expect(controller.nextPart(), isTrue);
      expect(controller.cid.value, 2);
      expect(controller.nextPart(), isTrue);
      expect(controller.cid.value, 3);
      expect(controller.nextPart(), isFalse);
      expect(controller.cid.value, 3);
    },
  );

  test('uses the displayed part order and skips missing CIDs', () {
    final controller = _UgcController()..cid.value = 3;
    controller.videoDetail.value.pages = [Part(cid: 3), Part(), Part(cid: 1)];
    expect(controller.nextPart(), isTrue);
    expect(controller.cid.value, 1);
    expect(controller.nextPart(), isFalse);
  });

  test('stops for a single part or when the current part is unknown', () {
    final controller = _UgcController();
    expect(controller.nextPart(), isFalse);
    controller.videoDetail.value.pages = [Part(cid: 1)];
    expect(controller.nextPart(), isFalse);
    controller.videoDetail.value.pages = [Part(cid: 2), Part(cid: 3)];
    expect(controller.nextPart(), isFalse);
    expect(controller.cid.value, 1);
  });

  test('only plays downloaded parts belonging to the same video', () {
    final controller = _LocalController()
      ..list = RxList([_Download(1, 1), _Download(1, 2), _Download(2, 1)])
      ..index.value = 0;
    expect(controller.nextPart(), isTrue);
    expect(controller.index.value, 1);
    expect(controller.nextPart(), isFalse);
    expect(controller.index.value, 1);
  });

  test('does not advance episodes online or offline', () {
    expect(PgcIntroController().nextPart(), isFalse);
    final controller = _LocalController()
      ..list = RxList([_Download(1, null), _Download(1, null)])
      ..index.value = 0;
    expect(controller.nextPart(), isFalse);
    expect(controller.index.value, 0);
  });
}
