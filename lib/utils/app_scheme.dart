// ignore_for_file: constant_identifier_names

import 'dart:async' show StreamSubscription, unawaited;

import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/grpc/bilibili/app/listener/v1.pbenum.dart'
    show PlaylistSource;
import 'package:PiliPlus/http/search.dart';
import 'package:PiliPlus/models/common/fav_type.dart';
import 'package:PiliPlus/models/common/video/source_type.dart';
import 'package:PiliPlus/pages/article/view.dart';
import 'package:PiliPlus/pages/audio/view.dart';
import 'package:PiliPlus/pages/dynamics/widgets/vote.dart';
import 'package:PiliPlus/pages/fan/view.dart';
import 'package:PiliPlus/pages/follow/view.dart';
import 'package:PiliPlus/pages/follow_type/followed/view.dart';
import 'package:PiliPlus/pages/live/view.dart';
import 'package:PiliPlus/pages/rank/view.dart';
import 'package:PiliPlus/pages/subscription_detail/view.dart';
import 'package:PiliPlus/pages/video/reply_reply/view.dart';
import 'package:PiliPlus/utils/bili_utils.dart';
import 'package:PiliPlus/utils/desktop/window_controller.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/parse_string.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/reply_scheme_helper.dart';
import 'package:PiliPlus/utils/request_utils.dart';
import 'package:PiliPlus/utils/url_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

abstract final class PiliScheme {
  static late AppLinks appLinks;
  static StreamSubscription? listener;
  static final uriDigitRegExp = RegExp(r'/(\d+)');
  static final _prefixRegex = RegExp(r'^\S+://');

  static void init() {
    // Register our protocol only on Windows platform
    // registerProtocolHandler('bilibili');
    appLinks = AppLinks();

    listener?.cancel();
    listener = appLinks.uriLinkStream.listen(
      _onUriLink,
      onError: Utils.reportError,
    );
  }

  /// 深链回调的异常必须在这里收尾：`routePush` 是 async，异常落在返回的 Future
  /// 上而不是 stream 里，单靠 [StreamSubscription] 的 onError 收不到。
  static void _onUriLink(Uri uri) {
    unawaited(
      (PlatformUtils.isDesktop ? _desktopRoutePush(uri) : routePush(uri))
          .catchError((Object error, StackTrace stack) {
            Utils.reportError(error, stack);
            return false;
          }),
    );
  }

  static Future<bool> _desktopRoutePush(Uri uri) {
    WindowController.instance.window
      ?..show()
      ..focus();
    return routePush(uri);
  }

  static int? _videoProgress(Map<String, String> queryParameters) {
    if (queryParameters['start_progress'] case final p?) {
      return int.tryParse(p);
    } else if (queryParameters['dm_progress'] case final p?) {
      if (int.tryParse(p) case final progress?) {
        // 弹幕定位：与官方客户端一致，提前 3 秒
        return progress > 3000 ? progress - 3000 : 0;
      }
    } else if (queryParameters['t'] case final t0?) {
      if (double.tryParse(t0) case final t1?) {
        return (t1 * 1000).toInt();
      }
    }
    return null;
  }

  static Future<bool> routePushFromUrl(
    String url, {
    bool selfHandle = false,
    bool off = false,
    Map? parameters,
    int? businessId,
    int? oid,
  }) {
    try {
      if (url.startsWith('//')) {
        url = 'https:$url';
      } else if (!_prefixRegex.hasMatch(url)) {
        url = 'https://$url';
      }
      return routePush(
        Uri.parse(url),
        selfHandle: selfHandle,
        off: off,
        parameters: parameters,
        businessId: businessId,
        oid: oid,
      );
    } catch (_) {
      return Future.syncValue(false);
    }
  }

  /// 路由跳转
  static Future<bool> routePush(
    Uri uri, {
    bool selfHandle = false,
    bool off = false,
    Map? parameters,
    int? businessId,
    int? oid,
  }) async {
    // if (kDebugMode) debugPrint('onAppLink: $uri');

    final String scheme = uri.scheme;
    final String host = uri.host;
    final String path = uri.path;

    switch (scheme) {
      case 'bilibili':
        switch (host) {
          case 'root':
            Get.key.currentState!.popUntil(
              (Route<dynamic> route) => route.isFirst,
            );
            return true;
          case 'pgc':
            // bilibili://pgc/season/ep/123456?h5_awaken_params=random
            String? id = uriDigitRegExp.firstMatch(path)?.group(1);
            if (id != null) {
              bool isEp = path.contains('/ep/');
              final epId = isEp ? int.tryParse(id) : null;
              if (isEp && epId == null) return false;
              PageUtils.viewPgc(
                seasonId: isEp ? null : id,
                epId: epId,
                progress: _videoProgress(uri.queryParameters),
              );
              return true;
            }
            return false;
          case 'space':
            // bilibili://space/12345678?frommodule=XX&h5awaken=random
            String? mid = uriDigitRegExp.firstMatch(path)?.group(1);
            if (mid != null) {
              if (path.startsWith('/realname')) {
                RequestUtils.showUserRealName(mid);
                return true;
              }
              PageUtils.toDupNamed('/member?mid=$mid', off: off);
              return true;
            }
            return false;
          case 'video':
            // bilibili://video/12345678?page=0&h5awaken=random
            // bilibili://video/12345678?dm_progress=123000&cid=12345678&dmid=12345678
            // bilibili://video/{aid}/?comment_root_id=***&comment_secondary_id=***
            final queryParameters = uri.queryParameters;
            final (rootRpId, secondRpId) = parseCommentId(queryParameters);
            final aid = uriDigitRegExp.firstMatch(path)?.group(1);
            final bvid = IdUtils.bvRegex.firstMatch(path)?.group(0);
            final aidInt = aid != null ? int.tryParse(aid) : null;
            if (aidInt != null || bvid != null) {
              final cid = queryParameters['cid'];
              if (cid != null) {
                final cidInt = int.tryParse(cid);
                if (cidInt == null) return false;
                PageUtils.toVideoPage(
                  aid: aidInt,
                  bvid: bvid,
                  cid: cidInt,
                  progress: _videoProgress(queryParameters),
                  off: off,
                  rootRpId: rootRpId,
                  secondRpId: secondRpId,
                );
              } else {
                videoPush(
                  aidInt,
                  bvid,
                  off: off,
                  progress: _videoProgress(queryParameters),
                  rootRpId: rootRpId,
                  secondRpId: secondRpId,
                );
              }
              return true;
            }
            return false;
          case 'live':
            // bilibili://live/12345678?extra_jump_from=1&from=1&is_room_feed=1&h5awaken=random
            String? roomId = uriDigitRegExp.firstMatch(path)?.group(1);
            if (roomId != null) {
              final roomIdInt = int.tryParse(roomId);
              if (roomIdInt == null) return false;
              PageUtils.toLiveRoom(roomIdInt, off: off);
              return true;
            }
            return false;
          case 'bangumi':
            // bilibili://bangumi/season/12345678?h5_awaken_params=random
            if (path.startsWith('/season')) {
              String? seasonId = uriDigitRegExp.firstMatch(path)?.group(1);
              if (seasonId != null) {
                PageUtils.viewPgc(seasonId: seasonId, epId: null);
                return true;
              }
            }
            return false;
          case 'opus':
            bool hasMatch = _onPushDynDetail(uri, off);
            return hasMatch;
          case 'search':
            final keyword = uri.queryParameters['keyword'];
            if (keyword != null) {
              PageUtils.toDupNamed(
                '/searchResult',
                parameters: {'keyword': keyword},
                off: off,
              );
              return true;
            }
            Get.toNamed('/search');
            return true;
          case 'article':
            // bilibili://article/40679479?jump_opus=1&jump_opus_type=1&opus_type=article&h5awaken=random
            String? id = uriDigitRegExp.firstMatch(path)?.group(1);
            if (id != null) {
              ArticlePage.toArticlePage(
                id: id,
                type: .read,
                off: off,
              );
              return true;
            }
            return false;
          case 'comment':
            if (path.startsWith("/detail/") || path.startsWith("/msg_fold/")) {
              // bilibili://comment/detail/17/832703053858603029/238686570016/?subType=0&anchor=238686628816&showEnter=1&extraIntentId=0&scene=1&enterName=%E6%9F%A5%E7%9C%8B%E5%8A%A8%E6%80%81%E8%AF%A6%E6%83%85&enterUri=bilibili://following/detail/832703053858603029
              // bilibili://comment/msg_fold/1/22222/33333/11111/?enterUri=bilibili://video/22222 //(aid)
              // bilibili://comment/msg_fold/11/22222/33333/11111/?enterUri=bilibili://following/detail/44444 (dynId)
              final pathSegs = uri.pathSegments;
              final queryParams = uri.queryParameters;
              // 段数/数字先校验：截断或手改的深链在这里 `RangeError`/`FormatException`
              // 会冒到 uriLinkStream 的 zone（F3-05）。
              if (pathSegs.length < 4) return false;
              final type = int.tryParse(pathSegs[1]); // business_id
              final oid = pathSegs[2]; // subject_id
              final rootRpId = int.tryParse(pathSegs[3]); // root_id // target_id
              final oidInt = int.tryParse(oid);
              if (type == null || rootRpId == null || oidInt == null) {
                return false;
              }
              final anchor = queryParams['anchor']; // comment_secondary_id
              final secondRpId = anchor != null ? int.tryParse(anchor) : null;
              if (BiliUtils.isDynOrArticle(type)) {
                String? dynId;
                if (type == 17) {
                  dynId = oid;
                } else {
                  final enterUri = queryParams['enterUri'];
                  if (enterUri != null) {
                    dynId = uriDigitRegExp.firstMatch(enterUri)?.group(1);
                  }
                  if (dynId == null) return false;
                }
                PageUtils.pushDynFromId(
                  id: dynId,
                  rootRpId: rootRpId,
                  secondRpId: secondRpId,
                );
              } else {
                if (type == 1) {
                  videoPush(
                    oidInt,
                    null,
                    rootRpId: rootRpId,
                    secondRpId: secondRpId,
                  );
                } else {
                  // TODO:
                  final enterUri = queryParams['enterUri'];
                  VideoReplyReplyPanel.toReply(
                    oid: oidInt,
                    rootId: rootRpId,
                    rpId: secondRpId,
                    type: type,
                    uri: enterUri != null
                        ? Uri.parse(enterUri)
                        : const [11, 16, 17].contains(type)
                        ? Uri(
                            scheme: 'bilibili',
                            host: 'following',
                            path: 'detail/$oid',
                          )
                        : null,
                  );
                }
              }
              return true;
            }
            return false;
          case 'following':
            // businessId == 17 => dynId == oid
            // bilibili://following/detail/832703053858603029 (dynId)
            // bilibili://following/detail/12345678?comment_root_id=654321\u0026comment_on=1
            String? cvid = RegExp(
              r'^/detail/cv(\d+)',
              caseSensitive: false,
            ).matchAsPrefix(path)?.group(1);
            if (cvid != null) {
              ArticlePage.toArticlePage(
                id: cvid,
                type: .read,
                off: off,
              );
              return true;
            }
            if ((oid != null || BiliUtils.isDynOrArticle(businessId)) &&
                path.startsWith("/detail/")) {
              final queryParameters = uri.queryParameters;
              final dynId = uriDigitRegExp.firstMatch(path)?.group(1);
              final (rootRpId, secondRpId) = parseCommentId(queryParameters);
              if (dynId != null && rootRpId != null) {
                PageUtils.pushDynFromId(
                  id: dynId,
                  rootRpId: rootRpId,
                  secondRpId: secondRpId,
                );
                return true;
              }
            }
            return _onPushDynDetail(uri, off);
          case 'album':
            String? rid = uriDigitRegExp.firstMatch(path)?.group(1);
            if (rid != null) {
              PageUtils.pushDynFromId(rid: rid, off: off);
              return true;
            }
            return false;
          case 'medialist':
            String? mediaId = uriDigitRegExp.firstMatch(path)?.group(1);
            if (mediaId != null) {
              PageUtils.toDupNamed(
                '/favDetail',
                parameters: {
                  'mediaId': mediaId,
                  'heroTag': Utils.makeHeroTag(mediaId),
                },
                off: off,
              );
              return true;
            }
            return false;
          // bilibili://browser/?url=https%3A%2F%2Fwww.bilibili.com%2F
          case 'browser':
            if (selfHandle) return false;
            final url = uri.queryParameters['url'];
            if (url != null) {
              _toWebview(url, off, parameters);
              return true;
            }
            return false;
          case bilibili_m:
            // bilibili://m.bilibili.com/topic-detail?topic_id=1028161&frommodule=H5&h5awaken=xxx
            final id = uri.queryParameters['topic_id'];
            if (id != null) {
              PageUtils.toDupNamed(
                '/dynTopic',
                parameters: {'id': id},
                off: off,
              );
              return true;
            }
            return false;
          case 'cheese':
            // bilibili://cheese/season/123456
            String? seasonId = uriDigitRegExp.firstMatch(path)?.group(1);
            if (seasonId != null) {
              PageUtils.viewPugv(seasonId: seasonId);
              return true;
            }
            return false;
          case 'history':
            Get.toNamed('/history');
            return true;
          case 'main':
            if (path.startsWith('/favorite')) {
              final tab = uri.queryParameters['tab'];
              int index = 0;
              if (tab != null) {
                try {
                  index = FavTabType.values.byName(tab).index;
                } catch (e) {
                  if (kDebugMode) debugPrint('favorite jump: $e');
                }
              }
              Get.toNamed('/fav', arguments: index);
              return true;
            }
            return false;
          case 'livearea':
            Get.to(
              SimpleScaffold(
                appBar: AppBar(title: const Text('直播')),
                body: const ViewSafeArea.horizontal(child: LivePage()),
              ),
            );
            return true;
          case 'rank':
            Get.to(
              SimpleScaffold(
                appBar: AppBar(title: const Text('排行榜')),
                body: const ViewSafeArea.horizontal(child: RankPage()),
              ),
            );
            return true;
          case 'login':
            Get.toNamed('/loginPage');
            return true;
          case 'music':
            if (path.startsWith('/playlist/')) {
              final mediaId = uriDigitRegExp.firstMatch(path)?.group(1);
              if (mediaId != null) {
                Get.toNamed(
                  '/favDetail',
                  parameters: {
                    'mediaId': mediaId,
                    'heroTag': Utils.makeHeroTag(mediaId),
                  },
                );
                return true;
              }
            }
            return false;
          case 'download':
            Get.toNamed('/download');
            return true;
          default:
            if (!selfHandle) {
              // if (kDebugMode) debugPrint('$uri');
              SmartDialog.showToast('未知路径:$uri，请截图反馈给开发者');
            }
            return false;
        }
      case 'http' || 'https':
        return _fullPathPush(
          uri,
          selfHandle: selfHandle,
          off: off,
          parameters: parameters,
        );
      default:
        final aid = IdUtils.avRegexExact.matchAsPrefix(path)?.group(1);
        final bvid = IdUtils.bvRegexExact.matchAsPrefix(path)?.group(0);
        final aidInt = aid != null ? int.tryParse(aid) : null;
        if (aidInt != null || bvid != null) {
          videoPush(
            aidInt,
            bvid,
            off: off,
          );
          return true;
        }
        if (!selfHandle) {
          // if (kDebugMode) debugPrint('$uri');
          SmartDialog.showToast('未知路径:$uri，请截图反馈给开发者');
        }
        return false;
    }
  }

  static const b23_tv = 'b23.tv';
  static const bili2233_cn = 'bili2233.cn';
  static const bilibili = 'bilibili.com';
  static const bilibili_m = 'm.$bilibili';
  static const bilibili_t = 't.$bilibili';
  static const bilibili_live = 'live.$bilibili';
  static const bilibili_space = 'space.$bilibili';
  static const bilibili_search = 'search.$bilibili';
  static const bilibili_music = 'music.$bilibili';

  static Future<bool> _fullPathPush(
    Uri uri, {
    bool selfHandle = false,
    bool off = false,
    Map? parameters,
  }) async {
    // https://m.bilibili.com/bangumi/play/ss39708
    // https | m.bilibili.com | /bangumi/play/ss39708

    String host = uri.host;

    void launchURL() {
      if (!selfHandle) {
        _toWebview(uri.toString(), off, parameters);
      }
    }

    late final redirect = host.contains(b23_tv) || host.contains(bili2233_cn);

    if (!host.contains(bilibili) && !redirect) {
      launchURL();
      return false;
    }

    // redirect
    if (redirect) {
      String? redirectUrl = await UrlUtils.parseRedirectUrl(uri.toString());
      if (redirectUrl != null) {
        uri = Uri.parse(redirectUrl);
        host = uri.host;
      }
    }

    if (!host.contains(bilibili)) {
      launchURL();
      return false;
    }

    final path = uri.path;
    late final queryParameters = uri.queryParameters;

    if (host.contains(bilibili_t)) {
      if (_onPushDynDetail(uri, off)) {
        return true;
      } else if (path.startsWith('/vote')) {
        // t.bilibili.com/vote/h5/index?vote_id={{vote_id}}#/result
        if (queryParameters['vote_id'] case final voteIdStr?) {
          final voteId = int.tryParse(voteIdStr);
          if (voteId != null) {
            if (Get.context != null) {
              showVoteDialog(Get.context!, voteId);
            }
            return true;
          }
        }
      }
      launchURL();
      return false;
    } else if (host.contains(bilibili_live)) {
      String? roomId = uriDigitRegExp.firstMatch(path)?.group(1);
      if (roomId != null) {
        final roomIdInt = int.tryParse(roomId);
        if (roomIdInt != null) {
          PageUtils.toLiveRoom(roomIdInt, off: off);
          return true;
        }
      }
      launchURL();
      return false;
    } else if (host.contains(bilibili_space)) {
      void toType({
        required String mid,
        required String? type,
      }) {
        switch (type) {
          case 'follow':
            FollowPage.toFollowPage(mid: mid);
            break;
          case 'fans':
            FansPage.toFansPage(mid: mid);
            break;
          case 'followed':
            FollowedPage.toFollowedPage(mid: mid);
            break;
          default:
            PageUtils.toDupNamed('/member?mid=$mid', off: off);
        }
      }

      // space.bilibili.com/h5/follow?mid={{mid}}&type={{type}}
      if (path.startsWith('/h5/follow')) {
        final mid = queryParameters['mid'];
        final type = queryParameters['type'];
        if (mid != null) {
          toType(mid: mid, type: type);
          return true;
        }
      }

      // space.bilibili.com/{{uid}}/lists/{{season_id}}
      // space.bilibili.com/{{uid}}/lists?sid={{season_id}}
      // space.bilibili.com/{{uid}}/channel/collectiondetail?sid={{season_id}}
      final sid =
          queryParameters['sid'] ??
          RegExp(r'lists/(\d+)').firstMatch(path)?.group(1);
      if (sid != null) {
        final sidInt = int.tryParse(sid);
        if (sidInt != null) {
          SubDetailPage.toSubDetailPage(sidInt);
          return true;
        }
      }

      // space.bilibili.com/{{mid}}/relation/{{type}}
      final mid = uriDigitRegExp.firstMatch(path)?.group(1);
      final type = RegExp(r'relation/([a-z]+)').firstMatch(path)?.group(1);
      if (mid != null) {
        toType(mid: mid, type: type);
        return true;
      }
      launchURL();
      return false;
    } else if (host.contains(bilibili_search)) {
      String? keyword = uri.queryParameters['keyword'];
      if (keyword != null) {
        PageUtils.toDupNamed(
          '/searchResult',
          parameters: {'keyword': keyword},
          off: off,
        );
        return true;
      }
      launchURL();
      return false;
    } else if (host.contains(bilibili_music)) {
      // music.bilibili.com/pc/music-detail?music_id=MA***
      // music.bilibili.com/h5-music-detail?music_id=MA***
      if (path.contains('music-detail')) {
        final musicId = uri.queryParameters['music_id'];
        if (musicId != null && musicId.startsWith('MA')) {
          PageUtils.toDupNamed(
            '/musicDetail',
            parameters: {'musicId': musicId},
          );
          return true;
        }
      }
      launchURL();
      return false;
    }

    final pathSegments = uri.pathSegments;
    if (pathSegments.isEmpty) {
      launchURL();
      return false;
    }
    final first = pathSegments.first;
    final String? area = const ['mobile', 'h5', 'v'].contains(first)
        ? pathSegments.elementAtOrNull(1)
        : first;
    // if (kDebugMode) debugPrint('area: $area');
    switch (area) {
      case 'note' || 'note-app':
        String? id = uri.queryParameters['cvid'];
        if (id != null) {
          ArticlePage.toArticlePage(
            id: id,
            type: .read,
            off: off,
          );
          return true;
        }
        launchURL();
        return false;
      case 'dynamic' || 'opus':
        bool hasMatch = _onPushDynDetail(uri, off);
        if (!hasMatch) {
          launchURL();
        }
        return hasMatch;
      case 'playlist':
        // http://m.bilibili.com/playlist/pl12345678?bvid=BVxxxxxxxx&page_type=4
        String? mediaId = RegExp(
          r'/pl(\d+)',
          caseSensitive: false,
        ).firstMatch(path)?.group(1);
        String? bvid =
            uri.queryParameters['bvid'] ??
            IdUtils.bvRegex.firstMatch(path)?.group(0);
        if (bvid != null) {
          if (mediaId != null) {
            final res = await SearchHttp.ab2cWithDimension(bvid: bvid);
            final cid = res?.cid;
            if (cid != null) {
              PageUtils.toVideoPage(
                bvid: bvid,
                cid: cid,
                dimension: res!.dimension,
                // title: res.title,
                extraArguments: {
                  'sourceType': SourceType.playlist,
                  'favTitle': '播放列表',
                  'mediaId': mediaId,
                  'desc': true,
                  'isContinuePlaying': true,
                },
              );
            }
          } else {
            videoPush(null, bvid, off: off);
          }
          return true;
        }
        launchURL();
        return false;
      case 'bangumi':
        // www.bilibili.com/bangumi/play/ep{eid}?start_progress={offset}&thumb_up_dm_id={dmid}
        // if (kDebugMode) debugPrint('番剧');
        bool hasMatch = PageUtils.viewPgcFromUri(
          path,
          progress: _videoProgress(uri.queryParameters),
        );
        if (hasMatch) {
          return true;
        }
        launchURL();
        return false;
      case 'video':
        // if (kDebugMode) debugPrint('投稿');
        final res = IdUtils.matchAvorBv(input: path);
        if (res.isNotEmpty) {
          final queryParameters = uri.queryParameters;
          final part = queryParameters['p'];
          final (rootRpId, secondRpId) = parseCommentId(queryParameters);
          videoPush(
            res.av,
            res.bv,
            off: off,
            progress: _videoProgress(queryParameters),
            part: part,
            rootRpId: rootRpId,
            secondRpId: secondRpId,
          );
          return true;
        }
        launchURL();
        return false;
      case 'read':
        if (path.contains('readlist')) {
          String? id = RegExp(
            r'/rl(\d+)',
            caseSensitive: false,
          ).firstMatch(path)?.group(1);
          if (id != null) {
            PageUtils.toDupNamed(
              '/articleList',
              parameters: {'id': id},
              off: off,
            );
            return true;
          }
          launchURL();
          return false;
        }
        // if (kDebugMode) debugPrint('专栏');
        String? id = RegExp(
          r'cv(\d+)',
          caseSensitive: false,
        ).firstMatch(path)?.group(1);
        if (id != null) {
          ArticlePage.toArticlePage(
            id: id,
            type: .read,
            off: off,
          );
          return true;
        }
        launchURL();
        return false;
      case 'space':
        // if (kDebugMode) debugPrint('个人空间');
        String? mid = uriDigitRegExp.firstMatch(path)?.group(1);
        if (mid != null) {
          PageUtils.toDupNamed(
            '/member?mid=$mid',
            off: off,
          );
          return true;
        }
        launchURL();
        return false;
      case 'medialist':
        String? mediaId = RegExp(r'/ml(\d+)').firstMatch(path)?.group(1);
        if (mediaId != null) {
          PageUtils.toDupNamed(
            '/favDetail',
            parameters: {
              'mediaId': mediaId,
              'heroTag': Utils.makeHeroTag(mediaId),
            },
            off: off,
          );
          return true;
        }
        launchURL();
        return false;
      case 'topic' || 'topic-detail':
        String? id = uri.queryParameters['topic_id'];
        if (id != null) {
          PageUtils.toDupNamed(
            '/dynTopic',
            parameters: {'id': id},
            off: off,
          );
          return true;
        }
        launchURL();
        return false;
      case 'comment':
        // https://www.bilibili.com/h5/comment/sub?oid=123456&pageType=1&root=87654321
        // https://www.bilibili.com/h5/comment/sub?oid=***&pageType=***&root=***&comment_secondary_id=***
        final queryParameters = uri.queryParameters;
        final oid = queryParameters['oid'];
        final root = queryParameters['root'];
        final pageType = queryParameters['pageType'];
        final commentSecondaryId = queryParameters[secondRpIdKey];
        if (oid != null && root != null) {
          final rootRpId = int.tryParse(root);
          final secondRpId = commentSecondaryId != null
              ? int.tryParse(commentSecondaryId)
              : null;
          if (BiliUtils.isDynOrArticle(pageType)) {
            PageUtils.pushDynFromId(
              id: oid,
              rootRpId: rootRpId,
              secondRpId: secondRpId,
            );
          } else {
            final oidInt = int.tryParse(oid);
            if (oidInt == null) {
              launchURL();
              return false;
            }
            videoPush(
              oidInt,
              null,
              rootRpId: rootRpId,
              secondRpId: secondRpId,
            );
          }
          return true;
        }
        launchURL();
        return false;
      case 'match' || 'game':
        if (path.contains('match/data/detail') ||
            path.contains('match/singledata')) {
          String? cid = uriDigitRegExp.firstMatch(path)?.group(1);
          if (cid != null) {
            PageUtils.toDupNamed(
              '/matchInfo',
              parameters: {'cid': cid},
              off: off,
            );
            return true;
          }
        }
        launchURL();
        return false;
      case 'cheese':
        // https://www.bilibili.com/cheese/play/ss123456
        bool hasMatch = PageUtils.viewPgcFromUri(path, isPgc: false);
        if (hasMatch) {
          return true;
        }
        launchURL();
        return false;
      case 'audio':
        // https://www.bilibili.com/audio/au123456
        String? oid = RegExp(
          r'/au(\d+)',
          caseSensitive: false,
        ).firstMatch(path)?.group(1);
        if (oid != null) {
          final oidInt = int.tryParse(oid);
          if (oidInt != null) {
            AudioPage.toAudioPage(
              itemType: 3,
              oid: oidInt,
              from: PlaylistSource.AUDIO_CARD,
            );
            return true;
          }
        }
        launchURL();
        return false;
      case 'bubble' || 'tribee':
        // https://www.bilibili.com/bubble/home/1
        // https://www.bilibili.com/tribee/home/1
        final id = uriDigitRegExp.firstMatch(path)?.group(1);
        if (id != null) {
          Get.toNamed('/bubble', arguments: {'id': id});
          return true;
        }
        launchURL();
        return false;
      case 'vote':
        // www.bilibili.com/h5/vote?vote_id=***&dynamic_id=***
        final queryParameters = uri.queryParameters;
        final voteId = parseIntOrNull(queryParameters['vote_id']);
        final dynamicId = queryParameters['dynamic_id'];
        if (voteId != null) {
          showVoteDialog(
            Get.context!,
            voteId,
            dynamicId: parseIntOrNull(dynamicId),
          );
          return true;
        }
        return false;
      default:
        final res = IdUtils.matchAvorBv(input: area?.split('?').first);
        if (res.isNotEmpty) {
          videoPush(
            res.av,
            res.bv,
            off: off,
          );
          return true;
        }
        launchURL();
        return false;
    }
  }

  static bool _onPushDynDetail(Uri uri, bool off) {
    String? id = uriDigitRegExp.firstMatch(uri.path)?.group(1);
    final queryParameters = uri.queryParameters;
    final isRid = queryParameters['type'] == '2';
    final (rootRpId, secondRpId) = parseCommentId(queryParameters);
    if (id != null) {
      PageUtils.pushDynFromId(
        id: isRid ? null : id,
        rid: isRid ? id : null,
        off: off,
        rootRpId: rootRpId,
        secondRpId: secondRpId,
      );
      return true;
    }
    return false;
  }

  static void _toWebview(
    String url,
    bool off,
    Map? parameters,
  ) {
    PageUtils.toDupNamed(
      '/webview',
      parameters: {
        'url': url,
        ...?parameters,
      },
      off: off,
    );
  }

  // 投稿跳转
  static Future<void> videoPush(
    int? aid,
    String? bvid, {
    bool showDialog = true,
    bool off = false,
    int? progress, // milliseconds
    String? part,
    int? rootRpId,
    int? secondRpId,
  }) async {
    try {
      aid ??= IdUtils.bv2av(bvid!);
      bvid ??= IdUtils.av2bv(aid);
      if (showDialog) {
        SmartDialog.showLoading<dynamic>(msg: '获取中...');
      }
      final res = await SearchHttp.ab2cWithDimension(
        bvid: bvid,
        aid: aid,
        part: parseIntOrNull(part),
      );
      final cid = res?.cid;
      if (showDialog) {
        SmartDialog.dismiss();
      }
      if (cid != null) {
        PageUtils.toVideoPage(
          aid: aid,
          bvid: bvid,
          cid: cid,
          progress: progress,
          off: off,
          dimension: res!.dimension,
          // title: res.title,
          rootRpId: rootRpId,
          secondRpId: secondRpId,
        );
      }
    } catch (e) {
      SmartDialog.dismiss();
      SmartDialog.showToast('video获取失败: $e');
    }
  }
}
