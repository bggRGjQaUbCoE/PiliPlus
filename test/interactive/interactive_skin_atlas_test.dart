import 'dart:ui' show Rect;

import 'package:PiliPlus/pages/video/interactive/interactive_skin_atlas.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('InteractiveSkinAtlas URL 与缓存命名', () {
    test('白名单 HTTPS 与 http 自动升级', () {
      expect(
        InteractiveSkinAtlasCache.normalizeSkinUrl(
          'https://i0.hdslb.com/bfs/app/skin.png',
        ),
        'https://i0.hdslb.com/bfs/app/skin.png',
      );
      expect(
        InteractiveSkinAtlasCache.normalizeSkinUrl(
          'http://i0.hdslb.com/bfs/app/skin.png',
        ),
        'https://i0.hdslb.com/bfs/app/skin.png',
      );
      expect(
        InteractiveSkinAtlasCache.normalizeSkinUrl('https://evil.com/skin.png'),
        isNull,
      );
      expect(
        InteractiveSkinAtlasCache.normalizeSkinUrl(
          'https://hdslb.com.evil.com/skin.png',
        ),
        isNull,
      );
      expect(
        InteractiveSkinAtlasCache.normalizeSkinUrl('file:///tmp/skin.png'),
        isNull,
      );
      expect(InteractiveSkinAtlasCache.normalizeSkinUrl('default.png'), isNull);
      expect(InteractiveSkinAtlasCache.normalizeSkinUrl(''), isNull);
    });
    test('文件名清洗防路径穿越', () {
      final String name = InteractiveSkinAtlasCache.fileNameForUrl(
        'https://i0.hdslb.com/bfs/app/../a b.png',
      );
      expect(name.contains('/'), isFalse);
      expect(name.contains(' '), isFalse);
      expect(name.endsWith('.png'), isTrue);
    });
    test('切片几何与图集基准一致', () {
      expect(
        InteractiveSkinAtlas.baseSlice1,
        const Rect.fromLTWH(0, 0, 619, 216),
      );
      expect(
        InteractiveSkinAtlas.baseSlice2,
        const Rect.fromLTWH(0, 216, 241, 156),
      );
      expect(
        InteractiveSkinAtlas.baseSlice3,
        const Rect.fromLTWH(241, 216, 108, 108),
      );
    });
    test('center2 是图集绝对坐标且严格位于 slice2 内', () {
      expect(
        InteractiveSkinAtlas.baseCenter2,
        const Rect.fromLTWH(112, 284, 17, 20),
      );
      final Rect s = InteractiveSkinAtlas.baseSlice2;
      final Rect c = InteractiveSkinAtlas.baseCenter2;
      expect(c.left, greaterThanOrEqualTo(s.left));
      expect(c.top, greaterThanOrEqualTo(s.top));
      expect(c.right, lessThanOrEqualTo(s.right));
      expect(c.bottom, lessThanOrEqualTo(s.bottom));
    });
  });

  group('nineSliceEdges 真 9-patch 边角', () {
    // @3x 图集：slice2 全宽 241*3，center 位于图集绝对 112..129（相对 slice2 112..129）。
    test('边角 = 切片像素 / srcScale，不随目标尺寸变化', () {
      final List<double> e = nineSliceEdges(
        start: 0,
        centerStart: 112,
        centerEnd: 129,
        end: 241,
        dstSize: 400,
        srcScale: 3,
      );
      expect(e[0], closeTo(112 / 3, 0.001));
      expect(e[1], closeTo((241 - 129) / 3, 0.001));
    });
    test('目标过窄时按比例缩小边角且不反转', () {
      final List<double> e = nineSliceEdges(
        start: 0,
        centerStart: 112,
        centerEnd: 129,
        end: 241,
        dstSize: 60,
        srcScale: 3,
      );
      expect(e[0] + e[1], closeTo(60, 0.001));
      expect(e[0], greaterThanOrEqualTo(0));
      expect(e[1], greaterThanOrEqualTo(0));
    });
    test('任意目标尺寸下 dx/dy 单调递增并落在 dst 内', () {
      for (final double w in <double>[20, 48, 96, 200, 480, 900]) {
        for (final double h in <double>[20, 48, 96, 200, 480]) {
          final List<double> hCaps = nineSliceEdges(
            start: 0,
            centerStart: 112,
            centerEnd: 129,
            end: 241,
            dstSize: w,
            srcScale: 3,
          );
          final List<double> vCaps = nineSliceEdges(
            start: 216,
            centerStart: 284,
            centerEnd: 304,
            end: 372,
            dstSize: h,
            srcScale: 3,
          );
          final double x0 = 10,
              x1 = x0 + hCaps[0],
              x2 = x0 + w - hCaps[1],
              x3 = x0 + w;
          final double y0 = 5,
              y1 = y0 + vCaps[0],
              y2 = y0 + h - vCaps[1],
              y3 = y0 + h;
          expect(
            x0 <= x1 && x1 <= x2 && x2 <= x3,
            isTrue,
            reason: 'dx 单调 w=$w',
          );
          expect(
            y0 <= y1 && y1 <= y2 && y2 <= y3,
            isTrue,
            reason: 'dy 单调 h=$h',
          );
          expect(x3 - x0, closeTo(w, 0.001));
          expect(y3 - y0, closeTo(h, 0.001));
        }
      }
    });
  });
}
