import 'dart:io';

import 'package:PiliPlus/http/creator.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

/// 创作中心页面控制器：只读概览 / 趋势 / 稿件 / 合集 / 画像 / 收益 / 电磁力，
/// 以及受二次确认保护的写操作封装。
class CreatorCenterController extends GetxController {
  final AccountService accountService = Get.find<AccountService>();

  final loading = true.obs;
  final errorMsg = ''.obs;
  final overview = Rxn<Map<String, dynamic>>();
  final trendList = Rxn<List<dynamic>>();
  final dist = Rxn<Map<String, dynamic>>();
  final archives = Rxn<Map<String, dynamic>>();
  final archiveCovers = Rxn<Map<String, String>>();
  final seasons = Rxn<Map<String, dynamic>>();
  final portrayal = Rxn<Map<String, dynamic>>();
  final earnings = Rxn<Map<String, dynamic>>();
  final rating = Rxn<Map<String, dynamic>>();

  @override
  void onInit() {
    super.onInit();
    // 未登录：直接跳回登录界面，不请求创作中心接口。
    // AccountService 未同步时，仍以本地主账号 Cookie 作为登录态依据。
    final loggedIn = accountService.isLogin.value || Accounts.main.isLogin;
    if (!loggedIn) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (Get.currentRoute == '/creatorCenter') Get.back();
        Get.toNamed('/loginPage');
      });
      return;
    }
    queryAll();
  }

  Future<void> queryAll() async {
    loading.value = true;
    errorMsg.value = '';
    await Future.wait([
      _loadMap(overview, () => CreatorHttp.getMember('x/web/index/stat')),
      _loadList(
        trendList,
        () => CreatorHttp.getMemberList('x/web/data/pandect', {'type': 1}),
      ),
      _loadMap(dist, () => CreatorHttp.getMember('x/web/data/base')),
      _loadMap(
        archives,
        () => CreatorHttp.getMember('x2/creative/web/archives/sp', {
          'pn': 1,
          'ps': 20,
        }),
      ),
      _loadMap(
        seasons,
        () => CreatorHttp.getMember('x2/creative/web/seasons', {
          'pn': 1,
          'ps': 20,
        }),
      ),
      _loadMap(
        portrayal,
        () => CreatorHttp.getMember('x/web/data/v2/fans/stat/portrayal'),
      ),
      _loadMap(
        earnings,
        () => CreatorHttp.getMember('x/earnings/up/index/income'),
      ),
      _loadMap(rating, CreatorHttp.getRating),
    ]);
    await _enrichArchiveCovers();
    final allEmpty = [
      overview,
      trendList,
      dist,
      archives,
      seasons,
      portrayal,
      earnings,
      rating,
    ].every((rx) => rx.value == null);
    if (allEmpty) errorMsg.value = '创作中心数据加载失败，请稍后重试';
    loading.value = false;
  }

  Future<void> _loadMap(
    Rxn<Map<String, dynamic>> rx,
    Future<Map<String, dynamic>> Function() task,
  ) async {
    try {
      rx.value = await task();
    } catch (_) {
      rx.value = null;
    }
  }

  Future<void> _loadList(
    Rxn<List<dynamic>> rx,
    Future<List<dynamic>> Function() task,
  ) async {
    try {
      rx.value = await task();
    } catch (_) {
      rx.value = null;
    }
  }

  /// 创作中心稿件列表不返回封面，补充读取公开视频详情里的 `pic`。
  Future<void> _enrichArchiveCovers() async {
    final audits = archives.value?['arc_audits'];
    if (audits is! List || audits.isEmpty) return;

    final entries = await Future.wait(
      audits.map((item) async {
        final arc = item is Map ? item['Archive'] : null;
        if (arc is! Map) return null;
        final bvid = arc['bvid']?.toString();
        if (bvid == null || bvid.isEmpty) return null;
        try {
          final intro = await VideoHttp.videoIntro(bvid: bvid);
          final pic = intro.dataOrNull?.pic;
          if (pic == null || pic.isEmpty) return null;
          return MapEntry(bvid, pic);
        } catch (_) {
          return null;
        }
      }),
    );

    archiveCovers.value = {
      for (final entry in entries.whereType<MapEntry<String, String>>())
        entry.key: entry.value,
    };
  }

  // ------------------------------------------------------------- 写操作
  // 写接口已接入，但只允许在界面二次确认后的单次窗口内调用；
  // CreatorHttp.writeConfirmed 默认 false，未确认时在本地拦截，不会发网络请求。

  Future<void> refreshSeasons() => _loadMap(
    seasons,
    () => CreatorHttp.getMember('x2/creative/web/seasons', {
      'pn': 1,
      'ps': 20,
    }),
  );

  Future<void> refreshArchives() async {
    await _loadMap(
      archives,
      () => CreatorHttp.getMember('x2/creative/web/archives/sp', {
        'pn': 1,
        'ps': 20,
      }),
    );
    await _enrichArchiveCovers();
  }

  Future<bool> _runWrite(
    Future<dynamic> Function() action,
    String okMsg,
  ) async {
    CreatorHttp.writeConfirmed = true;
    try {
      await action();
      SmartDialog.showToast(okMsg);
      await Future.wait([refreshSeasons(), refreshArchives()]);
      return true;
    } catch (e) {
      SmartDialog.showToast('$e');
      return false;
    } finally {
      CreatorHttp.writeConfirmed = false;
    }
  }

  Future<bool> createSeason(String title, {String? desc, String? cover}) =>
      _runWrite(
        () => CreatorHttp.seasonCreate(title: title, desc: desc, cover: cover),
        '合集已创建',
      );

  Future<bool> deleteSeason(int seasonId) => _runWrite(
    () => CreatorHttp.seasonDel(seasonId: seasonId),
    '合集已删除',
  );

  Future<bool> deleteDynamic(String dynId) => _runWrite(
    () => CreatorHttp.deleteDynamic(dynId: dynId),
    '动态已删除',
  );

  Future<bool> deleteArticle(int cvid) => _runWrite(
    () => CreatorHttp.deleteArticle(cvid: cvid),
    '专栏已删除',
  );

  Future<bool> uploadArchive({
    required String filePath,
    required String title,
    required int tid,
    required String tag,
    String desc = '',
    String? coverUrl,
    bool noSubmit = false,
  }) => _runWrite(
    () => CreatorHttp.uploadArchive(
      file: File(filePath),
      title: title,
      tid: tid,
      tag: tag,
      desc: desc,
      coverUrl: coverUrl,
      noSubmit: noSubmit,
    ),
    noSubmit ? '文件已上传，未投递' : '投稿完成',
  );
}
