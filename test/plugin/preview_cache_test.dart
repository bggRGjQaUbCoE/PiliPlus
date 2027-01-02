import 'dart:async';
import 'dart:ui' as ui;

import 'package:PiliPlus/plugin/pl_player/preview_cache.dart';
import 'package:flutter_test/flutter_test.dart';

ui.Image _sheet() {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder);
  final picture = recorder.endRecording();
  final image = picture.toImageSync(2, 2);
  picture.dispose();
  return image;
}

void main() {
  final cache = PreviewCache();
  tearDown(cache.clear);

  test(
    'evicts the least recently used sheet, not the visible handle',
    () async {
      Future<ui.Image> load(String _) async => _sheet();
      for (final key in ['a', 'b', 'c', 'a', 'd']) {
        (await cache.load(key, load))!.dispose();
      }
      expect(cache.lookup('b'), isNull);
      final visible = cache.lookup('a')!;
      cache.clear();
      expect(visible.debugDisposed, isFalse);
      visible.dispose();
    },
  );

  test(
    'thermal trim releases cached sheets but not the visible handle',
    () async {
      final local = PreviewCache();
      addTearDown(local.clear);
      final visible = await local.load('a', (_) async => _sheet());
      (await local.load('b', (_) async => _sheet()))!.dispose();
      local.limit = 1;
      expect(local.lookup('a'), isNull);
      expect(visible!.debugDisposed, isFalse);
      visible.dispose();
      local.lookup('b')!.dispose();
    },
  );

  test('shares pending decode but gives each view its own handle', () async {
    final pending = Completer<ui.Image>();
    final first = cache.load('a', (_) => pending.future);
    final second = cache.load('a', (_) => fail('duplicate decode'));
    pending.complete(_sheet());
    (await first)!.dispose();
    final other = (await second)!;
    expect(other.debugDisposed, isFalse);
    other.dispose();
  });

  test(
    'clearing discards late images without disturbing a new request',
    () async {
      final pending = Completer<ui.Image>();
      final first = cache.load('a', (_) => pending.future);
      cache.clear();
      final fresh = await cache.load('a', (_) async => _sheet());
      final stale = _sheet();
      pending.complete(stale);
      expect(await first, isNull);
      expect(stale.debugDisposed, isTrue);
      final cached = cache.lookup('a')!;
      expect(cached.isCloneOf(fresh!), isTrue);
      cached.dispose();
      fresh.dispose();
    },
  );

  test('fast scrubbing keeps only the newest waiting decode', () async {
    final cache = PreviewCache()..limit = 1;
    final running = Completer<ui.Image>();
    final first = cache.load('first', (_) => running.future);
    final obsolete = cache.load('obsolete', (_) => fail('obsolete decode'));
    var started = false;
    final latest = cache.load('latest', (_) async {
      started = true;
      return _sheet();
    });
    expect(await obsolete, isNull);
    expect(started, isFalse);
    running.complete(_sheet());
    (await first)!.dispose();
    (await latest)!.dispose();
    expect(started, isTrue);
    expect(cache.lookup('first'), isNull);
    cache.clear();
  });

  test('clearing drops the waiting job and releases all callers', () async {
    final cache = PreviewCache()..limit = 1;
    final running = Completer<ui.Image>();
    final first = cache.load('first', (_) => running.future);
    final waiting = cache.load('waiting', (_) => fail('decode after clear'));
    cache.clear();
    expect(await first, isNull);
    expect(await waiting, isNull);
    final stale = _sheet();
    running.complete(stale);
    await Future<void>.delayed(Duration.zero);
    expect(stale.debugDisposed, isTrue);
  });

  test('failed loads can be retried', () async {
    expect(await cache.load('a', (_) async => null), isNull);
    (await cache.load('a', (_) async => _sheet()))!.dispose();
  });
}
