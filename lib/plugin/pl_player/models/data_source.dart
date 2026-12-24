import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:path/path.dart' as path;

sealed class DataSource {
  final String videoSource;
  final String? audioSource;

  DataSource({
    required this.videoSource,
    required this.audioSource,
  });
}

class NetworkSource extends DataSource {
  NetworkSource({
    required super.videoSource,
    required super.audioSource,
    this.refresh,
  });

  /// Fetches fresh URLs. Returns `null` if the request is stale or fails.
  ///
  /// `isCurrent` reports whether the player still uses this source.
  final Future<RefreshResult?> Function(bool Function() isCurrent)? refresh;

  static final _deadline = RegExp(r'[?&]deadline=(\d+)');

  /// Whether any URL's `deadline` (Unix seconds) has passed.
  bool get isExpired {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    for (final source in [videoSource, audioSource]) {
      if (source == null) continue;

      for (final match in _deadline.allMatches(source)) {
        final deadline = int.tryParse(match.group(1)!);
        if (deadline != null && now >= deadline) return true;
      }
    }

    return false;
  }
}

typedef RefreshResult = ({
  NetworkSource source,
  int? rotate,
  Volume? volume,

  /// Applies the fetched page state once the new player source has opened.
  bool Function() commit,
});

class FileSource extends DataSource {
  final String dir;
  final bool isMp4;

  FileSource({
    required this.dir,
    required this.isMp4,
    required bool hasDashAudio,
    required String typeTag,
  }) : super(
         videoSource: path.join(
           dir,
           typeTag,
           isMp4 ? PathUtils.videoNameType1 : PathUtils.videoNameType2,
         ),
         audioSource: isMp4 || !hasDashAudio
             ? null
             : path.join(dir, typeTag, PathUtils.audioNameType2),
       );
}
