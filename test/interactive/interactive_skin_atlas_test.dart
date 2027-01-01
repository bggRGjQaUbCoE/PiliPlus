import 'dart:ui' show Rect;
import 'package:PiliPlus/pages/video/interactive/interactive_skin_atlas.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('InteractiveSkinAtlas URL 与缓存命名', () {
    test('白名单 HTTPS 与 http 自动升级', () {
      expect(InteractiveSkinAtlasCache.normalizeSkinUrl('https://i0.hdslb.com/bfs/app/skin.png'), 'https://i0.hdslb.com/bfs/app/skin.png');
      expect(InteractiveSkinAtlasCache.normalizeSkinUrl('http://i0.hdslb.com/bfs/app/skin.png'), 'https://i0.hdslb.com/bfs/app/skin.png');
      expect(InteractiveSkinAtlasCache.normalizeSkinUrl('https://evil.com/skin.png'), isNull);
      expect(InteractiveSkinAtlasCache.normalizeSkinUrl('https://hdslb.com.evil.com/skin.png'), isNull);
      expect(InteractiveSkinAtlasCache.normalizeSkinUrl('file:///tmp/skin.png'), isNull);
      expect(InteractiveSkinAtlasCache.normalizeSkinUrl('default.png'), isNull);
      expect(InteractiveSkinAtlasCache.normalizeSkinUrl(''), isNull);
    });
    test('文件名清洗防路径穿越', () {
      final String name = InteractiveSkinAtlasCache.fileNameForUrl('https://i0.hdslb.com/bfs/app/../a b.png');
      expect(name.contains('/'), isFalse);
      expect(name.contains(' '), isFalse);
      expect(name.endsWith('.png'), isTrue);
    });
    test('切片几何与图集基准一致', () {
      expect(InteractiveSkinAtlas.baseSlice1, const Rect.fromLTWH(0, 0, 619, 216));
      expect(InteractiveSkinAtlas.baseSlice2, const Rect.fromLTWH(0, 216, 241, 156));
      expect(InteractiveSkinAtlas.baseSlice3, const Rect.fromLTWH(241, 216, 108, 108));
    });
  });
}