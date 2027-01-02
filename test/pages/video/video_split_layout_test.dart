import 'dart:math' as math;

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/action_item.dart';
import 'package:PiliPlus/pages/video/widgets/video_layout.dart';
import 'package:PiliPlus/pages/video/widgets/video_layout_constraints.dart';
import 'package:PiliPlus/pages/video/widgets/video_split_handle.dart';
import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void _setTestViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Widget _buildSplitTestHarness({
  required Size size,
  required ValueNotifier<double?> splitRatio,
  required ValueNotifier<bool> isDraggingNotifier,
  required VideoSplitMetricsHolder metricsHolder,
  VideoLayoutType layoutType = VideoLayoutType.HLH,
  bool controlsVisible = false,
  bool hideOnControls = true,
  bool isFullScreen = false,
  EdgeInsets padding = EdgeInsets.zero,
  required ValueChanged<double> onCommitRatio,
  required VoidCallback onResetRatio,
  Key? playerKey,
  Key? bodyKey,
  Key? handleKey,
}) {
  return MaterialApp(
    home: Center(
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: Builder(
          builder: (context) {
            final colorScheme = ColorScheme.of(context);
            return VideoLayout(
              layoutType: layoutType,
              appBar: const ColoredBox(color: Colors.black),
              player: ColoredBox(key: playerKey, color: Colors.blue),
              body: ColoredBox(key: bodyKey, color: Colors.green),
              intro:
                  layoutType == VideoLayoutType.HLH ||
                      layoutType == VideoLayoutType.HLV
                  ? const ColoredBox(color: Colors.orange)
                  : null,
              handle: VideoSplitHandle(
                key: handleKey,
                controlsVisible: controlsVisible,
                hideOnControls: hideOnControls,
                metricsHolder: metricsHolder,
                splitRatio: splitRatio,
                isDraggingNotifier: isDraggingNotifier,
                onCommitRatio: onCommitRatio,
                onResetRatio: onResetRatio,
              ),
              overlay: VideoSplitPreviewOverlay(
                isDragging: isDraggingNotifier,
                splitRatio: splitRatio,
                metricsHolder: metricsHolder,
                colorScheme: colorScheme,
              ),
              splitRatioListenable: splitRatio,
              metricsHolder: metricsHolder,
              padding: padding,
              isPortrait: false,
              isFullScreen: isFullScreen,
            );
          },
        ),
      ),
    ),
  );
}

Widget _buildResponsiveActionRow({
  required double width,
  required int itemCount,
  required double textScale,
}) {
  final labels = const [
    '123.4万',
    '点踩',
    '12.3万',
    '99.9万',
    '缓存',
    '再看',
    '10.2万',
  ].take(itemCount).toList();

  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(
        size: Size(width, 200),
        textScaler: TextScaler.linear(textScale),
      ),
      child: Scaffold(
        body: SizedBox(
          width: width,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final minItemWidth = MediaQuery.textScalerOf(context)
                  .scale(48.0)
                  .clamp(48.0, 72.0);
              final minWidth = minItemWidth * itemCount;
              final row = SizedBox(
                height: 48,
                width: math.max(constraints.maxWidth, minWidth),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final label in labels)
                      ActionItem(
                        icon: const Icon(Icons.thumb_up_outlined),
                        text: label,
                        semanticsLabel: label,
                      ),
                  ],
                ),
              );
              if (constraints.maxWidth < minWidth) {
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: row,
                );
              }
              return row;
            },
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('computeVideoSplitLayout', () {
    test('default formula matches exact upstream dimensions', () {
      for (final caseData in const [
        (Size(1280, 800), EdgeInsets.only(top: 24, left: 16, right: 16)),
        (Size(1024, 768), EdgeInsets.zero),
        (Size(700, 500), EdgeInsets.zero),
      ]) {
        final size = caseData.$1;
        final padding = caseData.$2;
        final appBarHeight = padding.top;

        double expectedPlayerWidth =
            clampDouble(size.height / size.width * 1.08, 0.5, 0.7) * size.width;
        double expectedRightWidth = size.width - expectedPlayerWidth;
        if (size.width >= 720) {
          expectedRightWidth = clampDouble(expectedRightWidth, 360, 425);
          expectedPlayerWidth = size.width - expectedRightWidth;
        }
        final expectedPlayerHeight =
            (expectedPlayerWidth - padding.left) / Style.aspectRatio16x9;

        final result = computeVideoSplitLayout(
          maxWidth: size.width,
          maxHeight: size.height,
          padding: padding,
          appBarHeight: appBarHeight,
          isFullScreen: false,
          splitRatio: null,
        );

        expect(result.playerWidth, closeTo(expectedPlayerWidth, 1e-6));
        expect(result.rightWidth, closeTo(expectedRightWidth, 1e-6));
        expect(result.playerHeight, closeTo(expectedPlayerHeight, 1e-6));
      }
    });

    test(
      'clamps custom split ratio to [0.30, 0.85] with min pane widths',
      () {
        final low = computeVideoSplitLayout(
          maxWidth: 1280,
          maxHeight: 800,
          padding: EdgeInsets.zero,
          appBarHeight: 0,
          isFullScreen: false,
          splitRatio: 0.10,
        );
        expect(low.playerWidth, closeTo(1280 * kMinVideoSplitRatio, 1e-6));
        expect(
          low.rightWidth,
          closeTo(1280 * (1 - kMinVideoSplitRatio), 1e-6),
        );
        expect(
          low.playerWidth / low.playerHeight,
          closeTo(Style.aspectRatio16x9, 1e-6),
        );

        // On 1280x800, max width is bounded by 1280 - 200 = 1080 (< 1280 * 0.85 = 1088).
        final high = computeVideoSplitLayout(
          maxWidth: 1280,
          maxHeight: 800,
          padding: EdgeInsets.zero,
          appBarHeight: 0,
          isFullScreen: false,
          splitRatio: 0.95,
        );
        expect(high.playerWidth, closeTo(1080, 1e-6));
        expect(high.rightWidth, closeTo(kMinVideoSplitRightWidth, 1e-6));
        expect(
          high.playerWidth / high.playerHeight,
          closeTo(Style.aspectRatio16x9, 1e-6),
        );

        // On wider 1600x1000, kMaxVideoSplitRatio (0.85 -> 1360dp) applies.
        final wideHigh = computeVideoSplitLayout(
          maxWidth: 1600,
          maxHeight: 1000,
          padding: EdgeInsets.zero,
          appBarHeight: 0,
          isFullScreen: false,
          splitRatio: 0.95,
        );
        expect(
          wideHigh.playerWidth,
          closeTo(1600 * kMaxVideoSplitRatio, 1e-6),
        );
        expect(
          wideHigh.rightWidth,
          closeTo(1600 * (1 - kMaxVideoSplitRatio), 1e-6),
        );
      },
    );

    test('clamps minRatio and maxRatio safely on small/short viewports', () {
      final narrow = computeVideoSplitLayout(
        maxWidth: 640,
        maxHeight: 480,
        padding: EdgeInsets.zero,
        appBarHeight: 0,
        isFullScreen: false,
        splitRatio: 0.10,
      );
      expect(narrow.playerWidth, closeTo(kMinVideoSplitLeftWidth, 1e-6));

      final short = computeVideoSplitLayout(
        maxWidth: 1200,
        maxHeight: 400,
        padding: EdgeInsets.zero,
        appBarHeight: 20,
        isFullScreen: false,
        splitRatio: 0.85,
      );
      const maxAvailableHeight = 380.0;
      expect(short.playerHeight, lessThanOrEqualTo(maxAvailableHeight + 1e-6));
      expect(
        short.playerWidth,
        lessThanOrEqualTo(maxAvailableHeight * Style.aspectRatio16x9 + 1e-6),
      );
      expect(short.maxRatio, lessThan(kMaxVideoSplitRatio));
      expect(maxAvailableHeight - short.playerHeight, greaterThanOrEqualTo(0));
    });
  });

  group('VideoLayout + VideoSplitHandle (Live real-time tracking)', () {
    testWidgets('updates layout in real time during drag and commits once', (
      tester,
    ) async {
      _setTestViewport(tester, const Size(1000, 800));
      const playerKey = ValueKey('player');
      const bodyKey = ValueKey('body');
      const handleKey = ValueKey('handle');
      final splitRatio = ValueNotifier<double?>(0.60);
      final isDragging = ValueNotifier<bool>(false);
      final metrics = VideoSplitMetricsHolder();
      addTearDown(splitRatio.dispose);
      addTearDown(isDragging.dispose);

      var commitCount = 0;
      double? committedRatio;

      await tester.pumpWidget(
        _buildSplitTestHarness(
          size: const Size(1000, 800),
          splitRatio: splitRatio,
          isDraggingNotifier: isDragging,
          metricsHolder: metrics,
          playerKey: playerKey,
          bodyKey: bodyKey,
          handleKey: handleKey,
          onCommitRatio: (ratio) {
            commitCount++;
            committedRatio = ratio;
          },
          onResetRatio: () => splitRatio.value = null,
        ),
      );

      final initialPlayerRect = tester.getRect(find.byKey(playerKey));
      final initialBodyRect = tester.getRect(find.byKey(bodyKey));
      final handleRect = tester.getRect(find.byKey(handleKey));
      expect(handleRect.width, kVideoSplitHandleSize);
      expect(handleRect.height, kVideoSplitHandleSize);
      expect(handleRect.center.dx, closeTo(initialPlayerRect.right, 1e-6));
      expect(handleRect.center.dy, closeTo(initialBodyRect.center.dy, 1e-6));

      // Drag left by 100dp -> 0.60 -> 0.50 immediately while dragging.
      final gesture = await tester.startGesture(handleRect.center);
      await gesture.moveBy(const Offset(-100, 0));
      await tester.pump();

      expect(isDragging.value, isTrue);
      expect(splitRatio.value, closeTo(0.50, 0.01));
      expect(commitCount, 0);
      expect(tester.getRect(find.byKey(playerKey)).width, closeTo(500, 1.0));
      expect(tester.getRect(find.byKey(bodyKey)).width, closeTo(500, 1.0));
      expect(
        tester.getRect(find.byKey(handleKey)).center.dy,
        closeTo(initialBodyRect.center.dy, 1e-6),
      );

      // Release persists once and clears dragging flag.
      await gesture.up();
      await tester.pumpAndSettle();

      expect(isDragging.value, isFalse);
      expect(commitCount, 1);
      expect(committedRatio, closeTo(0.50, 0.01));
      final updatedPlayerRect = tester.getRect(find.byKey(playerKey));
      expect(
        updatedPlayerRect.width / updatedPlayerRect.height,
        closeTo(Style.aspectRatio16x9, 1e-3),
      );
    });

    testWidgets('small 12dp drag already responds with 4dp touch slop', (
      tester,
    ) async {
      _setTestViewport(tester, const Size(1000, 800));
      const playerKey = ValueKey('player');
      const handleKey = ValueKey('handle');
      final splitRatio = ValueNotifier<double?>(0.60);
      final isDragging = ValueNotifier<bool>(false);
      final metrics = VideoSplitMetricsHolder();
      addTearDown(splitRatio.dispose);
      addTearDown(isDragging.dispose);

      await tester.pumpWidget(
        _buildSplitTestHarness(
          size: const Size(1000, 800),
          splitRatio: splitRatio,
          isDraggingNotifier: isDragging,
          metricsHolder: metrics,
          playerKey: playerKey,
          handleKey: handleKey,
          onCommitRatio: (_) {},
          onResetRatio: () {},
        ),
      );

      final handleRect = tester.getRect(find.byKey(handleKey));
      final gesture = await tester.startGesture(handleRect.center);
      await gesture.moveBy(const Offset(12, 0));
      await tester.pump();

      expect(isDragging.value, isTrue);
      expect(tester.getRect(find.byKey(playerKey)).width, closeTo(612, 1.0));

      await gesture.up();
      await tester.pumpAndSettle();
      expect(isDragging.value, isFalse);
    });

    testWidgets('double-tap on handle resets ratio to default', (tester) async {
      _setTestViewport(tester, const Size(1000, 800));
      const playerKey = ValueKey('player');
      const handleKey = ValueKey('handle');
      final splitRatio = ValueNotifier<double?>(0.45);
      final isDragging = ValueNotifier<bool>(false);
      final metrics = VideoSplitMetricsHolder();
      addTearDown(splitRatio.dispose);
      addTearDown(isDragging.dispose);

      var resetCount = 0;

      await tester.pumpWidget(
        _buildSplitTestHarness(
          size: const Size(1000, 800),
          splitRatio: splitRatio,
          isDraggingNotifier: isDragging,
          metricsHolder: metrics,
          playerKey: playerKey,
          handleKey: handleKey,
          onCommitRatio: (_) {},
          onResetRatio: () {
            resetCount++;
          },
        ),
      );

      expect(tester.getRect(find.byKey(playerKey)).width, closeTo(450, 1.0));

      await tester.tap(find.byKey(handleKey));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.byKey(handleKey));
      await tester.pumpAndSettle();

      expect(resetCount, 1);
      expect(splitRatio.value, isNull);
      final defaultLayout = computeVideoSplitLayout(
        maxWidth: 1000,
        maxHeight: 800,
        padding: EdgeInsets.zero,
        appBarHeight: 0,
        isFullScreen: false,
      );
      expect(
        tester.getRect(find.byKey(playerKey)).width,
        closeTo(defaultLayout.playerWidth, 1e-6),
      );
    });

    testWidgets('hides and disables handle when player controls are visible', (
      tester,
    ) async {
      _setTestViewport(tester, const Size(1000, 800));
      const handleKey = ValueKey('handle');
      final splitRatio = ValueNotifier<double?>(0.60);
      final isDragging = ValueNotifier<bool>(false);
      final metrics = VideoSplitMetricsHolder();
      addTearDown(splitRatio.dispose);
      addTearDown(isDragging.dispose);

      double? committedRatio;

      await tester.pumpWidget(
        _buildSplitTestHarness(
          size: const Size(1000, 800),
          splitRatio: splitRatio,
          isDraggingNotifier: isDragging,
          metricsHolder: metrics,
          controlsVisible: true,
          handleKey: handleKey,
          onCommitRatio: (ratio) => committedRatio = ratio,
          onResetRatio: () {},
        ),
      );
      await tester.pumpAndSettle();

      final opacityWidget = tester.widget<AnimatedOpacity>(
        find.descendant(
          of: find.byKey(handleKey),
          matching: find.byType(AnimatedOpacity),
        ),
      );
      expect(opacityWidget.opacity, 0.0);

      final ignoreWidget = tester.widget<IgnorePointer>(
        find.descendant(
          of: find.byKey(handleKey),
          matching: find.byType(IgnorePointer),
        ),
      );
      expect(ignoreWidget.ignoring, isTrue);

      await tester.drag(
        find.byKey(handleKey),
        const Offset(-120, 0),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();

      expect(isDragging.value, isFalse);
      expect(committedRatio, isNull);
    });

    testWidgets('dragging outside handle on body or player does not resize', (
      tester,
    ) async {
      _setTestViewport(tester, const Size(1000, 800));
      const playerKey = ValueKey('player');
      const bodyKey = ValueKey('body');
      final splitRatio = ValueNotifier<double?>(0.60);
      final isDragging = ValueNotifier<bool>(false);
      final metrics = VideoSplitMetricsHolder();
      addTearDown(splitRatio.dispose);
      addTearDown(isDragging.dispose);

      double? committedRatio;

      await tester.pumpWidget(
        _buildSplitTestHarness(
          size: const Size(1000, 800),
          splitRatio: splitRatio,
          isDraggingNotifier: isDragging,
          metricsHolder: metrics,
          playerKey: playerKey,
          bodyKey: bodyKey,
          onCommitRatio: (ratio) => committedRatio = ratio,
          onResetRatio: () {},
        ),
      );

      await tester.drag(find.byKey(bodyKey), const Offset(-100, 0));
      await tester.drag(find.byKey(playerKey), const Offset(-100, 0));
      await tester.pumpAndSettle();

      expect(isDragging.value, isFalse);
      expect(committedRatio, isNull);
    });

    testWidgets('fullscreen toggle hides handle and restores custom ratio', (
      tester,
    ) async {
      _setTestViewport(tester, const Size(1000, 800));
      const playerKey = ValueKey('player');
      const handleKey = ValueKey('handle');
      final splitRatio = ValueNotifier<double?>(0.45);
      final isDragging = ValueNotifier<bool>(false);
      final metrics = VideoSplitMetricsHolder();
      addTearDown(splitRatio.dispose);
      addTearDown(isDragging.dispose);

      var isFullScreen = false;
      late StateSetter outerSetState;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            outerSetState = setState;
            return _buildSplitTestHarness(
              size: const Size(1000, 800),
              splitRatio: splitRatio,
              isDraggingNotifier: isDragging,
              metricsHolder: metrics,
              isFullScreen: isFullScreen,
              playerKey: playerKey,
              handleKey: handleKey,
              onCommitRatio: (_) {},
              onResetRatio: () {},
            );
          },
        ),
      );

      expect(tester.getRect(find.byKey(playerKey)).width, closeTo(450, 1e-6));
      expect(find.byKey(handleKey), findsOneWidget);

      outerSetState(() => isFullScreen = true);
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(playerKey)).width, closeTo(1000, 1e-6));

      outerSetState(() => isFullScreen = false);
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(playerKey)).width, closeTo(450, 1e-6));
      expect(find.byKey(handleKey), findsOneWidget);
    });

    testWidgets(
      'non-HLH layoutType (HS) preserves upstream layout and hides split handle',
      (tester) async {
        _setTestViewport(tester, const Size(1000, 800));
        final splitRatio = ValueNotifier<double?>(0.45);
        final isDragging = ValueNotifier<bool>(false);
        final metrics = VideoSplitMetricsHolder();
        const playerKey = ValueKey('player');
        const bodyKey = ValueKey('body');
        const handleKey = ValueKey('handle');
        addTearDown(splitRatio.dispose);
        addTearDown(isDragging.dispose);

        await tester.pumpWidget(
          _buildSplitTestHarness(
            size: const Size(1000, 800),
            layoutType: VideoLayoutType.HS,
            splitRatio: splitRatio,
            isDraggingNotifier: isDragging,
            metricsHolder: metrics,
            playerKey: playerKey,
            bodyKey: bodyKey,
            handleKey: handleKey,
            onCommitRatio: (_) {},
            onResetRatio: () {},
          ),
        );

        final playerRect = tester.getRect(find.byKey(playerKey));
        final bodyRect = tester.getRect(find.byKey(bodyKey));
        expect(playerRect.width, closeTo(1000, 1e-6));
        expect(playerRect.height, closeTo(320, 1e-6));
        expect(bodyRect.width, closeTo(1000, 1e-6));
        expect(tester.getSize(find.byKey(handleKey)), Size.zero);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'desktop mode (hideOnControls: false) keeps handle interactive when controls are visible',
      (tester) async {
        _setTestViewport(tester, const Size(1000, 800));
        final splitRatio = ValueNotifier<double?>(null);
        final isDragging = ValueNotifier<bool>(false);
        final metrics = VideoSplitMetricsHolder();
        final committed = <double>[];
        const playerKey = ValueKey('player');
        const handleKey = ValueKey('handle');
        addTearDown(splitRatio.dispose);
        addTearDown(isDragging.dispose);

        await tester.pumpWidget(
          _buildSplitTestHarness(
            size: const Size(1000, 800),
            splitRatio: splitRatio,
            isDraggingNotifier: isDragging,
            metricsHolder: metrics,
            controlsVisible: true,
            hideOnControls: false,
            playerKey: playerKey,
            handleKey: handleKey,
            onCommitRatio: committed.add,
            onResetRatio: () {},
          ),
        );

        final initialWidth = tester.getRect(find.byKey(playerKey)).width;
        final handleCenter = tester.getCenter(find.byKey(handleKey));
        final gesture = await tester.startGesture(handleCenter);
        await tester.pump();
        await gesture.moveBy(const Offset(-120, 0));
        await tester.pump();
        expect(
          tester.getRect(find.byKey(playerKey)).width,
          lessThan(initialWidth - 100),
        );
        await gesture.up();
        await tester.pumpAndSettle();
        expect(committed.length, 1);
      },
    );
  });

  group('Responsive action row overflow protection', () {
    for (final width in const [220.0, 280.0, 320.0, 480.0]) {
      for (final itemCount in const [7, 6]) {
        testWidgets(
          'no RenderFlex overflow for $itemCount items at width=$width (1.25x text)',
          (tester) async {
            await tester.pumpWidget(
              _buildResponsiveActionRow(
                width: width,
                itemCount: itemCount,
                textScale: 1.25,
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });
}
