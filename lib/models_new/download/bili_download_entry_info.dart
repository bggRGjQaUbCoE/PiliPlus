import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/video/play/url.dart' show Volume;
import 'package:PiliPlus/models_new/download/download_info.dart';
import 'package:PiliPlus/models_new/sponsor_block/segment_item.dart';
import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';
import 'package:PiliPlus/models_new/video/video_play_info/subtitle.dart';
import 'package:PiliPlus/models_new/video/video_play_info/view_point.dart';
import 'package:PiliPlus/pages/audio/view.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart'
    show MultiSelectData;
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:get/route_manager.dart';
import 'package:material_ui/material_ui.dart';

int downloadEntrySort(BiliDownloadEntryInfo a, BiliDownloadEntryInfo b) {
  return a.sortKey.compareTo(b.sortKey);
}

class BiliDownloadEntryInfo with MultiSelectData {
  int mediaType;
  bool hasDashAudio;
  bool audioOnly;
  bool isCompleted;
  int totalBytes;
  int downloadedBytes;
  final String title;
  String? typeTag;
  final String cover;
  int? videoQuality;
  int? audioQuality;
  int preferedVideoQuality;
  int? preferedAudioQuality;
  String qualityPithyDescription;
  String? audioQualityPithyDescription;
  final int guessedTotalBytes;
  int totalTimeMilli;
  final int danmakuCount;
  final int timeUpdateStamp;
  final int timeCreateStamp;
  final bool canPlayInAdvance;
  bool interruptTransformTempFile;
  final int avid;
  final int? spid;
  final String bvid;
  final int? ownerId;
  final String? ownerName;
  PageInfo? pageData;
  final String? seasonId; // pgc
  final SourceInfo? source;
  EpInfo? ep;
  List<SegmentItemModel>? segments;
  SeasonInfo? seasonInfo;
  List<Subtitle>? subtitles;
  List<ViewPoint>? viewPoints;
  Volume? volume;

  late String pageDirPath;
  late String entryDirPath;
  late DownloadStatus status = .wait;

  int get cid => source?.cid ?? pageData!.cid;

  String get pageId => seasonId ?? avid.toString();

  int get sortKey => ep?.sortIndex ?? pageData!.page;

  String get showTitle {
    if (pageData case PageInfo(:final part)) {
      return part != null && part.isNotEmpty ? part : title;
    }
    if (ep case final ep?) {
      return ep.showTitle ?? '${ep.index} ${ep.indexTitle}';
    }
    return title;
  }

  Widget get qaBadge {
    final String badge;
    if (audioOnly) {
      badge = '音频';
    } else {
      badge = videoQuality != null
          ? VideoQuality.safeFromCode(videoQuality!)?.shortDesc ??
                qualityPithyDescription
          : qualityPithyDescription;
    }
    return PBadge(
      text: badge,
      right: 6.0,
      top: 6.0,
      type: .gray,
    );
  }

  DownloadPageInfo toDownloadPageInfo(String pageId, {int? sortKey}) =>
      DownloadPageInfo(
        pageId: pageId,
        dirPath: pageDirPath,
        title: title,
        cover: cover,
        sortKey: sortKey ?? this.sortKey,
        seasonType: ep?.seasonType,
        entries: [this],
      );

  void toVideoPage() {
    if (ep case final ep?) {
      if (ep.from == VideoType.pugv.name) {
        PageUtils.viewPugv(
          seasonId: seasonId,
          epId: ep.episodeId,
        );
      } else {
        PageUtils.viewPgc(
          seasonId: seasonId,
          epId: ep.episodeId,
        );
      }
      return;
    }
    PageUtils.toVideoPage(
      aid: avid,
      bvid: bvid,
      cid: cid,
      epId: ep?.episodeId,
      title: title,
      cover: cover,
      dimension: pageData?.dimension,
    );
  }

  void toAudioPage() {
    AudioPage.toAudioPage(offline: true, cid: cid);
  }

  Widget moreBtn(ColorScheme colorScheme) => SizedBox(
    width: 29,
    height: 29,
    child: PopupMenuButton(
      padding: EdgeInsets.zero,
      position: PopupMenuPosition.under,
      icon: Icon(
        Icons.more_vert_outlined,
        color: colorScheme.outline,
        size: 18,
      ),
      itemBuilder: (_) => [
        PopupMenuItem(
          height: 38,
          onTap: toAudioPage,
          child: const Text('听音频', style: TextStyle(fontSize: 13)),
        ),
        PopupMenuItem(
          height: 38,
          onTap: toVideoPage,
          child: const Text('查看详情页', style: TextStyle(fontSize: 13)),
        ),
        if (PlatformUtils.isDesktop)
          PopupMenuItem(
            height: 38,
            child: const Text('打开本地文件夹', style: TextStyle(fontSize: 13)),
            onTap: () => PathUtils.openDir(entryDirPath),
          )
        else
          PopupMenuItem(
            height: 38,
            child: const Text('复制缓存路径', style: TextStyle(fontSize: 13)),
            onTap: () => Utils.copyText(entryDirPath),
          ),
        if (ownerId case final mid?)
          PopupMenuItem(
            height: 38,
            child: Text(
              '访问${ownerName != null ? '：$ownerName' : '用户主页'}',
              style: const TextStyle(fontSize: 13),
            ),
            onTap: () => Get.toNamed('/member?mid=$mid'),
          ),
      ],
    ),
  );

  BiliDownloadEntryInfo({
    this.mediaType = 1,
    this.hasDashAudio = false,
    this.audioOnly = false,
    required this.isCompleted,
    required this.totalBytes,
    required this.downloadedBytes,
    required this.title,
    this.typeTag,
    required this.cover,
    this.videoQuality,
    this.audioQuality,
    required this.preferedVideoQuality,
    this.preferedAudioQuality,
    this.qualityPithyDescription = '',
    this.audioQualityPithyDescription,
    required this.guessedTotalBytes,
    required this.totalTimeMilli,
    required this.danmakuCount,
    this.timeUpdateStamp = 0,
    this.timeCreateStamp = 0,
    this.canPlayInAdvance = false,
    this.interruptTransformTempFile = false,
    required this.avid,
    this.spid,
    required this.bvid,
    this.ownerId,
    this.ownerName,
    this.pageData,
    this.seasonId,
    this.source,
    this.ep,
    this.segments,
    this.seasonInfo,
    this.subtitles,
    this.viewPoints,
    this.volume,
  });

  factory BiliDownloadEntryInfo.fromJson(
    Map<String, dynamic> json,
    String entryDirPath,
  ) => BiliDownloadEntryInfo(
    mediaType: json['media_type'] as int,
    hasDashAudio: json['has_dash_audio'] as bool,
    audioOnly: json['audio_only'] ?? false,
    isCompleted: json['is_completed'] as bool,
    totalBytes: json['total_bytes'] as int,
    downloadedBytes: json['downloaded_bytes'] as int,
    title: json['title'] as String,
    typeTag: json['type_tag'] as String?,
    cover: json['cover'] as String,
    videoQuality: json['video_quality'] as int?,
    audioQuality: json['audio_quality'] as int?,
    preferedVideoQuality: json['prefered_video_quality'] as int,
    preferedAudioQuality: json['prefered_audio_quality'] as int?,
    qualityPithyDescription: json['quality_pithy_description'] as String,
    audioQualityPithyDescription:
        json['audio_quality_pithy_description'] as String?,
    guessedTotalBytes: json['guessed_total_bytes'] as int,
    totalTimeMilli: json['total_time_milli'] as int,
    danmakuCount: json['danmaku_count'] as int,
    timeUpdateStamp: json['time_update_stamp'] as int,
    timeCreateStamp: json['time_create_stamp'] as int,
    canPlayInAdvance: json['can_play_in_advance'] as bool,
    interruptTransformTempFile: json['interrupt_transform_temp_file'] as bool,
    avid: json['avid'] as int,
    spid: json['spid'] as int?,
    bvid: json['bvid'] as String,
    ownerId: json['owner_id'] as int?,
    ownerName: json['owner_name'] as String?,
    pageData: json['page_data'] != null
        ? PageInfo.fromJson(json['page_data'] as Map<String, dynamic>)
        : null,
    seasonId: json['season_id'] is int
        ? json['season_id'].toString()
        : json['season_id'] as String?,
    source: json['source'] != null
        ? SourceInfo.fromJson(json['source'] as Map<String, dynamic>)
        : null,
    ep: json['ep'] != null
        ? EpInfo.fromJson(json['ep'] as Map<String, dynamic>)
        : null,
    segments: SegmentItemModel.fromCache(json['segments']),
    seasonInfo: json['season_info'] != null
        ? SeasonInfo.fromJson(json['season_info'] as Map<String, dynamic>)
        : null,
    subtitles: LocalSubtitle.fromCache(json['subtitles'], entryDirPath),
    viewPoints: ViewPoint.fromCache(json['view_points']),
    volume: .fromCache(json['volume']),
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'media_type': mediaType,
    'has_dash_audio': hasDashAudio,
    'audio_only': audioOnly,
    'is_completed': isCompleted,
    'total_bytes': totalBytes,
    'downloaded_bytes': downloadedBytes,
    'title': title,
    'type_tag': ?typeTag,
    'cover': cover,
    'video_quality': ?videoQuality,
    'audio_quality': ?audioQuality,
    'prefered_video_quality': preferedVideoQuality,
    'prefered_audio_quality': ?preferedAudioQuality,
    'quality_pithy_description': qualityPithyDescription,
    'audio_quality_pithy_description': ?audioQualityPithyDescription,
    'guessed_total_bytes': guessedTotalBytes,
    'total_time_milli': totalTimeMilli,
    'danmaku_count': danmakuCount,
    'time_update_stamp': timeUpdateStamp,
    'time_create_stamp': timeCreateStamp,
    'can_play_in_advance': canPlayInAdvance,
    'interrupt_transform_temp_file': interruptTransformTempFile,
    'avid': avid,
    'spid': ?spid,
    'bvid': bvid,
    'owner_id': ownerId,
    'owner_name': ownerName,
    'page_data': ?pageData?.toJson(),
    'season_id': ?seasonId,
    'source': ?source?.toJson(),
    'ep': ?ep?.toJson(),
    'segments': ?segments?.map((e) => e.toJson()).toList(),
    'season_info': ?seasonInfo?.toJson(),
    'subtitles': ?subtitles?.map((e) => e.toJson()).toList(),
    'view_points': ?viewPoints?.map((e) => e.toJson()).toList(),
    'volume': ?volume?.toJson(),
  };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is BiliDownloadEntryInfo) {
      return cid == other.cid;
    }
    return false;
  }

  @override
  int get hashCode => cid.hashCode;
}

class SeasonInfo {
  final int index;
  final int id;
  final String title;
  final String cover;
  final int mid;
  final String uname;

  SeasonInfo({
    required this.index,
    required this.id,
    required this.title,
    required this.cover,
    required this.mid,
    required this.uname,
  });

  factory SeasonInfo.fromJson(Map<String, dynamic> json) => SeasonInfo(
    index: json['index'] as int,
    id: json['id'] as int,
    title: json['title'] as String,
    cover: json['cover'] as String,
    mid: json['mid'] as int,
    uname: json['uname'] as String,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'index': index,
    'id': id,
    'title': title,
    'cover': cover,
    'mid': mid,
    'uname': uname,
  };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is SeasonInfo) {
      return id == other.id;
    }
    return false;
  }

  @override
  int get hashCode => id.hashCode;
}

class PageInfo {
  final int cid;
  final int page;
  final String? from;
  final String? part;
  final String? vid;
  final bool hasAlias;
  final int tid;
  int width;
  int height;
  final int rotate;
  final String? downloadTitle;
  final String? downloadSubtitle;

  bool get isCacheWidth => width <= height;

  Dimension get dimension =>
      Dimension(rotate: rotate == 1, width: width, height: height);

  PageInfo({
    required this.cid,
    required this.page,
    this.from,
    this.part,
    this.vid,
    required this.hasAlias,
    required this.tid,
    this.width = 0,
    this.height = 0,
    this.rotate = 0,
    this.downloadTitle,
    this.downloadSubtitle,
  });

  factory PageInfo.fromJson(Map<String, dynamic> json) => PageInfo(
    cid: json['cid'] as int,
    page: json['page'] as int,
    from: json['from'] as String?,
    part: json['part'] as String?,
    vid: json['vid'] as String?,
    hasAlias: json['has_alias'] as bool,
    tid: json['tid'] as int,
    width: json['width'] as int,
    height: json['height'] as int,
    rotate: json['rotate'] as int,
    downloadTitle: json['download_title'] as String?,
    downloadSubtitle: json['download_subtitle'] as String?,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'cid': cid,
    'page': page,
    'from': ?from,
    'part': ?part,
    'vid': ?vid,
    'has_alias': hasAlias,
    'tid': tid,
    'width': width,
    'height': height,
    'rotate': rotate,
    'download_title': downloadTitle,
    'download_subtitle': downloadSubtitle,
  };
}

class SourceInfo {
  final int avId;
  final int cid;

  SourceInfo({
    required this.avId,
    required this.cid,
  });

  factory SourceInfo.fromJson(Map<String, dynamic> json) => SourceInfo(
    avId: json['av_id'] as int,
    cid: json['cid'] as int,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'av_id': avId,
    'cid': cid,
  };
}

class EpInfo {
  final int avId;
  final int page;
  final int danmaku;
  final String cover;
  final int episodeId;
  final String index;
  final String indexTitle;
  final String? showTitle;
  final String from;
  final int seasonType;
  int width;
  int height;
  final int rotate;
  final String link;
  final String bvid;
  final int sortIndex;

  EpInfo({
    required this.avId,
    required this.page,
    required this.danmaku,
    required this.cover,
    required this.episodeId,
    required this.index,
    required this.indexTitle,
    this.showTitle,
    required this.from,
    required this.seasonType,
    required this.width,
    required this.height,
    required this.rotate,
    this.link = '',
    this.bvid = '',
    this.sortIndex = 0,
  });

  factory EpInfo.fromJson(Map<String, dynamic> json) => EpInfo(
    avId: json['av_id'] as int,
    page: json['page'] as int,
    danmaku: json['danmaku'] as int,
    cover: json['cover'] as String,
    episodeId: json['episode_id'] as int,
    index: json['index'] as String,
    indexTitle: json['index_title'] as String,
    showTitle: json['show_title'] as String?,
    from: json['from'] as String,
    seasonType: json['season_type'] as int,
    width: json['width'] as int,
    height: json['height'] as int,
    rotate: json['rotate'] as int,
    link: json['link'] as String,
    bvid: json['bvid'] as String,
    sortIndex: json['sort_index'] as int,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'av_id': avId,
    'page': page,
    'danmaku': danmaku,
    'cover': cover,
    'episode_id': episodeId,
    'index': index,
    'index_title': indexTitle,
    'show_title': showTitle,
    'from': from,
    'season_type': seasonType,
    'width': width,
    'height': height,
    'rotate': rotate,
    'link': link,
    'bvid': bvid,
    'sort_index': sortIndex,
  };
}

enum DownloadStatus {
  downloading('正在下载'),
  audioDownloading('正在下载音频'),
  getDanmaku('获取弹幕'),
  getPlayUrl('获取播放地址'),
  //
  completed('下载完成'),
  failDownload('下载失败'),
  failDownloadAudio('音频下载失败'),
  failDanmaku('获取弹幕失败'),
  failPlayUrl('获取播放地址失败'),
  noAudioFile('无独立音频文件'),
  pause('暂停中'),
  wait('等待中'),
  ;

  final String message;
  const DownloadStatus(this.message);

  bool get isDownloading => index <= 3;
}
