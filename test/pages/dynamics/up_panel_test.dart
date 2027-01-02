import 'package:PiliPlus/models/common/dynamic/up_panel_position.dart';
import 'package:PiliPlus/pages/dynamics/widgets/up_panel.dart';
import 'package:PiliPlus/pages/dynamics/widgets/up_panel_layout.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test(
    'fixed creators keep a readable sidebar folded and widen when opened',
    () {
      final folded = _layout(466, clearance: const EdgeInsets.only(right: 84));
      expect(folded.position, UpPanelPosition.leftFixed);
      expect(folded.stripCardWidth, isNull);
      expect(folded.width, inInclusiveRange(148, 180));
      expect(466 - folded.width!, greaterThanOrEqualTo(280));
      expect(folded.clearance, EdgeInsets.zero);

      for (final (width, minFeed) in [(669.0, 440.0), (951.0, 700.0)]) {
        final opened = _layout(width);
        expect(opened.position, UpPanelPosition.leftFixed);
        expect(opened.width, inInclusiveRange(196, 248));
        expect(width - opened.width!, greaterThanOrEqualTo(minFeed));
      }

      final right = _layout(
        951,
        preference: .rightFixed,
        clearance: const EdgeInsets.only(right: 84),
      );
      expect(right.position, UpPanelPosition.rightFixed);
      expect(right.clearance.right, 84);
      expect(
        _layout(466, preference: .leftDrawer).position,
        UpPanelPosition.leftDrawer,
      );
      expect(_layout(951, preference: .top).position, UpPanelPosition.top);
      expect(_layout(466, adaptForDuo: false).width, 64);
    },
  );

  test(
    'a fixed panel without enough feed room falls back to the same edge',
    () {
      final left = _layout(390);
      final right = _layout(
        466,
        preference: .rightFixed,
        clearance: const EdgeInsets.only(right: 84),
      );
      expect(left.position, UpPanelPosition.leftDrawer);
      expect(right.position, UpPanelPosition.rightDrawer);
      expect(right.clearance.right, 84);
      expect(right.width!, greaterThan(200));
    },
  );

  testWidgets('a long creator name is readable in all Duo poses', (
    tester,
  ) async {
    const name = '一个名字很长也能看得清的创作者账号';
    const scaled = TextScaler.linear(1.75);
    var taps = 0;
    var profileOpens = 0;
    final nameFinder = find.text(name);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    for (final (size, clearance) in [
      (const Size(466, 678), const EdgeInsets.only(right: 84)),
      (const Size(669, 951), EdgeInsets.zero),
      (const Size(951, 669), const EdgeInsets.only(right: 84)),
    ]) {
      final layout = _layout(size.width, clearance: clearance);
      tester.view.physicalSize = size;
      final avatarWidth = layout.denseSidebar ? 34.0 : 46.0;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: size, textScaler: scaled),
            child: Align(
              alignment: .topLeft,
              child: SizedBox(
                height: layout.height(scaled),
                width: layout.width ?? size.width - layout.clearance.horizontal,
                child: ListView(
                  scrollDirection: layout.isTop ? .horizontal : .vertical,
                  children: [
                    FollowedUpTile(
                      name: name,
                      avatar: SizedBox.square(dimension: avatarWidth),
                      stripWidth: layout.stripCardWidth,
                      selected: true,
                      onTap: () => taps++,
                      onLongPress: () => profileOpens++,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      final paragraph = tester.renderObject<RenderParagraph>(nameFinder);
      expect(paragraph.didExceedMaxLines, isFalse, reason: 'Viewport $size');
      expect(tester.takeException(), isNull);
      await tester.tap(nameFinder);
      await tester.longPress(nameFinder);
    }
    expect(taps, 3);
    expect(profileOpens, 3);
  });
}

UpPanelLayout _layout(
  double width, {
  UpPanelPosition preference = .leftFixed,
  EdgeInsets clearance = EdgeInsets.zero,
  bool adaptForDuo = true,
}) => UpPanelLayout.forViewport(
  preference: preference,
  width: width,
  adaptForDuo: adaptForDuo,
  sideClearance: clearance,
);
