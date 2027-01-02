import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/cdn_type.dart';
import 'package:PiliPlus/models/common/video/video_decode_type.dart';
import 'package:PiliPlus/models/video/play/url.dart'
    show AudioItem, VideoItem, FormatItem;
import 'package:PiliPlus/models_new/live/live_room_play_info/codec.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;

(String userAgent, String? referer) playerHeaders(bool grpc) {
  if (grpc) return const (Constants.userAgentApp, null);
  return const (BrowserUa.pc, HttpString.baseUrl);
}

abstract final class VideoUtils {
  static CDNService cdnService = Pref.defaultCDNService;
  static String? liveCdnUrl = Pref.liveCdnUrl;
  static bool disableAudioCDN = Pref.disableAudioCDN;

  static const _proxyTf = 'proxy-tf-all-ws.bilivideo.com';

  static final _mirrorRegex = RegExp(
    r'^https?://(?:upos-\w+-(?!302)\w+|(?:upos|proxy)-tf-[^/]+)\.(?:bilivideo|akamaized)\.(?:com|net)(?::\d{1,5})?/upgcxcode',
  );

  static final _mCdnTfRegex = RegExp(
    r'^https?://(?:(?:(?:\d{1,3}\.){3}\d{1,3}|[^/]+\.mcdn\.bilivideo\.(?:com|cn|net))(?:\:\d{1,5})?/v\d/resource)',
  );

  static bool isAkamaiUrl(String url) =>
      Uri.tryParse(url)?.host == CDNService.akamai.host;

  /// Akamai 节点拒绝开放式 Range 请求（如 bytes=0- 或不带 Range 返回 403），
  /// 需要让 FFmpeg 使用有界分段请求；该选项对同一条目所有轨道生效，
  /// 因此仅在实际使用的轨道全部为 Akamai 地址时启用。
  static bool needsAkamaiBoundedRange(
    String videoSource,
    String? audioSource, {
    bool onlyAudio = false,
  }) {
    final useAudioOnly =
        onlyAudio && audioSource != null && audioSource.isNotEmpty;
    final video = useAudioOnly ? audioSource : videoSource;
    final audio = useAudioOnly ? null : audioSource;
    if (!isAkamaiUrl(video)) return false;
    return audio == null || audio.isEmpty || isAkamaiUrl(audio);
  }

  static String getCdnUrl(
    Iterable<String> urls, {
    CDNService? defaultCDNService,
    bool isAudio = false,
  }) {
    defaultCDNService ??= cdnService;

    if (defaultCDNService == CDNService.baseUrl) {
      return urls.first;
    }

    if (defaultCDNService == CDNService.akamai &&
        !(isAudio && disableAudioCDN)) {
      // Akamai URLs have their own signature (e.g. hdnts). Replacing another
      // CDN's host preserves the wrong signature and results in HTTP 403.
      // Keep the API-provided URL intact, including its encoded query string.
      return urls.firstWhere(
        (url) => Uri.tryParse(url)?.host == CDNService.akamai.host,
        orElse: () => urls.first,
      );
    }

    String? mcdnTf;
    String? mcdnUpgcxcode;

    String last = '';
    for (final url in urls) {
      last = url;
      if (_mirrorRegex.hasMatch(url)) {
        final uri = Uri.parse(url);
        if (uri.queryParameters['os'] == 'mcdn') {
          // upos-sz-mirrorcoso1.bilivideo.com os=mcdn
          mcdnUpgcxcode = url;
        } else {
          if (defaultCDNService == CDNService.backupUrl ||
              (isAudio && disableAudioCDN)) {
            // Keep the signed host, but normalize an explicit port
            // (e.g. :4483) to 443.
            return uri.hasPort ? uri.replace(port: 443).toString() : url;
          }
          return uri
              .replace(host: defaultCDNService.host, port: 443)
              .toString();
        }
      }

      if (_mCdnTfRegex.hasMatch(url)) {
        mcdnTf = url;
        continue;
      }

      // upos-\w*-302.* & bcache & mcdn host but upgcxcode path
      if (url.contains('/upgcxcode/')) {
        mcdnUpgcxcode = url;
        continue;
      }

      // may be deprecated
      if (url.contains('szbdyd.com')) {
        final uri = Uri.parse(url);
        final hostname =
            uri.queryParameters['xy_usource'] ?? defaultCDNService.host;
        return uri
            .replace(scheme: 'https', host: hostname, port: 443)
            .toString();
      }

      if (kDebugMode) {
        debugPrint('unknown cdn type: $url');
      }
    }

    return mcdnUpgcxcode == null
        ? mcdnTf == null
              ? last
              : Uri(
                  scheme: 'https',
                  host: _proxyTf,
                  queryParameters: {'url': mcdnTf},
                ).toString()
        : Uri.parse(mcdnUpgcxcode)
              .replace(
                host: defaultCDNService.host ?? CDNService.ali.host,
                port: 443,
              )
              .toString();
  }

  static String getLiveCdnUrl(CodecItem e, {int index = 0}) {
    final urlInfo = e.urlInfo.getOrFirst(index);
    return (liveCdnUrl ?? urlInfo.host) + e.baseUrl + urlInfo.extra;
  }

  static int _findAvailableVideoQuality(
    List<VideoItem> videoList,
    List<int>? acceptQuality,
    int preferQuality,
  ) {
    if (videoList.any((e) => e.id == preferQuality)) return preferQuality;
    final highestVideoQa = videoList.first.id;
    if (preferQuality >= highestVideoQa) {
      return highestVideoQa;
    }

    if (acceptQuality != null && acceptQuality.isNotEmpty) {
      final target = acceptQuality.findTargetMedia((e) => e, preferQuality);
      if (videoList.any((video) => video.id == target)) return target;
    }

    return videoList.findTargetMedia((e) => e.id, preferQuality).id;
  }

  // support_formats may advertise a codec without a matching DASH track, or
  // omit a track supplied by the second request for additional qualities.
  static Map<VideoDecodeFormatType, VideoItem> tracksForQuality(
    Iterable<VideoItem> videoList,
    int quality,
  ) {
    final tracks = <VideoDecodeFormatType, VideoItem>{};
    for (final video in videoList) {
      if (video.id != quality) continue;
      final codec = video.codecs;
      if (codec == null) continue;
      for (final format in VideoDecodeFormatType.values) {
        if (format.codes.any(codec.startsWith)) {
          tracks.putIfAbsent(format, () => video);
          break;
        }
      }
    }
    return tracks;
  }

  static (VideoDecodeFormatType?, VideoItem) selectTrack(
    List<VideoItem> videos,
    int quality,
    List<VideoDecodeFormatType> preferred, {
    VideoDecodeFormatType? manual,
  }) {
    final tracks = tracksForQuality(videos, quality);
    // Keep a playable stream even if the service omits or adds a codec name.
    if (tracks.isEmpty) {
      return (null, videos.firstWhere((video) => video.id == quality));
    }
    if (manual != null && tracks.containsKey(manual)) {
      return (manual, tracks[manual]!);
    }
    final selected = preferred.firstWhere(
      tracks.containsKey,
      orElse: () => tracks.keys.first,
    );
    return (selected, tracks[selected]!);
  }

  static (
    int targetQuality,
    FormatItem targetFormat,
    VideoDecodeFormatType? targetDecode,
    VideoItem targetVideo,
  )
  findTargetVideo(
    List<VideoItem> videoList,
    int preferQuality,
    List<int>? acceptQuality,
    List<FormatItem> supportFormats,
    List<VideoDecodeFormatType> preferCodecs,
  ) {
    assert(videoList.isNotEmpty);

    final targetQuality = _findAvailableVideoQuality(
      videoList,
      acceptQuality,
      preferQuality,
    );

    final targetFormat = supportFormats.firstWhere(
      (e) => e.quality == targetQuality,
      orElse: () => FormatItem(quality: targetQuality),
    );

    final (targetDecode, targetVideo) = selectTrack(
      videoList,
      targetQuality,
      preferCodecs,
    );

    return (targetVideo.id, targetFormat, targetDecode, targetVideo);
  }

  static AudioItem findTargetAudio(
    List<AudioItem> audioList,
    int preferQuality,
  ) {
    assert(audioList.isNotEmpty);

    final preferredRank = AudioQuality.fromCode(preferQuality).rank;
    return audioList.findTargetMedia(
      (audio) => AudioQuality.fromCode(audio.id).rank,
      preferredRank,
    );
  }
}
