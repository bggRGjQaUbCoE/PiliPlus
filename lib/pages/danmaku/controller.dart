import 'dart:collection';
import 'dart:io' show File;

import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliPlus/grpc/dm.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/danmaku/segment_retry.dart';
import 'package:PiliPlus/pages/danmaku/segment_window.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/danmaku_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:path/path.dart' as path;

class PlDanmakuController {
  PlDanmakuController(
    this._cid,
    this._plPlayerController,
    this._isFileSource,
  ) : _mergeDanmaku = _plPlayerController.mergeDanmaku;

  final bool _mergeDanmaku;
  final bool _isFileSource;
  late final _isLogin = Accounts.main.isLogin;
  final PlPlayerController _plPlayerController;

  final _local = <int, List<DanmakuElem>>{};
  final _window = SegmentWindow<DanmakuElem>();

  int _cid;
  var _retry = SegmentRetry();
  final _clock = Stopwatch()..start();
  bool _disposed = false;

  void dispose() {
    _disposed = true;
    _local.clear();
    _window.clear();
  }

  void reset(int cid) {
    _cid = cid;
    _local.clear();
    _window.clear();
    _retry = SegmentRetry();
    _fileDmLoaded = false;
  }

  Future<void> queryDanmaku(int segmentIndex) async {
    if (_isFileSource || _disposed) return;
    if (_window[segmentIndex] != null ||
        !_retry.canRequest(segmentIndex, _clock.elapsedMilliseconds)) {
      return;
    }
    final slot = _window.begin(segmentIndex);
    final LoadingState<DmSegMobileReply> res;
    try {
      res = await DmGrpc.dmSegMobile(
        cid: _cid,
        segmentIndex: segmentIndex + 1,
      );
    } on Exception {
      if (identical(slot, _window[segmentIndex])) _recordFailure(segmentIndex);
      return;
    }

    if (!identical(slot, _window[segmentIndex])) return;
    if (res case Success(:final response)) {
      _retry.succeeded(segmentIndex);
      if (response.state == 1) {
        _plPlayerController.dmState.add(_cid);
      }
      _handleDanmaku(response.elems, slot);
    } else {
      _recordFailure(segmentIndex);
    }
  }

  void _recordFailure(int segmentIndex) {
    _window.remove(segmentIndex);
    _retry.failed(segmentIndex, _clock.elapsedMilliseconds);
  }

  void _handleDanmaku(
    List<DanmakuElem> elems,
    Map<int, List<DanmakuElem>> target,
  ) {
    if (_disposed || elems.isEmpty) return;
    final uniques = HashMap<String, DanmakuElem>();
    final filters = _plPlayerController.filters;
    final shouldFilter = filters.count != 0;
    for (final element in elems) {
      if (_isLogin) {
        element.isSelf = element.midHash == _plPlayerController.midHash;
      }

      if (!element.isSelf) {
        if (_mergeDanmaku) {
          final elem = uniques[element.content];
          if (elem == null) {
            uniques[element.content] = element..count = 1;
          } else {
            elem.count++;
            continue;
          }
        }

        if (shouldFilter && filters.remove(element)) {
          continue;
        }
      }

      final int pos = element.progress ~/ 100; //每0.1秒存储一次
      (target[pos] ??= []).add(element);
    }
  }

  List<DanmakuElem>? getCurrentDanmaku(int progress) {
    if (_isFileSource) {
      initFileDmIfNeeded();
      return _local[progress ~/ 100];
    }
    final segment = DmUtils.calcSegment(progress);
    if (_window.moveTo(segment)) _retry.retainAround(segment);
    final slot = _window[segment];
    if (slot == null) {
      if (_retry.canRequest(segment, _clock.elapsedMilliseconds)) {
        queryDanmaku(segment);
      }
      return null;
    }
    return slot[progress ~/ 100];
  }

  bool _fileDmLoaded = false;

  void initFileDmIfNeeded() {
    if (_fileDmLoaded) return;
    _fileDmLoaded = true;
    _initFileDm();
  }

  @pragma('vm:notify-debugger-on-exception')
  Future<void> _initFileDm() async {
    try {
      final cid = _cid;
      final file = File(
        path.join(
          (_plPlayerController.dataSource as FileSource).dir,
          PathUtils.danmakuName,
        ),
      );
      if (!file.existsSync()) return;
      final bytes = await file.readAsBytes();
      if (cid != _cid || bytes.isEmpty) return;
      final elem = DmSegMobileReply.fromBuffer(bytes).elems;
      _handleDanmaku(elem, _local);
    } catch (e, s) {
      Utils.reportError(e, s);
    }
  }
}
