import 'dart:async';
import 'dart:typed_data';

import 'package:PiliPlus/common/widgets/video_card/video_card_v.dart';
import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/home_tab_type.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/models/model_hot_video_item.dart';
import 'package:PiliPlus/models/model_rec_video_item.dart';
import 'package:PiliPlus/pages/home/controller.dart';
import 'package:PiliPlus/pages/home/view.dart';
import 'package:PiliPlus/pages/hot/controller.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/pages/rcmd/controller.dart';
import 'package:PiliPlus/pages/rcmd/view.dart';
import 'package:PiliPlus/services/account_service.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:dio/dio.dart' as dio;
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';

class _Feed extends RcmdController {
  final first = Completer<LoadingState>();
  bool withoutFirstCid = false;

  @override
  Future<LoadingState> customGetData() => first.future;

  void complete() {
    first.complete(
      Success(
        List.generate(
          240,
          (index) => RcmdVideoItemModel.fromJson({
            'id': index + 1,
            if (index != 0 || !withoutFirstCid) 'cid': index + 101,
            'goto': 'av',
            'title': 'fixture $index',
            'duration': 60,
            'pubdate': 1600000000,
            'owner': {'mid': 42, 'name': 'author'},
            'stat': {'view': index * 10, 'danmaku': index},
          }),
        ),
      ),
    );
  }
}

class _Hot extends HotController {
  @override
  Future<LoadingState<List<HotVideoItemModel>>> customGetData() async =>
      const Success([]);
}

class _DelayedCidHttp implements dio.HttpClientAdapter {
  final requests = <Completer<dio.ResponseBody>>[];

  @override
  Future<dio.ResponseBody> fetch(
    dio.RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) {
    if (options.path != Api.ab2c) {
      throw StateError('Unexpected HTTP in navigation test: ${options.path}');
    }
    final request = Completer<dio.ResponseBody>();
    requests.add(request);
    return request.future;
  }

  void complete([int index = 0]) => requests[index].complete(
    dio.ResponseBody.fromString(
      '{"code":0,"data":[{"cid":991}]}',
      200,
      headers: {
        dio.Headers.contentTypeHeader: ['application/json'],
      },
    ),
  );

  @override
  void close({bool force = false}) {}
}

Future<_DelayedCidHttp> _tabbedHome(
  WidgetTester tester, {
  bool mainTabBarView = false,
}) async {
  await tester.binding.setSurfaceSize(const Size(420, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await GStorage.setting.putAll({
    SettingBoxKey.autoUpdate: false,
    SettingBoxKey.enableSearchWord: false,
    SettingBoxKey.checkDynamic: false,
    SettingBoxKey.mainTabBarView: mainTabBarView,
    SettingBoxKey.navBarSort: [
      NavigationBarType.home.index,
      NavigationBarType.mine.index,
    ],
    SettingBoxKey.tabBarSort: [HomeTabType.rcmd.index, HomeTabType.hot.index],
  });
  Get.put<AccountService>(AccountService());
  final main = Get.put(MainController());
  final feed = _Feed()..withoutFirstCid = true;
  Get
    ..put<RcmdController>(feed)
    ..put<HotController>(_Hot());
  Request();
  final oldAdapter = Request.dio.httpClientAdapter;
  final http = _DelayedCidHttp();
  Request.dio.httpClientAdapter = http;
  addTearDown(() => Request.dio.httpClientAdapter = oldAdapter);
  await tester.pumpWidget(
    GetMaterialApp(
      defaultTransition: Transition.noTransition,
      initialRoute: '/',
      getPages: [
        GetPage(
          name: '/',
          page: () => Scaffold(
            body: mainTabBarView
                ? TabBarView(
                    controller: main.controller,
                    physics: const NeverScrollableScrollPhysics(),
                    children: const [
                      HomePage(),
                      Center(child: Text('我的页面')),
                    ],
                  )
                : PageView(
                    controller: main.controller,
                    physics: const NeverScrollableScrollPhysics(),
                    children: const [
                      HomePage(),
                      Center(child: Text('我的页面')),
                    ],
                  ),
            bottomNavigationBar: Row(
              children: [
                TextButton(
                  onPressed: () => main.setIndex(0),
                  child: const Text('首页导航'),
                ),
                TextButton(
                  onPressed: () => main.setIndex(1),
                  child: const Text('我的导航'),
                ),
              ],
            ),
          ),
        ),
        GetPage(
          name: '/videoV',
          page: () => Scaffold(body: Text('cid ${Get.arguments['cid']}')),
        ),
      ],
    ),
  );
  feed.complete();
  await tester.pumpAndSettle();
  return http;
}

void main() {
  setUpAll(() async {
    GStorage.setting = await Hive.openBox('setting', bytes: Uint8List(0));
    GStorage.userInfo = await Hive.openBox('userInfo', bytes: Uint8List(0));
  });
  tearDownAll(Hive.close);
  tearDown(Get.reset);

  for (final selection in [
    'stay',
    'hot',
    'mine',
    'hot-return',
    'mine-return',
  ]) {
    testWidgets('missing CID respects navigation selection: $selection', (
      tester,
    ) async {
      final http = await _tabbedHome(tester);
      final card = tester.widget<VideoCardV>(
        find.ancestor(
          of: find.text('fixture 0'),
          matching: find.byType(VideoCardV),
        ),
      );
      expect(card.videoItem.cid, isNull);
      expect(card.navigationToken!(), isNotNull);
      await tester.tap(find.text('fixture 0'));
      await tester.pumpAndSettle();
      expect(http.requests, hasLength(1));
      if (selection.startsWith('hot')) {
        await tester.tap(find.text('热门'));
        await tester.pumpAndSettle();
        if (selection.endsWith('return')) {
          await tester.tap(find.text('推荐'));
          await tester.pumpAndSettle();
        }
      } else if (selection.startsWith('mine')) {
        await tester.tap(find.text('我的导航'));
        await tester.pumpAndSettle();
        expect(find.text('我的页面'), findsOneWidget);
        if (selection.endsWith('return')) {
          await tester.tap(find.text('首页导航'));
          await tester.pumpAndSettle();
        }
      }
      http.complete();
      await tester.pumpAndSettle();
      if (selection == 'stay') {
        expect(find.text('cid 991'), findsOneWidget);
        expect(Get.currentRoute, '/videoV');
      } else {
        expect(find.text('cid 991'), findsNothing);
        expect(Get.currentRoute, '/');
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('main TabBarView rejects CID after switching to mine', (
    tester,
  ) async {
    final http = await _tabbedHome(tester, mainTabBarView: true);
    await tester.tap(find.text('fixture 0'));
    await tester.pumpAndSettle();
    expect(http.requests, hasLength(1));
    await tester.tap(find.text('我的导航'));
    await tester.pumpAndSettle();
    expect(find.text('我的页面'), findsOneWidget);
    http.complete();
    await tester.pumpAndSettle();
    expect(find.text('cid 991'), findsNothing);
    expect(Get.currentRoute, '/');
  });

  testWidgets('swiping to hot rejects the late CID', (tester) async {
    final http = await _tabbedHome(tester);
    await tester.tap(find.text('fixture 0'));
    await tester.pumpAndSettle();
    expect(http.requests, hasLength(1));
    await tester.timedDrag(
      find.byType(RcmdPage),
      const Offset(-330, 0),
      const Duration(milliseconds: 350),
    );
    await tester.pumpAndSettle();
    expect(Get.find<HomeController>().tabController.index, 1);
    http.complete();
    await tester.pumpAndSettle();
    expect(find.text('cid 991'), findsNothing);
    expect(Get.currentRoute, '/');
  });

  testWidgets('two delayed CID responses open only one detail route', (
    tester,
  ) async {
    final http = await _tabbedHome(tester);
    await tester.tap(find.text('fixture 0'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('fixture 0'));
    await tester.pumpAndSettle();
    expect(http.requests, hasLength(2));
    http
      ..complete(0)
      ..complete(1);
    await tester.pumpAndSettle();
    expect(find.text('cid 991'), findsOneWidget);
    Get.back();
    await tester.pumpAndSettle();
    expect(Get.currentRoute, '/');
    expect(find.text('cid 991'), findsNothing);
  });
}
