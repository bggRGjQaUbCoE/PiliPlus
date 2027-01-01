import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

/// 官方 619x372 五合一皮肤雪碧图（@3x）。
class InteractiveSkinAtlas {
  InteractiveSkinAtlas._({
    required this.image,
    required this.hasVisibleSlice1,
    required this.hasVisibleSlice2,
    required this.hasVisibleSlice3,
  });
  final ui.Image image;
  final bool hasVisibleSlice1;
  final bool hasVisibleSlice2;
  final bool hasVisibleSlice3;
  static const double baseWidth = 619;
  static const double baseHeight = 372;
  static const Rect baseSlice1 = Rect.fromLTWH(0, 0, 619, 216);
  static const Rect baseSlice2 = Rect.fromLTWH(0, 216, 241, 156);
  static const Rect baseSlice3 = Rect.fromLTWH(241, 216, 108, 108);
  static const Rect baseCenter1 = Rect.fromLTWH(295, 96, 29, 24);

  /// 图集绝对坐标：Slice 2 位于 (0, 216)，center 相对 Slice 2 的 (112, 68)。
  static const Rect baseCenter2 = Rect.fromLTWH(112, 284, 17, 20);
  Rect get slice1 => _scale(baseSlice1);
  Rect get slice2 => _scale(baseSlice2);
  Rect get slice3 => _scale(baseSlice3);
  Rect get center1 => _scale(baseCenter1);
  Rect get center2 => _scale(baseCenter2);
  Rect _scale(Rect r) => Rect.fromLTWH(
    r.left * image.width / baseWidth,
    r.top * image.height / baseHeight,
    r.width * image.width / baseWidth,
    r.height * image.height / baseHeight,
  );

  /// 9-patch 边角换算到逻辑像素的缩放系数：Slice 坐标按 619x372 基线映射。
  /// 标准 1857x1116 图集下为 3.0（@3x）；其它尺寸按比例跟随。
  double get srcScale => image.width / baseWidth;

  static Future<InteractiveSkinAtlas?> decode(Uint8List bytes) async {
    try {
      final ui.Codec codec = await ui.instantiateImageCodec(bytes);
      final ui.FrameInfo frame = await codec.getNextFrame();
      final ui.Image image = frame.image;
      if (image.width < baseWidth || image.height < baseHeight) {
        image.dispose();
        return null;
      }
      final double ratio = image.width / image.height;
      final double baseRatio = baseWidth / baseHeight;
      if ((ratio - baseRatio).abs() / baseRatio > 0.05) {
        image.dispose();
        return null;
      }
      final ByteData? data = await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (data == null) {
        image.dispose();
        return null;
      }
      bool visible(Rect slice) {
        final int x0 = (slice.left * image.width / baseWidth).floor().clamp(
          0,
          image.width - 1,
        );
        final int y0 = (slice.top * image.height / baseHeight).floor().clamp(
          0,
          image.height - 1,
        );
        final int x1 = ((slice.right) * image.width / baseWidth).ceil().clamp(
          1,
          image.width,
        );
        final int y1 = ((slice.bottom) * image.height / baseHeight)
            .ceil()
            .clamp(1, image.height);
        for (int y = y0; y < y1; y += 8) {
          for (int x = x0; x < x1; x += 8) {
            final int a = data.getUint8((y * image.width + x) * 4 + 3);
            if (a > 16) return true;
          }
        }
        return false;
      }

      return InteractiveSkinAtlas._(
        image: image,
        hasVisibleSlice1: visible(baseSlice1),
        hasVisibleSlice2: visible(baseSlice2),
        hasVisibleSlice3: visible(baseSlice3),
      );
    } catch (_) {
      return null;
    }
  }
}

/// 皮肤加载三级来源 + L1 LRU（6 张远程）+ 60s 坏链负缓存。
class InteractiveSkinAtlasCache {
  InteractiveSkinAtlasCache._();
  static const int maxRemoteEntries = 6;
  static const int maxBytes = 2 * 1024 * 1024;
  static const Duration timeout = Duration(seconds: 5);
  static const String defaultAsset =
      'assets/images/player_interact_default_skin.png';
  static final Map<String, Future<InteractiveSkinAtlas?>> _pending =
      <String, Future<InteractiveSkinAtlas?>>{};
  static final Map<String, InteractiveSkinAtlas> _lru =
      <String, InteractiveSkinAtlas>{};
  static final Map<String, DateTime> _badUntil = <String, DateTime>{};
  static Future<InteractiveSkinAtlas?>? _defaultFuture;

  static Future<InteractiveSkinAtlas?> defaultAtlas() {
    return _defaultFuture ??= _loadDefault();
  }

  static Future<InteractiveSkinAtlas?> _loadDefault() async {
    try {
      final ByteData data = await rootBundle.load(defaultAsset);
      return InteractiveSkinAtlas.decode(data.buffer.asUint8List());
    } catch (_) {
      return null;
    }
  }

  static String? normalizeSkinUrl(String? raw) {
    final String s = (raw ?? '').trim();
    if (s.isEmpty ||
        s.toLowerCase().endsWith('/default.png') ||
        s.toLowerCase() == 'default.png')
      return null;
    Uri? uri = Uri.tryParse(s);
    if (uri == null || uri.host.isEmpty) return null;
    if (uri.scheme == 'http') {
      if (!_allowedHost(uri.host)) return null;
      uri = uri.replace(scheme: 'https');
    }
    if (uri.scheme != 'https' || !_allowedHost(uri.host)) return null;
    return uri.toString();
  }

  static bool _allowedHost(String host) {
    final String h = host.toLowerCase();
    for (final String domain in <String>[
      'hdslb.com',
      'bilivideo.com',
      'biliimg.com',
    ]) {
      if (h == domain || h.endsWith('.' + domain)) return true;
    }
    return false;
  }

  static String fileNameForUrl(String url) {
    final Uri? uri = Uri.tryParse(url);
    String name = uri == null || uri.pathSegments.isEmpty
        ? ''
        : uri.pathSegments.last;
    name = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    if (name.length > 80 || name.isEmpty)
      name = url.hashCode.abs().toString() + '.png';
    if (!name.contains('.')) name = name + '.png';
    return name;
  }

  static Future<InteractiveSkinAtlas?> load(String? rawUrl) {
    final String? url = normalizeSkinUrl(rawUrl);
    if (url == null) return defaultAtlas();
    final InteractiveSkinAtlas? cached = _lru[url];
    if (cached != null) {
      _lru.remove(url);
      _lru[url] = cached;
      return Future<InteractiveSkinAtlas?>.value(cached);
    }
    final Future<InteractiveSkinAtlas?>? inflight = _pending[url];
    if (inflight != null) return inflight;
    final Future<InteractiveSkinAtlas?> future = _loadRemote(url)
        .whenComplete(() => _pending.remove(url));
    _pending[url] = future;
    return future;
  }

  static Future<InteractiveSkinAtlas?> _loadRemote(String url) async {
    final DateTime now = DateTime.now();
    final DateTime? bad = _badUntil[url];
    if (bad != null && now.isBefore(bad)) return defaultAtlas();
    final File? file = await _cacheFile(url);
    if (file != null && await file.exists()) {
      try {
        final InteractiveSkinAtlas? local = await InteractiveSkinAtlas.decode(
          await file.readAsBytes(),
        );
        if (local != null) {
          _remember(url, local);
          return local;
        }
      } catch (_) {}
      try {
        await file.delete();
      } catch (_) {}
    }
    final Uint8List? bytes = await _download(url);
    if (bytes != null) {
      final InteractiveSkinAtlas? atlas = await InteractiveSkinAtlas.decode(
        bytes,
      );
      if (atlas != null) {
        _remember(url, atlas);
        if (file != null) {
          try {
            await file.parent.create(recursive: true);
            final File tmp = File(file.path + '.tmp');
            await tmp.writeAsBytes(bytes, flush: true);
            await tmp.rename(file.path);
          } catch (_) {}
        }
        return atlas;
      }
    }
    _badUntil[url] = DateTime.now().add(const Duration(seconds: 60));
    return defaultAtlas();
  }

  static Future<File?> _cacheFile(String url) async {
    try {
      final Directory dir = await getTemporaryDirectory();
      return File(dir.path + '/interactive_skin/' + fileNameForUrl(url));
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List?> _download(String url) async {
    final HttpClient client = HttpClient()..connectionTimeout = timeout;
    try {
      final HttpClientRequest req = await client
          .getUrl(Uri.parse(url))
          .timeout(timeout);
      final HttpClientResponse resp = await req.close().timeout(timeout);
      if (resp.statusCode != 200) return null;
      if (resp.contentLength > maxBytes) return null;
      final List<int> data = <int>[];
      await for (final List<int> chunk in resp.timeout(timeout)) {
        data.addAll(chunk);
        if (data.length > maxBytes) return null;
      }
      return Uint8List.fromList(data);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static void _remember(String url, InteractiveSkinAtlas atlas) {
    final InteractiveSkinAtlas? old = _lru.remove(url);
    if (old != null && !identical(old, atlas)) old.image.dispose();
    _lru[url] = atlas;
    while (_lru.length > maxRemoteEntries) {
      final String key = _lru.keys.first;
      final InteractiveSkinAtlas? evicted = _lru.remove(key);
      evicted?.image.dispose();
    }
  }

  static void clear({bool disposeDefault = false}) {
    for (final InteractiveSkinAtlas a in _lru.values) {
      a.image.dispose();
    }
    _lru.clear();
    _badUntil.clear();
    _pending.clear();
    if (disposeDefault) {
      _defaultFuture = null;
    }
  }
}

/// 9-patch 边角逻辑宽度：由切片像素坐标按 [srcScale]（@3x）换算为固定 dp，
/// center 必须位于 src 内。边角保持原始逻辑尺寸不拉伸，只拉伸中间安全区；
/// 边角之和超过目标尺寸时按最小比例等比缩小，保证切片区间单调不反转。
List<double> nineSliceEdges({
  required double start,
  required double centerStart,
  required double centerEnd,
  required double end,
  required double dstSize,
  required double srcScale,
}) {
  final double scale = srcScale <= 0 ? 1.0 : srcScale;
  double capA = math.max(0.0, (centerStart - start) / scale);
  double capB = math.max(0.0, (end - centerEnd) / scale);
  if (capA + capB > dstSize && dstSize > 0) {
    final double k = dstSize / (capA + capB);
    capA *= k;
    capB *= k;
  }
  return <double>[capA, capB];
}

/// 将 619x372 图集里的任意切片按真 9-patch 拉伸绘制。
///
/// [src] 为图集中的切片矩形，[center] 为**图集绝对坐标**的中间安全区，
/// 必须严格位于 [src] 内部；[dst] 为目标绘制矩形。
void drawNineSlice(
  Canvas canvas,
  ui.Image image,
  Rect src,
  Rect center,
  Rect dst, {
  Color? overlay,
  double srcScale = 3.0,
}) {
  assert(
    center.left >= src.left &&
        center.top >= src.top &&
        center.right <= src.right &&
        center.bottom <= src.bottom,
    'nine-slice center $center 必须位于 src $src 内',
  );
  if (dst.width <= 0 || dst.height <= 0 || src.width <= 0 || src.height <= 0) {
    if (overlay != null) {
      canvas.drawRect(dst, Paint()..color = overlay);
    }
    return;
  }
  final Rect c = Rect.fromLTRB(
    center.left.clamp(src.left, src.right).toDouble(),
    center.top.clamp(src.top, src.bottom).toDouble(),
    center.right.clamp(src.left, src.right).toDouble(),
    center.bottom.clamp(src.top, src.bottom).toDouble(),
  );
  final List<double> hCaps = nineSliceEdges(
    start: src.left,
    centerStart: c.left,
    centerEnd: c.right,
    end: src.right,
    dstSize: dst.width,
    srcScale: srcScale,
  );
  final List<double> vCaps = nineSliceEdges(
    start: src.top,
    centerStart: c.top,
    centerEnd: c.bottom,
    end: src.bottom,
    dstSize: dst.height,
    srcScale: srcScale,
  );
  final List<double> sx = <double>[src.left, c.left, c.right, src.right];
  final List<double> sy = <double>[src.top, c.top, c.bottom, src.bottom];
  final List<double> dx = <double>[
    dst.left,
    dst.left + hCaps[0],
    dst.right - hCaps[1],
    dst.right,
  ];
  final List<double> dy = <double>[
    dst.top,
    dst.top + vCaps[0],
    dst.bottom - vCaps[1],
    dst.bottom,
  ];
  final Paint paint = Paint()..filterQuality = FilterQuality.medium;
  for (int i = 0; i < 3; i++) {
    for (int j = 0; j < 3; j++) {
      final Rect s = Rect.fromLTRB(sx[i], sy[j], sx[i + 1], sy[j + 1]);
      final Rect d = Rect.fromLTRB(dx[i], dy[j], dx[i + 1], dy[j + 1]);
      if (s.width <= 0 || s.height <= 0 || d.width <= 0 || d.height <= 0)
        continue;
      canvas.drawImageRect(image, s, d, paint);
    }
  }
  if (overlay != null) {
    final Paint p = Paint()..color = overlay;
    canvas.drawRect(dst, p);
  }
}

class SkinNineSlicePainter extends CustomPainter {
  const SkinNineSlicePainter({
    required this.atlas,
    required this.slice,
    required this.center,
    this.overlay,
  });
  final InteractiveSkinAtlas atlas;
  final Rect slice;
  final Rect center;
  final Color? overlay;
  @override
  void paint(Canvas canvas, Size size) {
    drawNineSlice(
      canvas,
      atlas.image,
      slice,
      center,
      Offset.zero & size,
      overlay: overlay,
      srcScale: atlas.srcScale,
    );
  }

  @override
  bool shouldRepaint(covariant SkinNineSlicePainter old) =>
      old.atlas != atlas || old.slice != slice || old.overlay != overlay;
}

class SkinSlicePainter extends CustomPainter {
  const SkinSlicePainter({required this.atlas, required this.slice});
  final InteractiveSkinAtlas atlas;
  final Rect slice;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(
      atlas.image,
      slice,
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(covariant SkinSlicePainter old) =>
      old.atlas != atlas || old.slice != slice;
}
