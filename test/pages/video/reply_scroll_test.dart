import 'package:PiliPlus/models/common/reply/reply_sort_type.dart';
import 'package:PiliPlus/pages/video/reply/controller.dart';
import 'package:PiliPlus/pages/video/reply/view.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class _Controller extends VideoReplyController {
  _Controller() : super(heroTag: 'video');

  @override
  ReplySortType get prefSortType => ReplySortType.hot;

  @override
  Future<void> queryData([bool isRefresh = true]) async {}
}

void main() {
  for (final nested in [false, true]) {
    testWidgets('Only switching videos resets the list (nested: $nested)', (
      tester,
    ) async {
      addTearDown(Get.reset);
      final controller = Get.put<VideoReplyController>(
        _Controller(),
        tag: 'video',
      );
      final panel = VideoReplyPanel(heroTag: 'video', isNested: nested);
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              height: 260,
              child: nested
                  ? ExtendedNestedScrollView(
                      onlyOneScrollInBody: true,
                      headerSliverBuilder: (_, _) => [
                        const SliverToBoxAdapter(child: SizedBox(height: 72)),
                      ],
                      body: panel,
                    )
                  : panel,
            ),
          ),
        ),
      );
      final scrollable = find.descendant(
        of: find.byType(VideoReplyPanel),
        matching: find.byType(Scrollable),
      );
      final position = tester.state<ScrollableState>(scrollable).position
        ..jumpTo(100);
      await tester.pump();
      expect(position.pixels, 100);
      final outer = nested
          ? tester
                .state<ExtendedNestedScrollViewState>(
                  find.byType(ExtendedNestedScrollView),
                )
                .outerController
          : null;
      final before = outer?.offset;
      if (nested) expect(before, greaterThan(0));

      await controller.onRefresh();
      await tester.pump();
      expect(position.pixels, 100);

      enableFeedback = false;
      controller.queryBySort();
      await tester.pump();
      expect(controller.sortType.value, ReplySortType.time);
      expect(position.pixels, 100);

      controller.onVideoChange();
      await tester.pump();
      expect(position.pixels, 0);
      if (nested) expect(outer!.offset, before);

      await tester.fling(scrollable, const Offset(0, -80), 900);
      await tester.pump(const Duration(milliseconds: 16));
      expect(position.pixels, greaterThan(0));
      controller.onVideoChange();
      await tester.pump(const Duration(milliseconds: 300));
      expect(position.pixels, 0);
    });
  }
}
