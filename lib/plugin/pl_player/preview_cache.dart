import 'dart:async';
import 'dart:ui' as ui;

class _Request {
  _Request(this.url, this.loader);
  final String url;
  final Future<ui.Image?> Function(String) loader;
  final waiters = <Completer<ui.Image?>>[];

  Future<ui.Image?> subscribe() {
    final waiter = Completer<ui.Image?>();
    waiters.add(waiter);
    return waiter.future;
  }

  void finish(ui.Image? image) {
    for (final waiter in waiters) {
      waiter.complete(image?.clone());
    }
    waiters.clear();
  }
}

class PreviewCache {
  final _images = <String, ui.Image>{};
  final _pending = <String, _Request>{};
  _Request? _queued;
  int _running = 0;
  int _limit = 3;

  set limit(int value) {
    assert(value > 0);
    _limit = value;
    _trim();
    _pump();
  }

  void _trim() {
    while (_images.length > _limit) {
      _images.remove(_images.keys.first)!.dispose();
    }
  }

  // Each caller owns its handle, even if memory pressure evicts the sheet.
  ui.Image? lookup(String url) {
    final image = _images.remove(url);
    if (image == null) return null;
    _images[url] = image;
    return image.clone();
  }

  Future<ui.Image?> load(
    String url,
    Future<ui.Image?> Function(String) loader,
  ) {
    // There is only one scrub target. Skip any obsolete work not yet started.
    final queued = _queued;
    if (queued != null && queued.url != url) {
      _pending.remove(queued.url);
      queued.finish(null);
      _queued = null;
    }
    final cached = lookup(url);
    if (cached != null) return Future.value(cached);
    final pending = _pending[url];
    if (pending != null) return pending.subscribe();
    final request = _Request(url, loader);
    final result = request.subscribe();
    _pending[url] = _queued = request;
    _pump();
    return result;
  }

  void _pump() {
    final request = _queued;
    if (request == null || _running >= (_limit == 1 ? 1 : 2)) return;
    _queued = null;
    _running++;
    unawaited(_decode(request));
  }

  Future<void> _decode(_Request request) async {
    final url = request.url;
    try {
      final image = await Future.sync(() => request.loader(url));
      if (!identical(_pending[url], request)) {
        image?.dispose();
        return;
      }
      if (image != null) {
        _images[url] = image;
        _trim();
      }
      request.finish(image);
    } catch (error, stack) {
      for (final waiter in request.waiters) {
        waiter.completeError(error, stack);
      }
    } finally {
      if (identical(_pending[url], request)) _pending.remove(url);
      _running--;
      _pump();
    }
  }

  void clear() {
    _queued = null;
    for (final request in _pending.values) {
      request.finish(null);
    }
    _pending.clear();
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
  }
}
